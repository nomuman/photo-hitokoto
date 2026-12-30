import { reviewSite } from './review-passkey.mjs'
import { appName, language } from './prompt.mjs'
import { reviewCopy } from './alerts/review-strings.mjs'
import { alertCopy } from './alerts/strings.mjs'
import page from './alerts/alerts.html'
import reviewClient from './alerts/review.js'
import client from './alerts/client.js'
import worker from './alerts/sw.js'
import pictures from './.generated/review-photos.txt'
import icon from './alerts/alerts.png'

const cookie = '__Host-hitokotoAlerts'
const hex = /^[a-f0-9]{64}$/
const headers = {
  'Cache-Control': 'private, no-store', 'Referrer-Policy': 'no-referrer',
  'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; script-src 'self'; connect-src 'self'; img-src 'self' https://photo-hitokoto-images.nomuman625.workers.dev/topics/v1/; manifest-src 'self'; worker-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
  'Permissions-Policy': 'publickey-credentials-create=(self), publickey-credentials-get=(self)',
  'X-Frame-Options': 'DENY', 'X-Content-Type-Options': 'nosniff', 'X-Robots-Tag': 'noindex, nofollow',
  'Cross-Origin-Resource-Policy': 'same-origin', 'Cross-Origin-Opener-Policy': 'same-origin',
  Vary: 'Accept-Language'
}
const response = (value, status = 200, extra) => Response.json(value, { status, headers: { ...headers, ...extra } })
const reject = () => response({ error: 'denied' }, 403)
const escape = value => value.replaceAll('&', '&amp;').replaceAll('"', '&quot;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')

let catalogue
function attachPictures(items, lang) {
  if (!items.length) return
  catalogue ??= pictures.split('\n')
  for (const item of items) {
    const day = (Date.parse(item.day) - Date.UTC(2026, 11, 27)) / 86_400_000
    const line = catalogue[day * 2 + Number(item.slot === 18)]
    if (!line) continue
    const [id, path, labels] = JSON.parse(line)
    if (id === day + '.' + item.slot) item.picture = { path, alt: labels[lang] ?? labels.original }
  }
}

function assets(path, lang) {
  const name = appName(lang)
  const copy = alertCopy(lang)
  const asset = (body, type) => new Response(body, { headers: { ...headers, 'Content-Type': type, 'Content-Language': lang } })
  if (path === '') {
    const fields = { name, title: copy.title, dir: lang === 'ar' ? 'rtl' : 'ltr', lang, copy: JSON.stringify(copy), review: JSON.stringify(reviewCopy(lang)) }
    return asset(page.replace(/{{(\w+)}}/g, (_, key) => escape(fields[key])), 'text/html; charset=utf-8')
  }
  if (path === 'manifest.webmanifest') return asset(JSON.stringify({
    id: '/alerts/', start_url: '/alerts/', scope: '/alerts/', name: copy.title, short_name: copy.title,
    display: 'standalone', background_color: '#faf8f3', theme_color: '#faf8f3',
    icons: [{ src: '/alerts/alerts.png', type: 'image/png', sizes: '192x192' }]
  }), 'application/manifest+json')
  if (path === 'alerts.png') return asset(icon, 'image/png')
  if (path === 'review.js') return asset(reviewClient, 'text/javascript; charset=utf-8')
  if (path === 'client.js') return asset(client, 'text/javascript; charset=utf-8')
  if (path === 'sw.js') {
    const text = { name, test: copy.welcome, report: copy.report }
    return asset('const text = ' + JSON.stringify(text) + '\n' + worker, 'text/javascript; charset=utf-8')
  }
  return response({}, 404)
}

export async function alertRoute(request, env, digest) {
  const { origin, pathname } = new URL(request.url)
  const path = pathname.slice('/alerts/'.length)
  if (request.method === 'GET') return assets(path, language(request.headers.get('Accept-Language')))
  const review = path === 'review/begin' || path === 'review/finish'
  if (request.method !== 'POST' || (!review && !['state', 'link', 'activate', 'test', 'stop', 'receipt'].includes(path))) {
    return response({}, 404)
  }
  if (review && (origin !== reviewSite || request.headers.get('X-Hitokoto-Review') !== '1' ||
      ![null, 'same-origin'].includes(request.headers.get('Sec-Fetch-Site')))) return reject()
  if (!env.REPORT_VAPID || request.headers.get('Origin') !== origin ||
      request.headers.get('Content-Type')?.split(';')[0] !== 'application/json' ||
      !request.headers.has('Content-Length') || Number(request.headers.get('Content-Length')) > (path === 'review/finish' ? 8192 : 2048) ||
      request.headers.has('Content-Encoding')) return reject()
  const input = await request.json().catch(() => null)
  const session = request.headers.get('Cookie')?.split(/;\s*/).find(v => v.startsWith(cookie + '='))?.slice(cookie.length + 1)
  const code = ['link', 'receipt'].includes(path) ? input?.code : session
  if (!input || typeof code !== 'string' || !hex.test(code)) return reject()
  const key = 'alerts:' + await digest(request.headers.get('CF-Connecting-IP') || 'local')
  if (!(await env.API_RATE_LIMITER.limit({ key })).success) return response({ error: 'limit' }, 429)
  if (review) {
    const hash = await digest(session)
    const command = path === 'review/begin'
      ? {
          action: 'begin', hash, operation: input.operation, ref: input.ref,
          setup: typeof input.code === 'string' && /^[0-9]{12}$/.test(input.code)
            ? await digest('review-setup:' + input.code) : undefined
        }
      : { action: 'finish', hash, challenge: input.challenge, credential: input.credential }
    const result = await env.WORLD.getByName('captions-v2').reviewClient(command)
    if (result.error === 'denied') return reject()
    if (result.page) attachPictures(result.page.items, language(request.headers.get('Accept-Language')))
    return response(result, result.error ? 409 : 200)
  }
  const token = path === 'link' ? crypto.randomUUID().replaceAll('-', '') + crypto.randomUUID().replaceAll('-', '') : null
  const decision = {
    action: path, hash: path === 'receipt' ? code : await digest(code),
    candidate: token ? await digest(token) : undefined, subscription: path === 'activate' ? input.subscription : undefined
  }
  const result = await env.WORLD.getByName('captions-v2').alertClient(decision)
  if (result.error === 'denied') return reject()
  if (result.error) return response(result, result.error === 'limit' ? 429 : 400)
  if (path === 'state') result.publicKey = JSON.parse(env.REPORT_VAPID).publicKey
  const extra = {}
  if (token || path === 'stop' || path === 'activate') {
    const age = path === 'stop' ? 0 : token ? 604800 : 31536000
    extra['Set-Cookie'] = cookie + '=' + (token || session) + '; Path=/; Secure; HttpOnly; SameSite=Strict; Max-Age=' + age
  }
  return response(result, 200, extra)
}
