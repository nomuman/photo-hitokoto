import { appName } from './prompt.mjs'

const titles = {
  ja: 'プライバシー',
  en: 'Privacy',
  ko: '개인정보 처리방침',
  'zh-Hans': '隐私政策',
  'zh-Hant': '隱私權政策',
  es: 'Privacidad',
  fr: 'Confidentialité',
  de: 'Datenschutz',
  it: 'Privacy',
  pt: 'Privacidade',
  id: 'Privasi',
  ar: 'الخصوصية',
  th: 'ความเป็นส่วนตัว',
  vi: 'Quyền riêng tư'
}

function escapeText(text) {
  return text.replaceAll('&', '&amp;').replaceAll('<', '&lt;')
}

export function privacyPage(template, lang) {
  const title = escapeText(appName(lang) + ' · ' + titles[lang])
  return template.replace('<html lang="ja">', '<html lang="' + lang + '">')
    .replace(/<title>[^<]*<\/title>/, () => '<title>' + title + '</title>')
    .replace('<article id="' + lang + '"', '<article data-preferred id="' + lang + '"')
}
