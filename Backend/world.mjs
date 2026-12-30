import { ClubError, schedule, validated, counter } from './club.mjs'

const schema = [
  'CREATE TABLE IF NOT EXISTS writers (id TEXT PRIMARY KEY, credential TEXT NOT NULL UNIQUE, suspended INTEGER NOT NULL DEFAULT 0, storeKey TEXT)',
  'CREATE INDEX IF NOT EXISTS byStore ON writers(storeKey) WHERE storeKey IS NOT NULL',
  'CREATE TABLE IF NOT EXISTS storeStops (storeKey TEXT PRIMARY KEY) WITHOUT ROWID',
  'CREATE TABLE IF NOT EXISTS captions (seq INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT NOT NULL UNIQUE, writer TEXT NOT NULL REFERENCES writers(id) ON DELETE CASCADE, ticket TEXT NOT NULL, day TEXT NOT NULL, slot INTEGER NOT NULL, message TEXT NOT NULL, sent INTEGER NOT NULL, held INTEGER NOT NULL DEFAULT 0, laughs INTEGER NOT NULL DEFAULT 0, score INTEGER NOT NULL DEFAULT 0, country TEXT, UNIQUE(writer, ticket))',
  'CREATE INDEX IF NOT EXISTS byWriterPhoto ON captions(writer,day,slot,held)',
  'CREATE INDEX IF NOT EXISTS timeline ON captions(held, seq DESC)',
  'CREATE INDEX IF NOT EXISTS byPhoto ON captions(day, slot, held, seq DESC)',
  'CREATE INDEX IF NOT EXISTS dailyBest ON captions(day, held, score DESC)',
  'CREATE TABLE IF NOT EXISTS reactions (post TEXT NOT NULL REFERENCES captions(id) ON DELETE CASCADE, writer TEXT NOT NULL REFERENCES writers(id) ON DELETE CASCADE, eligible INTEGER NOT NULL, PRIMARY KEY(post, writer))',
  'CREATE INDEX IF NOT EXISTS reactionsByWriter ON reactions(writer)',
  'CREATE TABLE IF NOT EXISTS reports (post TEXT NOT NULL REFERENCES captions(id) ON DELETE CASCADE, reporter TEXT NOT NULL REFERENCES writers(id) ON DELETE CASCADE, reason TEXT NOT NULL, sent INTEGER NOT NULL, resolved INTEGER, PRIMARY KEY(post, reporter))',
  'CREATE INDEX IF NOT EXISTS reportsByWriter ON reports(reporter)',
  'CREATE INDEX IF NOT EXISTS reportsByState ON reports(resolved,post,sent)',
  'CREATE TABLE IF NOT EXISTS pendingReviews (post TEXT PRIMARY KEY REFERENCES captions(id) ON DELETE CASCADE) WITHOUT ROWID',
  'CREATE TABLE IF NOT EXISTS retired (credential TEXT NOT NULL, ticket TEXT NOT NULL, until INTEGER NOT NULL, PRIMARY KEY(credential, ticket))',
  'CREATE INDEX IF NOT EXISTS expires ON retired(until)',
  'CREATE INDEX IF NOT EXISTS slotLeaders ON captions(day,slot,held,score DESC,seq)',
  'CREATE TABLE IF NOT EXISTS extended (post TEXT PRIMARY KEY REFERENCES captions(id) ON DELETE CASCADE)',
  'CREATE TABLE IF NOT EXISTS showcase (post TEXT PRIMARY KEY REFERENCES captions(id) ON DELETE CASCADE,writer TEXT NOT NULL REFERENCES writers(id) ON DELETE CASCADE,pen TEXT)',
  'CREATE INDEX IF NOT EXISTS byArtist ON showcase(writer)',
  'CREATE TABLE IF NOT EXISTS notices (seq INTEGER PRIMARY KEY AUTOINCREMENT,post TEXT NOT NULL UNIQUE REFERENCES captions(id) ON DELETE CASCADE,writer TEXT NOT NULL REFERENCES writers(id) ON DELETE CASCADE)',
  'CREATE INDEX IF NOT EXISTS byRecipient ON notices(writer,seq DESC)',
  'CREATE TABLE IF NOT EXISTS selections (writer TEXT PRIMARY KEY REFERENCES writers(id) ON DELETE CASCADE,week TEXT NOT NULL,day TEXT NOT NULL,slot INTEGER NOT NULL)',
  'CREATE TABLE IF NOT EXISTS weeklyTotals (week TEXT NOT NULL,day TEXT NOT NULL,slot INTEGER NOT NULL,total INTEGER NOT NULL,PRIMARY KEY(week,day,slot))'
]

