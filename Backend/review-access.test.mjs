import { test } from 'node:test'
import assert from 'node:assert/strict'
import { randomBytes, randomUUID } from 'node:crypto'
import { DatabaseSync } from 'node:sqlite'
import { setupWorld, reviewWorld, worldAction } from './world.mjs'
import { ReportAlerts } from './report-alerts.mjs'
import { ReviewAccess } from './review-access.mjs'
import { listReviews, reviewTarget, nextCursor, decideReview } from './review-data.mjs'

const now = Date.parse('2026-12-27T19:00:00+09:00')
const id = () => randomBytes(32).toString('hex')
const entry = (message = '庭の雪だるま') => ({
  action: 'publish', day: '2026-12-27', slot: 9, message, ticket: randomUUID(), showFlag: true
})

function context(t) {
  const db = new DatabaseSync(':memory:', { enableForeignKeyConstraints: true })
  t.after(() => db.close())
  const sql = { exec(query, ...args) {
    const rows = db.prepare(query).all(...args)
    return { toArray: () => rows }
  } }
  const storage = { sql, transactionSync(fn) {
    db.exec('BEGIN')
    try {
      const result = fn()
      db.exec('COMMIT')
      return result
    } catch (error) {
      db.exec('ROLLBACK')
      throw error
    }
  } }
  setupWorld(sql)
  const alerts = new ReportAlerts(sql)
  const desk = new ReviewAccess(alerts, storage)
  const hash = id()
  alerts.set('device', { hash })
  alerts.set('delivery', { confirmed: true })
  const send = (user, data, when = now) => storage.transactionSync(() => worldAction(sql, user, data, when, 'JP', undefined, user.padEnd(43, '_')))
  const flag = (post, user = 'reader', reason = 'privacy', when = now) =>
    send(user, { action: 'report', post, reason }, when)
  const account = entry('昨日のつづき')
  send('reader', account)
  const setup = id()
  const enable = () => desk.manage({ action: 'review-setup', hash: setup }, now)
  const begin = (operation, ref) => desk.begin({ hash, operation, ref, setup }, now)
  const take = options => desk.take(hash, options.challenge, now)
  const key = { id: id(), publicKey: id(), user: id(), counter: 0, opened: false }
  const enroll = () => {
    enable()
    const { prompt } = take(begin('enroll').options)
    assert.equal(desk.complete(hash, prompt, key, now).ok, true)
  }
  const open = () => {
    const { prompt } = take(begin('open').options)
    return desk.complete(hash, prompt, { ...key, opened: true }, now).page
  }
  return { db, sql, desk, alerts, hash, send, flag, setup, enable, begin, take, key, enroll, open }
}

test('an alert receipt, current device and private one-time grant are all required before passkey creation', t => {
  const { alerts, hash, desk, begin, enable, setup, take, key } = context(t)
  alerts.set('delivery', {})
  assert.equal(enable().error, 'denied')
  alerts.set('delivery', { confirmed: true })
  assert.equal(begin('open').mode, 'off')
  const grant = enable()
  assert.equal(begin('open').mode, 'setup')
  assert.equal(desk.begin({ hash: id(), operation: 'enroll', setup }, now).error, 'denied')
  assert.equal(desk.begin({ hash, operation: 'enroll', setup }, grant.until).mode, 'off')
  for (let i = 0; i < 5; i++) {
    assert.equal(desk.begin({ hash, operation: 'enroll', setup: id() }, now).error, i === 4 ? 'expired' : 'code')
  }
  assert.equal(begin('enroll').mode, 'off')
  enable()
  const { options } = begin('enroll')
  assert.equal(options.rp.id, 'photo-hitokoto.nomuman625.workers.dev')
  assert.equal(options.authenticatorSelection.userVerification, 'required')
  const { prompt } = take(options)
  assert.equal(take(options), undefined)
  assert.equal(desk.complete(hash, prompt, key, now).ok, true)
  assert.equal(begin('enroll').error, 'denied')
  assert.equal(enable().error, 'denied')
  assert.equal(desk.manage({ action: 'review-status' }, now).registered, true)
})

