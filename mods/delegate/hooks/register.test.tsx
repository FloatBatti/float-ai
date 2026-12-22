import { expect, test } from 'claude-code/testing'

const SURFACES = ['terminal', 'desktop'] as const
const TASK = 'make the search box wait until I stop typing'
const ORDER = 'Goal\nSearchBox.tsx waits until typing stops.\n\nLimits\nDo not commit.'

const pane = (surface: (typeof SURFACES)[number]) =>
  ({
    plugin: 'delegate',
    surface,
    component: 'Pane',
    requestId: 'delegate',
    props: { title: 'Delegate', isFocused: true, bodyColumns: 60, placement: 'dock', scroll: { offset: 0, bodyRows: 30 }, view: {} },
  }) as const

const answered = (text: string) => ({ value: { isAnswered: true, text, usage: { input_tokens: 1, output_tokens: 1 } } }) as never

for (const surface of SURFACES) {
  test(`${surface}: writes the order from the conversation, and copies it as the person left it`, async ($, on) => {
    const asked: string[] = []
    const copied: string[] = []
    on('model.fork', (_, e) => {
      asked.push(e.prompt)
      return answered(ORDER)
    })
    on('ui.copy', (_, e) => {
      copied.push(e.text)
      return { value: { isCopied: true } } as never
    })
    const ui = await $.ui.mount(pane(surface))
    await ui.input({ key: 'task', text: TASK, kind: 'change' })
    await ui.select({ key: 'reach', value: 'read' })
    await ui.press({ key: 'prepare' })
    expect(asked.length).toBe(1)
    expect(asked[0]).toContain(TASK)
    expect(asked[0]).toContain('must not change any file')
    await ui.press({ key: 'copy' })
    await ui.input({ key: 'order', text: `${ORDER}\nNo new dependencies.`, kind: 'change' })
    await ui.press({ key: 'copy' })
    expect(copied).toEqual([ORDER, `${ORDER}\nNo new dependencies.`])
    expect(await ui.find({ type: 'Text', text: /Copied/ })).toBeDefined()
    await ui.unmount()
  })

  test(`${surface}: an empty task asks nothing of the model`, async ($, on) => {
    let asked = 0
    on('model.fork', () => {
      asked++
      return answered(ORDER)
    })
    const ui = await $.ui.mount(pane(surface))
    await ui.press({ key: 'prepare' })
    expect(asked).toBe(0)
    expect(await ui.find({ type: 'Text', text: /one sentence is enough/ })).toBeDefined()
    await ui.unmount()
  })

  test(`${surface}: with no conversation yet, a small model works from the task alone`, async ($, on) => {
    const models: string[] = []
    on('model.fork', () => ({ value: { isAnswered: false, reason: 'nothing-to-fork' } }) as never)
    on('model.complete', (_, e) => {
      models.push(e.model)
      return answered(ORDER)
    })
    const ui = await $.ui.mount(pane(surface))
    await ui.input({ key: 'task', text: TASK, kind: 'change' })
    await ui.press({ key: 'prepare' })
    expect(models).toEqual(['haiku'])
    expect(await ui.find({ key: 'copy' })).toBeDefined()
    await ui.unmount()
  })

  test(`${surface}: says why it failed and keeps the task`, async ($, on) => {
    on('model.fork', () => ({ value: { isAnswered: false, reason: 'api-error', status: 429, error: 'rate_limit' } }) as never)
    const ui = await $.ui.mount(pane(surface))
    await ui.input({ key: 'task', text: TASK, kind: 'change' })
    await ui.press({ key: 'prepare' })
    expect(await ui.find({ type: 'Text', text: /usage limit/ })).toBeDefined()
    expect((await ui.find({ key: 'task' }))?.props.value).toBe(TASK)
    await ui.unmount()
  })
  test(`${surface}: a reply that comes after Cancel changes nothing`, async ($, on) => {
    let reply = (_: never) => {}
    on('model.fork', () => new Promise<never>(resolve => { reply = resolve }))
    const ui = await $.ui.mount(pane(surface))
    // Enter in the field writes the order too.
    await ui.input({ key: 'task', text: TASK })
    await ui.press({ key: 'cancel' })
    reply(answered(ORDER))
    // Let everything that waited for the reply run.
    for (let i = 0; i < 50; i++) await Promise.resolve()
    expect(await ui.find({ key: 'copy' })).toBeUndefined()
    expect((await ui.find({ key: 'task' }))?.props.value).toBe(TASK)
    await ui.unmount()
  })

  test(`${surface}: says so when the copy does not take`, async ($, on) => {
    on('model.fork', () => answered(ORDER))
    on('ui.copy', () => ({ value: { isCopied: false } }) as never)
    const ui = await $.ui.mount(pane(surface))
    await ui.input({ key: 'task', text: TASK, kind: 'change' })
    await ui.press({ key: 'prepare' })
    await ui.press({ key: 'copy' })
    expect(await ui.find({ type: 'Text', text: /could not be copied/ })).toBeDefined()
    await ui.unmount()
  })
}

test('/delegate <task> answers with the order where no pane can be drawn', async ($, on) => {
  on('ui.open', () => ({ value: { isPlaced: false } }) as never)
  on('model.fork', () => answered(ORDER))
  const command = ($ as unknown as { command: { run: (e: unknown) => Promise<{ text: string }> } }).command
  expect((await command.run({ command: 'delegate', args: TASK })).text).toBe(ORDER)
})
