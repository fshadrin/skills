// Reads what the script prints and the files it keeps. Nothing here touches the computer: text in, values out.
import type { AccountUsage, Records, Run, Usage } from '../types'

export const BUDGETS = ['Codex-first', 'Claude-first', 'Best value', 'Two lanes', 'Max quality'] as const
export const LEADS = ['Auto', 'Supervisor', 'Planner', 'Lead'] as const

const num = (text: string | undefined): number | null =>
  text === undefined || text.trim() === '' || !Number.isFinite(Number(text)) ? null : Number(text)

/** The lines of `cx.sh panel`. Null when they are cut short. */
export function parseUsage(text: string, now: number): Usage | null {
  const usage: Usage = { checkedAt: now, zone: 0, account: 'main', backup: 'none', first: 'main', isChosen: false, isOtherFree: false, accounts: [], running: [] }
  let isWhole = false
  for (const line of text.split(/\r?\n/)) {
    const [kind, ...f] = line.split('\t')
    if (kind === 'tz') {
      const m = /^([+-])(\d\d)(\d\d)$/.exec(f[0] ?? '')
      if (m) usage.zone = (m[1] === '-' ? -1 : 1) * (Number(m[2]) * 60 + Number(m[3]))
    } else if (kind === 'account') {
      usage.account = f[0] === 'backup' ? 'backup' : 'main'
      usage.backup = f[1] || 'none'
      usage.first = f[2] === 'backup' ? 'backup' : 'main'
      usage.isChosen = f[3] === 'chosen'
      usage.isOtherFree = f[4] === 'yes'
    } else if (kind === 'usage') {
      const one: AccountUsage = {
        account: f[0] === 'backup' ? 'backup' : 'main',
        step: f[1] || 'unknown',
        at: num(f[2]),
        hasCredits: f[3] === 'yes',
        hasRoom: f[4] !== 'no',
        windows: [],
      }
      usage.accounts.push(one)
    } else if (kind === 'window') {
      const used = num(f[2])
      const one = usage.accounts.find(a => a.account === f[0])
      if (one && used !== null)
        one.windows.push({ minutes: num(f[1]) ?? 0, used, gone: num(f[3]), resets: num(f[4]), isOld: f[5] === 'old' })
    } else if (kind === 'running') {
      usage.running.push({ task: f[0] ?? '', name: f[1] ?? '', mode: f[2] ?? '', since: num(f[3]) ?? 0 })
    } else if (kind === 'end') isWhole = true
  }
  return isWhole ? usage : null
}

/** plans.md: `key: value` lines, the first of each key. */
export function parsePlans(text: string): Record<string, string> {
  const plans: Record<string, string> = {}
  for (const line of text.split(/\r?\n/)) {
    const m = /^\s*([a-z_]+)\s*:\s*(.*?)\s*$/i.exec(line)
    if (m?.[1] && m[2] && !(m[1].toLowerCase() in plans)) plans[m[1].toLowerCase()] = m[2]
  }
  return plans
}

/** The rows of a log by their column names, so a log with more or fewer columns still reads. */
export function rows(text: string): Record<string, string>[] {
  const [head, ...rest] = text.split(/\r?\n/).filter(line => line !== '')
  const names = (head ?? '').split(',')
  return rest.map(line => {
    const cells = line.split(',')
    return Object.fromEntries(names.map((name, i) => [name, cells[i] ?? '']))
  })
}

export function readRecords(
  files: { plans: string; runs: string; reviews: string; stopped: string | null },
  now: number,
): Records {
  const since = now - 7 * 86_400_000
  const time = (row: Record<string, string>) => Date.parse(row.date ?? '')
  const runs = rows(files.runs).filter(row => Number.isFinite(time(row)))
  const recent = runs.filter(row => time(row) >= since)
  const reviews = rows(files.reviews).filter(row => time(row) >= since)
  const sum = (list: Record<string, string>[], key: string) =>
    list.reduce((total, row) => total + (num(row[key]) ?? 0), 0)
  const last = runs.slice(-5).reverse().map((row): Run => ({
    at: time(row),
    task: row.task ?? '',
    name: row.run ?? '',
    mode: row.mode ?? '',
    minutes: row.minutes ?? '',
    result: row.result ?? '',
  }))
  return {
    plans: parsePlans(files.plans),
    stopped:
      files.stopped === null ? null : (/^Why: (.*)$/m.exec(files.stopped.replaceAll('\r', ''))?.[1] ?? ''),
    runs: last,
    lastRun: last[0] ? `${last[0].at}/${last[0].task}/${last[0].name}` : '',
    week: {
      runs: recent.length,
      tokens: sum(recent, 'tokens'),
      reviews: reviews.length,
      found: sum(reviews, 'found'),
      confirmed: sum(reviews, 'confirmed'),
    },
  }
}

/** The saved spelling of a mode, whatever its capitals in plans.md. */
export const known = (list: readonly string[], value: string | undefined): string | undefined =>
  list.find(one => one.toLowerCase() === value?.toLowerCase())

/** Git's own bash from `git --exec-path`. On Windows a plain `bash` can be the one of WSL, which has other files. */
export function gitBash(execPath: string): string | null {
  const m = /^(.*?)\/(?:mingw(?:32|64)|ucrt64|clang(?:32|64|arm64)|usr)\/libexec\/git-core\/?$/.exec(execPath.trim().replaceAll('\\', '/'))
  return m?.[1] ? `${m[1]}/bin/bash.exe` : null
}

/** A Git Bash path (/d/x) as Windows spells it. */
export const native = (path: string): string => path.replace(/^\/([a-zA-Z])\//, '$1:/').replaceAll('\\', '/')
