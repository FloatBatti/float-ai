import { expect, test } from 'claude-code/testing'

const BAND = {
  plugin: 'prompt-polish',
  surface: 'terminal',
  component: 'AbovePrompt',
  props: { hasSurvey: false, isCollapsed: false, isWorking: false, maxRows: 10, bodyColumns: 80 } as never,
} as const

for (const { language, button, notice } of [
  { language: 'es', button: '✦ Mejorar pedido', notice: /nada que mejorar/ },
  { language: 'en', button: '✦ Refine prompt', notice: /Nothing to refine/ },
]) {
  test(`speaks the language of float-ai's menus: ${language}`, async ($, on) => {
    on('settings.read', () => ({ value: {} }) as never)
    on('env.get', (_, e) => ({ value: e.name === 'FLOAT_MODS_LANG' ? language : undefined }))
    on('prompt.read', () => ({ value: { text: '', cursor: 0 } }) as never)
    const ui = await $.ui.mount(BAND)
    expect((await ui.find({ key: 'refine' }))?.props.label).toBe(button)
    await ui.press({ key: 'refine' })
    expect(await ui.find({ type: 'Text', text: notice })).toBeDefined()
    await ui.unmount()
  })
}
