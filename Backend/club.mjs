const schema = [
  "CREATE TABLE IF NOT EXISTS accounts (id TEXT PRIMARY KEY, credential TEXT UNIQUE NOT NULL, name TEXT NOT NULL)",
  "CREATE TABLE IF NOT EXISTS circles (id TEXT PRIMARY KEY, name TEXT NOT NULL, host TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, invite TEXT UNIQUE, expires INTEGER)",
  "CREATE TABLE IF NOT EXISTS members (circle TEXT REFERENCES circles(id) ON DELETE CASCADE, user TEXT REFERENCES accounts(id) ON DELETE CASCADE, PRIMARY KEY(circle, user))",
  "CREATE INDEX IF NOT EXISTS groupsByUser ON members(user, circle)",
  "CREATE TABLE IF NOT EXISTS posts (id TEXT PRIMARY KEY, circle TEXT NOT NULL, author TEXT NOT NULL, entry TEXT NOT NULL, day TEXT NOT NULL, slot INTEGER NOT NULL, message TEXT NOT NULL, at INTEGER NOT NULL, FOREIGN KEY(circle, author) REFERENCES members(circle, user) ON DELETE CASCADE, UNIQUE(circle, author, day, slot), UNIQUE(author, entry, circle))",
  "CREATE INDEX IF NOT EXISTS daily ON posts(circle, day, slot)",
  "CREATE TABLE IF NOT EXISTS laughs (post TEXT REFERENCES posts(id) ON DELETE CASCADE, circle TEXT NOT NULL, user TEXT NOT NULL, at INTEGER NOT NULL, PRIMARY KEY(post, user), FOREIGN KEY(circle, user) REFERENCES members(circle, user) ON DELETE CASCADE)",
  "CREATE INDEX IF NOT EXISTS laughsByMember ON laughs(circle, user)"
]

export class ClubError extends Error {
  constructor(code, status = 400) {
    super(code)
    this.status = status
  }
}

function requireValue(ok, code = 'invalid', status = 400) {
  if (!ok) throw new ClubError(code, status)
}

function id(value) {
  requireValue(typeof value === 'string' && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(value))
  return value
}

export const counter = new Intl.Segmenter('ja', { granularity: 'grapheme' })

export function validated(value, max) {
  requireValue(typeof value === 'string' && value.length <= max * 16)
  const result = value.trim().normalize('NFC')
  requireValue(result.length && [...counter.segment(result)].length <= max, 'length')
  requireValue(!/[\p{Cc}\u2028\u2029\u202a-\u202e\u2066-\u2069\u200b\ufeff]/u.test(result), 'invalid')
  requireValue(/[\p{Letter}\p{Number}\p{Punctuation}\p{Symbol}]/u.test(result), 'length')
  const text = result.normalize('NFKC').toLowerCase().replace(/[\s\u200c-\u200f]/g, '')
  requireValue(!/(https?:|www\.|[\w.%-]+@[\w.-]+\.\w+|(?:\d[-().ー–−]*){9,}|死ね|しねよ|殺す|消えろ|[都道府県].{1,14}[市区町村].{1,12}\d)/u.test(text), 'content')
  return result
}

export function schedule(day, now) {
  requireValue(typeof day === 'string' && /^20\d{2}-\d{2}-\d{2}$/.test(day) && day >= '2026-12-27')
  const morning = Date.parse(day + 'T09:00:00+09:00')
  requireValue(Number.isFinite(morning) && new Date(morning).toISOString().slice(0, 10) === day)
  requireValue(now >= morning, 'future')
  return { evening: morning + 9 * 3600000, close: morning + 12 * 3600000 }
}

export function initialize(sql) {
  for (const statement of schema) sql.exec(statement)
}

