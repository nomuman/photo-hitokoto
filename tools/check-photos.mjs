import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync, readdirSync } from 'node:fs'
import '../Backend/verify-photos.mjs'

const base = new URL(process.env.HITOKOTO_PHOTOS ?? 'http://127.0.0.1:8798')
assert(base.origin === 'https://photo-hitokoto-images.nomuman625.workers.dev' ||
  (base.hostname === '127.0.0.1' && base.protocol === 'http:'))
const root = new URL('../Backend/public/topics/v1/', import.meta.url)

async function download(path, mime, size) {
  const url = new URL('/topics/v1/' + path, base.origin)
  const response = await fetch(url, { redirect: 'error', signal: AbortSignal.timeout(20000) })
  assert.equal(response.status, 200, path)
  assert.equal(response.headers.get('Content-Type').split(';')[0], mime)
  assert.equal(response.headers.get('X-Content-Type-Options'), 'nosniff')
  assert.match(response.headers.get('Cache-Control'), /immutable/)
  assert(!response.headers.has('Set-Cookie'))
  const data = Buffer.from(await response.arrayBuffer())
  assert.equal(data.length, size, path)
  return data
}

for (const catalog of readdirSync(root).filter(name => /^year-\d+\.json$/.test(name))) {
  const local = readFileSync(new URL(catalog, root))
  const result = await download(catalog, 'application/json', local.length)
  assert(result.equals(local), catalog)
  const year = catalog.match(/\d+/)[0]
  const pictures = JSON.parse(local)
  const failures = []
  let next = 0
  async function check() {
    while (next < pictures.length) {
      const photo = pictures[next++]
      const path = year + '/scene-' + String(photo.code).padStart(2, '0') + '.webp'
      try {
        const raw = await download(path, 'image/webp', photo.bytes)
        assert.equal(createHash('sha256').update(raw).digest('hex'), photo.sha256, path)
      } catch (error) {
        failures.push(path)
        console.error(path, error.code, error.actual, error.expected)
      }
    }
  }
  await Promise.all([check(), check(), check()])
  assert.equal(failures.length, 0, catalog + ' mismatches')
  console.log(base.origin, catalog, pictures.length, 'images matched')
}
