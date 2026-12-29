const fs = require('node:fs')
const path = require('node:path')
const sharp = require('sharp')
require('./Lettering.cjs')

const destination = process.argv[2] || 'BrandAssets'

async function exportBrand() {
  fs.mkdirSync(destination, { recursive: true })
  const frames = Array.from({ length: 20 }, (_, index) => ({
    input: path.join('frames', String(index).padStart(2, '0') + '.png'),
    left: (index % 5) * 320,
    top: Math.floor(index / 5) * 320,
  }))
  await sharp({ create: { width: 1600, height: 1280, channels: 3, background: '#ffffff' } })
    .composite(frames)
    .jpeg({ quality: 94, chromaSubsampling: '4:4:4' })
    .toFile(path.join(destination, 'LaunchFrames.jpg'))
  for (const lang of ['ja', 'en']) {
    const suffix = lang.toUpperCase()
    for (const [key, name, width] of [
      ['type', 'Wordmark' + suffix, 864],
      ['type-dark', 'Wordmark' + suffix + 'Dark', 864],
      ['compact', 'ShareLogo' + suffix, 358],
    ]) {
      await sharp('svg/' + lang + '-' + key + '.svg', { density: 220 })
        .resize(width)
        .png({ compressionLevel: 9 })
        .toFile(path.join(destination, name + '.png'))
    }
  }
}
exportBrand().catch((error) => {
  console.error(error)
  process.exitCode = 1
})
