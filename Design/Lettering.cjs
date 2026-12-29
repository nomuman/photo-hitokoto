const fs = require('fs')
const ink = '#231F20',
  red = '#E93C1C',
  gold = '#FFBC0E',
  paper = '#FFFDF6',
  sky = '#47BDF2'
const swatches = {
  primary: [paper, sky, gold, ink, ink, red],
  compact: [red, '#FF9020', paper, paper, ink, red],
  mono: [ink, 'none', ink, 'none', ink, ink],
  white: [paper, 'none', paper, 'none', paper, paper],
  reverse: [paper, sky, gold, ink, paper, gold],
}
const edge =
  'M28 11H96Q111 11 111 26V83Q111 98 96 98H60Q55 98 51 102Q43 110 29 114Q23 116 25 110L28 101Q29 98 25 98Q12 97 12 83V26Q12 11 28 11Z'
const landscape =
  'M21 55V27Q21 20 28 20H95Q102 20 102 27V55C102 60 98 64 94 60L85.6 50.5Q82 46 78.4 50.5L70 60Q61.5 69 53 60L44.6 50.5Q41 46 37.4 50.5L29 60C25 64 21 60 21 55Z'
const cutout =
  'M21 58V27Q21 20 28 20H95Q102 20 102 27V58Q102 65 95 65Q92 65 89 62L82 54L74 62Q70 66 61.5 66Q53 66 49 62L41 54L34 62Q31 65 28 65Q21 65 21 58Z'
const eyes = 'M28.5 59.9L38 49.5Q41 46.2 44 49.5L53.5 59.9M69.5 59.9L79 49.5Q82 46.2 85 49.5L94.5 59.9'
const smile = 'M43.5 76C51.5 86.8 72.5 86.8 80.5 74'
function mark([base, field, sun, face, type]) {
  const border =
    base === paper && field === sky && type === ink ? ' stroke="#e93b1c" stroke-width="6"' : ''
  const holes = field === 'none'
  return `<g transform="translate(2 0) rotate(-9 61.5 57)" stroke-linecap="round" stroke-linejoin="round">
${holes ? `<defs><mask id="cut" maskUnits="userSpaceOnUse" x="0" y="0" width="128" height="128"><path fill="white" d="${edge}"/><path fill="black" d="${cutout}"/><path stroke="black" stroke-width="7.6" fill="none" d="${smile}"/></mask></defs><path d="${edge}" fill="${base}" mask="url(#cut)"/>` : `<path fill="${base}" d="${edge}"${border}/><path fill="${field}" d="${landscape}"/><path fill="none" stroke="${face}" stroke-width="7.6" d="${eyes}${smile}"/>`}
<circle cx="61.5" cy="34" r="9.3" fill="${sun}"/></g>`
}
function letters(ink, accent, lang, small) {
  const to = 'M28 14Q29 28 39 45M79 33C55 39 15 51 18 73C20 90 53 91 80 85'
  const p = (x, d, w, c = ink, transform = '') =>
    `<path transform="translate(${x}) ${transform}" d="${d}" stroke="${c}" stroke-width="${w}"/>`
  const dot = (x, y, r, c = ink) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${c}"/>`
  const kana = small ? 15.1 : 13.8
  const eye = small
    ? 'M23 21.3H77Q87.2 21.3 87.2 31V58Q87.2 67.7 77 67.7H23Q12.8 67.7 12.8 58V31Q12.8 21.3 23 21.3ZM25.2 28.6H74.8V60.4H25.2Z'
    : 'M23 20.8H77Q87.2 20.8 87.2 31V58Q87.2 68.2 77 68.2H23Q12.8 68.2 12.8 58V31Q12.8 20.8 23 20.8ZM25.2 29.2H74.8V59.8H25.2Z'
  const ja = [
    p(0, 'M10 26V17Q10 10 17 10H83Q90 10 90 17V26', 13.2),
    p(0, 'M35 26Q33 37 27 51H67Q78 51 76 62L73 78Q71 95 47 90', 13.2),
    p(0, 'M34 34H70M9 70H91', 12.7),
    p(110, 'M12 11H88', 11),
    p(110, 'M50 4V23', 12.4),
    `<path transform="translate(110)" fill="${ink}" fill-rule="evenodd" d="${eye}"/>`,
    p(110, 'M20 38H80M20 51H80', small ? 6.0 : 7.1),
    p(110, 'M9 78.5H91', 10.9),
    p(110, 'M35 86Q24 93 12 94M65 86Q76 92 88 94', 11.8),
    p(214, 'M9 22L82 18C38 30 21 85 72 88', kana, accent, 'rotate(-4 50 50)'),
    p(214, 'M71 47L77 57M88 40L94 50', 9.6, accent, 'rotate(-4 50 50)'),
    p(316, 'M8 26Q23 26 35 21C-10 104 92 116 76 19Q82 34 96 45', kana),
    p(416, to, kana),
    p(507, 'M19 23Q43 19 75 23L61 34M18 62C4 88 43 93 81 85', kana),
    p(596, to, kana),
  ]
  const en = [
    p(0, 'M68 24C47 3 10 14 10 49C10 83 46 96 69 74', 16.5),
    p(83, 'M55 35V83M54 57C53 26 9 25 9 59C9 92 51 93 54 62', 15.8),
    p(157, 'M9 35V104M10 57C11 26 55 25 55 59C55 92 13 93 10 62', 15.8),
    p(230, 'M19 17V65Q19 87 40 81M6 36H37', 15.8),
    p(287, 'M8 37V83', 15.8),
    dot(295, 11, 9),
    p(313, 'M56 59C56 92.5 9 92.5 9 59C9 25.5 56 25.5 56 59Z', 15.8),
    p(387, 'M9 35V83M9 56C9 26 52 23 52 55V83', 15.8),
    p(475, 'M7 16H67M37 17V83', 16.5),
    p(558, 'M9 11V83M9 56C9 26 52 23 52 55V83', 15.8),
    p(630, 'M8 37V83', 15.8),
    dot(638, 11, 9),
    p(657, 'M45 39C33 31 10 33 10 46C10 61 45 55 45 71C45 86 20 86 8 78', 14.7),
    p(722, 'M17 11L11 52', 17.6, accent),
    dot(730, 81, 10.2, accent),
  ]
  return `<g stroke-linecap="round" stroke-linejoin="round" fill="none">${(lang === 'ja' ? ja : en).join('')}</g>`
}
function save(path, width, height, body, title) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width * 2}" height="${height * 2}" viewBox="0 0 ${width} ${height}" role="img" aria-label="${title}">${body}</svg>`
  fs.writeFileSync(path + '.svg', svg)
}
fs.mkdirSync('svg', { recursive: true })
for (const [name, palette] of Object.entries(swatches)) {
  save('svg/mark-' + name, 128, 128, mark(palette), '写真でひとこと / Caption This!')
  for (const lang of ['en', 'ja']) {
    const title = lang === 'ja' ? '写真でひとこと' : 'Caption This!'
    const w = lang === 'ja' ? 694 : 761
    const y = lang === 'ja' ? 10 : 9
    const word = letters(palette[4], palette[5], lang, name === 'compact')
    save(
      'svg/' + lang + '-' + name,
      w + 150,
      128,
      mark(palette) + `<g transform="translate(145 ${y})">${word}</g>`,
      title,
    )
    if (['primary', 'reverse'].includes(name))
      save(
        'svg/' + lang + '-type' + (name === 'primary' ? '' : '-dark'),
        w + 6,
        128,
        `<g transform="translate(5 ${y})">${word}</g>`,
        title,
      )
  }
}
