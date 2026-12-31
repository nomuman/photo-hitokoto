import { test } from 'node:test'
import assert from 'node:assert/strict'
import { randomBytes, randomUUID } from 'node:crypto'
import { DatabaseSync } from 'node:sqlite'
import { suspensionKey, verifyDownload } from './app-transaction.mjs'
import { setupWorld, worldAction, reviewWorld } from './world.mjs'
import { listReviews, decideReview } from './review-data.mjs'

const now = Date.parse('2026-12-30T12:00:00+09:00')
const secret = randomBytes(32).toString('hex')
const transaction = {
  receiptType: 'Production', bundleId: 'jp.nomuman.photo-hitokoto', appAppleId: 6852779232,
  receiptCreationDate: Date.now(), appTransactionId: randomUUID()
}
const first = suspensionKey(transaction, secret)
const second = suspensionKey({ ...transaction, appTransactionId: randomUUID() }, secret)
const caption = () => ({ action: 'publish', day: '2026-12-27', slot: 9, message: 'もうお昼？', ticket: randomUUID() })

function setup(t, legacy = false) {
  const db = new DatabaseSync(':memory:', { enableForeignKeyConstraints: true })
  t.after(() => db.close())
  const all = (query, ...values) => db.prepare(query).all(...values)
  const sql = { exec(query, ...values) {
    const rows = all(query, ...values)
    return { toArray: () => rows }
  } }
  if (legacy) {
    db.exec('CREATE TABLE writers (id TEXT PRIMARY KEY, credential TEXT NOT NULL UNIQUE, suspended INTEGER NOT NULL DEFAULT 0)')
    db.exec("INSERT INTO writers VALUES('existing','old',0),('stopped','former',1)")
  }
  setupWorld(sql)
  setupWorld(sql)
  const send = (user, input, key, time = now) => {
    db.exec('BEGIN')
    try {
      const result = worldAction(sql, user, input, time, 'JP', undefined, key)
      db.exec('COMMIT')
      return result
    } catch (error) {
      db.exec('ROLLBACK')
      throw error
    }
  }
  const flag = post => send('reader', { action: 'report', post, reason: 'spam' })
  const decision = operation => {
    const { page, view } = listReviews(sql, now)
    assert.equal(page.items.length, 1)
    assert(!JSON.stringify(page).includes(first))
    assert(decideReview(sql, view, { operation, ref: page.items[0].ref }, now))
  }
  return { sql, all, send, flag, decision }
}

test('a verified App Store transaction produces only a service- and environment-specific tag', () => {
  assert.match(first, /^[A-Za-z0-9_-]{43}$/)
  assert.notEqual(first, second)
  assert.notEqual(first, suspensionKey(transaction, randomBytes(32).toString('hex')))
  assert.notEqual(first, suspensionKey({ ...transaction, receiptType: 'Sandbox', appAppleId: undefined }, secret))
  assert.equal(first, suspensionKey({ ...transaction, receiptCreationDate: Date.now() - 10_000, deviceVerification: randomUUID() }, secret))
  assert.throws(() => suspensionKey(transaction))
  for (const change of [
    { appTransactionId: '' }, { appTransactionId: '0' }, { appTransactionId: undefined },
    { receiptType: 'LocalTesting' }, { receiptType: 'Xcode' }, { appAppleId: 1 },
    { bundleId: 'com.example' }, { receiptCreationDate: Date.now() + 3_600_000 }
  ]) assert.throws(() => suspensionKey({ ...transaction, ...change }, secret))
})

test('unverified data and unsupported transaction formats are never accepted as a store binding', async () => {
  for (const value of [null, first, transaction, JSON.stringify(transaction), 'X'.repeat(16_385), 'a.b.c']) {
    await assert.rejects(verifyDownload(value, secret))
  }
})

