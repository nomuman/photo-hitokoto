import { test } from 'node:test'
import assert from 'node:assert/strict'
import { createHash, randomBytes, randomUUID } from 'node:crypto'
import { schedule, validated } from './club.mjs'

const root = process.env.HITOKOTO_BASE ?? 'http://127.0.0.1:8797'
assert.match(root, /^http:\/\/127\.0\.0\.1:\d+$/)
const day = '2026-12-27'
const slot = 9

test('store-gated publishing does not accept client identifiers or unsigned data', async () => {
  const headers = { Authorization: 'Bearer ' + randomBytes(32).toString('hex'), 'Content-Type': 'application/json' }
  const post = { action: 'publish', day, slot, ticket: randomUUID(), message: '窓際の席' }
  const send = async (input, status, error, path = '/v4') => {
    const response = await fetch(root + path, { method: 'POST', headers, body: JSON.stringify(input) })
    assert.equal(response.status, status)
    assert.equal(response.headers.get('Cache-Control'), 'no-store')
    const body = await response.json()
    if (error) assert.deepEqual(body, { error })
    return body
  }
  await send(post, 403, 'storeRequired')
  await send({ action: 'week' }, 409, 'unsupported', '/v3')
  await send({ action: 'choose', day, slot }, 409, 'unsupported', '/v3')
  await send({ action: 'choose', day, slot, appTransaction: 'unverified' }, 409, 'unsupported')
  await send({ ...post, storeKey: randomBytes(32).toString('base64url'), appTransactionId: 'example' }, 403, 'storeRequired')
  await send({ ...post, appTransaction: 'unverified' }, 403, 'store')
  await send({ ...post, appTransaction: 'unverified' }, 403, 'store', '/v3')
  await send({ action: 'erase' }, 400, 'invalid')
  await send({ ...post, excess: 'a'.repeat(4100) }, 413, 'size')
  const status = await send({ action: 'status', ticket: post.ticket }, 200, null, '/v3')
  assert.equal(status.state, 'absent')
})

function client() {
  const auth = randomBytes(32).toString('hex')
  return async (action, data = {}, status = 200) => {
    const res = await fetch(root + '/v1', {
      method: 'POST',
      headers: { Authorization: 'Bearer ' + auth, 'Content-Type': 'application/json' },
      body: JSON.stringify({ action, ...data }),
      signal: AbortSignal.timeout(45000)
    })
    const body = await res.json()
    assert.equal(res.status, status, action + ': ' + (body.error || res.status))
    return body
  }
}

test('Japanese graphemes, private information and blanks', () => {
  const text = '👩🏻‍🍳'.repeat(40)
  assert.equal(validated(text, 40), text)
  for (const bad of [text + '！', '   ', '\u200b', 'あ\nい', 'へぇ ０９０−００００−００００', 'https://example.test', 'a@example.test']) {
    assert.throws(() => validated(bad, 40))
  }
})

test('Japan release and Best cutoff are fixed across time zones', () => {
  const t = Date.parse('2027-01-01T00:00:00Z')
  assert.throws(() => schedule('2027-01-01', t - 1))
  assert.deepEqual(schedule('2027-01-01', t), {evening: t + 32400000, close: t + 43200000})
  assert.throws(() => schedule('2027-02-29', t + 86400000 * 100))
  assert.throws(() => schedule('2026-12-26', t))
})

test('only the approved invitation script can run on the public pages', async () => {
  for (const path of ['/', '/privacy', '/photo/0.9', '/invite']) {
    const response = await fetch(root + path)
    assert.equal(response.status, 200)
    const policy = response.headers.get('Content-Security-Policy')
    const scripts = [...(await response.text()).matchAll(/<script>([\s\S]*?)<\/script>/g)]
    assert.equal(scripts.length, path === '/invite' ? 1 : 0)
    const expected = scripts.length
      ? "'sha256-" + createHash('sha256').update(scripts[0][1]).digest('base64') + "'"
      : "'none'"
    assert.equal(policy.split(';').map(s => s.trim()).find(s => s.startsWith('script-src ')), 'script-src ' + expected)
    assert.match(policy, /frame-ancestors 'none'/)
    assert.match(policy, /base-uri 'none'/)
  }
})

