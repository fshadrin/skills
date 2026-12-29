// The control panel, on every surface that can draw it. Run: claude plugin test plugins/codex-handoff
import type { On } from 'claude-code'
import { expect, mock, test } from 'claude-code/testing'
import type { Engine } from 'claude-code/testing'

import { gitBash, native, parseUsage, readRecords } from '../hooks/panel-data'
import { findJobs, idTime, readTitle } from '../hooks/panel-running'
import type { Files, Known } from '../hooks/panel-running'
import { when, words } from '../hooks/panel-words'

const NOW = Date.UTC(2030, 0, 10, 12, 0)
const HOME = '/home/someone/codex-handoff'
const HEAD =
  'date,task,run,mode,effort,model,minutes,exit,finished,result,week_before,week_after,5h_before,5h_after,tighter,budget,lead,session,tokens,claude,account'
const FILES: Record<string, string> = {
  'plans.md':
    'claude_plan: Max\nclaude_model: Opus\nchatgpt_plan: Plus\ncodex_reports: plus\ntighter: codex\nbudget: Claude-first\nlead: Planner\ncodex_out: carry-on\n',
  'runs-log.csv': `${HEAD}
2030-01-01T09:00:00Z,old-task,build,build,high,m,5,0,yes,ok,1%,2%,,,codex,Best value,Auto,s,1000,Opus,main
2030-01-10T09:00:00Z,login-page,review-1,read,xhigh,m,12,0,yes,ok,40%,41%,,,codex,Best value,Auto,s,2000000,Opus,main
2030-01-10T11:00:00Z,search-box,build,build,high,m,31,1,no,failed,41%,42%,,,codex,Best value,Auto,s,3000000,Opus,main
`,
  'review-results.csv': 'date,task,run,effort,tokens,found,confirmed\n2030-01-10T09:12:00Z,login-page,review-1,xhigh,2000000,4,3\n',
}
const at = (ms: number) => Math.floor(ms / 1000)
const ONE = [
  'tz\t+0900',
  'account\tmain\tnone',
  `usage\tmain\t1\t${at(NOW)}\tno`,
  `window\tmain\t10080\t56\t43\t${at(NOW) + 4 * 86400}\tlive`,
  'end',
].join('\n')
const TWO = [
  'tz\t+0000',
  'account\tbackup\tok\tmain\tauto\tno',
  `usage\tmain\t4\t${at(NOW)}\tno\tno`,
  `window\tmain\t10080\t100\t80\t${at(NOW) + 86400}\tlive`,
  `usage\tbackup\t0\t${at(NOW)}\tno`,
  `window\tbackup\t10080\t12\t20\t${at(NOW) + 5 * 86400}\tlive`,
  'end',
].join('\n')

