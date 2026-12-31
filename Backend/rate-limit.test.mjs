import { test } from 'node:test'
import assert from 'node:assert/strict'
import { randomBytes, randomUUID } from 'node:crypto'
import { setTimeout as wait } from 'node:timers/promises'
import { allowedAtEdge } from './rate-limit.mjs'

test('edge checks credentials and separates shared writes from privacy controls', async () => {
  const keys = []
  const limiter = { async limit({ key }) {
    keys.push(key)
    return { success: key !== 'write:network' && key !== 'blocked' }
  } }
  const allowed = (action, user = 'user') => allowedAtEdge(limiter, action, user, 'network')
  for (const action of ['publish', 'showcase', 'laugh', 'report']) {
    assert.equal(await allowed(action), false)
    assert.deepEqual(keys.splice(0), ['user', 'write:network'])
  }
  for (const action of ['withdraw', 'erase', 'removeFlag', 'removeName']) {
    assert.equal(await allowed(action), true)
    assert.deepEqual(keys.splice(0), ['user', 'delete:network'])
  }
  assert.equal(await allowed('status'), true)
  assert.equal(await allowed('feed', 'blocked'), false)
  assert.deepEqual(keys, ['user', 'blocked'])
})

test('a temporary limiter error does not discard a denial or stop the object from checking an allowed request', async () => {
  const limiter = { async limit({ key }) {
    if (key.startsWith('write:')) throw new Error('temporarily unavailable')
    return { success: key === 'allowed' }
  } }
  assert.equal(await allowedAtEdge(limiter, 'publish', 'blocked', 'network'), false)
  assert.equal(await allowedAtEdge(limiter, 'publish', 'allowed', 'network'), true)
})

const root = new URL(process.env.HITOKOTO_BASE ?? 'http://127.0.0.1:8797')
const token = () => randomBytes(32).toString('hex')

test('local Worker limits one credential before calling the Durable Object', async t => {
  if (root.hostname !== '127.0.0.1' || root.protocol !== 'http:') return t.skip('loopback only')
  const credential = token()
  const ticket = randomUUID()
  const request = (key = credential) => fetch(new URL('/api/v1', root), {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + key, 'Content-Type': 'application/json' },
    body: JSON.stringify({ action: 'status', ticket }),
    redirect: 'error'
  })
  const untilNextWindow = 60000 - Date.now() % 60000
  if (untilNextWindow < 30000) await wait(untilNextWindow)
  for (let batch = 0; batch < 9; batch++) {
    await Promise.all(Array.from({ length: 10 }, async () => {
      const response = await request()
      assert.equal(response.status, 200)
      assert.deepEqual(await response.json(), { state: 'absent' })
    }))
  }
  const limited = await request()
  assert.equal(limited.status, 429)
  assert.equal(limited.headers.get('Retry-After'), '60')
  assert.equal(limited.headers.get('Cache-Control'), 'no-store')
  assert.deepEqual(await limited.json(), { error: 'limit' })
  assert.equal((await request(token())).status, 200)
  assert.equal((await fetch(new URL('/privacy', root))).status, 200)
})
