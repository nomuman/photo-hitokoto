import { check, uuid } from './validation.mjs'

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

export function initialize(sql) {
  for (const statement of schema) sql.exec(statement)
}

export function operate(sql, credential, { action, entry }) {
  if (action === 'erase') {
    sql.exec('DELETE FROM accounts WHERE credential=?', credential)
    return { circles: [] }
  }
  check(action === 'forget', 'unsupported', 409)
  sql.exec('DELETE FROM posts WHERE author=(SELECT id FROM accounts WHERE credential=?) AND entry=?', credential, uuid(entry))
  return { ok: true }
}
