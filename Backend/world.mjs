import { ClubError, schedule, validated } from './club.mjs'

const schema = [
  'CREATE TABLE IF NOT EXISTS writers (id TEXT PRIMARY KEY, credential TEXT NOT NULL UNIQUE, suspended INTEGER NOT NULL DEFAULT 0)',
  'CREATE TABLE IF NOT EXISTS captions (seq INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT NOT NULL UNIQUE, writer TEXT NOT NULL REFERENCES writers(id) ON DELETE CASCADE, ticket TEXT NOT NULL, day TEXT NOT NULL, slot INTEGER NOT NULL, message TEXT NOT NULL, sent INTEGER NOT NULL, held INTEGER NOT NULL DEFAULT 0, laughs INTEGER NOT NULL DEFAULT 0, score INTEGER NOT NULL DEFAULT 0, UNIQUE(writer, ticket), UNIQUE(writer, day, slot))',
  'CREATE INDEX IF NOT EXISTS timeline ON captions(held, seq DESC)',
  'CREATE INDEX IF NOT EXISTS byPhoto ON captions(day, slot, held, seq DESC)',
  'CREATE INDEX IF NOT EXISTS dailyBest ON captions(day, held, score DESC)',
  'CREATE TABLE IF NOT EXISTS reactions (post TEXT NOT NULL REFERENCES captions(id) ON DELETE CASCADE, writer TEXT NOT NULL REFERENCES writers(id) ON DELETE CASCADE, eligible INTEGER NOT NULL, PRIMARY KEY(post, writer))',
  'CREATE INDEX IF NOT EXISTS reactionsByWriter ON reactions(writer)',
  'CREATE TABLE IF NOT EXISTS reports (post TEXT NOT NULL REFERENCES captions(id) ON DELETE CASCADE, reporter TEXT NOT NULL REFERENCES writers(id) ON DELETE CASCADE, reason TEXT NOT NULL, sent INTEGER NOT NULL, resolved INTEGER, PRIMARY KEY(post, reporter))',
  'CREATE INDEX IF NOT EXISTS reportsByWriter ON reports(reporter)',
  'CREATE TABLE IF NOT EXISTS retired (credential TEXT NOT NULL, ticket TEXT NOT NULL, until INTEGER NOT NULL, PRIMARY KEY(credential, ticket))',
  'CREATE INDEX IF NOT EXISTS expires ON retired(until)'
]

export function setupWorld(sql) {
  for (const statement of schema) sql.exec(statement)
}

function check(ok, code = 'invalid', status = 400) {
  if (!ok) throw new ClubError(code, status)
}

function uuid(value) {
  check(typeof value === 'string' && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(value))
  return value
}

function photo(input, now) {
  const { evening } = schedule(input.day, now)
  check(input.slot === 9 || input.slot === 18)
  check(input.slot !== 18 || now >= evening, 'future')
}

