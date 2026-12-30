import type { E2EConfig } from 'e2e'
import { web } from '@e2e-dev/web'
import { mobile } from '@e2e-dev/mobile'

const url = process.env.HITOKOTO_BASE ?? 'http://127.0.0.1:8797'
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(url)) throw new Error('Use a local Hitokoto Worker')

const device = process.env.HITOKOTO_SIMULATOR ?? 'Hitokoto-Preview-E2E'
if (!/^Hitokoto-Preview-E2E(-[a-zA-Z0-9]+)?$/.test(device)) throw new Error('Use a dedicated E2E simulator')

export default {
  tests: 'tests/**/*.spec.ts',
  workers: 1,
  retries: 0,
  launchTimeout: 300_000,
  timeout: 360_000,
  actionTimeout: 65_000,
  assertionTimeout: 30_000,
  targets: [
    {
      name: 'webkit',
      engine: web({ browser: 'webkit', locale: 'ja-JP', viewport: { width: 375, height: 667 } }),
      app: { url }
    },
    {
      name: 'chromium',
      engine: web({ locale: 'ar', viewport: { width: 320, height: 640 } }),
      app: { url }
    },
    {
      engine: mobile({ platform: 'ios', device, transition: 1800 }),
      app: {
        bundleId: 'jp.nomuman.photo-hitokoto',
        launchArguments: ['-AppleLanguages', '(ja)', '-AppleLocale', 'ja_JP']
      }
    }
  ]
} satisfies E2EConfig