function createTables(sql) {
  for (const statement of schema) {
    if (statement.startsWith('CREATE TABLE')) sql.exec(statement)
  }
}

export function setupWorld(sql) {
  createTables(sql)
  const [writers] = sql.exec("SELECT sql FROM sqlite_master WHERE type='table' AND name='writers'").toArray()
  if (!/\bstoreKey\b/i.test(writers.sql)) sql.exec('ALTER TABLE writers ADD COLUMN storeKey TEXT')
  const [existing] = sql.exec("SELECT sql FROM sqlite_master WHERE type='table' AND name='captions'").toArray()
  if (!/\bcountry\b/i.test(existing.sql)) sql.exec('ALTER TABLE captions ADD COLUMN country TEXT')
  const migrate = /UNIQUE\(writer,day,slot\)/i.test(existing?.sql.replace(/\s/g, '') ?? '')
  if (migrate) {
    const tables = ['captions', 'reactions', 'reports', 'pendingReviews', 'extended', 'showcase', 'notices']
    for (const table of tables) sql.exec('ALTER TABLE ' + table + ' RENAME TO old_' + table)
    createTables(sql)
    for (const table of tables) {
      if (table === 'reactions') {
        sql.exec('INSERT INTO reactions(rowid,post,writer,eligible) SELECT rowid,post,writer,eligible FROM old_reactions')
      } else {
        sql.exec('INSERT INTO ' + table + ' SELECT * FROM old_' + table)
      }
    }
    for (const table of tables.reverse()) sql.exec('DROP TABLE old_' + table)
  }
  for (const statement of schema) {
    if (statement.startsWith('CREATE INDEX')) sql.exec(statement)
  }
}

function check(ok, code = 'invalid', status = 400) {
  if (!ok) throw new ClubError(code, status)
}

function uuid(value) {
  check(typeof value === 'string' && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(value))
  return value
}

function photo(input, now) {
  const { evening } = schedule(input.day, now)
  check(input.slot === 9 || input.slot === 18)
  check(input.slot !== 18 || now >= evening, 'future')
}

const addressNumber = '[\\p{Nd}〇零一二三四五六七八九十百]{1,5}'
const streetAddress = new RegExp(addressNumber + '丁目' + addressNumber + '番地?' + addressNumber + '号', 'u')

