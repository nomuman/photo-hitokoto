import { test } from 'node:test'
import assert from 'node:assert/strict'
import { randomUUID, randomBytes } from 'node:crypto'
import { DatabaseSync } from 'node:sqlite'
import { promptPage } from './prompt.mjs'
import { worldAction, setupWorld, reviewWorld, publicCaption } from './world.mjs'

const day = '2026-12-27'
const time = hour => Date.parse(day + 'T' + hour + ':00:00+09:00')
const caption = (message, extra = {}) => ({ action: 'publish', day, slot: 9, ticket: randomUUID(), message, ...extra })
function world(t, legacy = false) {
  const db = new DatabaseSync(':memory:')
  t.after(() => db.close())
  const sql = { exec(query, ...params) {
    const rows = db.prepare(query).all(...params)
    return { toArray: () => rows }
  } }
  const setup = () => {
    db.exec('BEGIN')
    setupWorld(sql)
    db.exec('COMMIT')
    assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(), [])
  }
  setup()
  if (legacy) {
    db.exec('DROP TABLE captions')
    db.exec('CREATE TABLE captions (seq INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT NOT NULL UNIQUE, writer TEXT NOT NULL REFERENCES writers(id) ON DELETE CASCADE, ticket TEXT NOT NULL, day TEXT NOT NULL, slot INTEGER NOT NULL, message TEXT NOT NULL, sent INTEGER NOT NULL, held INTEGER NOT NULL DEFAULT 0, laughs INTEGER NOT NULL DEFAULT 0, score INTEGER NOT NULL DEFAULT 0, country TEXT, UNIQUE(writer, ticket), UNIQUE(writer, day, slot))')
  }
  send.setup = setup
  send.dropCountry = () => db.exec('ALTER TABLE captions DROP COLUMN country')
  function send(user, input, now = time(19), version = 2, country) {
    db.exec('BEGIN')
    try {
      const value = user === 'review' ? reviewWorld(sql, input, now) : worldAction(sql, user, input, now, version, country)
      db.exec('COMMIT')
      return value
    } catch (err) {
      db.exec('ROLLBACK')
      throw err
    }
  }
  send.v3 = (user,input,now,country) => send(user,input,now,3,country)
  send.plan = (user, shelf) => {
    const steps = []
    worldAction({ exec(query, ...values) {
      if (query.startsWith('SELECT ') && query.includes(' AS reacted')) {
        steps.push(...db.prepare('EXPLAIN QUERY PLAN ' + query).all(...values).map(row => row.detail))
      }
      return sql.exec(query, ...values)
    } }, user, {action:'feed',shelf}, time(19), 3)
    return steps
  }
  return send
}

test('migration keeps existing captions, related rows and individual publication rights', t => {
  const send = world(t, true)
  const { v3 } = send
  const first = caption('長'.repeat(45))
  const { post } = v3('author', first)
  const reader = v3('reader', caption('I can read'))
  v3('reader', { action: 'laugh', post })
  v3('author', { action: 'showcase', works: [post], pen: 'Pen' })
  const held = v3('other', caption('In review'))
  v3('reader', { action: 'report', post: held.post, reason: 'spam' })
  const feed = { action: 'feed', day, slot: 9 }
  const snapshot = () => [
    v3('author', feed), send('reader', feed), v3('reader', { action: 'feed', shelf: 'liked' }),
    v3('author', { action: 'feed', shelf: 'responses' }), send('review', { action: 'queue' })
  ]
  const before = snapshot()
  assert.throws(() => v3('author', caption('Another')), /UNIQUE/)
  send.dropCountry()
  send.setup()
  send.setup()
  assert.deepEqual(snapshot(), before)
  const another = caption('Another')
  const second = v3('author', another)
  assert.notEqual(post, second.post)
  assert.deepEqual(v3('author', first), { state: 'public', post })
  assert.deepEqual(v3('author', another), second)
  assert.throws(() => v3('author', { ...another, slot: 18 }), /conflict/)
  assert.equal(v3('reader', feed).items.length, 3)
  v3('reader', { action: 'report', post: second.post, reason: 'spam' })
  assert.equal(v3('author', feed).items.length, 2)
  v3('author', { action: 'withdraw', ticket: first.ticket })
  assert.deepEqual(v3('author', feed).items, [])
  assert.throws(() => v3('author', { action: 'laugh', post: reader.post }), /locked/)
  send('review', { action: 'restore', post: second.post })
  assert.equal(v3('author', feed).items.length, 2)
  assert.equal(v3('author', { action: 'feed', shelf: 'responses' }).items.length, 0)
  v3('author', { action: 'withdraw', ticket: another.ticket })
  assert.deepEqual(v3('author', feed).items, [])
})

test('multiple answers to one prompt paginate and receive reactions independently', t => {
  const { v3 } = world(t)
  v3('reader', caption('Here'))
  const mine = Array.from({ length: 22 }, (_, i) => v3('writer', caption('Answer ' + i)).post)
  const feed = { action: 'feed', day, slot: 9 }
  const page = v3('reader', feed)
  const more = v3('reader', { ...feed, before: page.next })
  assert.equal(page.items.length, 20)
  assert.equal(more.next, null)
  assert.deepEqual([...page.items, ...more.items].filter(i => !i.ticket).map(i => i.id), [...mine].reverse())
  for (const post of mine.slice(0, 2)) {
    assert.equal(v3('reader', { action: 'laugh', post }).laughs, 1)
    assert.equal(v3('reader', { action: 'laugh', post }).laughs, 1)
    assert.throws(() => v3('writer', { action: 'laugh', post }), /self/)
  }
  assert.deepEqual(v3('writer', { action: 'feed', shelf: 'responses' }).items.map(i => i.id), [mine[1], mine[0]])
})

