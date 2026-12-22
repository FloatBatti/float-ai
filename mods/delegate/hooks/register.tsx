import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { DelegateReach, DelegateStep } from '../types'
import { texts } from './texts'

const PANE = 'delegate'

const step = atom({ plugin: 'delegate', key: 'step' } as const, 'ask' as DelegateStep)
const reach = atom({ plugin: 'delegate', key: 'reach' } as const, 'write' as DelegateReach)
const task = atom({ plugin: 'delegate', key: 'task' } as const, '')
const order = atom({ plugin: 'delegate', key: 'order' } as const, '')
const note = atom({ plugin: 'delegate', key: 'note' } as const, '')

const RULES = `You write an order for another AI coding agent (Codex, Copilot or any other) that will do a task the person hands over.
That agent sees only this order: nothing of the conversation, no memory of it. It works in the same repository.
- Write in the language of the task (Spanish stays Spanish), the headings too.
- Sections, each a heading line and then its text, in this order: Goal; What is already known; Where to look; Limits; Done when. Leave out one you have nothing true to put in.
- Goal: the task in one or two sentences, with the concrete names its vague words ("this", "lo de antes") point to.
- What is already known: only the facts, causes and decisions of the conversation this task needs, each one stated so that it stands alone.
- Where to look: file paths relative to the repository, and commands to run, only ones the conversation names.
- Done when: how to check it, from the task and the conversation. Invent no requirement.
- Never write a password, key, token or other secret, even if the conversation holds one: say which one is needed and that the person has it.
- Do not do the task or answer it.
Reply with the order alone: no preamble, no code fence around it.`

const LIMITS: Record<DelegateReach, string> = {
  write: 'It may change files. It must not commit or push. Say so under Limits.',
  read: 'It must not change any file: it answers with what it finds and what it proposes. Say so under Limits.',
}

type Written = { text: string } | { error: string }

// The order for $what. The session's own transcript first, for what is already known; before
// the first turn ends (or during one) there is none, and a small model works from the task alone.
async function write($: EngineInterface, what: string, may: DelegateReach, signal: AbortSignal): Promise<Written> {
  const t = await texts($)
  const ask = `${LIMITS[may]}\n\nThe task:\n<task>\n${what}\n</task>`
  let reply = await $.model.fork({ prompt: `${RULES}\n\n${ask}`, effort: 'low' })
  if (!reply.isAnswered && reply.reason === 'nothing-to-fork') {
    reply = await $.model.complete({ model: 'haiku', system: RULES, prompt: ask, maxTokens: 2048 }, { signal })
  }
  if (!reply.isAnswered) {
    const why = reply.reason !== 'api-error' ? reply.reason
      : reply.status === null ? t.noResponse
      : reply.error === 'rate_limit' ? t.rateLimit
      : reply.error === 'authentication_failed' ? t.login
      : reply.error
    return { error: t.failed(why) }
  }
  const text = reply.text.trim()
  return text === '' ? { error: t.failed(t.nothingBack) } : { text }
}

// Each order gets a number; Cancel or a newer one makes an older reply stale.
let run = 0
let stop = new AbortController()
// What the fields hold as the person types. The state takes it on a press: a write per
// letter would redraw the field under their hands.
let typedTask: string | null = null
let typedOrder: string | null = null

async function go($: EngineInterface, to: DelegateStep, say = '') {
  await update($, step, () => to)
  await update($, note, () => say)
}

