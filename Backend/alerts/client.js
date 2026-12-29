const copy = JSON.parse(document.documentElement.dataset.copy)
const state = document.getElementById('state')
const action = document.getElementById('action')
const stop = document.getElementById('stop')
document.getElementById('privacy').textContent = copy.privacy
const standalone = navigator.standalone || matchMedia('(display-mode: standalone)').matches
let registration
let paired = false

async function post(route, body = {}) {
  const result = await fetch('/alerts/' + route, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body), redirect: 'error', cache: 'no-store'
  })
  if (!result.ok) throw new Error(result.status === 403 ? 'expired' : result.status === 429 ? 'slow' : 'error')
  return result.json()
}

function show(message, label, handler, canStop = false) {
  state.textContent = copy[message]
  action.hidden = !label
  action.textContent = copy[label] || ''
  action.onclick = handler ? () => perform(handler) : null
  stop.hidden = !canStop
  stop.textContent = copy.stop
}

async function perform(work) {
  action.disabled = stop.disabled = true
  try {
    await work()
  } catch (error) {
    const code = ['expired', 'slow'].includes(error.message) ? error.message : 'error'
    if (code === 'expired') show('expired')
    else show(code, 'retry', start)
  } finally {
    action.disabled = stop.disabled = false
  }
}

function active(message) {
  show(message, 'test', async () => {
    await post('test')
    active('sending')
  }, true)
}

stop.onclick = () => {
  if (!confirm(copy.stop)) return
  perform(async () => {
    await post('stop')
    paired = false
    const sub = await registration.pushManager.getSubscription().catch(() => null)
    await sub?.unsubscribe().catch(() => {})
    show('stopped')
  })
}

async function start() {
  if (location.hash.length > 1) {
    const code = location.hash.slice(1)
    await post('link', { code })
    history.replaceState(null, '', '/alerts/')
  }
  const info = await post('state')
  if (!standalone) return show('install')
  if (!('serviceWorker' in navigator) || !('Notification' in window)) return show('blocked')
  await navigator.serviceWorker.register('/alerts/sw.js', { scope: '/alerts/' })
  registration = await navigator.serviceWorker.ready
  if (!registration.pushManager) return show('blocked')
  paired = info.paired
  if (paired) {
    const current = await registration.pushManager.getSubscription()
    if (!current || Notification.permission !== 'granted') return show('blocked', 'retry', start, true)
    return active(info.confirmed ? 'active' : 'sending')
  }
  if (Notification.permission === 'denied') return show('blocked', 'retry', start)
  show('ready', 'enable', async () => {
    if (await Notification.requestPermission() !== 'granted') return show('blocked', 'retry', start)
    const key = atob(info.publicKey.replaceAll('-', '+').replaceAll('_', '/'))
    const subscription = await registration.pushManager.getSubscription() || await registration.pushManager.subscribe({
      userVisibleOnly: true, applicationServerKey: Uint8Array.from(key, char => char.charCodeAt(0))
    })
    await post('activate', { subscription })
    paired = true
    active('sending')
  })
}

navigator.serviceWorker?.addEventListener('message', event => {
  if (paired && event.data === 'confirmed') active('active')
})
document.addEventListener('visibilitychange', () => {
  if (paired && !document.hidden && !action.disabled) perform(start)
})
perform(start)