test('only a current publication for this date and slot unlocks captions and reactions', t => {
  const send = world(t)
  const feed = { action: 'feed', day, slot: 9 }
  const secret = caption('Morning caption')
  const { post } = send('author', secret)
  const evening = caption('Evening caption', { slot: 18 })
  send('reader', evening)
  const tomorrow = time(19) + 86400000
  send('reader', caption('Tomorrow', { day: '2026-12-28' }), tomorrow)
  const assertLocked = () => {
    for (const request of [feed, { action: 'feed' }, { action: 'feed', before: 2 }]) {
      const page = send('reader', { ...request, writer: 'author', ticket: secret.ticket }, tomorrow)
      assert.ok(!page.items.some(i => i.id === post))
      assert.ok(!JSON.stringify(page).includes(secret.message))
      assert.deepEqual(page.locked, [{ day, slot: 9 }])
    }
    assert.throws(() => send('reader', { action: 'laugh', post }), /locked/)
    assert.throws(() => send('reader', { action: 'report', post, reason: 'spam' }), /locked/)
  }
  assert.deepEqual(send('guest', feed).items, [])
  assertLocked()
  const mine = caption('My answer')
  const published = send('reader', mine)
  assert.equal(send('reader', feed).items.find(i => i.id === post).message, secret.message)
  send('author', { action: 'report', post: published.post, reason: 'spam' })
  assertLocked()
  send('review', { action: 'restore', post: published.post })
  assert.equal(send('reader', feed).items.length, 2)
  send('reader', { action: 'withdraw', ticket: mine.ticket })
  assertLocked()
  assert.equal(send('reader', { ...feed, slot: 18 }).items[0].message, evening.message)
  send('reader', { action: 'erase' })
  assert.deepEqual(send('reader', { action: 'feed' }).items, [])
})

test('public readers never receive other writers’ private identifiers or tickets', t => {
  const send = world(t)
  const data = caption('今日は在宅勤務です。')
  const { post } = send('writer', data)
  send('reader', caption('Joining the morning'))
  const page = send('reader', { action: 'feed' })
  assert.equal(page.items.length, 2)
  const entry = page.items.find(i => i.id === post)
  assert.equal(entry.id, post)
  assert.equal(entry.ticket, null)
  assert.equal(entry.message, data.message)
  assert.deepEqual(Object.keys(entry).sort(), ['author','best','day','id','laughs','message','reacted','slot','ticket'])
  assert.notEqual(entry.author, 'writer')
  assert.equal(send('writer', { action: 'feed' }).items.find(i => i.id === post).ticket, data.ticket)
  assert.deepEqual(send('guest', {action:'status',ticket:data.ticket}), {state:'absent'})
  assert.deepEqual(send('writer', {action:'status',ticket:data.ticket}), {state:'public',post})
  assert.deepEqual(send('writer', data), {state:'public',post})
  assert.throws(() => send('writer', {...data,message:'changed'}), /conflict/)
  assert.notEqual(send('writer', caption('copy')).post, post)
  assert.throws(() => send('writer', { action: 'laugh',post }), /self/)
  assert.throws(() => send('writer', { action: 'report',post,reason:'spam' }), /self/)
  for (const action of ['create','invite','restore','queue','moderate','suspend']) {
    assert.throws(() => send('guest', {action}), /invalid/)
  }
})

