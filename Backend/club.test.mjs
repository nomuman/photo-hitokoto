import { test } from 'node:test'
import assert from 'node:assert/strict'
import { DatabaseSync } from 'node:sqlite'
import { initialize, operate } from './club.mjs'

function fixture(t) {
  const db = new DatabaseSync(':memory:')
  t.after(() => db.close())
  const sql = { exec: (text, ...params) => db.prepare(text).run(...params) }
  initialize(sql)
  const entry = crypto.randomUUID()
  db.exec(`
    INSERT INTO accounts VALUES ('a','key-a','A'),('b','key-b','B');
    INSERT INTO circles(id,name,host) VALUES ('1','one','a'),('2','two','b');
    INSERT INTO members VALUES ('1','a'),('1','b'),('2','a'),('2','b');
    INSERT INTO posts VALUES ('p','1','a','${entry}','2026-12-27',9,'a',1),
                             ('q','2','a','${entry}','2026-12-27',9,'a',1),
                             ('r','2','b','${entry}','2026-12-27',9,'b',1);
    INSERT INTO laughs VALUES ('p','1','b',2),('r','2','a',2);
  `)
  const ids = table => db.prepare('SELECT id FROM ' + table + ' ORDER BY id').all().map(row => row.id)
  return { db, sql, ids, entry }
}

test('legacy withdrawal removes only the owner’s copies of that entry and their reactions', t => {
  const { db, sql, ids, entry } = fixture(t)
  const forget = { action: 'forget', entry }
  assert.throws(() => operate(sql, 'key-a', { action: 'forget' }), /invalid/)
  assert.throws(() => operate(sql, 'key-a', { action: 'invite' }), /unsupported/)
  operate(sql, 'unknown', forget)
  assert.deepEqual(ids('posts'), ['p', 'q', 'r'])
  for (let i = 0; i < 2; i++) assert.deepEqual(operate(sql, 'key-a', forget), { ok: true })
  assert.deepEqual(ids('posts'), ['r'])
  assert.deepEqual(ids('accounts'), ['a', 'b'])
  assert.equal(db.prepare('SELECT post FROM laughs').get().post, 'r')
})

test('legacy deletion closes owned groups only and clears membership and reactions', t => {
  const { db, sql, ids } = fixture(t)
  const erase = { action: 'erase' }
  operate(sql, 'unknown', erase)
  assert.deepEqual(ids('accounts'), ['a', 'b'])
  for (let i = 0; i < 2; i++) assert.deepEqual(operate(sql, 'key-a', erase), { circles: [] })
  assert.deepEqual(ids('accounts'), ['b'])
  assert.deepEqual(ids('circles'), ['2'])
  assert.deepEqual(ids('posts'), ['r'])
  assert.equal(db.prepare('SELECT count(*) AS n FROM members').get().n, 1)
  assert.equal(db.prepare('SELECT count(*) AS n FROM laughs').get().n, 0)
})