test('only first publication needs proof, and app data never grants ownership of another installation', t => {
  const { all, send } = setup(t)
  const draft = { ...caption(), showFlag: true }
  send('reader', { action: 'feed' })
  assert.equal(all('SELECT * FROM writers').length, 0)
  assert.throws(() => send('a', { ...draft, storeKey: first, verifiedKey: first }), /storeRequired/)
  const original = send('a', draft, first)
  assert.deepEqual(original, send('a', draft))
  assert.throws(() => send('a', caption(), second), /storeMismatch/)
  send('b', caption(), first)
  const feed = send('b', { action: 'feed' })
  const other = feed.items.find(item => item.id === original.post)
  assert.equal(other.ticket, null)
  assert.equal(other.country, 'JP')
  assert(!JSON.stringify(feed).includes(first))
  assert.equal(send('b', { action: 'status', ticket: draft.ticket }).state, 'absent')
  send('b', { action: 'withdraw', ticket: draft.ticket })
  assert.equal(send('a', { action: 'status', ticket: draft.ticket }).state, 'public')
  send('a', { action: 'erase' })
  assert.equal(all('SELECT * FROM storeStops').length, 0)
  assert.equal(all('SELECT * FROM writers').length, 1)
  assert.equal(send('new', caption(), first).state, 'public')
})

test('retired actions cannot register a writer even with a verified download', t => {
  const { all, send } = setup(t)
  const topic = { day: '2027-01-01', slot: 9 }
  assert.throws(() => send('guest', { action: 'week' }), /invalid/)
  assert.throws(() => send('guest', { action: 'choose', ...topic }, first), /invalid/)
  assert.equal(all('SELECT * FROM writers').length, 0)
})

test('startup leaves retired data untouched and preserves posts, reactions and showcase', t => {
  const { sql, all, send } = setup(t)
  const retired = () => all("SELECT name FROM sqlite_master WHERE name IN ('selections','weeklyTotals')")
  assert.deepEqual(retired(), [])
  const { post } = send('author', caption(), first)
  send('reader', caption(), second)
  send('reader', { action: 'laugh', post })
  send('author', { action: 'showcase', works: [post], pen: 'ペン' })
  const snapshot = () => [
    all('SELECT * FROM writers ORDER BY id'),
    send('author', { action: 'feed', shelf: 'portfolio' }),
    send('reader', { action: 'feed', shelf: 'liked' })
  ]
  const before = snapshot()
  all('CREATE TABLE selections (writer TEXT PRIMARY KEY REFERENCES writers(id) ON DELETE CASCADE, week TEXT, day TEXT, slot INTEGER)')
  all('CREATE TABLE weeklyTotals (week TEXT, day TEXT, slot INTEGER, total INTEGER, PRIMARY KEY(week,day,slot))')
  all("INSERT INTO selections SELECT id,'2026-12-28','2027-01-01',9 FROM writers WHERE credential='author'")
  all("INSERT INTO weeklyTotals VALUES('2026-12-28','2027-01-01',9,1)")
  for (let i = 0; i < 2; i++) {
    all('BEGIN')
    setupWorld(sql)
    all('COMMIT')
    assert.equal(retired().length, 2)
    assert.equal(all('SELECT * FROM selections').length, 1)
    assert.equal(all('SELECT total FROM weeklyTotals')[0].total, 1)
    assert.deepEqual(all('PRAGMA foreign_key_check'), [])
    assert.deepEqual(snapshot(), before)
  }
})

test('upgrade preserves the original writer, validates before binding and never overwrites an existing suspension', t => {
  const { send, all } = setup(t, true)
  assert.throws(() => send('old', caption()), /storeRequired/)
  assert.throws(() => send('old', { ...caption(), message: '' }, first))
  assert.equal(all("SELECT storeKey FROM writers WHERE id='existing'")[0].storeKey, null)
  send('old', caption(), first)
  assert.equal(all("SELECT storeKey FROM writers WHERE id='existing'")[0].storeKey, first)
  assert.throws(() => send('former', caption(), second), /suspended/)
  assert.equal(all("SELECT storeKey FROM writers WHERE id='stopped'")[0].storeKey, null)
  assert.equal(all('PRAGMA foreign_key_check').length, 0)
})

