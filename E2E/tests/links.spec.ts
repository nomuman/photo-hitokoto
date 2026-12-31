import { test } from '@e2e-dev/web'
import { expect } from 'e2e'

const languages = ['ja', 'en', 'ko', 'zh-Hans', 'zh-Hant', 'es', 'fr', 'de', 'it', 'pt', 'ar', 'id', 'th', 'vi']

test('Morning and evening open distinct prompts', { platforms: ['web'] }, async ({ app, screen, browser }) => {
  for (const [key, number] of [['0.9', '001'], ['0.18', '002']]) {
    await app.open('/photo/' + key)
    const language = await browser.evaluate(() => navigator.language.split('-')[0])
    await expect(browser.locator('html')).toHaveAttribute('lang', language)
    await expect(browser.locator('html')).toHaveAttribute('dir', language === 'ar' ? 'rtl' : 'ltr')
    await expect(screen.getByRole('heading')).toBeVisible()
    await expect(browser.locator('bdi')).toHaveText('No. ' + number)
    await expect(screen.getByRole('link')).toHaveAttribute('href', 'hitokoto://photo/' + key)
    expect(await browser.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true)
  }
})

test('Unavailable prompts never link to the app', { platforms: ['web'] }, async ({ app, browser }) => {
  for (const key of ['999999.9', '0.12', '00.9']) {
    await app.open('/photo/' + key)
    await expect(browser.locator('a[href^="hitokoto:"]')).toHaveCount(0)
    expect(await browser.evaluate(async () => (await fetch(location.href)).status)).toBe(404)
  }
})

test('Retired links cannot open a group or redirect to another page', { platforms: ['web'] }, async ({ app, browser }) => {
  await app.open('/invite#' + 'abcdef01'.repeat(6))
  await expect(browser.locator('a, script')).toHaveCount(0)
  expect(await browser.evaluate(async () => (await fetch(location.href, { redirect: 'error' })).status)).toBe(404)
})

test('Language selection shows one readable privacy article', { platforms: ['web'] }, async ({ app, browser }) => {
  await app.open('/privacy')
  await browser.locator('summary').tap()
  for (const language of languages) {
    await browser.locator('nav a[lang="' + language + '"]').tap()
    await expect(browser.locator('article:target')).toHaveAttribute('lang', language)
    await expect(browser.locator('article:target h1')).toBeVisible()
    expect(await browser.evaluate(() => ({
      articles: Array.from(document.querySelectorAll('article')).filter(a => a.offsetHeight).map(a => a.id),
      direction: getComputedStyle(document.body).direction,
      overflow: document.documentElement.scrollWidth > innerWidth
    }))).toEqual({ articles: [language], direction: language === 'ar' ? 'rtl' : 'ltr', overflow: false })
  }
})

test('An unregistered browser cannot see reports or controls', { platforms: ['web'] }, async ({ app, browser, screen }) => {
  await app.open('/alerts/')
  await expect(screen.getByRole('status')).toContainText(/運営者専用|للمشرفين فقط/)
  await expect(browser.locator('#review')).toBeHidden()
  await expect(browser.locator('#review')).toHaveText('')
  await expect(screen.getByRole('button')).toHaveCount(0)
})
