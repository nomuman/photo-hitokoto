export class RequestError extends Error {
  constructor(code, status = 400) {
    super(code)
    this.status = status
  }
}

export function check(ok, code = 'invalid', status = 400) {
  if (!ok) throw new RequestError(code, status)
}

export function uuid(value) {
  check(typeof value === 'string' && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(value))
  return value
}

export const counter = new Intl.Segmenter('ja', { granularity: 'grapheme' })

export function validated(value, max) {
  check(typeof value === 'string' && value.length <= max * 16)
  const result = value.trim().normalize('NFC')
  check(result.length && [...counter.segment(result)].length <= max, 'length')
  check(!/[\p{Cc}\u2028\u2029\u202a-\u202e\u2066-\u2069\u200b\ufeff]/u.test(result), 'invalid')
  check(/[\p{Letter}\p{Number}\p{Punctuation}\p{Symbol}]/u.test(result), 'length')
  const text = result.normalize('NFKC').toLowerCase().replace(/[\s\u200c-\u200f]/g, '')
  check(!/(https?:|www\.|[\w.%-]+@[\w.-]+\.\w+|(?:\d[-().ー–−]*){9,}|死ね|しねよ|殺す|消えろ|[都道府県].{1,14}[市区町村].{1,12}\d)/u.test(text), 'content')
  return result
}

export function schedule(day, now) {
  check(typeof day === 'string' && /^20\d{2}-\d{2}-\d{2}$/.test(day) && day >= '2026-12-27')
  const morning = Date.parse(day + 'T09:00:00+09:00')
  check(Number.isFinite(morning) && new Date(morning).toISOString().slice(0, 10) === day)
  check(now >= morning, 'future')
  return { evening: morning + 9 * 3600000, close: morning + 12 * 3600000 }
}