test('suspension covers other installations, deletion and reinstalls without retaining the deleted content', t => {
  for (const operation of ['suspend', 'suspendDelete']) {
    const { send, all, flag, decision } = setup(t)
    const a = caption(), b = caption()
    const post = send('a', a, first).post
    const sibling = send('b', b, first).post
    send('reader', caption(), second)
    send('b', { action: 'showcase', works: [sibling], pen: 'ペン' })
    flag(post)
    decision(operation)
    assert.equal(all('SELECT * FROM showcase').length, 0)
    assert.equal(send('b', { action: 'status', ticket: b.ticket }).state, 'held')
    for (const user of ['a','b']) {
      assert.throws(() => send(user, caption()), /suspended/)
      assert(send(user, { action: 'erase' }).ok)
    }
    assert.equal(all('SELECT * FROM writers WHERE storeKey=?', first).length, 0)
    assert.equal(all('SELECT * FROM captions').length, 1)
    assert.equal(all('SELECT * FROM reports').length, 0)
    assert.deepEqual(Object.keys(all('SELECT * FROM storeStops')[0]), ['storeKey'])
    assert.throws(() => send('fresh', caption(), first, now + 86_400_001), /suspended/)
    assert(send('fresh', { action: 'erase' }).ok)
    assert.throws(() => send('newer', caption(), first), /suspended/)
    assert.equal(send('different', caption(), second).state, 'public')
  }
})

test('deleting a reported caption or restoring it does not ban a download', t => {
  for (const operation of ['restore', 'delete']) {
    const { send, all, flag, decision } = setup(t)
    send('reader', caption(), second)
    flag(send('author', caption(), first).post)
    decision(operation)
    assert.equal(all('SELECT * FROM storeStops').length, 0)
    assert.equal(send('reinstall', caption(), first).state, 'public')
  }
})

test('unlinked legacy suspension cannot spill over to other anonymous writers', t => {
  const { sql, send, flag, all } = setup(t)
  send('reader', caption(), second)
  const post = send('old', caption(), first).post
  send('unrelated', caption(), first)
  sql.exec('UPDATE writers SET storeKey=NULL WHERE storeKey=?', first)
  flag(post)
  reviewWorld(sql, { action: 'suspend', post }, now)
  assert.equal(all('SELECT * FROM storeStops').length, 0)
  assert.throws(() => send('old', caption(), first), /suspended/)
  assert.equal(send('unrelated', caption(), first).state, 'public')
})

test('a moderator must review again if the writer links a download before confirmation', t => {
  const { sql, send, flag, all } = setup(t)
  send('reader', caption(), second)
  const { post } = send('author', caption(), first)
  sql.exec('UPDATE writers SET storeKey=NULL WHERE storeKey=?', first)
  flag(post)
  const { page, view } = listReviews(sql, now)
  send('author', caption(), first)
  const decision = { operation: 'suspend', ref: page.items[0].ref }
  assert(!decideReview(sql, view, decision, now))
  assert.equal(all('SELECT * FROM storeStops').length, 0)
  assert.equal(send('author', caption()).state, 'public')
})

test('ordinary removal of the last post is separate from suspending a download', t => {
  const { send, all } = setup(t)
  const original = caption()
  send('author', original, first)
  send('author', { action: 'withdraw', ticket: original.ticket })
  assert.equal(all('SELECT * FROM storeStops').length, 0)
  assert.equal(send('author', caption()).state, 'public')
  send('author', { action: 'erase' })
  assert.equal(all('SELECT * FROM writers WHERE storeKey=?', first).length, 0)
  assert.equal(send('reinstalled', caption(), first).state, 'public')
})