// Codex's own files, as Codex CLI 0.180 and the Codex app write them.
const CODEX = '/home/someone/.codex'
const stamp = (ms: number) => new Date(ms).toISOString()
const uuid = (ms: number, n: number) => `${ms.toString(16).padStart(12, '0').replace(/^(.{8})/, '$1-')}-7000-8000-${String(n).padStart(12, '0')}`
const row = (ms: number, type: string, payload: object) => `${JSON.stringify({ timestamp: stamp(ms), ordinal: 1, type, payload })}\n`
const turn = (ms: number, type: 'task_started' | 'task_complete' | 'turn_aborted', began = ms) => row(ms, 'event_msg', { type, turn_id: uuid(began, 9) })
type Made = { n: number; born: number; cwd: string; parent?: string; helper?: string; app?: boolean; title?: string; rest: string; lock?: boolean; home?: string; day?: number }
/** Adds one session file, and its lock unless told not to. Returns its id and its path. */
function session(files: Record<string, string>, one: Made): { id: string; path: string } {
  const id = uuid(one.born, one.n)
  const home = one.home ?? CODEX
  const path = `${home}/sessions/${stamp(one.day ?? one.born).slice(0, 10).replaceAll('-', '/')}/rollout-x-${id}.jsonl`
  const helper = one.parent ? { parent_thread_id: one.parent, source: { subagent: { thread_spawn: { parent_thread_id: one.parent, agent_path: `/root/${one.helper}` } } }, agent_path: `/root/${one.helper}` } : {}
  files[path] =
    row(one.born, 'session_meta', { session_id: one.parent ?? id, id, cwd: one.cwd, originator: one.app ? 'Codex Desktop' : 'codex_exec', ...helper, base_instructions: { text: 'You are "Codex". '.repeat(900) } }) +
    row(one.born, 'response_item', { type: 'message', role: 'user', content: [{ type: 'input_text', text: '# AGENTS.md instructions' }] }) +
    (one.title ? row(one.born, 'event_msg', { type: 'item_completed', turn_id: uuid(one.born, 9), item: { type: 'UserMessage', id: 'x', content: [{ type: 'text', text: one.title }] } }) : '') +
    one.rest
  if (one.lock !== false) files[`${home}/thread-writer-locks/${id}.lock`] = ''
  return { id, path }
}
const TREE = '/home/someone/codex-handoff/worktrees/shop-search-box'
/** A run through codex-handoff that began 12 minutes ago, in a worktree of the project "shop". */
const RUN = (): Record<string, string> => {
  const files: Record<string, string> = { [`${TREE}/.git`]: 'gitdir: /home/someone/shop/.git/worktrees/shop-search-box\n' }
  session(files, { n: 1, born: NOW - 12 * 60_000, cwd: TREE, title: '# Build the "search" box\n\nMore.', rest: turn(NOW - 12 * 60_000, 'task_started') + row(NOW - 60_000, 'response_item', {}) })
  return files
}
/** `Files` over a plain object, with a count of the bytes read. */
const disk = (all: Record<string, string>) => {
  const count = { bytes: 0 }
  const get = async (path: string) => {
    if (all[path] === undefined) throw new Error('ENOENT')
    return all[path]
  }
  const files: Files = {
    list: async path => {
      const names = Object.keys(all).filter(one => one.startsWith(`${path}/`)).map(one => ({ name: one.slice(path.length + 1) }))
      if (!names.length) throw new Error('ENOENT')
      return names
    },
    stat: async path => ({ size: (await get(path)).length }),
    read: async (path, { offset = 0, length = Infinity } = {}) => {
      const part = (await get(path)).slice(offset, offset + length)
      count.bytes += part.length
      return part
    },
  }
  return { files, count }
}

type World = { codex: Record<string, string>;  files: Record<string, string>; panel: string; ran: string[][]; isPlaced: boolean; error: string; prompts: (readonly string[] | undefined)[] }

