import { test } from 'node:test'
import assert from 'node:assert/strict'
import { DatabaseSync } from 'node:sqlite'
import { initialize, operate } from './club.mjs'

function room(t) {
  const db = new DatabaseSync(':memory:')
  t.after(() => db.close())
  const sql = {
    exec(text, ...params) {
      const result = db.prepare(text).all(...params)
      return { toArray: () => result }
    }
  }
  initialize(sql)
  const circle = crypto.randomUUID()
  const day = '2026-12-29'
  const close = Date.parse(day + 'T21:00:00+09:00')
  const at = (credential, action, data = {}, now = close - 100) => {
    db.exec('BEGIN')
    try {
      const value = operate(sql, credential, { circle, action, day, nickname: 'テスト', ...data }, now, data.invite)
      db.exec('COMMIT')
      return value
    } catch (err) {
      db.exec('ROLLBACK')
      throw err
    }
  }
  at('a', 'create', { name: 'テスト' })
  for (const name of ['b', 'c']) {
    at('a', 'invite', { invite: name })
    at(name, 'join', { invite: name })
  }
  const post = (credential, slot = 9, now) => at(credential, 'post', {
    slot, message: 'おなかすいた', entry: crypto.randomUUID()
  }, now).items.find(i => i.entry && i.slot === slot).id
  return {at, close, post}
}

test('朝夕の両方から集計し、同票は両方。締切後の投稿・票はベストに入らない', t => {
  const {at, close, post} = room(t)
  const morning = post('a'), evening = post('b', 18)
  at('b','laugh',{post:morning})
  at('c','laugh',{post:evening})
  assert.deepEqual(at('a','feed',{},close-1).winners, [])
  const after = post('c', 18, close)
  at('a','laugh',{post:after},close)
  at('b','laugh',{post:after},close+1)
  at('a','laugh',{post:evening},close+1)
  const feed = at('b','feed',{},close+10)
  assert.equal(feed.announced,true)
  assert.deepEqual(feed.winners.sort(),[morning,evening].sort())
  assert.equal(feed.items.find(i => i.id === after).laughs.length,2)
  at('a','unshare',{post:morning},close+11)
  assert.deepEqual(at('c','feed',{},close+12).winners,[evening])
})

test('夕方の先取りを拒否し、得票がなければ該当者なし', t => {
  const {at, close, post} = room(t)
  assert.throws(() => post('a', 18, close - 10800001), /future/)
  post('a', 18, close - 10800000)
  assert.deepEqual(at('a','feed',{},close).winners,[])
})

test('招待期限と退出。権限のない操作は何も書き換えない', t => {
  const {at,close,post} = room(t)
  const invite = 'one'
  const {expires} = at('a','invite',{invite},close)
  assert.throws(()=>at('guest','join',{invite},expires), /expired/)
  assert.equal(at('guest','list').me, undefined)
  const entry = post('b')
  const likes = at('c','laugh',{post:entry})
  assert.equal(likes.items[0].laughs.length, 1)
  at('c','erase')
  assert.equal(at('a','feed').items[0].laughs.length,0)
  at('a','erase')
  assert.equal(at('b','list').circles.length,0)
  assert.throws(()=>at('b','feed'),/access/)
})
