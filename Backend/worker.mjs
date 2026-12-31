import { DurableObject, WorkerEntrypoint } from 'cloudflare:workers'
import { RequestError } from './validation.mjs'
import { initialize, operate } from './club.mjs'
import { setupWorld, worldAction, reviewWorld } from './world.mjs'
import { allowedAtEdge } from './rate-limit.mjs'
import { verifyDownload } from './app-transaction.mjs'
import { ReviewAccess } from './review-access.mjs'
import { ReportAlerts } from './report-alerts.mjs'
import { alertRoute } from './alert-route.mjs'
import { language, promptPage } from './prompt.mjs'
import { privacyPage } from './pages.mjs'
import privacy from './public/privacy.html'

const headers = {
  'Cache-Control': 'no-store',
  'Referrer-Policy': 'no-referrer',
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY'
}
const json = (value, status = 200) => Response.json(value, { headers, status })
const html = (body, lang) => new Response(body, { headers: {
  ...headers, 'Content-Type': 'text/html; charset=utf-8',
  'Content-Language': lang, Vary: 'Accept-Language',
  'Content-Security-Policy': `default-src 'none'; style-src 'unsafe-inline'; script-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'`
} })
const hex = data => Array.from(data, n => n.toString(16).padStart(2, '0')).join('')
async function digest(text) {
  return hex(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text))))
}

class LimitedObject extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env)
    this.buckets = new Map()
  }

  allow(key, count, now) {
    if (this.buckets.size > 10000) {
      for (const [k, value] of this.buckets) if (value.until <= now) this.buckets.delete(k)
      if (this.buckets.size > 10000) return false
    }
    let entry = this.buckets.get(key)
    if (!entry || entry.until <= now) {
      entry = { used: 0, until: now + 60000 }
      this.buckets.set(key, entry)
    }
    return ++entry.used <= count
  }

  execute(credential, network, input, perform) {
    const now = Date.now()
    if (!this.allow(network, 300, now) || !this.allow(credential, 90, now) ||
        (input.action === 'publish' && (!this.allow('publish:' + network, 30, now) || !this.allow('write:' + credential, 8, now))) ||
        (input.action === 'showcase' && !this.allow('edit:' + credential, 10, now)) ||
        (['withdraw','erase'].includes(input.action) && !this.allow('delete:' + network, 60, now)) ||
        (input.action === 'report' && (!this.allow('report:' + network, 12, now) || !this.allow('flag:' + credential, 5, now)))) {
      return { status: 429, body: { error: 'limit' } }
    }
    try {
      const body = this.ctx.storage.transactionSync(() => perform(this.ctx.storage.sql, now))
      return { status: 200, body }
    } catch (error) {
      if (error instanceof RequestError) return { status: error.status, body: { error: error.message } }
      return { status: 503, body: { error: 'unavailable' } }
    }
  }
}

export class HitokotoClub extends LimitedObject {
  constructor(ctx, env) {
    super(ctx, env)
    initialize(ctx.storage.sql)
  }

  run(credential, network, input) {
    return this.execute(credential, network, input, sql => operate(sql, credential, input))
  }
}

export class HitokotoWorld extends LimitedObject {
  constructor(ctx, env) {
    super(ctx, env)
    ctx.storage.transactionSync(() => setupWorld(ctx.storage.sql))
    this.alerts = new ReportAlerts(ctx.storage.sql)
    this.reviews = new ReviewAccess(this.alerts, ctx.storage)
    if (env.REPORT_VAPID) ctx.waitUntil(this.scheduleAlerts())
  }

  async storeWrite(credential, network, input, country, proof) {
    let key
    if (proof !== undefined) {
      const now = Date.now()
      if (!this.allow('store:' + network, 30, now) || !this.allow('proof:' + credential, 8, now)) {
        return { status: 429, body: { error: 'limit' } }
      }
      try {
        key = await verifyDownload(proof, this.env.STORE_SUSPENSION_KEY)
      } catch {
        return { status: 403, body: { error: 'store' } }
      }
    }
    return this.run(credential, network, input, 4, country, key)
  }

  run(credential, network, input, version, country, verifiedKey) {
    let wake = false
    const result = this.execute(credential, network, input, (sql, now) =>
      worldAction(sql, credential, input, now, version, country, time => {
        this.reviews.invalidatePost(input.post, time)
        wake = this.alerts.report(time)
      }, verifiedKey))
    if (wake && result.status === 200) this.ctx.waitUntil(this.scheduleAlerts())
    return result
  }

  async scheduleAlerts() {
    if (!this.env.REPORT_VAPID) return
    const scheduled = await this.ctx.storage.getAlarm()
    const due = this.alerts.due()
    if (due !== undefined && (scheduled === null || scheduled > due)) {
      await this.ctx.storage.setAlarm(Math.max(due, Date.now() + 100))
    }
  }

  async alarm() {
    const storage = this.ctx.storage
    const job = storage.transactionSync(() => this.alerts.take(Date.now(), () =>
      reviewWorld(storage.sql, { action: 'status' }, Date.now()).pending))
    if (job) {
      const { status, retryAfter, reason } = await this.alerts.send(job, this.env.REPORT_VAPID)
        .catch(() => ({ status: 0, reason: 'preparation' }))
      storage.transactionSync(() => this.alerts.finish(job, status, Date.now(), retryAfter, reason))
    }
    await this.scheduleAlerts()
  }

