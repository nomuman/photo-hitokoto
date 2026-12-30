import assert from 'node:assert/strict'
import { readFileSync, readdirSync, writeFileSync, mkdirSync } from 'node:fs'

const resources = new URL('../Hitokoto/Resources/', import.meta.url)
const langs = readdirSync(resources).filter(folder => folder.endsWith('.lproj')).map(folder => folder.slice(0, -6))
const translations = Object.fromEntries(langs.map(lang => {
  const raw = readFileSync(new URL(lang + '.lproj/Localizable.strings', resources), 'utf8')
  const strings = new Map()
  for (const line of raw.split(/\r?\n/).filter(line => line.trim())) {
    const match = /^("(?:[^"\\]|\\.)*")\s*=\s*("(?:[^"\\]|\\.)*");$/.exec(line)
    assert(match, 'Invalid entry in ' + lang)
    strings.set(JSON.parse(match[1]), JSON.parse(match[2]))
  }
  return [lang, strings]
}))

const base = new URL('./public/topics/v1/', import.meta.url)
const pictures = []
for (const file of readdirSync(base).filter(name => /^year-[1-9]\d*\.json$/.test(name)).sort()) {
  const year = Number(file.slice(5, -5))
  for (const { id, code, alt } of JSON.parse(readFileSync(new URL(file, base), 'utf8'))) {
    assert(/^\d+\.(9|18)$/.test(id) && Number.isSafeInteger(code) && code > 0 && code <= 999999)
    const path = year + '/scene-' + String(code).padStart(2, '0') + '.webp'
    const descriptions = year === 1 ? Object.fromEntries(langs.map(lang => {
      const label = translations[lang].get(alt)
      assert(label, lang + ' missing photo ' + id)
      return [lang, label]
    })) : { original: alt }
    const index = Number(id.split('.')[0]) * 2 + Number(id.endsWith('.18'))
    assert(!pictures[index] && Math.floor(index / 730) === year - 1)
    pictures[index] = JSON.stringify([id, path, descriptions])
  }
}
const output = new URL('./.generated/', import.meta.url)
mkdirSync(output, { recursive: true })
writeFileSync(new URL('review-photos.txt', output), pictures.join('\n'))