/** What stands for the computer: files, cx.sh and the chat. */
function computer(on: On, change: Partial<World> = {}, env: Record<string, string> = {}): World {
  const world: World = { codex: {}, files: { ...FILES }, panel: ONE, ran: [], isPlaced: true, error: '', prompts: [], ...change }
  mock.env(on, { HOME: '/home/someone', LANG: 'en_US.UTF-8', ...env })
  mock.store(on)
  const file = (path: string) => {
    // On Windows the engine hands over D:\\home\\someone\\... for /home/someone/...
    const plain = path.replaceAll('\\', '/').replace(/^[A-Za-z]:/, '')
    const text = (plain.startsWith(`${HOME}/`) ? world.files[plain.slice(HOME.length + 1)] : undefined) ?? world.codex[plain]
    if (text === undefined) throw new Error(`no such file: ${path}`)
    return text
  }
  on('settings.read', () => ({ value: {} }))
  on('command.register', () => ({ value: { command: 'codex-panel' } }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('ui.open', () => ({ value: { isPlaced: world.isPlaced } }) as never)
  on('ui.close', () => ({ value: undefined }))
  on('fs.stat', (_, e) => ({ value: { size: file(e.path).length, kind: 'file', mtimeMs: 0 } }) as never)
  on('fs.read', (_, e) => {
    const { offset = 0, length = Infinity } = e as { offset?: number; length?: number }
    return { value: file(e.path).slice(offset, offset + length) } as never
  })
  on('fs.list', async (_, e) => ({ value: await disk(world.codex).files.list((e.path ?? '').replaceAll('\\', '/').replace(/^[A-Za-z]:/, '')) }) as never)
  on('process.run', (_, e) => {
    const argv = [...(e as unknown as { argv: string[] }).argv]
    world.ran.push(argv)
    const isPanel = argv[2] === 'panel'
    if (world.error && !isPanel) return { value: { exitCode: 2, stdout: '', stderr: `cx: ${world.error}` } } as never
    return { value: { exitCode: 0, stdout: isPanel ? world.panel : '', stderr: '' } } as never
  })
  on('prompt.submit', (_, e) => {
    world.prompts.push(e.context)
    return { text: e.text, context: e.context } as never
  })
  on('session.compact', (_, e) => ({ messages: e.messages }) as never)
  return world
}
const PANE = {
  plugin: 'codex-handoff',
  component: 'Pane',
  requestId: 'codex-panel',
  props: { title: 'Codex', isFocused: false, bodyColumns: 60, placement: 'dock', scroll: { offset: 0, bodyRows: 40 }, view: {} },
} as const
const press = (key: string) => ({ plugin: 'codex-handoff', key }) as const
const changes = (world: World) => world.ran.map(argv => argv.slice(2).join(' ')).filter(line => line !== 'panel')
const open = ($: Engine, args = '') => $.command.run({ command: 'codex-panel', args } as never)
const say = ($: Engine, text: string, command?: string) => $.prompt.submit({ text, ...(command ? { command } : {}) } as never)

test('usage, modes, runs and the week, on every surface', async ($, on) => {
  mock.clock(on, { now: NOW })
  computer(on)
  await open($)
  for (const surface of ['terminal', 'desktop', 'vscode', 'mobile'] as const) {
    const ui = await $.ui.mount({ ...PANE, surface })
    for (const text of [
      '56% used', '43% of the time gone', 'Resets Mon 14 Jan, 21:00', 'Ahead of pace', 'Checked just now',
      'Claude Max (Opus) · ChatGPT Plus', 'search-box / build', 'login-page / review-1', '· failed',
      '2 runs · 5M tokens', '1 reviews recorded: 4 problems found, 3 confirmed',
    ])
      expect(await ui.find({ type: 'Text', text }), `${surface}: ${text}`).toBeDefined()
    expect((await ui.find({ key: 'budget-Claude-first' }))?.text).toBe('✓ Claude-first')
    expect((await ui.find({ key: 'lead-Planner' }))?.text).toBe('✓ Planner')
    expect((await ui.find({ key: 'lead-Lead' }))?.text).toBe('Lead')
    await ui.unmount()
  }
})

test('Korean, by the button, by the command and by the settings, and it stays', async ($, on) => {
  mock.clock(on, { now: NOW })
  computer(on)
  await open($)
  const ui = await $.ui.mount({ ...PANE, surface: 'desktop' })
  await $.ui.press(press('lang'))
  for (const text of ['56% 사용', '1월 14일(월) 21:00 초기화', '최근 7일', '실행 2회 · 토큰 500만'])
    expect(await ui.find({ type: 'Text', text }), text).toBeDefined()
  await open($)
  expect(await ui.find({ type: 'Text', text: '사용량' })).toBeDefined()
  await open($, 'en')
  expect(await ui.find({ type: 'Text', text: 'Usage' })).toBeDefined()
  await ui.unmount()
})

test('Korean from the computer when nobody chose', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  computer(on, {}, { LANG: 'ko_KR.UTF-8' })
  expect((await open($))?.text).toBe(words.ko.opened)
  await clock.settle()
})

test('a mode for this chat reaches Claude once, with the next message, and changes no file', async ($, on) => {
  mock.clock(on, { now: NOW })
  const world = computer(on)
  await open($)
  const ui = await $.ui.mount({ ...PANE, surface: 'desktop' })
  await $.ui.press(press('budget-Best value'))
  await $.ui.press(press('budget-Two lanes'))
  expect((await ui.find({ key: 'budget-Two lanes' }))?.text).toBe('✓ Two lanes')
  await $.ui.press(press('budget-Max quality'))
  expect((await ui.find({ key: 'budget-Max quality' }))?.text).toBe('✓ Max quality')
  await say($, '/help', 'help')
  await say($, 'hello')
  await say($, 'again')
  expect(world.prompts[0]).toBeUndefined()
  expect(world.prompts[1]?.join()).toContain('"Max quality" as the budget mode')
  expect(world.prompts[1]?.join()).not.toContain('Best value')
  expect(world.prompts[2]).toBeUndefined()
  expect(changes(world)).toEqual([])
  await $.session.compact({ trigger: 'auto', messages: [{ role: 'user', text: 'hello', toolUses: [] }] } as never)
  await say($, 'after')
  expect(world.prompts[3]?.join()).toContain('"Max quality" as the budget mode')
  await $.ui.press(press('reset'))
  expect((await ui.find({ key: 'budget-Claude-first' }))?.text).toBe('✓ Claude-first')
  await ui.unmount()
})

test('a mode for every project goes through cx.sh, and its refusal is shown', async ($, on) => {
  mock.clock(on, { now: NOW })
  const world = computer(on)
  await open($)
  const ui = await $.ui.mount({ ...PANE, surface: 'desktop' })
  await $.ui.press(press('scope-all'))
  await $.ui.press(press('lead-Supervisor'))
  expect(changes(world)).toEqual(['set lead Supervisor'])
  expect(await ui.find({ type: 'Text', text: 'Saved: Supervisor' })).toBeDefined()
  world.error = 'plans.md is not set up yet'
  await $.ui.press(press('lead-Lead'))
  expect(await ui.find({ type: 'Text', text: 'plans.md is not set up yet' })).toBeDefined()
  await say($, 'hello')
  expect(world.prompts[0]?.join()).toContain('Supervisor')
  expect(world.prompts[0]?.join()).not.toContain('"Lead"')
  await ui.unmount()
})

test('a stop is lifted only by a second press', async ($, on) => {
  mock.clock(on, { now: NOW })
  const world = computer(on, { files: { ...FILES, 'codex-stopped.md': '# Codex is stopped\r\nWhy: the weekly limit was reached\r\n' } })
  await open($)
  const ui = await $.ui.mount({ ...PANE, surface: 'desktop' })
  expect(await ui.find({ type: 'Text', text: 'the weekly limit was reached' })).toBeDefined()
  await $.ui.press(press('resume'))
  await $.ui.press(press('resume-cancel'))
  await $.ui.press(press('resume'))
  expect(changes(world)).toEqual([])
  delete world.files['codex-stopped.md']
  await $.ui.press(press('resume-sure'))
  expect(changes(world)).toEqual(['resume'])
  expect(await ui.find({ type: 'Text', text: 'Codex is stopped' })).toBeUndefined()
  await ui.unmount()
})

test('two accounts, and the buttons that say which comes first', async ($, on) => {
  mock.clock(on, { now: NOW })
  const world = computer(on, { panel: TWO })
  await open($)
  const ui = await $.ui.mount({ ...PANE, surface: 'desktop' })
  expect(await ui.find({ type: 'Text', text: 'Backup account · in use' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: 'Out for now.' })).toBeDefined()
  expect((await ui.find({ key: 'account-auto' }))?.text).toBe('✓ Automatic: Main account')
  world.panel = TWO.replace('main\tauto\tno', 'backup\tchosen\tno')
  await $.ui.press(press('account-backup'))
  expect((await ui.find({ key: 'account-backup' }))?.text).toBe('✓ Backup account')
  await $.ui.press(press('account-auto'))
  expect(changes(world)).toEqual(['account backup', 'account auto'])
  world.panel = ONE.replace('main\tnone', 'main\tok\tmain\tauto\tyes').replace('\nend', `\nusage\tbackup\t0\t${at(NOW)}\tno\tyes\nend`)
  await $.ui.press(press('check'))
  expect(await ui.find({ type: 'Text', text: 'The other account has plenty left' })).toBeDefined()
  await ui.unmount()
})

test('where no panel is drawn, the command answers in text', async ($, on) => {
  mock.clock(on, { now: NOW })
  computer(on, { isPlaced: false })
  const text = (await open($))?.text ?? ''
  expect(text).toContain('Week: 56% used')
  expect(text).toContain('Claude-first · Planner')
})

test('nothing set up yet: it says so and draws', async ($, on) => {
  mock.clock(on, { now: NOW })
  computer(on, { files: {}, panel: 'tz\t+0000\naccount\tmain\tnone\nusage\tmain\tunknown\t\tno\nend\n' })
  await open($)
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  for (const text of ['Usage is not known', '/codex-handoff:plans', 'No Codex runs yet'])
    expect(await ui.find({ type: 'Text', text }), text).toBeDefined()
  await ui.unmount()
})

// Closes the panel as another part of Claude Code would.
const closer = {
  name: 'closer',
  register: (on: On) => {
    on('command.run', { command: 'close-it' }, async $ => {
      await $.ui.close({ id: 'codex-panel' })
      return { text: '' }
    })
  },
}
test('while it is open the files are read each minute, and nothing runs once it is closed', { plugins: [closer] }, async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const world = computer(on, { codex: RUN() })
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  await clock.advance(60 * 60_000)
  expect(world.ran.length).toBe(0)
  await open($)
  await clock.settle()
  expect(world.ran.length).toBe(1)
  await clock.advance(4 * 60_000)
  expect(world.ran.length).toBe(1)
  await clock.advance(2 * 60_000)
  expect(world.ran.length).toBe(2)
  await $.command.run({ command: 'close-it', args: '' } as never)
  await clock.advance(60 * 60_000)
  expect(world.ran.length).toBe(2)
})