test('management revocation, notification removal and device changes cancel pending approvals', t => {
  for (const loss of ['revoke', 'stop', 'replace', 'gone']) {
    const { alerts, desk, hash, key, enroll, begin, take } = context(t)
    enroll()
    const { prompt } = take(begin('open').options)
    if (loss === 'revoke') desk.manage({ action: 'review-revoke' }, now)
    if (loss === 'stop') alerts.client({ action: 'stop', hash }, now)
    if (loss === 'replace') {
      const candidate = id()
      alerts.set('invite', { candidate, until: now + 10_000 })
      alerts.client({ action: 'activate', hash: candidate, subscription: {
        endpoint: 'https://web.push.apple.com/' + id(),
        keys: { auth: 'A'.repeat(22), p256dh: 'B' + 'A'.repeat(86) }
      } }, now)
    }
    if (loss === 'gone') alerts.finish({ device: { hash } }, 410, now)
    assert.ok(desk.complete(hash, prompt, key, now).error)
    assert.equal(desk.manage({ action: 'review-status' }, now).registered, false)
    assert.equal(alerts.get('reviewPrompt'), undefined)
    assert.equal(alerts.get('reviewView'), undefined)
    assert.equal(!!alerts.get('device'), ['replace', 'revoke'].includes(loss))
  }
})

test('a challenge is short-lived, used once, and only authorizes the selected operation', t => {
  const { desk, alerts, hash, key, enroll, begin, take, send, flag, open } = context(t)
  const work = entry()
  flag(send('person', work).post)
  enroll()
  const initial = begin('open').options
  assert.equal(initial.userVerification, 'required')
  assert.equal(desk.take(hash, initial.challenge, now + 120_000), undefined)
  const page = open()
  const { ref } = page.items[0]
  assert.equal(begin('delete', id()).error, 'stale')
  assert.equal(begin('close', ref).error, 'stale')
  const first = take(begin('delete', ref).options)
  const second = take(begin('restore', ref).options)
  assert.equal(desk.complete(hash, first.prompt, key, now).error, 'stale')
  const changed = { ...second.prompt, operation: 'delete' }
  assert.deepEqual(desk.complete(hash, changed, key, now).page.items, [])
  assert.equal(send('person', { action: 'status', ticket: work.ticket }).state, 'public')
  assert.ok(desk.complete(hash, second.prompt, key, now).error)
  assert.equal(alerts.get('reviewView'), undefined)
})

test('review pages group reasons and return no account, reporter, post ID or country', t => {
  const { sql, send, flag } = context(t)
  const post = send('person', entry()).post
  send('person', { action: 'showcase', works: [post], pen: '雪の日' })
  flag(post)
  send('another', entry())
  flag(post, 'another', 'abuse', now + 7)
  const { page } = listReviews(sql, now + 8)
  assert.equal(page.items.length, 1)
  const { ref, ...item } = page.items[0]
  assert.notEqual(ref, post)
  assert.deepEqual(item, {
    day: '2026-12-27', slot: 9, pen: '雪の日', message: '庭の雪だるま', reported: now + 7,
    reasons: { abuse: 1, privacy: 1 }, suspended: false
  })
  assert.equal(JSON.stringify(page).includes(post), false)
  send('another', { action: 'erase' })
  send('reader', { action: 'erase' })
  const [remaining] = listReviews(sql, now + 10).page.items
  assert.equal(remaining.reported, null)
  assert.deepEqual(remaining.reasons, {})
})

test('deleting a held post removes only its server content, reactions, reasons, flag and dependent records', t => {
  const { db, sql, send, flag } = context(t)
  const item = entry('雪'.repeat(41))
  const { post } = send('writer', item)
  const other = entry('残る投稿')
  send('writer', other)
  send('writer', { action: 'showcase', works: [post], pen: '四月' })
  send('reader', { action: 'laugh', post })
  flag(post)
  const { view, page } = listReviews(sql, now)
  assert.ok(decideReview(sql, view, { operation: 'delete', ref: page.items[0].ref }, now))
  for (const table of ['reports', 'showcase', 'notices', 'reactions', 'pendingReviews']) {
    assert.equal(db.prepare('SELECT count(*) n FROM ' + table).get().n, 0)
  }
  assert.equal(send('writer', { action: 'status', ticket: item.ticket }).state, 'absent')
  assert.throws(() => send('writer', item), /retired/)
  assert.equal(send('writer', { action: 'status', ticket: other.ticket }).state, 'public')
  assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(), [])
  assert.equal(reviewWorld(sql, { action: 'status' }, now).pending, false)
})

