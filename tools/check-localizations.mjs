import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { invitationPage, privacyPage } from '../Backend/pages.mjs'
import { promptPage } from '../Backend/prompt.mjs'
import { reviewCopy } from '../Backend/alerts/review-strings.mjs'
import { alertCopy } from '../Backend/alerts/strings.mjs'

const root = new URL('../', import.meta.url)
const read = file => readFileSync(new URL(file, root), 'utf8')
const app = 'Hitokoto/'
const resources = app + 'Resources/'
const languages = readdirSync(new URL(resources, root))
  .filter(name => name.endsWith('.lproj')).map(name => name.slice(0, -6)).sort()

function strings(lang, table) {
  const path = resources + lang + '.lproj/' + table + '.strings'
  const result = new Map()
  for (const [offset, line] of read(path).split(/\r?\n/).entries()) {
    if (!line.trim()) continue
    const location = path + ':' + (offset + 1)
    const match = /^("(?:[^"\\]|\\.)*")\s*=\s*("(?:[^"\\]|\\.)*");$/.exec(line)
    assert(match, location + ' invalid entry')
    const key = JSON.parse(match[1])
    const value = JSON.parse(match[2])
    assert(!result.has(key), location + ' duplicate key ' + key)
    assert(key.trim() && value.trim() && !value.includes('\uFFFD'), location + ' empty or invalid text')
    if (table === 'Localizable') {
      const formats = s => s.match(/%(?:ld|@|%|.)?/gu) ?? []
      assert.deepEqual(formats(value), formats(key), location + ' format ' + key)
      if (lang !== 'ja') assert(!/[\u3041-\u3096\u30a1-\u30fa]/u.test(value), location + ' untranslated kana')
    }
    result.set(key, value)
  }
  return result
}

const photos = JSON.parse(read('Backend/public/topics/v1/year-1.json')).map(photo => photo.alt)
const keys = new Set(photos)
assert.equal(keys.size, photos.length, 'duplicate photo descriptions')
for (const file of readdirSync(new URL(app, root), { recursive: true })) {
  if (!file.endsWith('.swift')) continue
  const source = read(app + file)
  for (const match of source.matchAll(/\b(?:L|Text|Button|Label|Toggle|Section|TextField|Picker|accessibilityLabel|accessibilityHint|navigationTitle|alert)\(\s*("(?:[^"\\]|\\.)*")/g)) {
    keys.add(JSON.parse(match[1]))
  }
}

const project = read('Hitokoto.xcodeproj/project.pbxproj')
const invitation = read('Backend/invite.html')
const privacy = read('Backend/public/privacy.html')
const support = read('Backend/public/support.html')
assert(!/TestFlight|<script\b/i.test(privacy + support))
for (const pattern of [/<article id="([^"]+)"/g, /<a href="#([^"]+)"/g]) {
  assert.deepEqual([...privacy.matchAll(pattern)].map(m => m[1]).sort(), languages, 'privacy languages')
  assert.deepEqual([...support.matchAll(pattern)].map(m => m[1]).sort(), languages, 'support languages')
}