export function operate(sql, credential, input, now, inviteHash) {
  const all = (stmt, ...params) => sql.exec(stmt, ...params).toArray()
  const one = (stmt, ...params) => all(stmt, ...params)[0]
  const exec = (stmt, ...params) => sql.exec(stmt, ...params)
  const { action } = input
  let person = one('SELECT id, name FROM accounts WHERE credential=?', credential)
  const invitations = () => {
    requireValue(inviteHash, 'expired', 410)
    const row = one('SELECT id,name FROM circles WHERE invite=? AND expires>?', inviteHash, now)
    requireValue(row, 'expired', 410)
    return row
  }
  if (action === 'preview') return { preview: invitations() }
  const overview = () => {
    if (!person) return { circles: [] }
    const circles = all('SELECT c.id, c.name, c.host, (SELECT COUNT(*) FROM members WHERE circle=c.id) AS size FROM members m JOIN circles c ON c.id=m.circle WHERE m.user=? ORDER BY m.rowid', person.id)
    return { me: person, circles }
  }
  if (action === 'list') return overview()
  if (action === 'erase') {
    exec('DELETE FROM accounts WHERE credential=?', credential)
    return { circles: [] }
  }
  if (action === 'create' || action === 'join') {
    const nickname = validated(input.nickname, 12)
    if (!person) {
      person = { id: crypto.randomUUID(), name: nickname }
      exec('INSERT INTO accounts VALUES(?,?,?)', person.id, credential, nickname)
    }
    const mine = overview().circles
    if (action === 'create' && mine.some(c => c.id === input.circle && c.host === person.id)) return overview()
    requireValue(mine.length < 12, 'limit')
    let circle
    if (action === 'create') {
      circle = id(input.circle)
      const name = validated(input.name, 16)
      requireValue(!one('SELECT id FROM circles WHERE id=?', circle), 'conflict', 409)
      requireValue(!mine.some(c => c.name === name && c.host === person.id), 'duplicate', 409)
      exec('INSERT INTO circles(id,name,host) VALUES(?,?,?)', circle, name, person.id)
    } else {
      circle = invitations().id
      requireValue(!mine.some(c => c.id === circle), 'member', 409)
      requireValue(one('SELECT COUNT(*) AS n FROM members WHERE circle=?', circle).n < 24, 'full')
      exec('UPDATE circles SET invite=NULL,expires=NULL WHERE id=?', circle)
    }
    exec('INSERT INTO members VALUES(?,?)', circle, person.id)
    return { ...overview(), selected: circle }
  }
  if (action === 'forget') {
    if (person) exec('DELETE FROM posts WHERE author=? AND entry=?', person.id, id(input.entry))
    return { ok: true }
  }
  requireValue(person, 'access', 403)
  const user = person.id
  if (action === 'rename') {
    person.name = validated(input.nickname, 12)
    exec('UPDATE accounts SET name=? WHERE id=?', person.name, user)
    return overview()
  }
  const circle = id(input.circle)
  const group = one('SELECT c.* FROM members m JOIN circles c ON m.circle=c.id WHERE m.circle=? AND m.user=?', circle, user)
  requireValue(group, 'access', 403)
  const owner = group.host === user
  const checkHost = () => requireValue(owner, 'host', 403)
  if (action === 'invite' || action === 'revoke') {
    checkHost()
    const expires = now + 48 * 3600000
    const active = action === 'invite'
    requireValue(!active || inviteHash)
    exec('UPDATE circles SET invite=?,expires=? WHERE id=?', active ? inviteHash : null, active ? expires : null, circle)
    return active ? { expires } : { ok: true }
  }
  if (action === 'close') {
    checkHost()
    exec('DELETE FROM circles WHERE id=?', circle)
    return overview()
  }
  if (action === 'leave' || action === 'remove') {
    if (action === 'remove') checkHost()
    const target = action === 'leave' ? user : id(input.member)
    requireValue(target !== group.host, 'host', 403)
    exec('DELETE FROM members WHERE circle=? AND user=?', circle, target)
    return overview()
  }
  const day = input.day
  const { evening, close } = schedule(day, now)
  if (action === 'post') {
    const message = validated(input.message, 40)
    const entry = id(input.entry)
    const slot = input.slot
    requireValue(slot === 9 || slot === 18)
    requireValue(slot !== 18 || now >= evening, 'future')
    const existing = one('SELECT entry, message FROM posts WHERE circle=? AND author=? AND day=? AND slot=?', circle, user, day, slot)
    if (existing) {
      requireValue(existing.entry === entry && existing.message === message, 'conflict', 409)
    } else {
      requireValue(!one('SELECT id FROM posts WHERE circle=? AND author=? AND entry=?', circle, user, entry), 'conflict', 409)
      exec('INSERT INTO posts VALUES(?,?,?,?,?,?,?,?)', crypto.randomUUID(), circle, user, entry, day, slot, message, now)
    }
  } else if (action === 'laugh' || action === 'unshare') {
    const post = id(input.post)
    const item = one('SELECT author FROM posts WHERE circle=? AND day=? AND id=?', circle, day, post)
    if (action === 'laugh') {
      requireValue(item, 'gone', 404)
      requireValue(item.author !== user, 'self', 403)
      exec('INSERT OR IGNORE INTO laughs VALUES(?,?,?,?)', post, circle, user, now)
    } else if (item) {
      requireValue(item.author === user, 'author', 403)
      exec('DELETE FROM posts WHERE id=?', post)
    }
  } else requireValue(action === 'feed')
  const members = all('SELECT a.id,a.name FROM members m JOIN accounts a ON a.id=m.user WHERE m.circle=? ORDER BY m.rowid', circle)
  const items = all('SELECT id,slot,message,author,at,CASE WHEN author=? THEN entry END AS entry FROM posts WHERE circle=? AND day=? ORDER BY at,id', user, circle, day)
  const likes = all('SELECT l.post,l.user,l.at FROM posts p JOIN laughs l ON p.id=l.post WHERE p.circle=? AND p.day=? ORDER BY l.at', circle, day)
  const winner = new Set()
  let top = 0
  for (const item of items) {
    const reactions = likes.filter(l => l.post === item.id)
    item.laughs = reactions.map(l => l.user)
    if (now < close || item.at >= close) continue
    const score = reactions.filter(l => l.at < close).length
    if (score > top) {
      winner.clear()
      top = score
    }
    if (score && score === top) winner.add(item.id)
  }
  return {
    id: circle, name: group.name, host: group.host, members, items,
    day, announced: now >= close, winners: [...winner],
    inviteExpires: owner && group.expires > now ? group.expires : null
  }
}