test('20 at a time, no gaps/duplication when new posts arrive or boundary row is removed', t => {
  const send = world(t)
  const posts = Array.from({ length:45 }, (_, i) => caption('Order ' + i, {slot: i % 2 ? 9 : 18}))
  posts.forEach((data, i) => send(i < 2 ? 'viewer' : String(i), data))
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

test('a page of locked posts discloses only a prompt and still reaches older eligible posts', t => {
  const send = world(t)
  const mine = caption('Morning only')
  send('viewer', mine)
  send('author', caption('First post'))
  for (let i = 0; i < 20; i++) send(String(i), caption('Later ' + i, { slot: 18 }))
  const first = send('viewer', { action: 'feed' })
  assert.deepEqual(first, { items: [], locked: [{ day, slot: 18 }], next: 3 })
  const older = { action: 'feed', before: first.next }
  assert.deepEqual(send('viewer', older).items.map(i => i.message), ['First post', mine.message])
  send('viewer', { action: 'withdraw', ticket: mine.ticket })
  assert.deepEqual(send('viewer', older).items, [])
})

test('a withdrawal cancels even a publish arriving late; explicit republish uses a new ticket', t => {
  const send = world(t)
  const payload = caption('Hello')
  send('author',{action:'withdraw',ticket:payload.ticket})
  assert.throws(()=>send('author',payload), /retired/)
  const next = caption(payload.message)
  const {post} = send('author',next)
  send('stranger',{action:'withdraw',ticket:next.ticket})
  send('stranger',caption('My own'))
  assert.ok(send('stranger',{action:'feed'}).items.some(i=>i.id===post))
  send('stranger',{action:'laugh',post})
  send('author',{action:'withdraw',ticket:next.ticket})
  send('author',{action:'withdraw',ticket:next.ticket})
  assert.throws(()=>send('author',next), /retired/)
  assert.ok(!send('stranger',{action:'feed'}).items.some(i=>i.id===post))
  assert.throws(()=>send('stranger',{action:'laugh',post}),/gone/)
})

test('one laugh per reader, cutoff applies to scores, ties survive; account erasure cascades', t => {
  const send = world(t)
  for (const reader of ['c','d']) for (const slot of [9,18]) send(reader, caption(reader, {slot}))
  assert.throws(()=>send('a',caption('early',{slot:18}),time(17)),/future/)
  const a = send('a',caption('here')).post
  const b = send('b',caption('there',{slot:18})).post
  const scores = (reader, now) => send(reader,{action:'feed'},now).items.filter(i=>i.id===a || i.id===b)
  for (const post of [a,a,b,b]) assert.equal(send('c',{action:'laugh',post}).laughs,1)
  assert.deepEqual(scores('c').map(i=>i.best),[false,false])
  send('d',{action:'laugh',post:a},time(21))
  const after = scores('d', time(22))
  assert.deepEqual(after.map(i=>[i.best,i.laughs,i.reacted]),[[true,1,false],[true,2,true]])
  send('c',{action:'erase'},time(22))
  assert.deepEqual(scores('d',time(22)).map(i=>[i.best,i.laughs]),[[false,0],[false,1]])
  send('a',{action:'erase'})
  assert.equal(scores('d').length,1)
  assert.throws(()=>send('a',caption('late')),/retired/)
})

test('a report hides immediately, staff may restore or suspend; no public moderation route', t => {
  const send = world(t)
  assert.deepEqual(send('review', { action: 'status' }), { pending: false })
  for (const user of ['reader','different-reader']) send(user, caption(user))
  const data = caption('お昼休みにします')
  const {post} = send('author',data)
  const report = {action:'report',post,reason:'abuse'}
  assert.throws(()=>send('reader',{...report,reason:'???'}))
  send('reader', report)
  assert.deepEqual(send('review', { action: 'status' }), { pending: true })
  assert.ok(!send('reader',{action:'feed'}).items.some(i=>i.id===post))
  assert.equal(send('author',{action:'feed'}).items.length,0)
  assert.equal(send('author',{action:'status',ticket:data.ticket}).state,'held')
  assert.equal(send('review',{action:'queue'}).length,1)
  assert.throws(()=>send('guest',{action:'restore',post}))
  send('review',{action:'restore',post})
  assert.deepEqual(send('review', { action: 'status' }), { pending: false })
  send('reader',report)
  assert.ok(send('reader',{action:'feed'}).items.some(i=>i.id===post))
  send('different-reader',report)
  send('review',{action:'suspend',post})
  assert.deepEqual(send('author',{action:'feed'}).items,[])
  assert.throws(()=>send('author',caption('again',{slot:18})),/suspended/)
  send('author',{action:'withdraw',ticket:data.ticket})
  assert.equal(send('review',{action:'queue'}).length,0)
})

test('public captions and display names use the same contact and abuse rules as the app', t => {
  const { v3 } = world(t)
  const { post } = v3('writer', caption('一丁目の猫が宇宙に出勤'))
  for (const message of ['桜町一丁目二番三号', '空町３丁目４番地５号', '死\u2060ね', 'ｗｗｗ．example.test']) {
    assert.throws(() => v3('writer', caption(message)), /content/)
    assert.throws(() => v3('writer', { action: 'showcase', works: [post], pen: message }), /content/)
  }
  assert.equal(v3('writer', { action: 'feed' }).items.length, 1)
})

test('original Unicode preserved without external translation; personal data and threats rejected', () => {
  for (const text of ['今天不上班。','أنا في إجازة','À demain !','내일 봐요','🙂'.repeat(40),'वह मेरी सीट है।']) assert.equal(publicCaption(text), text)
  for (const text of ['https://example.com','x@example.me','０９０ー００００ー００００','@contact','123456789','去死','KILL YOURSELF','死ね','\u202eabc','A\nB']) {
    assert.throws(()=>publicCaption(text))
  }
})

test('legacy deletion cannot remove a public caption using the same installation',async t=>{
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
  const feed={action:'feed',day,slot:9}
  const data=caption('This meeting is over.')
  const {post}=await send(host,data)
  await send(host,{action:'forget',entry:data.ticket},'v1')
  await send(host,{action:'erase'},'v1')
  assert.deepEqual((await send(guest,feed)).items,[])
  assert.deepEqual((await send(guest,{action:'feed'})).items,[])
  await send(guest,{action:'laugh',post},'v2',403)
  await send(guest,{action:'report',post,reason:'spam'},'v2',403)
  const mine=caption('My public caption')
  await send(guest,mine)
  const item=(await send(guest,feed)).items.find(i=>i.id===post)
  assert.equal(item.message,data.message)
  assert.equal(item.ticket,null)
  await send(guest,{action:'moderate',post},'v2',400)
  const likes=await Promise.all([1,2].map(()=>send(guest,{action:'laugh',post})))
  assert.ok(likes.every(i=>i.laughs===1))
  await send(guest,{action:'withdraw',ticket:mine.ticket})
  assert.deepEqual((await send(guest,feed)).items,[])
  await send(host,{action:'withdraw',ticket:data.ticket})
  assert.ok(!(await send(guest,feed)).items.some(i=>i.id===post))
  await send(host,feed,'v1',409)
})

test('rank across photos follows only eligible, visible posts after removal, restoration and erasure', t => {
  const send = world(t)
  for (const user of ['c','d','x']) send(user, caption(user))
  for (const user of ['c','e','f']) send(user, caption(user,{slot:18}))
  const morning = send('a', caption('a')).post
  const evening = send('b', caption('b', {slot:18})).post
  for (const reader of ['c', 'd']) send(reader, {action:'laugh', post:morning})
  send('c', {action:'laugh', post:evening})
  for (const reader of ['e','f']) send(reader, {action:'laugh', post:evening}, time(22))
  const best = () => send('b', {action:'feed',day,slot:18}, time(23)).items.filter(x=>x.id===evening).map(x=>[x.laughs,x.best])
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

test('older readers keep their 40-character page, modern clients preserve 60 graphemes', t => {
  const send = world(t)
  const old = send('one', caption('A')).post
  const long = caption('👨‍👩‍👧‍👦'.repeat(60))
  assert.throws(() => send('two', {...long,message:'あ'.repeat(41)}), /length/)
  assert.throws(() => send('two', long), /invalid/)
  assert.throws(() => send.v3('two', {...long, message:long.message+'a'}), /length/)
  const post = send.v3('two', long).post
  const feed = {action:'feed'}
  assert.deepEqual(send('one',feed).items.map(x=>x.id),[old])
  assert.deepEqual(send.v3('one',feed).items.map(x=>x.message),[long.message,'A'])
  assert.equal(send.v3('one',{...feed,day,slot:9}).items[0].ticket,null)
  send.v3('one',{action:'laugh',post})
  assert.equal(send.v3('one',{...feed,shelf:'liked'}).items[0].message,long.message)
  send('two',{action:'withdraw',ticket:long.ticket})
  assert.deepEqual(send.v3('one',{...feed,shelf:'liked'}).items,[])
})

test('reader collection and first reactions are private, paged, and respect moderation and erasure', t => {
  const send = world(t)
  const v3 = send.v3
  const liked = {action:'feed',shelf:'liked'}
  const responses = {action:'feed',shelf:'responses'}
  for (const user of ['reader','other']) v3(user, caption(user))
  const ids = Array.from({length:23},(_,i)=>v3('author'+i,caption('line'+i)).post)
  for (const post of ids) v3('reader',{action:'laugh',post})
  v3('other',{action:'laugh',post:ids[0]})
  const first = v3('reader', liked)
  assert.equal(first.items.length,20)
  assert.ok(first.next>0)
  assert.deepEqual(v3('reader',{...liked,before:first.next}).items.map(x=>x.id),ids.slice(0,3).reverse())
  assert.ok(first.items.every(p=>p.reacted&&!p.ticket))
  assert.deepEqual(v3('other',liked).items.map(x=>x.id),[ids[0]])
  assert.deepEqual(v3('author0',responses).items.map(x=>[x.id,x.laughs]),[[ids[0],2]])
  assert.deepEqual(v3('other', responses).items,[])
  assert.throws(()=>v3('other',{...liked,author:ids[0]}))
  v3('reader',{action:'report',post:ids[0],reason:'spam'})
  assert.deepEqual(v3('other',liked).items,[])
  assert.deepEqual(v3('author0',responses).items,[])
  send('review',{action:'restore',post:ids[0]})
  v3('reader',{action:'erase'})
  assert.deepEqual(v3('author1',responses).items,[])
  assert.equal(v3('author0',responses).items[0].laughs,1)
})

test('withdrawal, suspension and review close every collection without exposing a name or body', t => {
  const send = world(t)
  const v3 = send.v3
  const morning = caption('公園の白いベンチ')
  const { post } = v3('author', morning)
  const pen = '白い鳥'
  v3('author', { action: 'showcase', works: [post], pen })
  const author = v3('author', { action: 'feed' }).items[0].author
  v3('reader', caption('別の回', { slot: 18 }))
  const mine = caption('赤いベンチ')
  const { post: mineID } = v3('reader', mine)
  const feeds = [{}, { day, slot: 9 }, { shelf: 'liked' }, { shelf: 'picks' }, { shelf: 'portfolio', author }]
  const page = args => v3('reader', { action: 'feed', ...args }, time(22))
  const expectAccess = open => {
    for (const args of feeds) {
      const result = page(args)
      assert.equal(result.items.some(row => row.id === post && row.message === morning.message && row.pen === pen), open)
      if (!open) {
        for (const value of [morning.message, author, pen, post]) assert.ok(!JSON.stringify(result).includes(value))
      }
    }
    if (!open) {
      assert.throws(() => v3('reader', { action: 'laugh', post }), /locked|suspended/)
      assert.throws(() => v3('reader', { action: 'report', post, reason: 'spam' }), /locked|suspended/)
      assert.deepEqual(send('reader', { action: 'feed', day, slot: 9 }, time(22)).items, [])
    }
  }
  v3('reader', { action: 'laugh', post })
  expectAccess(true)
  v3('author', { action: 'report', post: mineID, reason: 'other' })
  expectAccess(false)
  send('review', { action: 'restore', post: mineID })
  expectAccess(true)
  v3('reader', { action: 'withdraw', ticket: mine.ticket })
  expectAccess(false)
  const again = v3('reader', caption('別の回答')).post
  expectAccess(true)
  v3('author', { action: 'report', post: again, reason: 'other' })
  send('review', { action: 'suspend', post: again })
  expectAccess(false)
})

test('each slot wins independently, with deterministic picks, equal daily ties and no zero-score winners',t=>{
  const send=world(t), post=(who,slot)=>send.v3(who,caption(who,{slot})).post
  for (const user of ['r1','r2','r3','r4','view']) {
    post(user,9)
    post(user,18)
  }
  const a=post('a',9), b=post('b',18), c=post('c',18)
  for(const [u,p] of [['r1',a],['r2',a],['r1',b],['r2',c]]) send.v3(u,{action:'laugh',post:p})
  const read=h=>send.v3('view',{action:'feed',shelf:'picks'},time(h)).items
  assert.ok(read(20).every(x=>!x.best&&!x.slotBest))
  assert.deepEqual(read(21).map(x=>x.id),[b,a])
  const rows=send.v3('view',{action:'feed'},time(21)).items
  assert.ok(rows.slice(3).every(x=>!x.best&&!x.slotBest))
  assert.deepEqual(rows.slice(0,3).map(x=>[x.slotBest,x.best]),[[true,false],[true,false],[true,true]])
  send.v3('r3',{action:'laugh',post:c},time(21))
  assert.deepEqual(read(22).map(x=>x.id),[b,a])
  send.v3('r4',{action:'report',reason:'abuse',post:b},time(22))
  assert.deepEqual(read(22).map(x=>x.id),[c,a])
})

test('an author chooses up to three visible works explicitly, with optional name and revocation', t=>{
  const send=world(t), v3=send.v3
  const now=Date.parse('2026-12-30T21:00:00+09:00')
  const all=[0,1,2,3].map(i=>caption('自作'+i,{day:'2026-12-'+(27+i)}))
  for (const {day} of all) v3('reader', caption('Reader', {day}), now)
  v3('b', caption('Partial', {day:all[1].day}), now)
  const ids=all.map(v=>v3('a',v,now).post)
  const input={action:'showcase',works:ids.slice(0,3),pen:'小鳥'}
  const owner=v3('a',{action:'feed'},now).items[0].author
  const query={action:'feed',shelf:'portfolio',author:owner}
  assert.equal(v3('reader',query,now).items.length,0)
  assert.throws(()=>v3('b',input,now))
  assert.throws(()=>v3('a',{...input,pen:'@private'},now))
  assert.throws(()=>v3('a',{...input,works:ids},now))
  assert.throws(()=>v3('a',{...input,works:[ids[0],ids[0]]},now))
  assert.equal(v3('a',input,now).ok,true)
  assert.equal(v3('reader',query,now).items.length,3)
  assert.deepEqual(v3('b',query,now).items.map(row=>row.id),[ids[1]])
  assert.deepEqual(v3('b',query,now).locked,[])
  assert.ok(v3('reader',query,now).items.every(x=>x.pen==='小鳥' && x.featured && !x.ticket))
  assert.equal(v3('reader',{action:'feed'},now).items[0].pen,null)
  assert.equal(send('reader',{action:'feed'},now).items[1].pen,undefined)
  v3('a',{action:'withdraw',ticket:all[0].ticket},now)
  v3('b',{action:'report',post:ids[1],reason:'other'},now)
  assert.deepEqual(v3('reader',query,now).items.map(x=>x.id),[ids[2]])
  assert.throws(()=>v3('a',input,now))
  v3('a',{...input,works:[ids[2]],pen:''},now)
  assert.equal(v3('reader',query,now).items[0].pen,null)
  v3('a',{action:'showcase',works:[]},now)
  assert.deepEqual(v3('reader',query,now).items,[])
  const retained = v3('reader', { action: 'feed' }, now).items.find(post => post.id === ids[2])
  assert.equal(retained.message, all[2].message)
  assert.equal(retained.featured, false)
  assert.equal(retained.pen, null)
})

test('staff can check a reported public name but restoring its caption does not reattach it', t => {
  const send = world(t)
  send.v3('reader', caption('一言'))
  const { post } = send.v3('author', caption('お題への回答'))
  const selection = { action: 'showcase', works: [post], pen: '小鳥' }
  send.v3('author', selection)
  send.v3('reader', { action: 'report', post, reason: 'privacy' })
  assert.ok(send.v3('reader', { action: 'feed' }).items.every(row => row.id !== post))
  const [report] = send('review', { action: 'queue' })
  assert.equal(report.pen, '小鳥')
  assert.equal(report.ticket, undefined)
  send('review', { action: 'restore', post })
  const [restored] = send.v3('reader', { action: 'feed' }).items
  assert.equal(restored.id, post)
  assert.equal(restored.featured, false)
  assert.equal(restored.pen, null)
  assert.deepEqual(send.v3('author', { action: 'feed', shelf: 'portfolio' }).items, [])
  send.v3('author', selection)
  assert.equal(send.v3('reader', { action: 'feed' }).items[0].pen, '小鳥')
})

test('erasing the only reporter forgets the report without losing review of a held showcase', t => {
  const send = world(t)
  send.v3('reader', caption('もう一言'))
  const data = caption('別の景色に見えてきました')
  const { post } = send.v3('author', data)
  send.v3('author', { action: 'showcase', works: [post], pen: '小鳥' })
  send.v3('reader', { action: 'report', post, reason: 'privacy' })
  send.v3('reader', { action: 'erase' })
  assert.deepEqual(send('review', { action: 'status' }), { pending: true })
  assert.equal(send.v3('author', { action: 'status', ticket: data.ticket }).state, 'held')
  assert.deepEqual(send.v3('guest', { action: 'feed' }).items, [])
  assert.deepEqual(send('review', { action: 'queue' }).map(row => ({ ...row })), [
    { id: post, day, slot: 9, message: data.message, pen: '小鳥', reason: null, sent: null }
  ])
  send('review', { action: 'restore', post })
  assert.deepEqual(send('review', { action: 'queue' }), [])
  const [restored] = send.v3('author', { action: 'feed' }).items
  assert.equal(restored.featured, false)
  assert.equal(restored.pen, null)
})

test('other reports remain actionable once and review ends on withdrawal or a final decision', t => {
  const send = world(t)
  for (const decision of ['withdraw', 'remove', 'suspend']) {
    for (const number of ['first-', 'second-', 'third-']) send(number + decision, caption('参加者'))
    const data = caption('新しい一言')
    const { post } = send(decision, data)
    send('first-' + decision, { action: 'report', post, reason: 'abuse' })
    send('second-' + decision, { action: 'report', post, reason: 'spam' })
    send('first-' + decision, { action: 'erase' })
    assert.deepEqual(send('review', { action: 'queue' }).map(row => row.reason), ['spam'])
    send('second-' + decision, { action: 'erase' })
    assert.deepEqual(send('review', { action: 'queue' }).map(row => row.reason), [null])
    send('third-' + decision, { action: 'report', post, reason: 'other' })
    assert.deepEqual(send('review', { action: 'queue' }).map(row => row.reason), ['other'])
    send('third-' + decision, { action: 'erase' })
    if (decision === 'withdraw') send(decision, { action: 'withdraw', ticket: data.ticket })
    else send('review', { action: decision, post })
    assert.deepEqual(send('review', { action: 'queue' }), [])
    assert.deepEqual(send.v3('guest', { action: 'feed' }).items, [])
  }
})

test('prompts stay closed until release and require a published caption for reading', t => {
  const { v3 } = world(t)
  const topic = { day: '2027-01-01', slot: 9 }
  const release = Date.parse('2027-01-01T09:00:00+09:00')
  const answer = caption('hello', topic)
  const feed = { action: 'feed', ...topic }
  assert.throws(() => v3('reader', answer, release - 1), /future/)
  assert.throws(() => v3('reader', feed, release - 1), /future/)
  v3('author', answer, release)
  assert.deepEqual(v3('reader', feed, release).locked, [topic])
  assert.deepEqual(v3('reader', feed, release).items, [])
})

test('v3 HTTP and v2 use the same identity without disclosing long answers or private context',async t=>{
  const base = process.env.HITOKOTO_BASE ?? 'http://127.0.0.1:8797'
  if (!/^http:\/\/127\.0\.0\.1:[0-9]+$/.test(base)) return t.skip('Local only')
  const account = () => 'Bearer '+randomBytes(32).toString('hex')
  const a=account(), b=account()
  const call = async (user, input, route = 'v3') => {
    const response = await fetch(base+'/'+route,{method:'POST',headers:{authorization:user,'content-type':'application/json'},body:JSON.stringify(input)})
    assert.match(response.headers.get('cache-control'),/no-store/)
    const body=await response.json()
    assert.equal(response.status,200,JSON.stringify([input.action,body.error]))
    return body
  }
  t.after(async()=>{for(const u of [a,b]) await call(u,{action:'erase'})})
  const long = caption('👨‍👩‍👧‍👦'.repeat(60))
  const {post}=await call(a,long)
  assert.deepEqual((await call(b,{action:'feed',day,slot:9})).items, [])
  await call(b,caption('旧版の回答'),'v2')
  assert.equal((await call(a,{action:'status',ticket:long.ticket},'v2')).post,post)
  assert.ok(!(await call(b,{action:'feed'},'v2')).items.some(x=>x.id===post))
  assert.equal((await call(b,{action:'feed'})).items.find(x=>x.id===post).message,long.message)
  await call(a,{action:'showcase',works:[post],pen:'平社員'})
  await call(b,{action:'laugh',post})
  const [item]=(await call(b,{action:'feed',shelf:'liked'})).items
  assert.equal(item.pen,'平社員')
  assert.equal(item.ticket,null)
  assert.equal((await call(a,{action:'feed',shelf:'responses'})).items[0].laughs,1)
  await call(a,{action:'withdraw',ticket:long.ticket},'v2')
  assert.equal((await call(b,{action:'feed',shelf:'liked'})).items.length,0)
  const page=await fetch(base+'/photo/0.18',{headers:{'Accept-Language':'ja-JP'}})
  assert.equal(page.headers.get('Content-Language'),'ja')
  assert.equal(page.headers.get('Vary'),'Accept-Language')
  assert.equal(page.headers.get('Cache-Control'),'no-store')
  assert.equal(page.status,200)
  assert.match(await page.text(), /hitokoto:\/\/photo\/0.18/)
  for (const path of ['00.18','0.19','299999.18','0.18%2Fextra']) assert.equal((await fetch(base+'/photo/'+path)).status,404)
})

test('the HTTP endpoint uses Worker metadata for an optional flag and ignores client country fields', async t => {
  const base = process.env.HITOKOTO_BASE ?? 'http://127.0.0.1:8797'
  if (!/^http:\/\/127\.0\.0\.1:[0-9]+$/.test(base)) return t.skip('Local only')
  const token = 'Bearer ' + randomBytes(32).toString('hex')
  const call = async input => {
    const response = await fetch(base + '/v3', {
      method: 'POST',
      headers: { authorization: token, 'content-type': 'application/json', 'CF-IPCountry': 'ZZ' },
      body: JSON.stringify(input)
    })
    assert.equal(response.status, 200)
    return response.json()
  }
  t.after(() => call({ action: 'erase' }))
  const feed = () => call({ action: 'feed', day, slot: 9 })
  const hidden = caption('No flag', { country: 'DE' })
  const visible = caption('My flag', { showFlag: true, country: 'FR', networkCountry: 'VN' })
  await call(hidden)
  await call(visible)
  const { items } = await feed()
  assert.equal(items.find(item => item.ticket === hidden.ticket).country, undefined)
  const item = items.find(item => item.ticket === visible.ticket)
  const expected = process.env.HITOKOTO_TEST_COUNTRY
  if (expected) assert.equal(item.country, expected === 'none' ? undefined : expected)
  assert.notEqual(item.country, 'ZZ')
  assert(!('networkCountry' in item))
  await call({ action: 'removeFlag', ticket: visible.ticket })
  assert.equal((await feed()).items.find(post => post.ticket === visible.ticket).country, undefined)
})

test('a prompt link opens only when released, matching the number on the offline card', () => {
  assert.equal(promptPage('/photo/0.9', 'ja', time('09')-1), null)
  assert.equal(promptPage('/photo/0.18', 'ja', time('18')-1), null)
  const morning = promptPage('/photo/0.9', null, time('09'))
  assert.match(morning.body, /No\. 001/)
  assert.match(morning.body, /「自分だけに保存」/)
  assert.match(morning.body, /自分のひとことを公開している間だけ、同じお題の投稿が読めます/)
  assert.doesNotMatch(morning.body, /保存しても、同じお題の答えが読めます/)
  assert.match(promptPage('/photo/0.9', 'en', time('09')).body, /keep yours published for this prompt/)
  assert.match(promptPage('/photo/0.9', 'en', time('09')).body, /<strong>Caption This!<\/strong>/)
  assert.match(morning.body, /送ってくれた人/)
  assert.match(promptPage('/photo/0.18','ja',time('18')).body, /No\. 002/)
  assert.match(promptPage('/photo/32.9','ja',time('09')+32*86400000).body, /No\. 065/)
})

test('shared prompts use supported localized instructions with no tracking or reply upload', () => {
  const languages = {
    'ja-JP':'ja', 'en-GB':'en', 'ko-KR':'ko', 'zh-CN':'zh-Hans', 'zh-Hant':'zh-Hant',
    'zh-TW':'zh-Hant', 'zh-HK':'zh-Hant', 'zh-Hans-HK':'zh-Hans', 'es-419':'es', 'pt-BR':'pt',
    'id-ID':'id', 'ar-EG':'ar', 'fr-CA':'fr', 'de-DE':'de', 'it-IT':'it', 'th-TH':'th', 'vi-VN':'vi',
    'ja;q=0.2,en;q=0.8':'en', 'it;q=0,ko;q=0.1':'ko', 'nl,en;q=0.4':'en', '*':'ja'
  }
  for (const [header,lang] of Object.entries(languages)) {
    const page = promptPage('/photo/0.18',header,time('18'))
    assert.equal(page.lang,lang)
    assert.ok(page.body.includes('lang="' + lang + '"'))
    assert.ok(page.body.includes('dir="' + (lang === 'ar' ? 'rtl' : 'ltr') + '"'))
    assert.equal(page.body.match(/href="[^"]*"/g).join(''), 'href="hitokoto://photo/0.18"')
    assert.doesNotMatch(page.body, /<img|<script|<form|<input|https?:|undefined|src=/i)
  }
})

test('picks use one caption per photo before the daily cutoff', t => {
  const send = world(t)
  send.v3('a', caption('morning'))
  send.v3('a', caption('first evening', { slot:18 }))
  const second = send.v3('b', caption('second evening', { slot:18 })).post
  send.v3('reader', caption('回答'))
  send.v3('reader', caption('別の回答', {slot:18}))
  const picks = send.v3('reader', {action:'feed', shelf:'picks'})
  assert.deepEqual(picks.items.map(row => row.message), ['second evening','morning'])
  assert.equal(picks.next, null)
  assert.equal('weekly' in picks, false)
  send.v3('reader', {action:'report', post:second, reason:'spam'})
  assert.deepEqual(send.v3('reader', {action:'feed', shelf:'picks'}).items.map(row => row.message), ['first evening','morning'])
})

test('personal collections use their owner index before looking up a caption', t => {
  const send = world(t)
  send.v3('reader', caption('回答'))
  for (const [shelf, index] of [['portfolio','byArtist'],['liked','reactionsByWriter'],['responses','byRecipient']]) {
    const steps = send.plan('reader', shelf)
    assert.ok(steps[0].includes(index), JSON.stringify(steps))
    assert.ok(!steps.some(step => step.includes('SCAN c')), JSON.stringify(steps))
  }
})

test('existing multi-answer posts survive the country column upgrade without getting flags', t => {
  const send = world(t)
  send.v3('author', caption('one'))
  send.v3('author', caption('two'))
  const feed = () => send.v3('author', { action: 'feed' }).items
  const before = feed()
  send.dropCountry()
  send.setup()
  send.setup()
  assert.deepEqual(feed(), before)
  assert.ok(feed().every(item => !('country' in item)))
})

test('only an opted-in v3 publication can expose its original network country', t => {
  const send = world(t)
  const { v3 } = send
  const feed = { action: 'feed', day, slot: 9 }
  const opted = caption('One', { showFlag: true, country: 'FR', networkCountry: 'DE' })
  const { post } = v3('author', opted, time(10), 'JP')
  assert.deepEqual(v3('author', opted, time(11), 'US'), { state: 'public', post })
  assert.deepEqual(v3('other', feed).items, [])
  v3('reader', caption('Reader', { country: 'JP' }), time(12), 'JP')
  v3('author', caption('No flag', { showFlag: false }), time(12), 'JP')
  const old = send('author', caption('Legacy', { showFlag: true }), time(12), 2, 'US')
  assert.ok(send('reader', feed).items.every(item => !('country' in item)))
  const items = v3('reader', feed).items
  assert.equal(items.find(item => item.id === post).country, 'JP')
  assert.ok(items.filter(item => item.id !== post).every(item => !('country' in item)))
  assert.ok(items.some(item => item.id === old.post))
  for (const [permission, network] of [[1, 'JP'], ['true', 'US'], [true, 'T1'], [true, 'XX'], [true, 'ZZ'],
    [true, 'EU'], [true, 'jp'], [true, 'US '], [true, 'JPN'], [true, undefined], [true, null], [true, ['JP']]]) {
    v3('author', caption('No flag', { showFlag: permission, country: 'JP' }), time(12), network)
    assert.ok(!('country' in v3('reader', feed).items[0]))
  }
})

test('the author can remove one flag without losing reactions or restoring it on retry', t => {
  const { v3 } = world(t)
  const publish = caption('A', { showFlag: true })
  const { post } = v3('author', publish, time(10), 'FR')
  const next = v3('author', caption('B', { showFlag: true }), time(11), 'VN')
  v3('reader', caption('Reader'))
  v3('reader', { action: 'laugh', post })
  v3('author', { action: 'showcase', works: [post], pen: 'Pen' })
  const item = (user, shelf) => v3(user, { action: 'feed', shelf }).items.find(i => i.id === post)
  const author = item('reader', 'liked').author
  const portfolio = () => v3('reader', { action: 'feed', shelf: 'portfolio', author }).items
  const remove = { action: 'removeFlag', ticket: publish.ticket }
  assert.equal(portfolio()[0].country, 'FR')
  assert.equal(item('author', 'responses').country, 'FR')
  assert.throws(() => v3('reader', remove), /gone/)
  assert.equal(item('reader', 'liked').country, 'FR')
  assert.deepEqual(v3('author', remove), { ok: true })
  assert.deepEqual(v3('author', remove), { ok: true })
  v3('author', publish, time(20), 'CA')
  assert.equal(item('reader', 'liked').country, undefined)
  assert.equal(item('author', 'responses').laughs, 1)
  assert.equal(portfolio()[0].country, undefined)
  assert.equal(portfolio()[0].pen, 'Pen')
  assert.equal(v3('author', { action: 'feed' }).items.find(item => item.id === next.post).country, 'VN')
  v3('reader', { action: 'report', post: next.post, reason: 'other' })
  assert.ok(!JSON.stringify(v3('reader', { action: 'feed' })).includes('VN'))
  v3('author', { action: 'withdraw', ticket: publish.ticket })
  assert.throws(() => v3('author', remove), /gone/)
  assert.equal(portfolio().length, 0)
})

test('only explicitly signed posts show a unique public name, independent of flags and portfolio', t => {
  const send = world(t)
  const { v3 } = send
  const input = caption('窓際です', { pen: 'Ｋo Me', showFlag: true })
  const { post } = v3('one', input, time(19), 'JP')
  const anonymous = v3('one', caption('もう一つ'))
  const read = user => v3(user, { action: 'feed' }).items
  assert.deepEqual(read('two'), [])
  const duplicate = caption('別の投稿', { pen: 'kome' })
  assert.throws(() => v3('two', duplicate), /nameTaken/)
  assert.deepEqual(read('two'), [])
  const other = v3('two', { ...duplicate, pen: 'うぐいす' })
  assert.equal(read('two').find(row => row.id === anonymous.post).signature, undefined)
  assert.equal(send('two', { action: 'feed' }).items.find(row => row.id === post).signature, undefined)
  assert.equal(read('two').find(row => row.id === post).signature, input.pen)
  assert.equal(read('two').find(row => row.id === post).featured, false)
  assert.throws(() => v3('one', caption('別名', { pen: 'renamed' })), /nameOwned/)
  assert.throws(() => v3('three', caption('長い', { pen: '名'.repeat(17) })), /length/)
  assert.throws(() => v3('three', caption('連絡先', { pen: '@name' })), /content/)
  assert.throws(() => v3('three', caption('印', { pen: 'こめ✅' })), /invalid/)
  const third = v3('three', caption('別の作者'))
  assert.throws(() => v3('three', { action: 'showcase', works: [third.post], pen: 'KoME' }), /nameTaken/)
  v3('two', { action: 'laugh', post })
  v3('one', { action: 'showcase', works: [post] })
  assert.equal(read('two').find(row => row.id === post).signature, undefined)
  v3('one', { action: 'showcase', works: [post], pen: input.pen })
  const remove = { action: 'removeName', ticket: input.ticket }
  assert.throws(() => v3('two', remove), /gone/)
  v3('one', remove)
  v3('one', remove)
  assert.equal(v3('one', input).post, post)
  const item = read('two').find(row => row.id === post)
  assert.equal(item.signature, undefined)
  assert.equal(item.pen, null)
  assert.equal(item.featured, true)
  assert.equal(item.country, 'JP')
  assert.equal(item.laughs, 1)
  assert.throws(() => v3('three', caption('まだ予約中', { pen: 'kome' })), /nameTaken/)
  v3('one', { action: 'erase' })
  assert.ok(v3('three', caption('再登録', { pen: 'kome' })).post)
  assert.equal(read('two').find(row => row.id === other.post).signature, 'うぐいす')
})

test('a name is visible to moderators but does not come back on restore or anonymous retry', t => {
  const send = world(t)
  const { v3 } = send
  const input = caption('猫', { pen: 'よる' })
  const { post } = v3('one', input)
  const second = v3('one', caption('犬', { pen: input.pen }))
  v3('reader', caption('朝'))
  v3('reader', { action: 'report', post, reason: 'other' })
  assert.equal(send('review', { action: 'queue' })[0].pen, input.pen)
  send('review', { action: 'restore', post })
  const rows = v3('reader', { action: 'feed' }).items
  assert.equal(rows.find(r => r.id === post).signature, undefined)
  assert.equal(rows.find(r => r.id === second.post).signature, input.pen)
  const unsigned = caption('鳥')
  const original = v3('one', unsigned)
  v3('one', { ...unsigned, pen: input.pen })
  assert.equal(v3('reader', { action: 'feed' }).items.find(r => r.id === original.post).signature, undefined)
})
