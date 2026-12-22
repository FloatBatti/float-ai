export type DelegateStep = 'ask' | 'writing' | 'ready' | 'failed'

// What the other agent may do: change files, or only look and answer.
export type DelegateReach = 'write' | 'read'

declare module 'claude-code' {
  interface PluginState {
    delegate: {
      step: DelegateStep
      reach: DelegateReach
      task: string
      order: string
      // The last thing to tell the person: why it failed, or whether the copy took.
      note: string
    }
  }
}