test('suspension follows the writer of the selected post and optional deletion is limited to that post', t => {
  for (const operation of ['suspend', 'suspendDelete']) {
    const { sql, send, flag } = context(t)
    const a = entry(), b = entry('ほかの作品')
    flag(send('person', a).post)
    flag(send('person', b).post)
    const { page, view } = listReviews(sql, now)
    assert.ok(decideReview(sql, view, { operation, ref: page.items[0].ref }, now))
    assert.equal(send('person', { action: 'status', ticket: b.ticket }).state, operation === 'suspendDelete' ? 'absent' : 'held')
    assert.equal(send('person', { action: 'status', ticket: a.ticket }).state, 'held')
    assert.throws(() => send('person', entry('新作')), /suspended/)
    assert.equal(send('different', entry('別の人')).state, 'public')
    const next = listReviews(sql, now)
    const ref = next.page.items[0].ref
    assert.equal(next.page.items.length, 1)
    assert.equal(next.page.items[0].suspended, true)
    assert.equal(decideReview(sql, next.view, { operation: 'restore', ref }, now), false)
    assert.ok(decideReview(sql, next.view, { operation: 'close', ref }, now))
    assert.equal(listReviews(sql, now).page.items.length, 0)
    assert.ok(send('person', { action: 'erase' }).ok)
  }
})

test('new reports, resolved cases, expired screens and withdrawals cannot be acted on from a stale view', t => {
  for (const change of ['more', 'expired', 'withdrawn', 'restored', 'resolved', 'erased']) {
    const { sql, send, flag } = context(t)
    const a = entry()
    const { post } = send('person', a)
    flag(post)
    const { page, view } = listReviews(sql, now)
    const ref = page.items[0].ref
    assert.equal(reviewTarget(sql, view, 'delete', ref, now), post)
    if (change === 'more') {
      send('reader2', entry())
      flag(post, 'reader2')
    }
    if (change === 'withdrawn') send('person', { action: 'withdraw', ticket: a.ticket })
    if (change === 'erased') send('reader', { action: 'erase' })
    if (change === 'restored' || change === 'resolved') {
      reviewWorld(sql, { action: change === 'restored' ? 'restore' : 'remove', post }, now)
    }
    assert.equal(decideReview(sql, view, { operation: 'delete', ref }, change === 'expired' ? now + 180_000 : now), false)
  }
})

test('only 20 posts are returned at a time and same-time reports have a stable cursor', t => {
  const { sql, send, flag } = context(t)
  for (let i = 0; i < 25; i++) flag(send('writer', entry('作品' + i)).post)
  const first = listReviews(sql, now)
  const cursor = nextCursor(sql, first.view, first.page.next, now)
  assert.equal(nextCursor(sql, first.view, id(), now), undefined)
  assert.equal(nextCursor(sql, first.view, first.page.next, now + 180_000), undefined)
  const second = listReviews(sql, now, cursor)
  assert.ok(first.page.next)
  assert.equal(first.page.items.length, 20)
  assert.equal(second.page.items.length, 5)
  assert.equal(second.page.next, null)
  assert.equal(new Set([...first.page.items, ...second.page.items].map(item => item.message)).size, 25)
})

test('the saved view contains no post, name, reason or report time and a new report cancels an old approval', t => {
  const { alerts, desk, send, flag, enroll, open, begin, take, hash, key } = context(t)
  const work = entry()
  const { post } = send('writer', work)
  send('writer', { action: 'showcase', works: [post], pen: '夏休み' })
  flag(post)
  enroll()
  const { items } = open()
  const stored = JSON.stringify(alerts.get('reviewView'))
  for (const value of [post, work.message, '夏休み', 'privacy', String(now)]) assert(!stored.includes(value))
  const { prompt } = take(begin('delete', items[0].ref).options)
  desk.invalidatePost(post, now)
  assert.equal(desk.complete(hash, prompt, key, now).error, 'stale')
  assert.equal(send('writer', { action: 'status', ticket: work.ticket }).state, 'held')
})
