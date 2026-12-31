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
  for (let step = 1; step < 5; step++) {
    const next = screen.getByTestId(`guide-next-${step}`)
    await expect(next).toHaveAccessibleName('次へ')
    if (step === 4) {
      const example = screen.getByTestId('guide-caption')
      await expect(example).toHaveText('人手不足にもほどがある。')
      const another = screen.getByTestId('guide-example')
      for (const caption of ['散歩って言ったよね？', 'うちの犬、定期持ってた。', '人手不足にもほどがある。']) {
        await another.tap()
        await expect(example).toHaveText(caption)
      }
    }
    await next.tap()
  }
  const start = screen.getByTestId('guide-next-5')
  await expect(start).toHaveAccessibleName('今日のお題を見る')
  await start.tap()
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
  await screen.scrollUntilVisible(screen.getByTestId('write-again'), { direction: 'down' })
  await expect(screen.getByTestId('visibility')).toHaveAccessibleName(/自分だけ/)
  await expect(screen.getByTestId('see-world')).toHaveCount(0)
})

test('Blank and overlong captions cannot be saved until corrected', { platforms: ['ios'] }, async ({ screen }) => {
  await screen.getByTestId('guide-skip').tap()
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
    await screen.scrollTo('bottom')
    await expect.poll(async () => {
      const action = await screen.getByTestId('write-again').boundingBox()
      const tabs = await screen.getByRole('tablist').boundingBox()
      return action && tabs && action.y + action.height <= tabs.y
    }).toBe(true)
  }
  const remove = async (choice: string) => {
    const more = screen.getByTestId('more-record')
    await expect(more).toBeEnabled()
    const deletion = screen.getByTestId('delete-record')
    await expect.poll(async () => {
      if (!await deletion.isVisible()) await more.tap()
      return deletion.isVisible()
    }).toBe(true)
    await expect(deletion).toHaveAccessibleName('ひとことを削除')
    await deletion.tap()
    await expect(screen.getByRole('button', '削除する')).toBeVisible()
    await screen.getByRole('button', choice).tap()
    await expect(screen.getByRole('button', '削除する')).toHaveCount(0)
    await expect(screen.getByRole('button', 'キャンセル')).toHaveCount(0)
  }
  await screen.getByTestId('guide-skip').tap()
  await save('write', 'First answer')
  await save('write-again', 'Second answer')
  await remove('キャンセル')
  await expect(screen.getByTestId('answer')).toHaveText('Second answer')
  const answers = screen.getByTestId('choose-answer')
  await expect(answers).toBeVisible()
  await expect(answers).toHaveAccessibleName('2件')
  await expect(screen.getByTestId('visibility')).toHaveAccessibleName(/自分だけ/)
  await remove('削除する')
  await expect(screen.getByTestId('answer')).toHaveText('First answer')
  await app.restart()
  await expect(screen.getByTestId('answer')).toHaveText('First answer')
  await screen.scrollUntilVisible(screen.getByTestId('write-again'), { direction: 'down' })
  await expect(screen.getByTestId('choose-answer')).toHaveCount(0)
})