const BAND = { plugin: 'codex-handoff', component: 'AbovePrompt', props: { hasSurvey: false, bodyColumns: 100 } } as const
const start = ($: Engine) => $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })

test('what Codex works on stands above the message box in every chat, and goes when it is done', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const world = computer(on, { codex: RUN() })
  await start($)
  await clock.settle()
  for (const surface of ['terminal', 'desktop', 'vscode'] as const) {
    const ui = await $.ui.mount({ ...BAND, surface } as never)
    for (const text of ['Codex is working', 'shop: Build the "search" box', '12 min · codex-handoff'])
      expect(await ui.find({ type: 'Text', text }), `${surface}: ${text}`).toBeDefined()
    await ui.unmount()
  }
  expect(world.ran.length).toBe(0)
  const ui = await $.ui.mount({ ...BAND, surface: 'desktop' } as never)
  const path = Object.keys(world.codex).find(one => one.endsWith('.jsonl')) ?? ''
  await clock.advance(10 * 60_000)
  expect(await ui.find({ type: 'Text', text: 'no sign of life for 11 min' })).toBeDefined()
  world.codex[path] += turn(NOW + 11 * 60_000, 'task_complete', NOW - 12 * 60_000)
  await clock.advance(60_000)
  expect(await ui.find({ type: 'Text', text: 'Codex is working' })).toBeUndefined()
  await ui.unmount()
})

