// Finds what Codex is working on now, from the files Codex itself keeps: runs started by Claude and work in the Codex
// app alike. It only reads. `Files` is the part of $.fs it needs, so it also runs outside Claude Code.
import type { Job } from '../types'

export type Files = {
  list: (path: string) => Promise<readonly { name: string }[]>
  read: (path: string, range?: { offset?: number; length?: number }) => Promise<string>
  stat: (path: string) => Promise<{ size: number }>
}

type Thread = {
  path: string
  cwd: string
  /** The main thread's id: its own, or for a helper the one it works for. */
  root: string
  helper: string | null
  via: Job['via']
  isWorking: boolean
  startedAt: number | null
  lastAt: number
  /** How far the file was read. */
  size: number
  project?: string
  task?: string | null
  title?: string | null
}
/** What was found so far, by path, so each look reads only what is new. */
export type Known = Map<string, Thread>

export const QUIET = 10 * 60_000
/** Codex says nothing for so long only when it was cut off: its longest run through codex-handoff takes 90 minutes. */
const GONE = 2 * 3_600_000
const DAY = 86_400_000
const HEAD = 8_192
const TAIL = 262_144
/** The most to read at once. One record, such as a picture, can be longer than TAIL. */
const MOST = 4_000_000
/** Where the first message stands: behind the instructions Codex gets, which can take 200 KB. */
const OPENING = 600_000
const OVERLAP = 2_048

const base = (path: string) => path.replaceAll('\\', '/').replace(/\/+$/, '').split('/').pop() ?? ''
const quiet = <T,>(work: Promise<T>, or: T): Promise<T> => work.catch(() => or)

/** The time inside a Codex id (UUID version 7), or null. */
export const idTime = (id: string): number | null =>
  /^[0-9a-f]{8}-[0-9a-f]{4}-7/i.test(id) ? Number.parseInt(id.replace('-', '').slice(0, 12), 16) : null

/** The first value of a key in a piece of JSON that may be cut short. A quote inside a text is escaped, so it can't match. */
function value(json: string, key: string): string | null {
  const found = new RegExp(`"${key}":("(?:[^"\\\\]|\\\\.)*")`).exec(json)?.[1]
  if (!found) return null
  try {
    return JSON.parse(found) as string
  } catch {
    return null
  }
}

