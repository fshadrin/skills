// What the control panel (hooks/panel.tsx) keeps for the session.
export type Lang = 'en' | 'ko'

export type UsageWindow = {
  minutes: number
  used: number
  gone: number | null
  resets: number | null
  isOld: boolean
}

export type AccountUsage = {
  account: 'main' | 'backup'
  step: string
  at: number | null
  hasCredits: boolean
  hasRoom: boolean
  windows: UsageWindow[]
}

export type Running = { task: string; name: string; mode: string; since: number }

export type Usage = {
  checkedAt: number
  zone: number
  account: 'main' | 'backup'
  backup: string
  first: 'main' | 'backup'
  isChosen: boolean
  isOtherFree: boolean
  accounts: AccountUsage[]
  running: Running[]
}

export type Run = { at: number; task: string; name: string; mode: string; minutes: string; result: string }

export type Records = {
  plans: Record<string, string>
  stopped: string | null
  runs: Run[]
  lastRun: string
  week: { runs: number; tokens: number; reviews: number; found: number; confirmed: number }
}

export type Panel = {
  isOpen: boolean
  lang: Lang
  isEverywhere: boolean
  isChecking: boolean
  isConfirming: boolean
  problem: string | null
  note: string | null
  records: Records | null
  usage: Usage | null
}

export type Chat = { budget?: string; lead?: string; tell: string[] }

declare module 'claude-code' {
  interface PluginState {
    'codex-handoff': { panel: Shaped<Panel>; chat: Shaped<Chat> }
  }
}