test('its buttons open the panel and hide the line for this chat', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const world = computer(on, { codex: RUN() })
  await start($)
  await clock.settle()
  const ui = await $.ui.mount({ ...BAND, surface: 'desktop' } as never)
  await $.ui.press(press('live-open'))
  await clock.settle()
  expect(world.ran.length).toBe(1)
  const pane = await $.ui.mount({ ...PANE, surface: 'desktop' })
  for (const text of ['Working now', 'shop', '12 min · codex-handoff']) expect(await pane.find({ type: 'Text', text }), text).toBeDefined()
  await $.ui.press(press('live-hide'))
  await clock.advance(60_000)
  expect(await ui.find({ type: 'Text', text: 'Codex is working' })).toBeUndefined()
  expect(await pane.find({ type: 'Text', text: '13 min · codex-handoff' })).toBeDefined()
  await pane.unmount()
  await ui.unmount()
})

test('the panel says so when Codex works on nothing, and so does the text answer', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const world = computer(on)
  await open($)
  await clock.settle()
  const ui = await $.ui.mount({ ...PANE, surface: 'desktop' })
  expect(await ui.find({ type: 'Text', text: words.en.idle })).toBeDefined()
  await ui.unmount()
  world.isPlaced = false
  expect((await open($))?.text).toContain(words.en.idle)
  world.codex = RUN()
  expect((await open($))?.text).toContain('- shop: Build the "search" box (12 min · codex-handoff)')
})

