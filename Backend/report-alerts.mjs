import { encryptNotification, vapidHeaders } from '@block65/webcrypto-web-push'

const minute = 60_000
const hour = 60 * minute
const retry = [minute, 5 * minute, 30 * minute, 2 * hour, 6 * hour, 12 * hour]
const validHash = value => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value)
const secret = () => Array.from(crypto.getRandomValues(new Uint8Array(32)), n => n.toString(16).padStart(2, '0')).join('')
const ok = { ok: true }
const denied = { error: 'denied' }
const failureReasons = new Set([
  'BadTtl', 'BadUrgency', 'BadWebPushRequest', 'BadWebPushTopic', 'VapidPkHashMismatch',
  'IdleTimeout', 'BadAuthorizationHeader', 'BadJwtToken', 'BadVapidPublicKey', 'BadPath',
  'MethodNotAllowed', 'PayloadTooLarge', 'TooManyRequests', 'InternalServerError',
  'ServiceUnavailable', 'Shutdown', 'PayloadEmpty'
])

export function appleSubscription(value) {
  const { endpoint, keys } = value || {}
  if (typeof endpoint !== 'string' || !/^https:\/\/web\.push\.apple\.com\/[A-Za-z0-9_-]{20,1024}={0,2}$/.test(endpoint)) return
  if (typeof keys?.p256dh !== 'string' || !/^B[A-Za-z0-9_-]{86}$/.test(keys.p256dh)) return
  if (typeof keys.auth !== 'string' || !/^[A-Za-z0-9_-]{22}$/.test(keys.auth)) return
  return { endpoint, keys: { p256dh: keys.p256dh, auth: keys.auth } }
}

export class ReportAlerts {
  constructor(sql) {
    this.sql = sql
    sql.exec('CREATE TABLE IF NOT EXISTS reportAlerts (name TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID')
  }

  get(name) {
    const [item] = this.sql.exec('SELECT value FROM reportAlerts WHERE name=?', name).toArray()
    return item && JSON.parse(item.value)
  }

  set(name, value) {
    if (value === undefined) this.sql.exec('DELETE FROM reportAlerts WHERE name=?', name)
    else this.sql.exec('INSERT OR REPLACE INTO reportAlerts VALUES(?,?)', name, JSON.stringify(value))
  }

  report(now) {
    const current = this.get('report')
    if (current && !current.sending && !current.failed) return false
    this.set('report', { id: crypto.randomUUID(), due: now, attempts: 0 })
    return true
  }

  removeReview() {
    this.sql.exec("DELETE FROM reportAlerts WHERE name IN ('reviewGrant','reviewKey','reviewView','reviewPrompt')")
  }

  removeDevice() {
    this.removeReview()
    this.sql.exec("DELETE FROM reportAlerts WHERE name IN ('device','test','confirmation','delivery','auth')")
  }

  manage({ action, hash }, now) {
    if (action === 'alert-status') {
      const device = this.get('device')
      const invite = this.get('invite')
      const invitation = invite?.until > now
      const delivery = this.get('delivery')
      const report = this.get('report')
      const test = this.get('test')
      return {
        paired: !!device, invitation, linked: invitation && !!invite.candidate,
        problem: test?.problem ?? report?.problem ?? null,
        confirmed: !!delivery?.confirmed, lastAccepted: delivery?.accepted ?? null,
        queued: !!report, retryAt: this.due() ?? null, failed: !!(report?.failed || test?.failed)
      }
    }
    if (action === 'alert-invite' && validHash(hash)) {
      const until = now + 7 * 24 * hour
      this.set('invite', { hash, until })
      return { until }
    }
    if (action === 'alert-revoke') {
      this.removeDevice()
      this.set('invite')
      return ok
    }
    if (action === 'alert-test' && this.get('device')) return this.test(now)
    return denied
  }

  test(now) {
    if ((this.get('delivery')?.testAfter ?? 0) > now) return { error: 'limit' }
    this.set('delivery', { ...this.get('delivery'), testAfter: now + minute })
    this.set('test', { id: crypto.randomUUID(), due: now, attempts: 0 })
    return ok
  }

