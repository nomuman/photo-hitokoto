import { test } from 'node:test'
import assert from 'node:assert/strict'
import { randomUUID, randomBytes } from 'node:crypto'
import { DatabaseSync } from 'node:sqlite'
import { worldAction, setupWorld, reviewWorld, publicCaption } from './world.mjs'

const day = '2026-12-27'
const time = hour => Date.parse(day + 'T' + hour + ':00:00+09:00')
const caption = (message, extra = {}) => ({ action: 'publish', day, slot: 9, ticket: randomUUID(), message, ...extra })
function world(t) {
  const db = new DatabaseSync(':memory:')
  t.after(() => db.close())
  const sql = { exec(query, ...params) {
    const rows = db.prepare(query).all(...params)
    return { toArray: () => rows }
  } }
  setupWorld(sql)
  function send(user, input, now = time(19)) {
    db.exec('BEGIN')
    try {
      const value = user === 'review' ? reviewWorld(sql, input, now) : worldAction(sql, user, input, now)
      db.exec('COMMIT')
      return value
    } catch (err) {
      db.exec('ROLLBACK')
      throw err
    }
  }
  return send
}

test('read without joining, hide private identifiers, no speech or translation sent in status', t => {
  const send = world(t)
  const data = caption('今日は在宅勤務です。')
  const { post } = send('writer', data)
  const page = send('anyone', { action: 'feed' })
  assert.equal(page.items.length, 1)
  const [entry] = page.items
  assert.equal(entry.id, post)
  assert.equal(entry.ticket, null)
  assert.equal(entry.message, data.message)
  assert.deepEqual(Object.keys(entry).sort(), ['author','best','day','id','laughs','message','reacted','slot','ticket'])
  assert.notEqual(entry.author, 'writer')
  assert.equal(send('writer', { action: 'feed' }).items[0].ticket, data.ticket)
  assert.deepEqual(send('guest', {action:'status',ticket:data.ticket}), {state:'absent'})
  assert.deepEqual(send('writer', {action:'status',ticket:data.ticket}), {state:'public',post})
  assert.deepEqual(send('writer', data), {state:'public',post})
  assert.throws(() => send('writer', {...data,message:'changed'}), /conflict/)
  assert.throws(() => send('writer', caption('copy')), /conflict/)
  assert.throws(() => send('writer', { action: 'laugh',post }), /self/)
  assert.throws(() => send('writer', { action: 'report',post,reason:'spam' }), /self/)
  for (const action of ['create','invite','restore','queue','moderate','suspend']) {
    assert.throws(() => send('guest', {action}), /invalid/)
  }
})

test('20 at a time, no gaps/duplication when new posts arrive or boundary row is removed', t => {
  const send = world(t)
  const posts = Array.from({ length:45 }, (_, i) => caption('Order ' + i, {slot: i % 2 ? 9 : 18}))
  posts.forEach((data, i) => send(String(i), data))
  const first = send('viewer', {action:'feed',limit:500})
  assert.equal(first.items.length, 20)
  assert.equal(first.items[0].message,'Order 44')
  const latest = caption('Extra')
  send('guest', latest)
  send('25',{action:'withdraw',ticket:posts[25].ticket})
  const second = send('viewer', {action:'feed', before:first.next})
  const third = send('viewer', {action:'feed', before:second.next})
  assert.deepEqual([second.items.length,third.items.length,third.next],[20,5,null])
  const seen = [...first.items,...second.items,...third.items].map(i=>i.message)
  assert.deepEqual(seen, posts.map(i=>i.message).reverse())
  const filtered = send('viewer', {action:'feed',day,slot:9})
  assert.equal(filtered.items.length,20)
  assert.ok(filtered.items.every(i=>i.slot===9))
  for (const before of [0,-1,2.33,'5']) assert.throws(()=>send('viewer',{action:'feed',before}))
  assert.throws(()=>send('viewer',{action:'feed',day}))
})

test('a withdrawal cancels even a publish arriving late; explicit republish uses a new ticket', t => {
  const send = world(t)
  const payload = caption('Hello')
  send('author',{action:'withdraw',ticket:payload.ticket})
  assert.throws(()=>send('author',payload), /retired/)
  const next = caption(payload.message)
  const {post} = send('author',next)
  send('stranger',{action:'withdraw',ticket:next.ticket})
  assert.equal(send('third',{action:'feed'}).items.length,1)
  send('stranger',{action:'laugh',post})
  send('author',{action:'withdraw',ticket:next.ticket})
  send('author',{action:'withdraw',ticket:next.ticket})
  assert.throws(()=>send('author',next), /retired/)
  assert.equal(send('stranger',{action:'feed'}).items.length,0)
  assert.throws(()=>send('stranger',{action:'laugh',post}),/gone/)
})

