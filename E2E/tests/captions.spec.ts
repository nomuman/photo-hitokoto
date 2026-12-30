import { test } from '@e2e-dev/mobile'
import { expect } from 'e2e'

test.beforeEach(async ({ app, screen }) => {
  await app.clearState()
  const cancel = screen.getByRole('button', /^(キャンセル|Cancel)$/)
  if (await cancel.isVisible()) await cancel.tap()
})

test('Shared draft reopens privately after relaunch', { platforms: ['ios'] }, async ({ app, device, screen }) => {
  const openPrompt = async () => {
    const confirm = screen.getByRole('button', /^(開く|Open)$/)
    const photo = screen.getByTestId('photo-0.9')
    await device.openLink('hitokoto://photo/0.9')
    await expect.poll(async () => await confirm.isVisible() || await photo.isVisible()).toBe(true)
    if (await confirm.isVisible()) await confirm.tap()
    await expect(photo).toBeVisible()
  }
  await expect(screen.getByTestId('settings')).toBeVisible()
  await openPrompt()
  const write = screen.getByTestId('write')
  const caption = screen.getByTestId('caption')
  const send = screen.getByTestId('send')
  const line = 'Tomorrow is a good day'
  await write.tap()
  await caption.fill(line)
  await expect(caption).toHaveValue(line)
  await screen.getByTestId('audience').tap()
  await screen.getByText('同じお題の投稿者').tap()
  await expect(send).toHaveAccessibleName('公開する')
  await screen.getByRole('button', '閉じる').tap()
  await expect(screen.getByText(line)).toBeVisible()
  await app.restart()
  await expect(screen.getByTestId('settings')).toBeVisible()
  await openPrompt()
  await expect(screen.getByText(line)).toBeVisible()
  await write.tap()
  await expect(caption).toHaveValue(line)
  await expect(send).toHaveAccessibleName('自分だけに保存')
  await send.tap()
  await expect(screen.getByTestId('answer')).toHaveText(line)
  await expect(screen.getByTestId('visibility')).toHaveAccessibleName(/自分だけ/)
  await expect(screen.getByTestId('see-world')).toHaveCount(0)
})

test('Blank and overlong captions cannot be saved until corrected', { platforms: ['ios'] }, async ({ screen }) => {
  await screen.getByTestId('write').tap()
  const caption = screen.getByTestId('caption')
  const send = screen.getByTestId('send')
  await caption.fill('   ')
  await expect(send).toBeDisabled()
  const limit = 'abcde'.repeat(12)
  await caption.fill(limit + 'a')
  await expect(send).toBeDisabled()
  await expect(screen.getByTestId('excess-characters')).toHaveText('あと1文字減らしてください')
  await caption.fill(limit)
  await expect(screen.getByTestId('excess-characters')).toHaveCount(0)
  await expect(send).toBeEnabled()
  await send.tap()
  await expect(screen.getByTestId('answer')).toHaveText(limit)
})

test('Cancel then delete the second answer without losing the first', { platforms: ['ios'] }, async ({ app, screen }) => {
  const save = async (button: string, line: string) => {
    await screen.getByTestId(button).tap()
    await screen.getByTestId('caption').fill(line)
    const send = screen.getByTestId('send')
    await expect(send).toHaveAccessibleName('自分だけに保存')
    await send.tap()
    await expect(screen.getByTestId('answer')).toHaveText(line)
  }
  const remove = async (choice: string) => {
    await screen.getByTestId('more-record').tap()
    await screen.getByText('ひとことを削除').tap()
    await expect(screen.getByRole('button', '削除する')).toBeVisible()
    await screen.getByRole('button', choice).tap()
    await expect(screen.getByRole('button', '削除する')).toHaveCount(0)
  }
  await save('write', 'First answer')
  await save('write-again', 'Second answer')
  await remove('キャンセル')
  await expect(screen.getByTestId('answer')).toHaveText('Second answer')
  await expect(screen.getByTestId('choose-answer')).toBeVisible()
  await remove('削除する')
  await expect(screen.getByTestId('answer')).toHaveText('First answer')
  await app.restart()
  await expect(screen.getByTestId('answer')).toHaveText('First answer')
  await expect(screen.getByTestId('choose-answer')).toHaveCount(0)
})
