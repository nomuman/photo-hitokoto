import { test } from 'node:test'
import assert from 'node:assert/strict'
import { randomBytes, randomUUID } from 'node:crypto'
import { DatabaseSync } from 'node:sqlite'
import { appleSubscription, ReportAlerts } from './report-alerts.mjs'
import { setupWorld, worldAction, reviewWorld } from './world.mjs'
import { alertCopy } from './alerts/strings.mjs'

const now = Date.parse('2026-12-27T19:00:00+09:00')
const minute = 60_000
const code = () => randomBytes(32).toString('hex')
const phone = () => ({
  endpoint: 'https://web.push.apple.com/' + code(),
  keys: { auth: randomBytes(16).toString('base64url'), p256dh: 'B' + 'A'.repeat(86) }
})
function prepare(t) {
  const db = new DatabaseSync(':memory:')
  t.after(() => db.close())
  const sql = { exec(query, ...args) {
    const rows = db.prepare(query).all(...args)
    return { toArray: () => rows }
  } }
  setupWorld(sql)
  const alerts = new ReportAlerts(sql)
  const invite = () => {
    const hash = code()
    const { until } = alerts.manage({ action: 'alert-invite', hash }, now)
    const candidate = code()
    assert.ok(alerts.client({ action: 'link', hash, candidate }, now).ok)
    return { hash, candidate, until }
  }
  const activate = (hash, subscription = phone()) => alerts.client({ action: 'activate', hash, subscription }, now)
  const status = () => alerts.manage({ action: 'alert-status' }, now)
  const join = () => {
    const { candidate } = invite()
    assert.ok(activate(candidate).ok)
    const job = alerts.take(now, () => false)
    assert.equal(job.kind, 'test')
    alerts.finish(job, 201, now)
    return { member: candidate, receipt: job.check }
  }
  return { sql, alerts, invite, activate, status, join }
}

test('only an unexpired private invitation can register an iPhone, once', t => {
  const { alerts, activate, invite, status } = prepare(t)
  assert.equal(activate(code()).error, 'denied')
  const a = invite()
  assert.equal(alerts.client({ action: 'activate', hash: a.candidate, subscription: phone() }, a.until).error, 'denied')
  const b = invite()
  assert.equal(activate(a.candidate).error, 'denied')
  assert.equal(activate(b.candidate, {}).error, 'subscription')
  assert.ok(activate(b.candidate).ok)
  assert.equal(alerts.client({ action: 'link', hash: b.hash, candidate: code() }, now).error, 'denied')
  assert.equal(activate(b.candidate).error, 'denied')
  assert.equal(status().paired, true)
  assert.equal(status().invitation, false)
  const unknown = alerts.client({ action: 'state', hash: code() }, now)
  assert.deepEqual(unknown, { error: 'denied' })
  const state = alerts.client({ action: 'state', hash: b.candidate }, now)
  assert.deepEqual(state, { paired: true, confirmed: false })
})

test('only the operator sees whether a valid registration link was opened, with no codes', t => {
  const { alerts, activate, status } = prepare(t)
  const hash = code()
  const candidate = code()
  assert.equal(status().linked, false)
  const { until } = alerts.manage({ action: 'alert-invite', hash }, now)
  assert.equal(status().linked, false)
  assert.ok(alerts.client({ action: 'link', hash, candidate }, now).ok)
  const waiting = status()
  assert.equal(waiting.linked, true)
  assert.equal(waiting.paired, false)
  assert.equal(JSON.stringify(waiting).includes(hash), false)
  assert.equal(JSON.stringify(waiting).includes(candidate), false)
  assert.deepEqual(alerts.client({ action: 'state', hash: candidate }, now), { paired: false })
  assert.equal(alerts.manage({ action: 'alert-status' }, until).linked, false)
  assert.ok(activate(candidate).ok)
  assert.equal(status().linked, false)
  assert.equal(status().paired, true)
})

test('only Apple subscriptions are accepted and extra fields are discarded', () => {
  const good = phone()
  assert.deepEqual(appleSubscription({ ...good, name: 'ignore', message: 'ignore' }), good)
  for (const endpoint of ['https://example.test/' + code(), 'http://web.push.apple.com/' + code(),
    'https://web.push.apple.com.example.test/' + code(), good.endpoint + '?next=1', good.endpoint + '/extra']) {
    assert.equal(appleSubscription({ ...good, endpoint }), undefined)
  }
  assert.equal(appleSubscription({ ...good, keys: {} }), undefined)
})