  alertClient(input) {
    const result = this.ctx.storage.transactionSync(() => this.alerts.client(input, Date.now()))
    if (result.ok && ['activate', 'test'].includes(input.action)) this.ctx.waitUntil(this.scheduleAlerts())
    return result
  }

  reviewClient(input) {
    if (input.action === 'begin') return this.ctx.storage.transactionSync(() => this.reviews.begin(input, Date.now()))
    if (input.action === 'finish') return this.reviews.finish(input)
    return { error: 'denied' }
  }

  moderate(decision) {
    if (decision.action.startsWith('review-')) {
      return this.ctx.storage.transactionSync(() => this.reviews.manage(decision, Date.now()))
    }
    if (decision.action.startsWith('alert-')) {
      const result = this.ctx.storage.transactionSync(() => this.alerts.manage(decision, Date.now()))
      if (result.ok && decision.action === 'alert-test') this.ctx.waitUntil(this.scheduleAlerts())
      return result
    }
    return this.ctx.storage.transactionSync(() => reviewWorld(this.ctx.storage.sql, decision, Date.now()))
  }
}

export class Moderation extends WorkerEntrypoint {
  async fetch(request) {
    if (request.method !== 'POST') return json({ error: 'route' }, 404)
    const decision = await request.json().catch(() => null)
    if (!['status', 'queue', 'restore', 'remove', 'suspend',
      'alert-invite', 'alert-status', 'alert-test', 'alert-revoke',
      'review-setup', 'review-status', 'review-revoke'].includes(decision?.action)) {
      return json({ error: 'invalid' }, 400)
    }
    const value = await this.env.WORLD.getByName('captions-v2').moderate(decision)
    return json(value)
  }
}

export default {
  async fetch(request, env) {
    const { hostname, pathname } = new URL(request.url)
    if (pathname.startsWith('/alerts/')) {
      return alertRoute(request, env, digest).catch(() => json({ error: 'unavailable' }, 503))
    }
    if (request.method === 'GET') {
      const preferences = request.headers.get('Accept-Language')
      const page = promptPage(pathname, preferences, Date.now())
      if (page) return html(page.body, page.lang)
      if (pathname === '/privacy') {
        const lang = language(preferences)
        return html(privacyPage(privacy, lang), lang)
      }
    }
    if (!['/v1', '/v2', '/v3', '/v4'].includes(pathname) || request.method !== 'POST') return json({ error: 'route' }, 404)
    const auth = request.headers.get('Authorization')
    if (!/^Bearer [0-9a-f]{64}$/.test(auth || '')) return json({ error: 'auth' }, 401)
    if (request.headers.get('Content-Type')?.split(';')[0] !== 'application/json' ||
        !['identity', null].includes(request.headers.get('Content-Encoding'))) return json({ error: 'format' }, 415)
    const store = pathname === '/v4'
    if (!request.headers.has('Content-Length') || Number(request.headers.get('Content-Length')) > (store ? 20_480 : 4096)) return json({ error: 'size' }, 413)
    const input = await request.json().catch(() => null)
    if (!input || typeof input.action !== 'string') return json({ error: 'invalid' }, 400)
    const world = pathname !== '/v1'
    if (world && (input.action === 'week' || input.action === 'choose')) return json({ error: 'unsupported' }, 409)
    const publishing = input.action === 'publish'
    if (store && !publishing) return json({ error: 'invalid' }, 400)
    const proof = input.appTransaction
    delete input.appTransaction
    if (proof !== undefined && (!store || typeof proof !== 'string' || proof.length > 16_384)) return json({ error: 'store' }, 403)
    if (!world && !['forget', 'erase'].includes(input.action)) return json({ error: 'unsupported' }, 409)
    if (!store && publishing && (hostname !== '127.0.0.1' || env.ALLOW_LEGACY_POSTS !== 'true')) {
      return json({ error: 'unsupported' }, 409)
    }
    if (store && new TextEncoder().encode(JSON.stringify(input)).length > 4096) return json({ error: 'size' }, 413)
    const [credential, network] = await Promise.all([
      digest((world ? 'world:' : 'device:') + auth), digest('rate:' + (request.headers.get('CF-Connecting-IP') || 'local'))
    ])
    if (!await allowedAtEdge(env.API_RATE_LIMITER, input.action, credential, network)) {
      const response = json({ error: 'limit' }, 429)
      response.headers.set('Retry-After', '60')
      return response
    }
    try {
      const country = (store || pathname === '/v3') && publishing && input.showFlag === true
        ? request.cf?.country : null
      const object = world ? env.WORLD.getByName('captions-v2') : env.CLUB.getByName('testflight-v1')
      const { status, body } = store
        ? await object.storeWrite(credential, network, input, country, proof)
        : world ? await object.run(credential, network, input, pathname === '/v3' ? 3 : 2, country)
          : await object.run(credential, network, input)
      const response = json(body, status)
      if (status === 429) response.headers.set('Retry-After', '60')
      return response
    } catch {
      return json({ error: 'unavailable' }, 503)
    }
  }
}