export function publicCaption(value) {
  const message = validated(value, 40)
  const line = message.normalize('NFKC').toLowerCase().replace(/[\p{Cf}\s]/gu, '')
  check(!/[@＠]|(?:\p{Nd}[-().ー–−]*){9,}|(?:\w+\.)+(?:com|net|org|jp|io|app|dev|co|me|xyz|ru|cn)(?:$|[/?#])|(?:kill|hurt)yourself|(?:i[l’']*|iwill)killyou|gokillyourself|自殺しろ|ぶっ殺|自害しろ|去死|杀了你|殺了你|죽어라|죽여버|mátate|vamatart[eé]|vaimorrer|tötedich|tue-toi|くたばれ/u.test(line), 'content')
  return message
}

const pageSize = 20

function published(all, reader, day, slot) {
  return !!reader && all('SELECT 1 FROM captions WHERE writer=? AND day=? AND slot=? AND held=0', reader, day, slot).length > 0
}

function readPage(all, reader, input, now) {
  const before = input.before ?? Number.MAX_SAFE_INTEGER
  check(Number.isSafeInteger(before) && before > 0)
  const filtered = input.day !== undefined || input.slot !== undefined
  if (filtered) photo(input, now)
  if (filtered && !published(all, reader, input.day, input.slot)) {
    return { items: [], next: null, locked: [{ day: input.day, slot: input.slot }] }
  }
  if (!reader) return { items: [], next: null, locked: [] }
  const condition = filtered ? ' AND c.day=? AND c.slot=?' : ''
  const params = filtered ? [input.day, input.slot] : []
  const rows = all(
    'SELECT c.seq,c.id,c.writer AS author,c.day,c.slot,c.message,' +
    ' CASE WHEN c.writer=? THEN c.ticket END AS ticket,' +
    ' c.laughs,c.score,' +
    ' EXISTS (SELECT 1 FROM reactions WHERE post=c.id AND writer=?) AS reacted' +
    ' FROM captions c WHERE c.held=0 AND c.seq < ?' + condition +
    ' ORDER BY c.seq DESC LIMIT ?', reader, reader, before, ...params, pageSize + 1)
  const more = rows.length > pageSize
  if (more) rows.pop()
  const next = more ? rows[rows.length - 1].seq : null
  const items = []
  const locked = []
  const access = new Map()
  const scores = new Map()
  for (const item of rows) {
    if (!filtered) {
      const { day, slot } = item
      const key = day + '/' + slot
      if (!access.has(key)) {
        access.set(key, published(all, reader, day, slot))
        if (!access.get(key)) locked.push({ day, slot })
      }
      if (!access.get(key)) continue
    }
    delete item.seq
    item.reacted = Boolean(item.reacted)
    const { close } = schedule(item.day, now)
    if (item.score > 0 && now >= close && !scores.has(item.day)) {
      const [best] = all('SELECT score FROM captions WHERE day=? AND held=0 ORDER BY score DESC LIMIT 1', item.day)
      scores.set(item.day, best.score)
    }
    item.best = item.score === scores.get(item.day)
    delete item.score
    items.push(item)
  }
  return { items, next, locked }
}

export function worldAction(sql, credential, input, now) {
  const exec = (query, ...params) => sql.exec(query, ...params)
  const all = (query, ...params) => exec(query, ...params).toArray()
  const one = (query, ...params) => all(query, ...params)[0]
  const { action } = input
  const account = one('SELECT id,suspended FROM writers WHERE credential=?', credential)
  const reader = account?.id ?? ''
  if (action === 'feed') return readPage(all, account?.suspended ? '' : reader, input, now)
  if (action === 'status') {
    const row = one('SELECT id,held FROM captions WHERE writer=? AND ticket=?', reader, uuid(input.ticket))
    return row ? { state: row.held ? 'held' : 'public', post: row.id } : { state: 'absent' }
  }
  const retire = ticket => {
    exec('DELETE FROM retired WHERE until<=?', now)
    exec('INSERT OR REPLACE INTO retired VALUES(?,?,?)', credential, ticket, now + 86400000)
  }
  if (action === 'withdraw') {
    const ticket = uuid(input.ticket)
    retire(ticket)
    exec('DELETE FROM captions WHERE writer=? AND ticket=?', reader, ticket)
    return { ok: true }
  }
  if (action === 'erase') {
    retire('*')
    exec('UPDATE captions SET laughs=laughs-1, score=score-r.eligible FROM reactions r WHERE r.writer=? AND captions.id=r.post', reader)
    exec('DELETE FROM writers WHERE id=?', reader)
    return { ok: true }
  }
  check(!account?.suspended, 'suspended', 403)
  check(!one("SELECT 1 FROM retired WHERE credential=? AND ticket='*' AND until>?", credential, now), 'retired', 409)
  const writer = () => {
    if (account) return account.id
    const id = crypto.randomUUID()
    exec('INSERT INTO writers(id,credential) VALUES(?,?)', id, credential)
    return id
  }
  if (action === 'publish') {
    const ticket = uuid(input.ticket)
    check(!one('SELECT 1 FROM retired WHERE credential=? AND ticket=? AND until>?', credential, ticket, now), 'retired', 409)
    photo(input, now)
    const message = publicCaption(input.message)
    const author = writer()
    const previous = one('SELECT * FROM captions WHERE writer=? AND (ticket=? OR (day=? AND slot=?))', author, ticket, input.day, input.slot)
    if (previous) {
      check(previous.ticket === ticket && previous.day === input.day && previous.slot === input.slot && previous.message === message, 'conflict', 409)
      return { state: previous.held ? 'held' : 'public', post: previous.id }
    }
    const post = crypto.randomUUID()
    exec('INSERT INTO captions(id,writer,ticket,day,slot,message,sent) VALUES(?,?,?,?,?,?,?)',
      post, author, ticket, input.day, input.slot, message, now)
    return { state: 'public', post }
  }
  check(action === 'laugh' || action === 'report')
  const post = uuid(input.post)
  const item = one('SELECT writer,held,day,slot,laughs FROM captions WHERE id=?', post)
  check(item, 'gone', 404)
  check(reader !== item.writer, 'self', 403)
  check(published(all, reader, item.day, item.slot), 'locked', 403)
  if (action === 'report') {
    check(['abuse', 'privacy', 'spam', 'other'].includes(input.reason))
    const reporter = reader
    exec('INSERT OR IGNORE INTO reports(post,reporter,reason,sent) VALUES(?,?,?,?)', post, reporter, input.reason, now)
    if (one('SELECT 1 FROM reports WHERE post=? AND reporter=? AND resolved IS NULL', post, reporter)) {
      exec('UPDATE captions SET held=1 WHERE id=?', post)
    }
    return { ok: true }
  }
  check(!item.held, 'gone', 404)
  const eligible = now < schedule(item.day, now).close ? 1 : 0
  const added = one('INSERT OR IGNORE INTO reactions VALUES(?,?,?) RETURNING post', post, reader, eligible)
  if (added) exec('UPDATE captions SET laughs=laughs+1, score=score+? WHERE id=?', eligible, post)
  return { ok: true, laughs: item.laughs + (added ? 1 : 0) }
}

export function reviewWorld(sql, decision, now) {
  if (decision.action === 'queue') {
    return sql.exec('SELECT c.id,c.day,c.slot,c.message,r.reason,r.sent FROM reports r JOIN captions c ON c.id=r.post WHERE r.resolved IS NULL ORDER BY r.sent LIMIT 20').toArray()
  }
  const post = uuid(decision.post)
  check(['restore', 'remove', 'suspend'].includes(decision.action))
  check(sql.exec('SELECT id FROM captions WHERE id=? AND held=1', post).toArray().length === 1, 'gone', 404)
  if (decision.action === 'suspend') {
    sql.exec('UPDATE writers SET suspended=1 WHERE id=(SELECT writer FROM captions WHERE id=?)', post)
    sql.exec('UPDATE captions SET held=1 WHERE writer=(SELECT writer FROM captions WHERE id=?)', post)
  } else if (decision.action === 'restore') {
    sql.exec('UPDATE captions SET held=0 WHERE id=? AND writer IN (SELECT id FROM writers WHERE suspended=0)', post)
  }
  sql.exec('UPDATE reports SET resolved=? WHERE post=? AND resolved IS NULL', now, post)
  return { ok: true }
}