test('only the current iPhone can stop or test, receipt is single use, revoke leaves no destination', t => {
  const { alerts, join, status } = prepare(t)
  const first = join()
  assert.equal(alerts.client({ action: 'test', hash: first.member }, now).error, 'limit')
  const second = join()
  assert.equal(alerts.client({ action: 'receipt', hash: first.receipt }, now).error, 'denied')
  assert.equal(alerts.client({ action: 'stop', hash: first.member }, now).error, 'denied')
  assert.ok(alerts.client({ action: 'receipt', hash: second.receipt }, now).ok)
  assert.equal(alerts.client({ action: 'receipt', hash: second.receipt }, now).error, 'denied')
  assert.equal(status().confirmed, true)
  assert.ok(alerts.client({ action: 'test', hash: second.member }, now + minute).ok)
  assert.ok(alerts.client({ action: 'stop', hash: second.member }, now).ok)
  assert.equal(status().paired, false)
  join()
  alerts.manage({ action: 'alert-revoke' }, now)
  assert.equal(alerts.due(), undefined)
  assert.equal(alerts.get('device'), undefined)
})

test('new reports alone trigger alerts, the moderation queue stays private', t => {
  const { alerts, sql, join, status } = prepare(t)
  let signals = 0
  const act = (id, input, version = 3) => worldAction(sql, id, input, now, version, null, when => {
    signals++
    alerts.report(when)
  })
  const publish = id => act(id, { action: 'publish', message: 'local example', ticket: randomUUID(), day: '2026-12-27', slot: 9 })
  const { post } = publish('writer')
  const report = { action: 'report', post, reason: 'privacy' }
  assert.throws(() => act('writer', report), /self/)
  assert.throws(() => act('reader', report), /locked/)
  publish('reader')
  assert.throws(() => act('reader', { ...report, reason: 'unknown' }), /invalid/)
  assert.equal(signals, 0)
  assert.deepEqual(act('reader', report), { ok: true })
  act('reader', report, 2)
  assert.equal(signals, 1)
  assert.equal(status().queued, true)
  assert.equal(alerts.due(), undefined)
  join()
  assert.equal(alerts.due(), now)
  assert.ok(reviewWorld(sql, { action: 'status' }, now).pending)
  reviewWorld(sql, { action: 'restore', post }, now)
  act('reader', report)
  assert.equal(signals, 1)
  assert.equal(alerts.take(now, () => reviewWorld(sql, { action: 'status' }, now).pending), undefined)
  assert.equal(status().queued, false)
  assert.equal(alerts.sql.exec("SELECT value FROM reportAlerts WHERE value LIKE '%local example%'").toArray().length, 0)
})

test('reports received during delivery survive, bursts are batched without delaying the deadline', t => {
  const { alerts, join, status } = prepare(t)
  join()
  assert.equal(alerts.report(now), true)
  const first = alerts.take(now, () => true)
  assert.equal(first.kind, 'report')
  assert.equal(alerts.report(now + 1), true)
  alerts.finish(first, 201, now + 2)
  const due = now + 2 + 5 * minute
  assert.equal(alerts.due(), due)
  assert.equal(alerts.report(now + minute), false)
  assert.equal(alerts.due(), due)
  assert.equal(alerts.take(due - 1, () => true), undefined)
  alerts.finish(alerts.take(due, () => true), 201, due)
  assert.equal(status().queued, false)
  assert.equal(alerts.due(), undefined)
})

test('temporary errors back off, expired endpoints stop, a replacement resumes pending alerts', t => {
  const { alerts, join, status } = prepare(t)
  join()
  alerts.report(now)
  const first = alerts.take(now, () => true)
  alerts.finish(first, 503, now)
  assert.equal(alerts.due(), now + minute)
  const next = alerts.take(alerts.due(), () => true)
  alerts.finish(next, 429, now + minute, 10 * minute)
  assert.equal(alerts.due(), now + 11 * minute)
  alerts.finish(alerts.take(alerts.due(), () => true), 410, now + 11 * minute)
  assert.equal(status().paired, false)
  assert.equal(status().queued, true)
  assert.equal(alerts.due(), undefined)
  join()
  assert.equal(alerts.due(), now)
  assert.equal(alerts.take(now, () => true).kind, 'report')
})

test('an interrupted send can resume, permanent failures do not run an endless timer', t => {
  const { alerts, join, status } = prepare(t)
  join()
  alerts.report(now)
  alerts.take(now, () => true)
  assert.equal(alerts.due(), now + minute)
  for (let i = 0; i < 7; i++) {
    const due = alerts.due()
    alerts.finish(alerts.take(due, () => true), 500, due)
  }
  assert.equal(alerts.due(), undefined)
  assert.ok(status().failed)
  assert.equal(alerts.report(now), true)
  assert.equal(alerts.due(), now)
})

