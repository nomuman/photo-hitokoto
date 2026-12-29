import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { lstatSync, readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

const hashes = [
  'a9cbe98c2237c943c5250d7e36779fe615a04e9e23bf634c9d7767aa9c2972f4'
]
const hash = data => createHash('sha256').update(data).digest('hex')
const publicDir = fileURLToPath(new URL('./public', import.meta.url))
const root = join(publicDir, 'topics/v1')

function directory(path, names) {
  assert(lstatSync(path).isDirectory(), path)
  assert.deepEqual(readdirSync(path).sort(), names.sort(), path)
}
function read(path, limit) {
  const stat = lstatSync(path)
  assert(stat.isFile() && stat.size <= limit, path)
  return readFileSync(path)
}

directory(publicDir, ['_headers', 'privacy.html', 'support.html', 'topics'])
read(join(publicDir, '_headers'), 2048)
read(join(publicDir, 'privacy.html'), 128 * 1024)
read(join(publicDir, 'support.html'), 64 * 1024)
directory(join(publicDir, 'topics'), ['v1'])
directory(root, hashes.flatMap((_, index) => [String(index + 1), 'year-' + (index + 1) + '.json']))
let bytes = 0
for (const [index, expected] of hashes.entries()) {
  const year = String(index + 1)
  const raw = read(join(root, 'year-' + year + '.json'), 512 * 1024)
  assert.equal(hash(raw), expected, 'Catalog changed for year ' + year)
  const entries = JSON.parse(raw)
  assert.equal(entries.length, 730)
  assert.equal(new Set(entries.map(entry => entry.sha256)).size, 730)
  const names = []
  for (const [offset, { id, code, sha256, bytes: size, alt }] of entries.entries()) {
    assert.equal(id, (index * 365 + Math.floor(offset / 2)) + '.' + (offset % 2 ? '18' : '9'))
    assert(Number.isInteger(code) && code >= 1 && code <= 999999)
    assert(typeof alt === 'string' && alt.length > 0 && Buffer.byteLength(alt) <= 512 && !/\p{Cc}/u.test(alt))
    const file = 'scene-' + String(code).padStart(2, '0') + '.webp'
    const media = read(join(root, year, file), 256 * 1024)
    assert.equal(media.length, size, file)
    assert.equal(hash(media), sha256, file)
    assert.equal(media.toString('latin1', 0, 4), 'RIFF')
    assert.equal(media.readUInt32LE(4) + 8, size)
    assert.equal(media.toString('latin1', 8, 16), 'WEBPVP8 ')
    assert.equal(((media.readUInt32LE(16) + 1) & ~1) + 20, size)
    assert.equal(media.toString('hex', 23, 26), '9d012a')
    for (const position of [26, 28]) {
      const dimension = media.readUInt16LE(position)
      assert(dimension > 0 && dimension <= 2048)
    }
    names.push(file)
    bytes += size
  }
  directory(join(root, year), names)
}
console.log('Verified', hashes.length * 730, 'public WebP photos,', bytes, 'bytes')