test('private endpoints, iPhone invitation link and privacy page', async () => {
  for (const path of ['/moderate', '/moderation', '/queue', '/status']) {
    assert.equal((await fetch(root + path, { method: 'POST' })).status, 404)
  }
  const headers = { Authorization: 'Bearer ' + randomBytes(32).toString('hex'), 'Content-Type': 'application/json' }
  for (const action of ['queue', 'suspend', 'restore', 'remove']) {
    const res = await fetch(root + '/v3', { method: 'POST', headers, body: JSON.stringify({ action }) })
    assert.equal(res.status, 400)
    assert.equal(res.headers.get('Cache-Control'), 'no-store')
    assert.deepEqual(await res.json(), { error: 'invalid' })
  }
  assert.equal((await fetch(root + '/v1')).status, 404)
  assert.equal((await fetch(root + '/v1', {method:'POST'})).status, 401)
  const invitation = await fetch(root + '/invite')
  assert.equal(invitation.headers.get('Referrer-Policy'), 'no-referrer')
  assert.match(await invitation.text(), /photohitokoto:\/\/join#/)
  assert.match(await (await fetch(root + '/privacy')).text(), /プライバシー/)
  const file = await (await fetch(root + '/.well-known/apple-app-site-association')).json()
  assert.equal(file.applinks.details[0].components[0]['/'], '/invite')
})

test('links respect language preferences without using the visitor’s country or forwarding invitations', async () => {
  for (const [header, lang] of [['ar-EG', 'ar'], ['en;q=0.4,vi-VN', 'vi'], ['zh-Hant-TW', 'zh-Hant'], ['th-TH', 'th']]) {
    const headers = { 'Accept-Language': header, 'CF-IPCountry': 'JP' }
    for (const path of ['/photo/0.9', '/invite']) {
      const res = await fetch(root + path, { headers })
      assert.equal(res.headers.get('Content-Language'), lang)
      assert.equal(res.headers.get('Vary'), 'Accept-Language')
      const page = await res.text()
      assert(page.includes('<html lang="' + lang + '" dir="' + (lang === 'ar' ? 'rtl' : 'ltr') + '">'))
      if (path === '/invite') assert(page.includes('href="/privacy#' + lang + '"'))
    }
    const response = await fetch(root + '/privacy', { headers })
    assert.equal(response.headers.get('Vary'), 'Accept-Language')
    assert.equal(response.headers.get('Content-Language'), lang)
    const policy = await response.text()
    assert(policy.includes('<html lang="' + lang + '">'))
    assert(policy.includes('<article data-preferred id="' + lang + '"'))
    assert.equal(policy.match(/<article data-preferred/g).length, 1)
  }
})

test('one-time invites, membership isolation, idempotent writes and deletion', async t => {
  const host = client(), friend = client(), other = client()
  t.after(async () => {
    for (const user of [host, friend, other]) await user('erase')
    assert.deepEqual((await host('list')).circles, [])
  })
  const first = randomUUID(), second = randomUUID()
  const create = { circle: first, name: 'おためし', nickname: 'タルト' }
  const key = { day, circle: first }
  const account = await host('create', create)
  assert.equal(account.circles.length, 1)
  assert.equal((await host('create', create)).circles.length, 1)
  await host('create', {...create, circle: second, name:'別の輪'})
  await other('feed', key, 403)
  const old = await host('invite', key)
  const { invite } = await host('invite', key)
  await friend('preview', { invite: old.invite }, 410)
  assert.deepEqual((await friend('preview', { invite })).preview, { id: first, name: create.name })
  await friend('feed', key, 403)
  const member = await friend('join', { invite, nickname: 'プリン' })
  await other('join', { invite, nickname: 'ナッツ' }, 410)
  await friend('feed', { circle: second, day }, 403)
  await friend('invite', key, 403)
  await friend('close', key, 403)
  await friend('remove', { ...key, member: account.me.id }, 403)
  const message = { ...key, slot, entry: randomUUID(), message: '会議はおやつのあとです。' }
  await host('post', { ...message, message: '　' }, 400)
  await host('post', { ...message, message: 'あ'.repeat(41) }, 400)
  await host('post', { ...message, day:'2099-12-31' }, 400)
  const posted = await host('post', message)
  const post = posted.items[0].id
  assert.equal(posted.items[0].entry, message.entry)
  assert.equal((await host('post', message)).items.length, 1)
  await host('post', { ...message, message: '差し替え' }, 409)
  await host('laugh', { ...key, post }, 403)
  await friend('unshare', { ...key, post }, 403)
  assert.equal((await friend('feed', key)).items[0].entry, null)
  const reactions = await Promise.all([friend('laugh', { ...key, post }), friend('laugh', { ...key, post })])
  for (const r of reactions) {
    assert.deepEqual(r.items[0].laughs, [member.me.id])
    assert.deepEqual(r.winners, [])
  }
  assert.equal((await host('feed', {circle:second, day})).items.length, 0)
  await host('post', { ...message, circle:second })
  await friend('post', {...message, entry:randomUUID(), message:'やった！'})
  await host('remove', { ...key, member:member.me.id })
  await friend('feed', key, 403)
  const left = await host('feed', key)
  assert.equal(left.items.length, 1)
  assert.equal(left.items[0].laughs.length, 0)
  const pending = await host('invite', key)
  await host('revoke', key)
  await friend('join', { invite:pending.invite, nickname:'プリン' }, 410)
  await host('forget', {entry:message.entry})
  assert.equal((await host('feed', key)).items.length, 0)
  assert.equal((await host('feed', { circle:second,day })).items.length, 0)
  const link = await host('invite', key)
  const join = async c => {
    try {
      await c('join', {invite:link.invite,nickname:'参加者'})
      return true
    } catch (err) {
      if (err.actual !== 410) throw err
      return false
    }
  }
  const race = await Promise.all([join(friend), join(other)])
  assert.equal(race.filter(Boolean).length, 1)
  const winner = race[0] ? friend : other
  await winner('leave', key)
  assert.equal((await host('feed',key)).members.length, 1)
  await host('close',key)
  assert.equal((await host('list')).circles.length, 1)
})

test('alert registration has a separate scope and never exposes an unauthenticated moderation route', async () => {
  const page = await fetch(root + '/alerts/', { headers: { 'Accept-Language': 'ar' } })
  assert.equal(page.status, 200)
  assert.equal(page.headers.get('Set-Cookie'), null)
  assert.equal(page.headers.get('Referrer-Policy'), 'no-referrer')
  assert.match(page.headers.get('Content-Security-Policy'), /script-src 'self'/)
  assert.match(page.headers.get('Cache-Control'), /no-store/)
  assert.match(await page.text(), /lang="ar" dir="rtl"/)
  const manifest = await (await fetch(root + '/alerts/manifest.webmanifest')).json()
  assert.equal(manifest.scope, '/alerts/')
  assert.equal(manifest.start_url, manifest.scope)
  assert.equal(manifest.display, 'standalone')
  const worker = await fetch(root + '/alerts/sw.js')
  assert.match(worker.headers.get('Content-Type'), /javascript/)
  assert(!worker.headers.has('Service-Worker-Allowed'))
  for (const route of ['state', 'activate', 'test', 'stop', 'link', 'receipt', 'queue', 'alert-invite', 'alert-revoke']) {
    const result = await fetch(root + '/alerts/' + route, {
      method: 'POST', headers: { 'Content-Type': 'application/json', Origin: root }, body: '{}'
    })
    assert.equal(result.status, ['queue', 'alert-invite', 'alert-revoke'].includes(route) ? 404 : 403)
    assert.equal(result.headers.get('Set-Cookie'), null)
  }
})

test('mobile moderation is isolated from pairing and the public API, with no shared cache', async () => {
  const script = await fetch(root + '/alerts/review.js')
  assert.equal(script.status, 200)
  assert.match(script.headers.get('Cache-Control'), /no-store/)
  assert.match(script.headers.get('Content-Type'), /javascript/)
  for (const route of ['review/begin', 'review/finish', 'review-setup', 'review-status', 'review-revoke', 'review/delete', 'review/suspend']) {
    const url = root + '/alerts/' + route
    assert.equal((await fetch(url)).status, 404)
    const res = await fetch(url, { method: 'POST', headers: { Origin: root, 'Content-Type': 'application/json' }, body: '{}' })
    assert.equal(res.status, ['review/begin', 'review/finish'].includes(route) ? 403 : 404)
    assert.match(res.headers.get('Cache-Control'), /no-store/)
    assert(!res.headers.has('Access-Control-Allow-Origin'))
    assert(!res.headers.has('Set-Cookie'))
  }
})