test('all alert screens and notification types have text in the 14 app languages', () => {
  for (const lang of ['ja','en','ko','zh-Hans','zh-Hant','es','fr','de','it','pt','ar','id','th','vi']) {
    const text = alertCopy(lang)
    assert.equal(Object.keys(text).length, 17)
    for (const value of Object.values(text)) assert.ok(value?.trim(), lang)
    assert.notEqual(text.welcome, text.report)
  }
})

async function prepareSender(t) {
  const { alerts, status, invite, activate } = prepare(t)
  const signing = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify'])
  const device = await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits'])
  const raw = async key => Buffer.from(await crypto.subtle.exportKey('raw', key)).toString('base64url')
  const keys = JSON.stringify({
    publicKey: await raw(signing.publicKey),
    privateKey: (await crypto.subtle.exportKey('jwk', signing.privateKey)).d,
    subject: 'https://example.test/'
  })
  const target = phone()
  target.keys.p256dh = await raw(device.publicKey)
  assert.ok(activate(invite().candidate, target).ok)
  return { alerts, keys, target, status }
}

test('the sender uses encrypted Web Push, never follows redirects and reuses Apple authorization', async t => {
  const { alerts, keys, target } = await prepareSender(t)
  const job = alerts.take(now, () => true)
  const sent = []
  const request = async (url, options) => {
    assert.equal(url, target.endpoint)
    assert.equal(options.redirect, 'manual')
    assert.equal(options.method, 'POST')
    assert.equal(options.headers['Content-Encoding'], 'aes128gcm')
    const topic = options.headers.Topic
    assert.match(topic, /^[a-zA-Z0-9_-]{1,32}$/)
    const decoded = Buffer.from(topic, 'base64url')
    assert.equal(decoded.toString('base64url'), topic)
    assert.equal(decoded.toString(), sent.length ? 'post-reports' : 'test-message')
    assert.match(options.headers.Authorization, /^vapid t=.+, k=.+/)
    assert(!Buffer.from(options.body).includes(job.check))
    sent.push(options.headers.Authorization)
    return new Response(null, { status: 201 })
  }
  const test = await alerts.send(job, keys, request)
  alerts.finish(job, test.status, now)
  alerts.report(now)
  const report = alerts.take(now, () => true)
  assert.equal((await alerts.send(report, keys, request)).status, 201)
  assert.equal(sent[0] === sent[1], true)
  const busy = await alerts.send(report, keys, async () => new Response(null, {
    status: 429, headers: { 'Retry-After': '600' }
  }))
  assert.deepEqual(busy, { status: 429, retryAfter: 600_000 })
  alerts.finish(report, busy.status, now, busy.retryAfter)
  assert.equal(alerts.due(), now + 600_000)
})

test('only a delivery status and a known error code reach the operator, then clear on success', async t => {
  const { alerts, keys, target, status } = await prepareSender(t)
  const job = alerts.take(now, () => false)
  const error = reason => async () => Response.json({ reason, endpoint: target.endpoint }, { status: 403 })
  const unknown = await alerts.send(job, keys, error(target.endpoint))
  assert.deepEqual(unknown, { status: 403, retryAfter: 0 })
  const rejected = await alerts.send(job, keys, error('BadJwtToken'))
  assert.deepEqual(rejected, { status: 403, reason: 'BadJwtToken', retryAfter: 0 })
  const offline = await alerts.send(job, keys, async () => { throw new Error(target.endpoint) })
  assert.deepEqual(offline, { status: 0, reason: 'connection' })
  alerts.finish(job, rejected.status, now, rejected.retryAfter, rejected.reason)
  assert.deepEqual(status().problem, { status: 403, reason: 'BadJwtToken' })
  assert.equal(JSON.stringify(status()).includes(target.endpoint), false)
  alerts.finish(alerts.take(now + minute, () => false), 201, now + minute)
  assert.equal(status().problem, null)
})

test('a report during a failed send shares the retry deadline, old responses cannot revoke a replacement', t => {
  const { alerts, status, join } = prepare(t)
  join()
  alerts.report(now)
  const first = alerts.take(now, () => true)
  alerts.report(now + 1)
  alerts.finish(first, 503, now + 2)
  assert.equal(alerts.due(), now + minute + 2)
  const retry = alerts.take(alerts.due(), () => true)
  join()
  alerts.finish(retry, 410, now + 2 * minute)
  assert.equal(status().paired, true)
  assert.ok(status().queued)
})
