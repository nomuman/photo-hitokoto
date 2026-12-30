import { listReviews, reviewTarget, nextCursor, decideReview } from './review-data.mjs'
import { promptFor, verifyPasskey } from './review-passkey.mjs'

const denied = { error: 'denied' }
const stale = { error: 'stale' }
const setupLifetime = 30 * 60_000

export class ReviewAccess {
  constructor(alerts, storage) {
    this.alerts = alerts
    this.storage = storage
  }

  invalidatePost(post, now) {
    const view = this.alerts.get('reviewView')
    if (!view) return
    const [row] = this.storage.sql.exec('SELECT seq FROM captions WHERE id=?', post).toArray()
    if (view.until <= now || view.entries.some(item => item.seq === row?.seq)) this.alerts.set('reviewView')
  }

  enabled(hash) {
    const device = this.alerts.get('device')
    return !!device && device.hash === hash && !!this.alerts.get('delivery')?.confirmed
  }

  manage({ action, hash }, now) {
    if (action === 'review-revoke') {
      this.alerts.removeReview()
      return { ok: true }
    }
    const key = this.alerts.get('reviewKey')
    const grant = this.alerts.get('reviewGrant')
    if (action === 'review-status') {
      return { registered: !!key, opened: !!key?.opened, setupUntil: grant?.until > now ? grant.until : null }
    }
    if (action !== 'review-setup' || typeof hash !== 'string' || !/^[a-f0-9]{64}$/.test(hash)) return denied
    if (key || !this.enabled(this.alerts.get('device')?.hash)) return denied
    const until = now + setupLifetime
    this.alerts.removeReview()
    this.alerts.set('reviewGrant', { hash, until, remaining: 5 })
    return { until }
  }

  begin({ hash, operation, ref, setup }, now) {
    if (!this.enabled(hash)) return denied
    const key = this.alerts.get('reviewKey')
    const enrolling = operation === 'enroll'
    if (!key) {
      const grant = this.alerts.get('reviewGrant')
      if (!grant || grant.until <= now) return { mode: 'off' }
      if (operation === 'open') return { mode: 'setup' }
      if (!enrolling) return denied
      if (grant.hash !== setup) {
        grant.remaining--
        this.alerts.set('reviewGrant', grant.remaining > 0 ? grant : undefined)
        return { error: grant.remaining > 0 ? 'code' : 'expired' }
      }
    } else if (enrolling) {
      return denied
    } else if (operation !== 'open') {
      const view = this.alerts.get('reviewView')
      if (!view || now >= view.until || typeof ref !== 'string') return stale
      if (operation === 'older') {
        if (view.next !== ref) return stale
      } else if (!reviewTarget(this.storage.sql, view, operation, ref, now)) return stale
    }
    const { prompt, options } = promptFor(operation, key)
    prompt.until = now + 120_000
    if (operation === 'open') this.alerts.set('reviewView')
    else if (!enrolling) prompt.ref = ref
    this.alerts.set('reviewPrompt', prompt)
    return { mode: enrolling ? 'create' : 'verify', options }
  }

  take(hash, challenge, now) {
    if (!this.enabled(hash)) return
    const prompt = this.alerts.get('reviewPrompt')
    if (!prompt || prompt.taken || prompt.challenge !== challenge || now >= prompt.until) return
    this.alerts.set('reviewPrompt', { ...prompt, taken: true })
    return { prompt, key: this.alerts.get('reviewKey') }
  }

  complete(hash, prompt, verified, now) {
    if (!this.enabled(hash)) return denied
    const current = this.alerts.get('reviewPrompt')
    if (!verified || !current?.taken || current.challenge !== prompt.challenge || now >= current.until) return stale
    this.alerts.set('reviewPrompt')
    const key = this.alerts.get('reviewKey')
    const { operation, ref } = current
    if (operation === 'enroll') {
      if (key || !(this.alerts.get('reviewGrant')?.until > now)) return denied
      this.alerts.set('reviewGrant')
      this.alerts.set('reviewKey', verified)
      return { ok: true }
    }
    if (!key || key.id !== verified.id || key.user !== verified.user) return denied
    if (!key.opened || key.counter !== verified.counter) this.alerts.set('reviewKey', verified)
    let cursor
    const view = this.alerts.get('reviewView')
    if (operation === 'older') {
      cursor = nextCursor(this.storage.sql, view, ref, now)
      if (!cursor) return stale
    } else if (operation !== 'open') {
      if (!decideReview(this.storage.sql, view, current, now)) return stale
    }
    const result = listReviews(this.storage.sql, now, cursor)
    this.alerts.set('reviewView', result.page.items.length ? result.view : undefined)
    return { ok: true, page: result.page }
  }

  async finish({ hash, challenge, credential }) {
    const pending = this.storage.transactionSync(() => this.take(hash, challenge, Date.now()))
    if (!pending) return stale
    const verified = await verifyPasskey(pending, credential).catch(() => null)
    if (!verified) return { error: 'passkey' }
    return this.storage.transactionSync(() => this.complete(hash, pending.prompt, verified, Date.now()))
  }
}
