import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import { createHash, randomBytes, randomInt } from 'node:crypto'
import { execFileSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'

const [, , action, post, confirm, ...rest] = process.argv
const read = ['status', 'queue', 'alert-status', 'review-status'].includes(action)
const alert = ['alert-invite', 'alert-revoke', 'alert-test', 'review-setup', 'review-revoke'].includes(action)
if (rest.length || (read ? post !== undefined : alert ? post !== '--confirm' || confirm !== undefined : (
  !['restore', 'remove', 'suspend'].includes(action) ||
  !/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(post) || confirm !== '--confirm'
))) {
  console.error('moderate.mjs status | queue | (restore|remove|suspend) POST_ID --confirm')
  console.error('moderate.mjs alert-status | (alert-invite|alert-revoke|alert-test) --confirm')
  console.error('moderate.mjs review-status | (review-setup|review-revoke) --confirm')
  process.exit(2)
}
if (action === 'queue' && !process.stdout.isTTY) {
  console.error('Open the queue in a private terminal.')
  process.exit(2)
}

const decision = { action, post: alert ? undefined : post }
let qr
let setupCode
if (action === 'alert-invite') {
  const code = randomBytes(32).toString('hex')
  const script = fileURLToPath(new URL('./make-alert-qr.swift', import.meta.url))
  const image = execFileSync('swift', [script], {
    input: 'https://photo-hitokoto.nomuman625.workers.dev/alerts/#' + code
  })
  const folder = join(homedir(), 'Library', 'Application Support', 'Hitokoto')
  mkdirSync(folder, { recursive: true, mode: 0o700 })
  qr = join(mkdtempSync(join(folder, 'Alerts-')), '登録.png')
  writeFileSync(qr, image, { flag: 'wx', mode: 0o600 })
  decision.hash = createHash('sha256').update(code).digest('hex')
}

if (action === 'review-setup') {
  setupCode = randomInt(1_000_000_000_000).toString().padStart(12, '0')
  decision.hash = createHash('sha256').update('review-setup:' + setupCode).digest('hex')
}

const { getPlatformProxy } = createRequire(import.meta.url)('wrangler')
const proxy = await getPlatformProxy({
  configPath: fileURLToPath(new URL('../Backend/moderation.wrangler.jsonc', import.meta.url)),
  envFiles: [], remoteBindings: true, persist: false
})
try {
  const result = await proxy.env.REVIEW.fetch('https://moderation.invalid/', {
    method: 'POST', body: JSON.stringify(decision),
    headers: { 'Content-Type': 'application/json' }, redirect: 'error'
  })
  if (!result.ok) throw new Error('Review request failed (' + result.status + ')')
  const data = await result.json()
  if (data.error) throw new Error('Operation unavailable: ' + data.error)
  if (setupCode) {
    const folder = join(homedir(), 'Library', 'Application Support', 'Hitokoto')
    mkdirSync(folder, { recursive: true, mode: 0o700 })
    const file = join(mkdtempSync(join(folder, 'Review-')), '通報の登録コード.txt')
    const until = new Date(data.until).toLocaleString('ja-JP')
    writeFileSync(file, [
      '写真でひとこと　通報の確認', '',
      setupCode.match(/.{4}/g).join('  '), '',
      'iPhoneのベル「通報のお知らせ」を開き、この12桁を入力してパスキーを登録してください。',
      '期限　' + until + '（このMacの時刻）',
      'このコードをチャットやメールで送らないでください。使用後はこのファイルを削除できます。', ''
    ].join('\n'), { flag: 'wx', mode: 0o600 })
    console.log(JSON.stringify({ file, until: data.until }))
  } else console.log(JSON.stringify(qr ? { qr, until: new Date(data.until).toISOString() } : data, null, 2))
} finally {
  await proxy.dispose()
}
