import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'

const [, , action, post, confirm, ...rest] = process.argv
const read = ['status', 'queue'].includes(action)
if (rest.length || (read ? post !== undefined : (
  !['restore', 'remove', 'suspend'].includes(action) ||
  !/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(post) || confirm !== '--confirm'
))) {
  console.error('moderate.mjs status | queue | (restore|remove|suspend) POST_ID --confirm')
  process.exit(2)
}
if (action === 'queue' && !process.stdout.isTTY) {
  console.error('Open the queue in a private terminal.')
  process.exit(2)
}

const { getPlatformProxy } = createRequire(import.meta.url)('wrangler')
const proxy = await getPlatformProxy({
  configPath: fileURLToPath(new URL('../Backend/moderation.wrangler.jsonc', import.meta.url)),
  envFiles: [], remoteBindings: true, persist: false
})
try {
  const result = await proxy.env.REVIEW.fetch('https://moderation.invalid/', {
    method: 'POST', body: JSON.stringify({ action, post }),
    headers: { 'Content-Type': 'application/json' }, redirect: 'error'
  })
  if (!result.ok) throw new Error('Review request failed (' + result.status + ')')
  const data = await result.json()
  console.log(JSON.stringify(data, null, 2))
} finally {
  await proxy.dispose()
}
