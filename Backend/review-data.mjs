import { reviewWorld } from './world.mjs'

const reasons = ['abuse', 'privacy', 'spam', 'other']
const actions = new Set(['restore', 'delete', 'suspend', 'suspendDelete', 'close'])
const pageSize = 20

function pending(sql, post = null, cursor = null) {
  const restrict = post ? ' AND post=?' : ''
  const page = cursor ? ' AND (COALESCE(r.latest,c.sent),c.seq)<(?,?)' : ''
  return sql.exec(
    'WITH pending AS (' +
    'SELECT post,MAX(sent) latest,MAX(rowid) lastRow,COUNT(*) total,' +
    reasons.map(reason => "SUM(reason='" + reason + "') " + reason).join(',') +
    ' FROM reports WHERE resolved IS NULL' + restrict + ' GROUP BY post UNION ALL ' +
    'SELECT p.post,NULL,NULL,0,0,0,0,0 FROM pendingReviews p WHERE NOT EXISTS ' +
    '(SELECT 1 FROM reports WHERE post=p.post AND resolved IS NULL)' + restrict + ') ' +
    'SELECT r.*,c.seq,c.sent,c.day,c.slot,c.message,COALESCE(sig.pen,s.pen) AS pen,w.suspended,w.storeKey IS NOT NULL AS linked FROM pending r ' +
    'JOIN captions c ON c.id=r.post JOIN writers w ON w.id=c.writer LEFT JOIN showcase s ON s.post=c.id LEFT JOIN signatures sig ON sig.post=c.id ' +
    'WHERE c.held=1' + page + ' ORDER BY COALESCE(r.latest,c.sent) DESC,c.seq DESC LIMIT ?',
    ...(post ? [post, post] : []), ...(cursor ?? []), post ? 1 : pageSize + 1
  ).toArray()
}

function version(row) {
  return [row.lastRow, row.total, row.suspended, row.pen !== null, row.linked].join('.')
}

export function listReviews(sql, now, cursor) {
  const rows = pending(sql, null, cursor)
  const view = { until: now + 180_000, entries: [] }
  const items = rows.slice(0, pageSize).map(row => {
    const ref = crypto.randomUUID()
    view.entries.push({ ref, seq: row.seq, version: version(row) })
    return {
      ref, day: row.day, slot: row.slot, message: row.message, pen: row.pen,
      reported: row.latest, suspended: !!row.suspended,
      reasons: Object.fromEntries(reasons.filter(key => row[key]).map(key => [key, row[key]]))
    }
  })
  if (rows.length > pageSize) {
    view.next = crypto.randomUUID()
  }
  return { view, page: { items, next: view.next ?? null } }
}

function currentRow(sql, item) {
  if (!item) return
  const [caption] = sql.exec('SELECT id FROM captions WHERE seq=?', item.seq).toArray()
  if (!caption) return
  const [row] = pending(sql, caption.id)
  if (row && item.version === version(row)) return row
}

export function nextCursor(sql, view, ref, now) {
  if (!view?.next || view.next !== ref || now >= view.until) return
  const row = currentRow(sql, view.entries.at(-1))
  if (row) return [row.latest ?? row.sent, row.seq]
}

export function reviewTarget(sql, view, operation, ref, now) {
  if (!actions.has(operation) || !view || now >= view.until) return
  const row = currentRow(sql, view.entries.find(entry => entry.ref === ref))
  if (!row) return
  if (row.suspended && !['close', 'delete'].includes(operation)) return
  if (!row.suspended && operation === 'close') return
  return row.post
}

export function decideReview(sql, view, { operation, ref }, now) {
  const post = reviewTarget(sql, view, operation, ref, now)
  if (!post) return false
  if (operation === 'suspend' || operation === 'suspendDelete') {
    reviewWorld(sql, { action: 'suspend', post }, now)
  }
  if (operation === 'delete' || operation === 'suspendDelete') {
    sql.exec('DELETE FROM retired WHERE until<=?', now)
    sql.exec('INSERT OR REPLACE INTO retired(credential,ticket,until) ' +
      'SELECT w.credential,c.ticket,? FROM captions c JOIN writers w ON c.writer=w.id WHERE c.id=? AND c.held=1',
      now + 86_400_000, post)
    sql.exec('DELETE FROM captions WHERE id=? AND held=1', post)
  } else if (operation !== 'suspend') {
    reviewWorld(sql, { action: operation === 'restore' ? 'restore' : 'remove', post }, now)
  }
  return true
}