for (const lang of languages) {
  const notifications = alertCopy(lang)
  for (const [key, value] of Object.entries(notifications)) {
    assert(value?.trim() && !value.includes('\uFFFD'), lang + ' alert text ' + key)
  }
  assert.notEqual(notifications.report, notifications.welcome, lang + ' test and report must differ')
  const labels = strings(lang, 'Localizable')
  const review = reviewCopy(lang)
  assert.equal(Object.keys(review).length, 47)
  for (const [key, value] of Object.entries(review)) {
    assert(value?.trim() && !value.includes('\uFFFD'), lang + ' review text ' + key)
  }
  for (const [key, label] of Object.entries({
    abuse: '嫌がらせ・不適切な内容', privacy: '個人情報', spam: '宣伝・スパム', other: 'その他', cancel: 'キャンセル', lock: '閉じる'
  })) assert.equal(review[key], labels.get(label), lang + ' review action ' + key)
  const info = strings(lang, 'InfoPlist')
  for (const key of keys) assert(labels.has(key), lang + ' missing ' + key)
  for (const key of labels.keys()) assert(keys.has(key), lang + ' unused ' + key)
  const tags = labels.get('#写真でひとこと #CaptionThis').split(' ')
  assert(tags.includes('#CaptionThis') && new Set(tags).size === tags.length, lang + ' shared hashtag')
  assert(tags.every(tag => /^#[\p{L}\p{M}\p{N}_]+$/u.test(tag)), lang + ' invalid hashtag')
  const name = labels.get('写真でひとこと')
  assert.equal(info.get('CFBundleDisplayName'), name, lang + ' display name')
  assert.equal(new Set(photos.map(key => labels.get(key))).size, photos.length, lang + ' duplicate photo description')
  for (const table of ['Localizable', 'InfoPlist']) {
    assert(project.includes(lang + '.lproj/' + table + '.strings'), lang + ' unregistered ' + table)
  }
  const direction = lang === 'ar' ? 'rtl' : 'ltr'
  const page = promptPage('/photo/0.9', lang, Date.UTC(2027, 0, 1))
  assert.equal(page.lang, lang)
  assert(page.body.includes('lang="' + lang + '" dir="' + direction + '"') && page.body.includes('<strong>' + name + '</strong>'), lang + ' shared link')
  const invite = invitationPage(invitation, lang)
  assert(!invite.includes('{{') && invite.includes('<small>' + name + '</small>'), lang + ' invitation')
  assert(invite.includes('href="/privacy#' + lang + '">' + labels.get('プライバシー') + '</a>'), lang + ' privacy link')
  const policy = privacyPage(privacy, lang)
  assert(policy.includes('<title>' + name + ' · ' + labels.get('プライバシー') + '</title>'), lang + ' privacy title')
  assert(policy.includes('<article data-preferred id="' + lang + '"'), lang + ' preferred language')
  const article = privacy.split('<article id="' + lang + '" lang="' + lang + '"')[1]?.split('</article>')[0]
  assert(article && (lang !== 'ar' || article.startsWith(' dir="rtl"')), lang + ' privacy section')
  assert(article.split('</p>').some(p => p.includes(labels.get('お題一覧')) && p.includes('…') && p.includes(labels.get('代表作を選ぶ'))),
    lang + ' privacy missing showcase menu')
  const formerVoters = [...article.matchAll(/<p data-former-voters>(.*?)<\/p>/g)]
  assert.equal(formerVoters.length, 1, lang + ' former voter notice')
  assert(formerVoters[0][1].includes('<strong>' + labels.get('公開した投稿と反応を削除') + '</strong>'),
    lang + ' former voter deletion option')
  const storeNotice = [...article.matchAll(/<p data-store>([^<]+)<\/p>/g)]
  assert.equal(storeNotice.length, 2, lang + ' download verification and suspension')
  assert(storeNotice[0][1].includes('App Store') && storeNotice[1][1].includes('Apple'), lang + ' store purpose')
  for (const action of ['suspendNote', 'suspendDeleteNote']) {
    assert(review[action].includes('Apple'), lang + ' suspension scope ' + action)
  }
  const contact = labels.get('投稿のルールとお問い合わせ')
  const help = support.split('<article id="' + lang + '" lang="' + lang + '"')[1]?.split('</article>')[0]
  assert(help && (lang !== 'ar' || help.startsWith(' dir="rtl"')), lang + ' support section')
  for (const term of [name, contact, '60', '/privacy.html#' + lang, 'https://github.com/nomuman/photo-hitokoto/issues/new',
    'https://github.com/nomuman/photo-hitokoto/security/advisories/new']) {
    assert(help.includes(term), lang + ' support missing ' + term)
  }
  for (const term of ['Cloudflare', 'VPN', 'GPS', 'IP', 'support.html#' + lang, contact, labels.get('国旗を外す'), labels.get('保存したお題写真を削除'),
    labels.get('公開した投稿と反応を削除')]) {
    assert(article.includes(term), lang + ' privacy missing ' + term)
  }
}
console.log(languages.length, 'languages,', keys.size - photos.length, 'app strings and', photos.length, 'photo descriptions per language')
