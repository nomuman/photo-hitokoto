self.addEventListener('install', event => event.waitUntil(self.skipWaiting()))
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()))

self.addEventListener('push', event => {
  let data
  try { data = event.data?.json() } catch {}
  const test = data?.kind === 'test'
  event.waitUntil(self.registration.showNotification(text.name, {
    body: test ? text.test : text.report,
    tag: test ? 'test' : 'report',
    icon: '/alerts/alerts.png'
  }).then(async () => {
    if (test && data.check) {
      const receipt = await fetch('/alerts/receipt', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, credentials: 'omit',
        body: JSON.stringify({ code: data.check }), redirect: 'error'
      }).catch(() => {})
      if (receipt?.ok) {
        const pages = await self.clients.matchAll({ type: 'window', includeUncontrolled: true })
        for (const page of pages) if (new URL(page.url).pathname === '/alerts/') page.postMessage('confirmed')
      }
    }
  }))
})

self.addEventListener('notificationclick', event => {
  event.notification.close()
  event.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(async pages => {
    const page = pages.find(p => new URL(p.url).pathname === '/alerts/')
    if (!page) return self.clients.openWindow('/alerts/')
    const focused = await page.focus()
    focused.postMessage('review')
  }))
})