test('one laugh per reader, cutoff applies to votes, ties survive; account erasure cascades', t => {
  const send = world(t)
  assert.throws(()=>send('a',caption('early',{slot:18}),time(17)),/future/)
  const a = send('a',caption('here')).post
  const b = send('b',caption('there',{slot:18})).post
  for (const post of [a,a,b,b]) assert.equal(send('c',{action:'laugh',post}).laughs,1)
  assert.deepEqual(send('c',{action:'feed'}).items.map(i=>i.best),[false,false])
  send('d',{action:'laugh',post:a},time(21))
  const after = send('d',{action:'feed'}, time(22)).items
  assert.deepEqual(after.map(i=>[i.best,i.laughs,i.reacted]),[[true,1,false],[true,2,true]])
  send('c',{action:'erase'},time(22))
  assert.deepEqual(send('d',{action:'feed'},time(22)).items.map(i=>[i.best,i.laughs]),[[false,0],[false,1]])
  send('a',{action:'erase'})
  assert.equal(send('d',{action:'feed'}).items.length,1)
  assert.throws(()=>send('a',caption('late')),/retired/)
})

test('a report hides immediately, staff may restore or suspend; no public moderation route', t => {
  const send = world(t)
  const data = caption('お昼休みにします')
  const {post} = send('author',data)
  const report = {action:'report',post,reason:'abuse'}
  assert.throws(()=>send('reader',{...report,reason:'???'}))
  send('reader', report)
  assert.equal(send('guest',{action:'feed'}).items.length,0)
  assert.equal(send('author',{action:'status',ticket:data.ticket}).state,'held')
  assert.equal(send('review',{action:'queue'}).length,1)
  assert.throws(()=>send('guest',{action:'restore',post}))
  send('review',{action:'restore',post})
  send('reader',report)
  assert.equal(send('guest',{action:'feed'}).items.length,1)
  send('different-reader',report)
  send('review',{action:'suspend',post})
  assert.throws(()=>send('author',caption('again',{slot:18})),/suspended/)
  send('author',{action:'withdraw',ticket:data.ticket})
  assert.equal(send('review',{action:'queue'}).length,0)
})

test('original Unicode preserved without external translation; personal data and threats rejected', () => {
  for (const text of ['今天不上班。','أنا في إجازة','À demain !','내일 봐요','🙂'.repeat(40),'वह मेरी सीट है।']) assert.equal(publicCaption(text), text)
  for (const text of ['https://example.com','x@example.me','０９０ー００００ー００００','@contact','123456789','去死','KILL YOURSELF','死ね','\u202eabc','A\nB']) {
    assert.throws(()=>publicCaption(text))
  }
})

test('local Worker keeps prior group data separate even with same installation, public and private erasure independent',async t=>{
  const root=process.env.HITOKOTO_BASE ?? 'http://127.0.0.1:8797'
  if (!/^http:\/\/127\.0\.0\.1:[0-9]+$/.test(root)) return t.skip('Public writes run locally only')
  const auth=()=> 'Bearer '+randomBytes(32).toString('hex')
  const host=auth(), guest=auth()
  const send = async(user,body,route='v2',status=200)=>{
    const res=await fetch(root+'/'+route,{method:'POST',headers:{Authorization:user,'Content-Type':'application/json'},body:JSON.stringify(body)})
    assert.equal(res.status,status,body.action)
    return res.json()
  }
  t.after(async()=>{
    await send(host,{action:'erase'},'v1')
    for(const user of [host,guest]) await send(user,{action:'erase'})
  })
  const circle = randomUUID()
  await send(host,{action:'create',circle,nickname:'ひよこ',name:'昼休み'},'v1')
  await send(host,{action:'post',day,slot:9,entry:randomUUID(),message:'private ' + circle.slice(0,4),circle},'v1')
  const feed={action:'feed',day,slot:9}
  assert.ok(!(await send(guest,feed)).items.some(i=>i.message==='private '+circle.slice(0,4)))
  const data=caption('This meeting is over.')
  const {post}=await send(host,data)
  const item=(await send(guest,feed)).items.find(i=>i.id===post)
  assert.equal(item.message,data.message)
  assert.equal(item.ticket,null)
  await send(guest,{action:'moderate',post},'v2',400)
  const likes=await Promise.all([1,2].map(()=>send(guest,{action:'laugh',post})))
  assert.ok(likes.every(i=>i.laughs===1))
  await send(host,{action:'withdraw',ticket:data.ticket})
  assert.ok(!(await send(guest,feed)).items.some(i=>i.id===post))
  assert.equal((await send(host,{action:'feed',day,circle},'v1')).items.length,1)
})

test('rank across photos follows only eligible, visible posts after removal, restoration and erasure', t => {
  const send = world(t)
  const morning = send('a', caption('a')).post
  const evening = send('b', caption('b', {slot:18})).post
  for (const reader of ['c', 'd']) send(reader, {action:'laugh', post:morning})
  send('c', {action:'laugh', post:evening})
  for (const reader of ['e','f']) send(reader, {action:'laugh', post:evening}, time(22))
  const best = () => send('guest', {action:'feed',day,slot:18}, time(23)).items.map(x=>[x.laughs,x.best])
  assert.deepEqual(best(), [[3,false]])
  send('x', {action:'report',post:morning,reason:'spam'}, time(22))
  assert.deepEqual(best(), [[3,true]])
  send('review', {action:'restore',post:morning}, time(22))
  assert.deepEqual(best(), [[3,false]])
  for (const reader of ['d', 'f']) send(reader, {action:'erase'}, time(22))
  assert.deepEqual(best(), [[2,true]])
  send('c', {action:'erase'}, time(22))
  assert.deepEqual(best(), [[1,false]])
})