/** What the end of a session file says: the last start or end of a turn in it, that turn's start, the last record. */
export function readTail(text: string): { isWorking: boolean | null; startedAt: number | null; lastAt: number | null } {
  const events = [...text.matchAll(/"type":"event_msg","payload":\{"type":"(task_started|task_complete|turn_aborted)"/g)]
  const last = events.at(-1)
  const isWorking = last ? last[1] === 'task_started' : null
  const turn = [...text.slice(isWorking ? last?.index : 0).matchAll(/"turn_id":"([0-9a-f-]{36})"/g)]
  const id = (isWorking ? turn[0] : turn.at(-1))?.[1]
  const time = Date.parse([...text.matchAll(/^\{"timestamp":"([^"]+)"/gm)].at(-1)?.[1] ?? '')
  return { isWorking, startedAt: id ? idTime(id) : null, lastAt: Number.isFinite(time) ? time : null }
}

/** The first line of the first message, short enough for one line. */
export function readTitle(text: string): string | null {
  const item = /"item":\{"type":"(?:(UserMessage)"|FunctionCallOutput",[^{}]{0,300}?"kind":"delegation")/.exec(text)
  const rest = item ? text.slice(item.index) : ''
  // A chat that another chat of the Codex app opened begins with an order. Who it is for says more than how it starts.
  const order = item && !item[1] ? (/<input>\s*([\s\S]*?)\s*(?:<\/input>|$)/.exec(value(rest, 'output') ?? '')?.[1] ?? null) : null
  const message = order === null ? (item?.[1] ? value(rest, 'text') : null) : (/\bYou are (?:the |an? )?([^.\n]{3,80})/.exec(order)?.[1] ?? order)
  const line = message?.split('\n').map(one => one.replace(/^[#>*\s-]+/, '').replace(/[\\\s]+$/, '')).find(Boolean)
  return !line ? null : line.length > 90 ? `${line.slice(0, 89).trimEnd()}…` : line
}

async function open(files: Files, path: string, id: string): Promise<Thread | null> {
  const head = (await files.read(path, { offset: 0, length: HEAD })).split('"base_instructions"')[0] ?? ''
  const cwd = value(head, 'cwd')
  if (cwd === null) return null
  const agent = value(head, 'agent_path')
  const helper = value(head, 'parent_thread_id') === null ? null : base(agent ?? '') || value(head, 'agent_nickname') || '?'
  const via = /desktop/i.test(value(head, 'originator') ?? '') ? 'app' : /[\\/]codex-handoff[\\/]worktrees[\\/]/.test(cwd) ? 'handoff' : 'other'
  const root = helper === null ? id : (value(head, 'session_id') ?? value(head, 'parent_thread_id') ?? id)
  return { path, cwd, root, helper, via, isWorking: false, startedAt: null, lastAt: 0, size: 0 }
}

async function look(files: Files, one: Thread, time: number): Promise<void> {
  const { size } = await files.stat(one.path)
  if (size === one.size) return
  const seen = size < one.size ? 0 : one.size
  let from = 0
  let now = { isWorking: null, startedAt: null, lastAt: null } as ReturnType<typeof readTail>
  for (const most of [TAIL, MOST]) {
    from = Math.max(0, seen - OVERLAP, size - most)
    now = readTail(await files.read(one.path, { offset: from, length: size - from }))
    if (now.lastAt !== null) break
  }
  // No start and no end in a part that was cut off in front: the turn began before it and goes on.
  const isCut = from > seen
  one.isWorking = now.isWorking ?? (isCut || one.isWorking)
  if (now.startedAt !== null && (now.isWorking || isCut || one.startedAt === null)) one.startedAt = now.startedAt
  one.lastAt = now.lastAt ?? time
  one.size = size
}

/** The project's name, and the worktree's when the work is done in one. */
async function place(files: Files, one: Thread): Promise<void> {
  if (one.project !== undefined) return
  const git = await quiet(files.read(`${one.cwd.replaceAll('\\', '/')}/.git`, { offset: 0, length: 2_000 }), '')
  const repo = /^gitdir:\s*(.+?)[\\/]\.git[\\/]worktrees[\\/]/m.exec(git)?.[1]
  one.project = base(repo ?? one.cwd) || one.cwd
  one.task = repo ? base(one.cwd) : null
}

async function name(files: Files, one: Thread): Promise<void> {
  // Read once; again only while the message may not be there yet.
  if (one.title === undefined || (one.title === null && one.size < OPENING)) one.title = readTitle(await quiet(files.read(one.path, { offset: 0, length: OPENING }), ''))
}

/** The session files that may be at work in one Codex folder, by thread id. */
async function candidates(files: Files, home: string, now: number, known: Known): Promise<Map<string, string>> {
  const found = new Map<string, string>()
  const days = new Map<string, Promise<readonly { name: string }[]>>()
  const day = (time: number) => {
    const path = `${home}/sessions/${new Date(time).toISOString().slice(0, 10).replaceAll('-', '/')}`
    const list = days.get(path) ?? quiet(files.list(path), [])
    days.set(path, list)
    return list.then(all => all.map(file => ({ name: file.name, path: `${path}/${file.name}` })))
  }
  const locks = await quiet(files.list(`${home}/thread-writer-locks`), null as readonly { name: string }[] | null)
  if (locks === null) {
    // A Codex without this folder: the newest sessions. The folder's date is the user's, which can be tomorrow in UTC.
    const all = (await Promise.all([1, 0, -1].map(n => day(now + n * DAY)))).flat()
    for (const file of all.sort((a, b) => (a.name < b.name ? 1 : -1)).slice(0, 40)) {
      const id = /([0-9a-f-]{36})\.jsonl$/.exec(file.name)?.[1]
      if (id) found.set(id, file.path)
    }
    return found
  }
  // Codex holds one lock per open thread. In its app a lock stays while the thread waits, so the session decides.
  const paths = new Map([...known.values()].filter(one => one.path.startsWith(`${home}/`)).map(one => [one.path.slice(-42, -6), one.path]))
  for (const { name: file } of locks) {
    const id = /^([0-9a-f-]{36})\.lock$/.exec(file)?.[1]
    const time = id ? idTime(id) : null
    if (!id || time === null) continue
    let path = paths.get(id)
    for (const n of [0, 1, -1]) path ??= (await day(time + n * DAY)).find(one => one.name.endsWith(`-${id}.jsonl`))?.path
    if (path) found.set(id, path)
  }
  return found
}

/** Everything Codex works on now, newest first. A helper counts with the thread it works for. */
export async function findJobs(files: Files, homes: readonly string[], now: number, known: Known): Promise<Job[]> {
  const threads = new Map<string, Thread>()
  for (const home of homes)
    for (const [id, path] of await candidates(files, home, now, known)) {
      try {
        const one = known.get(path) ?? (await open(files, path, id))
        if (!one) continue
        known.set(path, one)
        await look(files, one, now)
        threads.set(id, one)
      } catch {
        // Gone or not readable at this moment: the next look tries again.
      }
    }
  const groups = new Map<string, Thread[]>()
  for (const one of threads.values())
    if (one.isWorking && now - one.lastAt < GONE) groups.set(one.root, [...(groups.get(one.root) ?? []), one])
  const jobs: Job[] = []
  for (const [root, working] of groups) {
    const main = threads.get(root)
    const lead = main ?? working[0]
    if (!lead) continue
    await place(files, lead)
    if (main) await name(files, main)
    // The main thread's own turn says since when. Without one at work, the helper that began first.
    const own = working.find(one => one.helper === null)
    const starts = (own ? [own] : working).map(one => one.startedAt ?? one.lastAt)
    jobs.push({
      id: root,
      project: lead.project ?? '',
      task: lead.task ?? null,
      title: main?.title ?? null,
      via: lead.via,
      startedAt: Math.min(...starts),
      lastAt: Math.max(...working.map(one => one.lastAt)),
      helpers: working.flatMap(one => (one.helper === null ? [] : [one.helper])).sort(),
    })
  }
  return jobs.sort((a, b) => b.startedAt - a.startedAt)
}