export function publicCaption(value, max = 60) {
  const message = validated(value, max)
  const line = message.normalize('NFKC').toLowerCase().replace(/[\p{Cf}\s]/gu, '')
  check(!streetAddress.test(line), 'content')
  check(!/https?:|www\.|[都道府県].{1,14}[市区町村].{1,12}\p{Nd}|死ね|しねよ|殺す|消えろ/u.test(line), 'content')
  check(!/[@＠]|(?:\p{Nd}[-().ー–−]*){9,}|(?:\w+\.)+(?:com|net|org|jp|io|app|dev|co|me|xyz|ru|cn)(?:$|[/?#])|(?:kill|hurt)yourself|(?:i[l’']*|iwill)killyou|gokillyourself|自殺しろ|ぶっ殺|自害しろ|去死|杀了你|殺了你|죽어라|죽여버|mátate|vamatart[eé]|vaimorrer|tötedich|tue-toi|くたばれ/u.test(line), 'content')
  return message
}

const pageSize = 20
const dayMS = 86_400_000
const monday = Date.parse('2026-12-28T09:00:00+09:00')
const dayKey = timestamp => new Date(timestamp + 9 * 3600000).toISOString().slice(0, 10)

function weekStart(now) {
  return monday + Math.floor((now - monday) / (7 * dayMS)) * 7 * dayMS
}

function thisWeek(all, reader, now) {
  if (now < monday) return { choices: [], voting: false }
  const start = weekStart(now)
  const week = dayKey(start)
  const friday = start + 4 * dayMS
  const voting = now < friday
  const [mine] = all('SELECT day,slot FROM selections WHERE writer=? AND week=?', reader, week)
  const totals = voting && !mine ? [] : all('SELECT day,slot,total FROM weeklyTotals WHERE week=? LIMIT 3', week)
  const choices = [[friday, 9], [friday, 18], [friday + dayMS, 9]].map(([date, slot]) => {
    const day = dayKey(date)
    const count = totals.find(t => t.day === day && t.slot === slot)?.total ?? 0
    const selected = mine?.day === day && mine.slot === slot
    const answered = selected && !voting && all(
      'SELECT 1 FROM captions WHERE day=? AND slot=? AND held=0 AND writer<>? LIMIT 1', day, slot, reader).length > 0
    return { day, slot, count, mine: selected, answered }
  })
  return { week, choices, voting }
}

function winningPrompts(all, now) {
  const start = weekStart(now)
  if (now < monday || now < start + 4 * dayMS) return []
  const rows = all('SELECT day,slot,total FROM weeklyTotals WHERE week=? AND total>0 ORDER BY total DESC,day,slot LIMIT 3', dayKey(start))
  return rows.filter(row => row.total === rows[0].total && Date.parse(row.day + 'T00:00:00+09:00') + row.slot * 3600000 <= now)
    .map(({day,slot,total}) => ({day,slot,count:total,mine:false}))
}

function forgetSelection(exec, reader) {
  exec('UPDATE weeklyTotals SET total=total-1 WHERE (week,day,slot) IN (SELECT week,day,slot FROM selections WHERE writer=?)', reader)
  exec('DELETE FROM selections WHERE writer=?', reader)
}

function choose(all, exec, reader, input, now) {
  const { week, choices, voting } = thisWeek(all, reader, now)
  check(voting, 'closed', 409)
  const choice = choices.find(c => c.day === input.day && c.slot === input.slot)
  check(choice)
  if (!choice.mine) {
    check(!choices.some(c => c.mine), 'conflict', 409)
    forgetSelection(exec, reader)
    exec('INSERT INTO selections(writer,week,day,slot) VALUES(?,?,?,?)', reader, week, choice.day, choice.slot)
    exec('INSERT INTO weeklyTotals VALUES(?,?,?,1) ON CONFLICT(week,day,slot) DO UPDATE SET total=total+1', week, choice.day, choice.slot)
    return thisWeek(all, reader, now)
  }
  return { week, choices, voting }
}

function showcase(one, exec, reader, input) {
  const works = input.works
  check(Array.isArray(works) && works.length <= 3 && new Set(works).size === works.length)
  const pen = input.pen === undefined || input.pen === '' ? null : publicCaption(input.pen, 16)
  for (const id of works) {
    check(one('SELECT 1 FROM captions WHERE writer=? AND id=? AND held=0', reader, uuid(id)), 'gone', 404)
  }
  exec('DELETE FROM showcase WHERE writer=?', reader)
  for (const id of works) exec('INSERT INTO showcase VALUES(?,?,?)', id, reader, pen)
  return { ok: true }
}

function bestOfSlots(all, now) {
  const result = []
  const closed = now - 21 * 3600000
  for (let offset = 0; offset < 3 && result.length < 3; offset++) {
    const day = dayKey(closed - offset * dayMS)
    for (const slot of [18, 9]) {
      const [top] = all('SELECT seq FROM captions WHERE day=? AND slot=? AND held=0 AND score>0 ORDER BY score DESC,seq LIMIT 1', day, slot)
      if (top) result.push(top.seq)
      if (result.length === 3) break
    }
  }
  return result
}

function published(all, reader, day, slot) {
  return !!reader && all('SELECT 1 FROM captions WHERE writer=? AND day=? AND slot=? AND held=0 LIMIT 1', reader, day, slot).length > 0
}

function readPage(all, reader, input, now, modern) {
  const before = input.before ?? Number.MAX_SAFE_INTEGER
  check(Number.isSafeInteger(before) && before > 0)
  const filtered = input.day !== undefined || input.slot !== undefined
  const shelf = input.shelf ?? 'latest'
  check(['latest', 'picks', 'liked', 'responses', 'portfolio'].includes(shelf))
  check(modern || shelf === 'latest')
  check(!filtered || shelf === 'latest')
  check(input.author === undefined || shelf === 'portfolio')
  if (filtered) {
    photo(input, now)
    if (!published(all, reader, input.day, input.slot)) {
      return { items: [], next: null, locked: [{ day: input.day, slot: input.slot }] }
    }
  }
  if (!reader) return { items: [], next: null, locked: [] }
  let source = 'captions c'
  let cursor = 'c.seq'
  let condition = 'c.held=0'
  const params = []
  let limit = pageSize
  let ranked = false
  if (!modern) condition += ' AND NOT EXISTS (SELECT 1 FROM extended WHERE post=c.id)'
  if (filtered) {
    condition += ' AND c.day=? AND c.slot=?'
    params.push(input.day, input.slot)
  } else if (shelf === 'liked') {
    cursor = 'r.rowid'
    source = 'reactions r CROSS JOIN captions c ON r.post=c.id'
    condition += ' AND r.writer=?'
    params.push(reader)
  } else if (shelf === 'responses') {
    cursor = 'n.seq'
    source = 'notices n CROSS JOIN captions c ON n.post=c.id'
    condition += ' AND n.writer=? AND c.writer=? AND c.laughs>0'
    params.push(reader, reader)
  } else if (shelf === 'portfolio') {
    source = 'showcase p CROSS JOIN captions c ON p.post=c.id'
    condition += ' AND p.writer=?'
    params.push(input.author === undefined ? reader : uuid(input.author))
    limit = 3
  } else if (shelf === 'picks') {
    const picks = bestOfSlots(all, now)
    ranked = picks.length > 0
    if (!ranked) {
      const recent = all(
        'SELECT COALESCE(max(CASE WHEN writer<>? THEN seq END),max(seq)) AS chosen ' +
        'FROM (SELECT day,slot,seq,writer FROM captions WHERE held=0 ORDER BY seq DESC LIMIT 20) ' +
        'GROUP BY day,slot ORDER BY max(seq) DESC LIMIT 3', reader)
      picks.push(...recent.map(item => item.chosen))
    }
    if (picks.length) {
      condition += ' AND c.seq IN (' + picks.map(() => '?').join(',') + ')'
      params.push(...picks)
    }
    limit = 3
  }
  const extra = shelf === 'portfolio' ? ', c.country,p.pen,1 AS featured' : modern ? ', c.country,s.pen,s.post IS NOT NULL AS featured' : ''
  const join = modern && shelf !== 'portfolio' ? ' LEFT JOIN showcase s ON s.post=c.id' : ''
  const order = ranked ? 'c.day DESC,c.slot DESC,c.seq DESC' : cursor + ' DESC'
  const rows = all(
    'SELECT ' + cursor + ' AS seq,c.id,c.writer AS author,c.day,c.slot,c.message,' +
    ' CASE WHEN c.writer=? THEN c.ticket END AS ticket,c.laughs,c.score,' +
    ' EXISTS (SELECT 1 FROM reactions WHERE post=c.id AND writer=?) AS reacted' + extra +
    ' FROM ' + source + join + ' WHERE ' + condition + ' AND ' + cursor + ' < ?' +
    ' ORDER BY ' + order + ' LIMIT ?', reader, reader, ...params, before, limit + 1)
  const more = rows.length > limit
  if (more) rows.pop()
  const next = more && limit === pageSize ? rows[rows.length - 1].seq : null
  const items = []
  const locked = []
  const access = new Map()
  const scores = new Map()
  for (const item of rows) {
    if (!filtered) {
      const { day, slot } = item
      const key = day + '/' + slot
      if (!access.has(key)) {
        access.set(key, published(all, reader, day, slot))
        if (!access.get(key) && shelf !== 'portfolio') locked.push({ day, slot })
      }
      if (!access.get(key)) continue
    }
    delete item.seq
    if (!item.country) delete item.country
    item.reacted = Boolean(item.reacted)
    const { close } = schedule(item.day, now)
    const slotKey = item.day + '.' + item.slot
    if (item.score > 0 && now >= close) {
      if (!scores.has(item.day)) {
        const [best] = all('SELECT score FROM captions WHERE day=? AND held=0 ORDER BY score DESC LIMIT 1', item.day)
        scores.set(item.day, best.score)
      }
      if (modern && !scores.has(slotKey)) {
        const [best] = all('SELECT score FROM captions WHERE day=? AND slot=? AND held=0 ORDER BY score DESC LIMIT 1', item.day, item.slot)
        scores.set(slotKey, best.score)
      }
    }
    item.best = item.score === scores.get(item.day)
    if (modern) {
      item.featured = Boolean(item.featured)
      item.slotBest = item.score === scores.get(slotKey)
    }
    delete item.score
    items.push(item)
  }
  return shelf === 'picks' ? { items, next, locked, weekly: winningPrompts(all, now) } : { items, next, locked }
}

const countries = new Set((
  'AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ BA BB BD BE BF BG BH BI BJ BL BM BN BO BQ BR BS BT BV BW BY BZ ' +
  'CA CC CD CF CG CH CI CK CL CM CN CO CR CU CV CW CX CY CZ DE DJ DK DM DO DZ EC EE EG EH ER ES ET FI FJ FK FM FO FR ' +
  'GA GB GD GE GF GG GH GI GL GM GN GP GQ GR GS GT GU GW GY HK HM HN HR HT HU ID IE IL IM IN IO IQ IR IS IT JE JM JO JP ' +
  'KE KG KH KI KM KN KP KR KW KY KZ LA LB LC LI LK LR LS LT LU LV LY MA MC MD ME MF MG MH MK ML MM MN MO MP MQ MR MS MT MU MV MW MX MY MZ ' +
  'NA NC NE NF NG NI NL NO NP NR NU NZ OM PA PE PF PG PH PK PL PM PN PR PS PT PW PY QA RE RO RS RU RW ' +
  'SA SB SC SD SE SG SH SI SJ SK SL SM SN SO SR SS ST SV SX SY SZ TC TD TF TG TH TJ TK TL TM TN TO TR TT TV TW TZ ' +
  'UA UG UM US UY UZ VA VC VE VG VI VN VU WF WS YE YT ZA ZM ZW'
).split(' '))

export function worldAction(sql, credential, input, now, version = 2, networkCountry = null, onReport, verifiedKey) {
  const modern = version === 3 || version === 4
  const exec = (query, ...params) => sql.exec(query, ...params)
  const all = (query, ...params) => exec(query, ...params).toArray()
  const one = (query, ...params) => all(query, ...params)[0]
  const { action } = input
  const account = one(version === 4
    ? 'SELECT id,suspended,storeKey FROM writers WHERE credential=?'
    : 'SELECT id,suspended FROM writers WHERE credential=?', credential)
  const reader = account?.id ?? ''
  if (action === 'feed') return readPage(all, account?.suspended ? '' : reader, input, now, modern)
  if (modern && action === 'week') return thisWeek(all, reader, now)
  if (action === 'status') {
    const row = one('SELECT id,held FROM captions WHERE writer=? AND ticket=?', reader, uuid(input.ticket))
    return row ? { state: row.held ? 'held' : 'public', post: row.id } : { state: 'absent' }
  }
  const retire = ticket => {
    exec('DELETE FROM retired WHERE until<=?', now)
    exec('INSERT OR REPLACE INTO retired VALUES(?,?,?)', credential, ticket, now + 86400000)
  }
  if (action === 'withdraw') {
    const ticket = uuid(input.ticket)
    retire(ticket)
    exec('DELETE FROM captions WHERE writer=? AND ticket=?', reader, ticket)
    return { ok: true }
  }
  if (modern && action === 'removeFlag') {
    check(one('UPDATE captions SET country=NULL WHERE writer=? AND ticket=? RETURNING id', reader, uuid(input.ticket)), 'gone', 404)
    return { ok: true }
  }
  if (action === 'erase') {
    retire('*')
    exec('UPDATE captions SET laughs=laughs-1, score=score-r.eligible FROM reactions r WHERE r.writer=? AND captions.id=r.post', reader)
    forgetSelection(exec, reader)
    exec('INSERT OR IGNORE INTO pendingReviews(post) SELECT post FROM reports WHERE reporter=? AND resolved IS NULL', reader)
    exec('DELETE FROM writers WHERE id=?', reader)
    return { ok: true }
  }
  check(!account?.suspended, 'suspended', 403)
  check(!one("SELECT 1 FROM retired WHERE credential=? AND ticket='*' AND until>?", credential, now), 'retired', 409)
  const writer = () => {
    if (version === 4) {
      if (account?.storeKey) {
        check(!verifiedKey || account.storeKey === verifiedKey, 'storeMismatch', 403)
      } else {
        check(typeof verifiedKey === 'string' && /^[A-Za-z0-9_-]{43}$/.test(verifiedKey), 'storeRequired', 403)
        check(!one('SELECT 1 FROM storeStops WHERE storeKey=?', verifiedKey), 'suspended', 403)
        if (account) exec('UPDATE writers SET storeKey=? WHERE id=?', verifiedKey, account.id)
      }
    }
    if (account) return account.id
    const id = crypto.randomUUID()
    exec('INSERT INTO writers(id,credential,storeKey) VALUES(?,?,?)', id, credential, version === 4 ? verifiedKey : null)
    return id
  }
  if (modern && action === 'choose') return choose(all, exec, writer(), input, now)
  if (modern && action === 'showcase') return showcase(one, exec, reader, input)
  if (action === 'publish') {
    const ticket = uuid(input.ticket)
    check(!one('SELECT 1 FROM retired WHERE credential=? AND ticket=? AND until>?', credential, ticket, now), 'retired', 409)
    photo(input, now)
    const message = publicCaption(input.message, modern ? 60 : 40)
    const author = writer()
    const previous = one('SELECT * FROM captions WHERE writer=? AND ticket=?', author, ticket)
    if (previous) {
      check(previous.day === input.day && previous.slot === input.slot && previous.message === message, 'conflict', 409)
      return { state: previous.held ? 'held' : 'public', post: previous.id }
    }
    const post = crypto.randomUUID()
    const country = modern && input.showFlag === true && countries.has(networkCountry) ? networkCountry : null
    exec('INSERT INTO captions(id,writer,ticket,day,slot,message,sent,country) VALUES(?,?,?,?,?,?,?,?)',
      post, author, ticket, input.day, input.slot, message, now, country)
    if (modern && [...counter.segment(message)].length > 40) exec('INSERT INTO extended VALUES(?)', post)
    return { state: 'public', post }
  }
  check(action === 'laugh' || action === 'report')
  const post = uuid(input.post)
  const item = one('SELECT writer,held,day,slot,laughs FROM captions WHERE id=?', post)
  check(item, 'gone', 404)
  check(reader !== item.writer, 'self', 403)
  check(published(all, reader, item.day, item.slot), 'locked', 403)
  if (action === 'report') {
    check(['abuse', 'privacy', 'spam', 'other'].includes(input.reason))
    const added = one('INSERT OR IGNORE INTO reports(post,reporter,reason,sent) VALUES(?,?,?,?) RETURNING post', post, reader, input.reason, now)
    if (added) {
      exec('UPDATE captions SET held=1 WHERE id=?', post)
      onReport?.(now)
    }
    return { ok: true }
  }
  check(!item.held, 'gone', 404)
  const eligible = now < schedule(item.day, now).close ? 1 : 0
  const added = one('INSERT OR IGNORE INTO reactions VALUES(?,?,?) RETURNING post', post, reader, eligible)
  if (added) exec('UPDATE captions SET laughs=laughs+1, score=score+? WHERE id=?', eligible, post)
  if (added && !item.laughs) {
    exec('INSERT OR REPLACE INTO notices(post,writer) VALUES(?,?)', post, item.writer)
  }
  return { ok: true, laughs: item.laughs + (added ? 1 : 0) }
}

function suspend(sql, writer, storeKey) {
  if (storeKey) sql.exec('INSERT OR IGNORE INTO storeStops(storeKey) VALUES(?)', storeKey)
  const members = storeKey ? 'SELECT id FROM writers WHERE storeKey=?' : 'SELECT ?'
  const where = ' WHERE writer IN (' + members + ')'
  const key = storeKey ?? writer
  sql.exec('UPDATE weeklyTotals SET total=total-votes.n FROM (' +
    'SELECT week,day,slot,COUNT(*) AS n FROM selections' + where + ' GROUP BY week,day,slot) AS votes ' +
    'WHERE weeklyTotals.week=votes.week AND weeklyTotals.day=votes.day AND weeklyTotals.slot=votes.slot', key)
  sql.exec('DELETE FROM selections' + where, key)
  sql.exec('DELETE FROM showcase' + where, key)
  sql.exec('UPDATE captions INDEXED BY byWriterPhoto SET held=1' + where + ' AND held=0', key)
  sql.exec('UPDATE writers SET suspended=1 WHERE id IN (' + members + ')', key)
}

export function reviewWorld(sql, decision, now) {
  if (decision.action === 'status') {
    const [row] = sql.exec('SELECT EXISTS(SELECT 1 FROM pendingReviews) OR EXISTS(SELECT 1 FROM reports WHERE resolved IS NULL) AS pending').toArray()
    return { pending: Boolean(row.pending) }
  }
  if (decision.action === 'queue') {
    return sql.exec(
      'WITH pending AS (SELECT post,reason,sent FROM reports WHERE resolved IS NULL UNION ALL ' +
      'SELECT p.post,NULL,NULL FROM pendingReviews p WHERE NOT EXISTS ' +
      '(SELECT 1 FROM reports WHERE post=p.post AND resolved IS NULL)) ' +
      'SELECT c.id,c.day,c.slot,c.message,s.pen,r.reason,r.sent FROM pending r ' +
      'JOIN captions c ON c.id=r.post LEFT JOIN showcase s ON s.post=c.id ' +
      'ORDER BY COALESCE(r.sent,c.sent),c.id LIMIT 20').toArray()
  }
  const post = uuid(decision.post)
  check(['restore', 'remove', 'suspend'].includes(decision.action))
  const [caption] = sql.exec('SELECT c.writer,w.storeKey FROM captions c JOIN writers w ON c.writer=w.id WHERE c.id=? AND c.held=1', post).toArray()
  check(caption, 'gone', 404)
  if (decision.action === 'suspend') {
    suspend(sql, caption.writer, caption.storeKey)
  } else {
    sql.exec('DELETE FROM showcase WHERE post=?', post)
    if (decision.action === 'restore') {
      sql.exec('UPDATE captions SET held=0 WHERE id=? AND writer IN (SELECT id FROM writers WHERE suspended=0)', post)
    }
  }
  sql.exec('DELETE FROM pendingReviews WHERE post=?', post)
  sql.exec('UPDATE reports SET resolved=? WHERE post=? AND resolved IS NULL', now, post)
  return { ok: true }
}
