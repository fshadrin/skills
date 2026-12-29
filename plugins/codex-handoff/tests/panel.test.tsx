// The control panel, on every surface that can draw it. Run: claude plugin test plugins/codex-handoff
import type { On } from 'claude-code'
import { expect, mock, test } from 'claude-code/testing'
import type { Engine } from 'claude-code/testing'

import { gitBash, native, parseUsage, readRecords } from '../hooks/panel-data'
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
  `running\tsearch-box\tfix-1\tfix\t${at(NOW) - 600}`,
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

type World = { files: Record<string, string>; panel: string; ran: string[][]; isPlaced: boolean; error: string; prompts: (readonly string[] | undefined)[] }

/** What stands for the computer: files, cx.sh and the chat. */
function computer(on: On, change: Partial<World> = {}, env: Record<string, string> = {}): World {
  const world: World = { files: { ...FILES }, panel: ONE, ran: [], isPlaced: true, error: '', prompts: [], ...change }
  mock.env(on, { HOME: '/home/someone', LANG: 'en_US.UTF-8', ...env })
  mock.store(on)
  const file = (path: string) => {
    // On Windows the engine hands over D:\\home\\someone\\... for /home/someone/...
    const plain = path.replaceAll('\\', '/').replace(/^[A-Za-z]:/, '')
    const text = plain.startsWith(`${HOME}/`) ? world.files[plain.slice(HOME.length + 1)] : undefined
    if (text === undefined) throw new Error(`no such file: ${path}`)
    return text
  }
  on('settings.read', () => ({ value: {} }))
  on('command.register', () => ({ value: { command: 'codex-panel' } }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('ui.open', () => ({ value: { isPlaced: world.isPlaced } }) as never)
  on('ui.close', () => ({ value: undefined }))
  on('fs.stat', (_, e) => ({ value: { size: file(e.path).length, kind: 'file', mtimeMs: 0 } }) as never)
  on('fs.read', (_, e) => ({ value: file(e.path) }) as never)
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
      'Claude Max (Opus) · ChatGPT Plus', 'search-box / fix-1', 'login-page / review-1', '· failed',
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
  const world = computer(on)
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
