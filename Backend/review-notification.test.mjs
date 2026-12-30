import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import { alertCopy } from './alerts/strings.mjs'

const script = readFileSync(new URL('./alerts/sw.js', import.meta.url), 'utf8')
function notifications(pages) {
  const events = {}
  const opened = []
  const shown = []
  const text = { name: '写真でひとこと', report: alertCopy('ja').report, test: alertCopy('ja').welcome }
  const self = {
    addEventListener: (type, handler) => { events[type] = handler },
    registration: { async showNotification(name, options) { shown.push({ name, ...options }) } },
    clients: {
      async matchAll() { return pages },
      async openWindow(url) { opened.push(url) }
    }
  }
  runInNewContext(script, { self, text, URL })
  const fire = async (event, data) => {
    let work
    events[event]({ ...data, waitUntil(value) { work = value } })
    assert.ok(work)
    await work
  }
  return { fire, opened, shown }
}

test('a report alert opens the protected page without including a reason, post or authorization in the link', async () => {
  const { fire, opened, shown } = notifications([{ url: 'https://example.test/invite' }])
  await fire('push', { data: { json: () => ({ kind: 'report', post: 'private value', reason: 'privacy' }) } })
  assert.equal(shown.length, 1)
  assert.equal(shown[0].tag, 'report')
  assert.equal(shown[0].body, alertCopy('ja').report)
  assert.deepEqual(Object.keys(shown[0]).sort(), ['body', 'icon', 'name', 'tag'])
  let closed = false
  await fire('notificationclick', { notification: { close() { closed = true } } })
  assert(closed)
  assert.deepEqual(opened, ['/alerts/'])
})

test('tapping an alert in an existing window asks for a fresh review instead of reusing an old post', async () => {
  const sent = []
  const { fire, opened } = notifications([{
    url: 'https://example.test/alerts/',
    async focus() { return { postMessage: message => sent.push(message) } }
  }])
  await fire('notificationclick', { notification: { close() {} } })
  assert.deepEqual(sent, ['review'])
  assert.deepEqual(opened, [])
})
