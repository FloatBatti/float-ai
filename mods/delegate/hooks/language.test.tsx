import { expect, test } from 'claude-code/testing'

const PANE = {
  plugin: 'delegate',
  surface: 'terminal',
  component: 'Pane',
  requestId: 'delegate',
  props: { title: 'Delegate', isFocused: true, bodyColumns: 60, placement: 'dock', scroll: { offset: 0, bodyRows: 30 }, view: {} },
} as const

// Claude Code's own `language`, the one float-ai's install left, and what the pane then speaks.
const CASES = [
  { claude: undefined, float: 'es', says: 'Qué quieres delegar' },
  { claude: undefined, float: 'en', says: 'What to hand over' },
  { claude: undefined, float: undefined, says: 'What to hand over' },
  { claude: 'spanish', float: 'en', says: 'Qué quieres delegar' },
  { claude: 'Español (Argentina)', float: undefined, says: 'Qué quieres delegar' },
  { claude: 'es-AR', float: undefined, says: 'Qué quieres delegar' },
  { claude: 'english', float: 'es', says: 'What to hand over' },
  { claude: 'Estonian', float: 'es', says: 'What to hand over' },
]

for (const { claude, float, says } of CASES) {
  test(`Claude Code in ${claude ?? 'no language'}, float-ai in ${float ?? 'none'}: ${says}`, async ($, on) => {
    on('settings.read', () => ({ value: claude === undefined ? {} : { language: claude } }) as never)
    on('env.get', (_, e) => ({ value: e.name === 'FLOAT_MODS_LANG' ? float : undefined }))
    const ui = await $.ui.mount(PANE)
    expect(await ui.find({ type: 'Text', text: says })).toBeDefined()
    await ui.unmount()
  })
}

test('what goes wrong is said in Spanish too', async ($, on) => {
  on('settings.read', () => ({ value: { language: 'spanish' } }) as never)
  on('model.fork', () => ({ value: { isAnswered: false, reason: 'api-error', status: 429, error: 'rate_limit' } }) as never)
  const ui = await $.ui.mount(PANE)
  await ui.input({ key: 'task', text: 'que el buscador espere' })
  expect(await ui.find({ type: 'Text', text: /llegaste al límite de uso/ })).toBeDefined()
  expect((await ui.find({ key: 'prepare' }))?.props.label).toBe('Reintentar')
  await ui.unmount()
})