test('working, waiting, cut off: only what works is found, with its helpers', async () => {
  const H = 3_600_000
  const all = RUN()
  const born = NOW - 30 * H
  const app = session(all, { n: 2, born, day: born + 13 * H, cwd: 'D:\\Work\\garden', app: true, title: 'Plan the garden', rest: turn(born, 'task_started') + turn(NOW - H, 'task_complete', born) })
  for (const [n, helper] of [[3, 'watering'], [4, 'plants']] as const)
    session(all, { n, born: NOW - n * 60_000, cwd: 'D:\\Work\\garden', app: true, parent: app.id, helper, rest: turn(NOW - n * 60_000, 'task_started') })
  session(all, { n: 5, born: NOW - 5 * 60_000, cwd: '/x/waits', app: true, rest: turn(NOW - 5 * 60_000, 'task_started') + turn(NOW, 'turn_aborted') })
  session(all, { n: 6, born: NOW - 5 * H, cwd: '/x/cut-off', app: true, rest: turn(NOW - 3 * H, 'task_started') })
  session(all, { n: 7, born: NOW - 5 * 60_000, cwd: '/x/closed', lock: false, rest: turn(NOW - 5 * 60_000, 'task_started') })
  session(all, { n: 8, born: NOW - 60_000, cwd: '/x/just-opened', rest: '' })
  const words = JSON.stringify(turn(NOW, 'task_complete'))
  const long = session(all, { n: 9, born: NOW - 2 * H, cwd: '/x/long', home: '/second', rest: turn(NOW - 2 * H, 'task_started') + row(NOW, 'response_item', { turn_id: uuid(NOW - 2 * H, 9), text: words }).repeat(3000) })
  all['/home/someone/.codex/thread-writer-locks/.coordination.lock'] = ''
  const { files, count } = disk(all)
  const known: Known = new Map()
  const homes = [CODEX, '/second']
  const jobs = await findJobs(files, homes, NOW, known)
  expect(jobs.map(job => [job.project, job.task, job.title, job.via, job.helpers.join(), NOW - job.startedAt])).toEqual([
    ['garden', null, 'Plan the garden', 'app', 'plants,watering', 4 * 60_000],
    ['shop', 'shop-search-box', 'Build the "search" box', 'handoff', '', 12 * 60_000],
    ['long', null, null, 'other', '', 2 * H],
  ])
  // Nothing new: nothing but the untitled one's opening is read again. Then its end, and a new turn of another.
  all[long.path] += turn(NOW, 'task_complete', NOW - 2 * H)
  all[app.path] += turn(NOW + 1000, 'task_started')
  count.bytes = 0
  const later = await findJobs(files, homes, NOW + 2000, known)
  expect(later.map(job => job.project)).toEqual(['garden', 'shop'])
  expect(later[0]?.startedAt).toBe(NOW + 1000)
  expect(count.bytes < 10_000).toBe(true)
})

test('a Codex that keeps no locks, and pieces of its files', async () => {
  const all: Record<string, string> = {}
  session(all, { n: 1, born: NOW, cwd: '/x/one', lock: false, rest: turn(NOW, 'task_started') })
  session(all, { n: 2, born: NOW, cwd: '/x/two', lock: false, rest: turn(NOW, 'task_started') + turn(NOW, 'task_complete') })
  expect((await findJobs(disk(all).files, [CODEX], NOW, new Map())).map(job => job.project)).toEqual(['one'])
  expect(await findJobs(disk({}).files, [CODEX], NOW, new Map())).toEqual([])
  expect(idTime('01a2b679-9779-7a53-b31c-0585066c852b')).toBe(0x01a2b6799779)
  const order = (input: string) => readTitle(JSON.stringify({ item: { type: 'FunctionCallOutput', id: 'x', name: 'create_thread', kind: 'delegation', output: `<codex_delegation>\n  <input>${input}</input>\n</codex_delegation>` } }))
  expect(order('The owner wants "separate" chats. You are the greenhouse lead. Read only.')).toBe('greenhouse lead')
  expect(order('Water the plants\\\nAll of them')).toBe('Water the plants')
  expect(idTime('not-an-id')).toBeNull()
  expect(readTitle('{"item":{"type":"UserMessage","content":[{"type":"text","text":"cut')).toBeNull()
  expect(readTitle(`{"item":{"type":"UserMessage","content":[{"type":"text","text":"${'a'.repeat(200)}"`)?.length).toBe(90)
})

test('paths, cut-short answers and logs of other versions', () => {
  for (const kind of ['mingw64', 'mingw32', 'ucrt64', 'clangarm64'])
    expect(gitBash(`C:/Program Files/Git/${kind}/libexec/git-core\n`), kind).toBe('C:/Program Files/Git/bin/bash.exe')
  expect(gitBash('/usr/lib/git-core')).toBeNull()
  expect(native('/d/work/codex-handoff')).toBe('D:/work/codex-handoff'.replace('D', 'd'))
  expect(parseUsage(ONE.replace('\nend', ''), NOW)).toBeNull()
  const old = readRecords({ plans: '', runs: 'date,task,run\n2030-01-10T09:00:00Z,a,b\nbroken', reviews: '', stopped: null }, NOW)
  expect(old.runs.length).toBe(1)
  expect(when('en', at(NOW), -300)).toBe('Thu 10 Jan, 07:00')
  for (const key of Object.keys(words.en.about)) expect(words.ko.about[key], key).toBeDefined()
  for (const key of Object.keys(words.en.steps)) expect(words.ko.steps[key], key).toBeDefined()
})
