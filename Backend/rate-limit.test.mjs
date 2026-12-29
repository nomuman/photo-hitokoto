import { test } from 'node:test'
import assert from 'node:assert/strict'
import { randomBytes, randomUUID } from 'node:crypto'
import { setTimeout as wait } from 'node:timers/promises'

const root = new URL(process.env.HITOKOTO_BASE ?? 'http://127.0.0.1:8797')
const token = () => randomBytes(32).toString('hex')

test('local Worker limits one credential across v2 and v3 before calling the Durable Object', async t => {
  if (root.hostname !== '127.0.0.1' || root.protocol !== 'http:') return t.skip('loopback only')
  const credential = token()
  const ticket = randomUUID()
  const request = (path, key = credential) => fetch(new URL(path, root), {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + key, 'Content-Type': 'application/json' },
    body: JSON.stringify(path === '/v1' ? { action: 'list' } : { action: 'status', ticket }),
    redirect: 'error'
  })
  const untilNextWindow = 60000 - Date.now() % 60000
  if (untilNextWindow < 30000) await wait(untilNextWindow)
  for (let batch = 0; batch < 9; batch++) {
    await Promise.all(Array.from({ length: 10 }, async (_, i) => {
      const response = await request(i % 2 ? '/v2' : '/v3')
      assert.equal(response.status, 200)
      assert.deepEqual(await response.json(), { state: 'absent' })
    }))
  }
  const limited = await request('/v3')
  assert.equal(limited.status, 429)
  assert.equal(limited.headers.get('Retry-After'), '60')
  assert.equal(limited.headers.get('Cache-Control'), 'no-store')
  assert.deepEqual(await limited.json(), { error: 'limit' })
  assert.equal((await request('/v3', token())).status, 200)
  assert.equal((await request('/v1')).status, 200)
  assert.equal((await fetch(new URL('/privacy', root))).status, 200)
})