async function prepare($: EngineInterface) {
  const what = (typedTask ?? (await read($, task))).trim()
  if (what === '') {
    await go($, 'ask', (await texts($)).empty)
    return
  }
  const mine = ++run
  stop = new AbortController()
  await update($, task, () => what)
  await go($, 'writing')
  const result = await write($, what, await read($, reach), stop.signal)
  if (mine !== run) return
  if ('error' in result) {
    await go($, 'failed', result.error)
    return
  }
  typedOrder = null
  await update($, order, () => result.text)
  await go($, 'ready')
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: 'delegate',
      description: (await texts($)).command,
    })
    // An order that was being written when the mod stopped has nobody waiting for it.
    if ((await read($, step)) === 'writing') await go($, 'ask')
    return next(e)
  })

  on('command.run', { command: 'delegate' }, async ($, e) => {
    const what = e.args.trim()
    const t = await texts($)
    const { isPlaced } = await $.ui.open({ id: PANE, title: t.title })
    if (what === '') {
      return { text: isPlaced ? t.opened : t.typeTask, isTextDisplayOnly: true }
    }
    typedTask = what
    if (isPlaced) {
      void prepare($)
      return { text: t.onItsWay, isTextDisplayOnly: true }
    }
    // Nowhere to draw a pane: the order is the answer.
    await prepare($)
    const isReady = (await read($, step)) === 'ready'
    return { text: isReady ? await read($, order) : await read($, note), isTextDisplayOnly: true }
  })

  // One button above the prompt box; it says how the order is going while the pane is closed.
  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    if (e.props.hasSurvey) return next(e)
    const { Button } = $.ui.resolve(e)
    const at = await read($, step)
    const t = await texts($)
    const label = at === 'writing' ? t.buttonWriting : at === 'ready' ? t.buttonReady : t.button
    return <Button key="delegate" label={label} onPress={() => $.ui.open({ id: PANE, title: t.title, focus: true })} />
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Button, Input, Select, Text } = $.ui.resolve(e)
    const at = await read($, step)
    const say = await read($, note)
    const t = await texts($)

    if (at === 'writing') {
      return (
        <Box flexDirection="column" gap={1}>
          <Text>{t.writing}</Text>
          <Box>
            <Button
              key="cancel"
              label={t.cancel}
              onPress={async () => {
                run++
                stop.abort()
                await go($, 'ask')
              }}
            />
          </Box>
        </Box>
      )
    }

    if (at === 'ready') {
      const text = typedOrder ?? (await read($, order))
      return (
        <Box flexDirection="column" gap={1}>
          <Text>{t.ready}</Text>
          <Input
            key="order"
            // The pane's rows less the lines around the field, so the buttons stay in sight.
            rows={Math.min(24, Math.max(5, e.props.scroll.bodyRows - 10))}
            value={text}
            submitLabel={t.keep}
            onInput={value => {
              typedOrder = value
            }}
            onSubmit={value => {
              typedOrder = value
            }}
          />
          <Box flexDirection="row" flexWrap="wrap" gap={1}>
            <Button
              key="copy"
              label={t.copy}
              variant="primary"
              onPress={async press => {
                const now = typedOrder ?? (await read($, order))
                await update($, order, () => now)
                const { isCopied } = await $.ui.copy({ text: now, surface: press.surface })
                await go($, 'ready', isCopied ? t.copied : t.notCopied)
              }}
            />
            <Button
              key="back"
              label={t.changeTask}
              onPress={() => go($, 'ask')}
            />
            <Button
              key="new"
              label={t.newOne}
              onPress={async () => {
                typedTask = ''
                await update($, task, () => '')
                await go($, 'ask')
              }}
            />
          </Box>
          {say !== '' && <Text dimColor>{say}</Text>}
        </Box>
      )
    }

    const what = typedTask ?? (await read($, task))
    return (
      <Box flexDirection="column" gap={1}>
        <Text bold>{t.what}</Text>
        <Input
          key="task"
          rows={3}
          value={what}
          placeholder={t.placeholder}
          submitLabel={t.enter}
          autoFocus
          onInput={value => {
            typedTask = value
          }}
          onSubmit={value => {
            typedTask = value
            void prepare($)
          }}
        />
        <Select
          key="reach"
          label={t.reach}
          value={await read($, reach)}
          options={[
            { value: 'write', label: t.mayWrite },
            { value: 'read', label: t.mayRead },
          ]}
          onSelect={value => {
            void update($, reach, () => (value === 'read' ? 'read' : 'write') as DelegateReach)
          }}
        />
        <Box>
          <Button key="prepare" label={at === 'failed' ? t.tryAgain : t.write} variant="primary" onPress={() => prepare($)} />
        </Box>
        {say !== '' && <Text color="yellow">{say}</Text>}
      </Box>
    )
  })
}