  client({ action, hash, candidate, subscription }, now) {
    if (!validHash(hash)) return denied
    if (action === 'receipt') {
      const confirmation = this.get('confirmation')
      if (!confirmation || confirmation.token !== hash || confirmation.until <= now) return denied
      this.set('delivery', { ...this.get('delivery'), confirmed: true })
      this.set('confirmation')
      return ok
    }
    const invite = this.get('invite')
    if (action === 'link') {
      if (!invite || invite.until <= now || invite.hash !== hash || !validHash(candidate)) return denied
      this.set('invite', { ...invite, candidate })
      return ok
    }
    if (invite?.candidate === hash && invite.until > now) {
      if (action === 'state') return { paired: false }
      if (action !== 'activate') return denied
      const target = appleSubscription(subscription)
      if (!target) return { error: 'subscription' }
      this.removeDevice()
      this.set('device', { hash, target })
      this.set('invite')
      this.test(now)
      const report = this.get('report')
      if (report) this.set('report', { id: crypto.randomUUID(), due: now, attempts: 0 })
      return ok
    }
    const device = this.get('device')
    if (!device || device.hash !== hash) return denied
    if (action === 'state') return { paired: true, confirmed: !!this.get('delivery')?.confirmed }
    if (action === 'test') return this.test(now)
    if (action === 'stop') {
      this.removeDevice()
      return ok
    }
    return denied
  }

  due() {
    if (!this.get('device')) return
    const next = []
    const test = this.get('test')
    const report = this.get('report')
    if (test && !test.failed) next.push(test.due)
    if (report && !report.failed) next.push(Math.max(report.due, this.get('delivery')?.after ?? 0))
    if (next.length) return Math.min(...next)
  }

  take(now, pending) {
    const device = this.get('device')
    if (!device) return
    const test = this.get('test')
    const kind = test && !test.failed && test.due <= now ? 'test' : 'report'
    const item = this.get(kind)
    if (!item || item.failed || item.due > now) return
    if (kind === 'report') {
      if ((this.get('delivery')?.after ?? 0) > now) return
      if (!pending()) {
        this.set('report')
        return
      }
    }
    const check = kind === 'test' ? secret() : undefined
    if (check) this.set('confirmation', { token: check, until: now + hour })
    this.set(kind, { ...item, sending: true, due: now + minute })
    return { device, kind, item, check }
  }

  finish(job, status, now, retryAfter = 0, reason) {
    if (this.get('device')?.hash !== job.device.hash) return
    const { kind, item } = job
    if (status === 404 || status === 410) {
      this.removeDevice()
      return
    }
    if (status >= 200 && status < 300) {
      const delivery = { ...this.get('delivery'), accepted: now }
      if (kind === 'report') delivery.after = now + 5 * minute
      this.set('delivery', delivery)
      if (this.get(kind)?.id === item.id) this.set(kind)
      return
    }
    if (status === 401 || status === 403) this.set('auth')
    const current = this.get(kind)
    if (!current || (kind === 'test' && current.id !== item.id)) return
    const attempts = item.attempts + 1
    const wait = retry[item.attempts]
    this.set(kind, {
      id: current.id, attempts, failed: !wait, problem: { status, reason: reason ?? null },
      due: now + Math.max(wait ?? 0, Math.min(24 * hour, retryAfter))
    })
  }

  async send(job, keys, request = fetch) {
    const subscription = appleSubscription(job.device.target)
    if (!subscription) return { status: 410 }
    const data = new TextEncoder().encode(JSON.stringify({ kind: job.kind, check: job.check }))
    const vapid = JSON.parse(keys)
    let auth = this.get('auth')
    if (!auth || auth.key !== vapid.publicKey || Date.now() >= auth.refresh) {
      const { headers } = await vapidHeaders(subscription, vapid)
      auth = { key: vapid.publicKey, value: headers.authorization, refresh: Date.now() + 10 * hour }
      if (this.get('device')?.hash === job.device.hash) this.set('auth', auth)
    }
    const body = await encryptNotification(subscription, data, { pad: false })
    if (this.get('device')?.hash !== job.device.hash) return { status: 410 }
    const response = await request(subscription.endpoint, {
      method: 'POST', body, redirect: 'manual', signal: AbortSignal.timeout(10_000),
      headers: {
        'Content-Type': 'application/octet-stream', 'Content-Encoding': 'aes128gcm',
        Authorization: auth.value, TTL: job.kind === 'test' ? '600' : '43200',
        Urgency: 'high', Topic: btoa(job.kind === 'test' ? 'test-message' : 'post-reports')
      }
    }).catch(error => error?.name === 'TimeoutError' ? 'timeout' : 'connection')
    if (typeof response === 'string') return { status: 0, reason: response }
    const value = response.headers.get('Retry-After')
    const retryAfter = /^\d+$/.test(value) ? Number(value) * 1000 : Date.parse(value) - Date.now()
    const result = { status: response.status, retryAfter: retryAfter > 0 ? retryAfter : 0 }
    if (response.status >= 400) {
      const message = await response.json().catch(() => null)
      if (failureReasons.has(message?.reason)) result.reason = message.reason
    } else {
      await response.body?.cancel().catch(() => {})
    }
    return result
  }
}
