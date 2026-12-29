// The control panel: /codex-panel opens it beside the chat, in the terminal and in the desktop app's Code tab.
// It reads the files codex-handoff keeps and asks cx.sh for the rest. Every change goes through cx.sh, and only when
// the user presses a button. It never starts a Codex run and calls no model.
import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { AccountUsage, Chat, Job, Lang, Live, Panel, Records, UsageWindow } from '../types'
import { BUDGETS, LEADS, gitBash, known, native, parsePlans, parseUsage, readRecords } from './panel-data'
import { QUIET, findJobs } from './panel-running'
import type { Files, Known } from './panel-running'
import { ago, status, when, words } from './panel-words'
import type { Words } from './panel-words'

const PANE = 'codex-panel'
const MINUTE = 60_000
const LOOK = 20_000
const panel = atom(
  { plugin: 'codex-handoff', key: 'panel' } as const,
  {
    isOpen: false, lang: 'en', isEverywhere: false, isChecking: false, isConfirming: false,
    problem: null, note: null, records: null, usage: null,
  } as Panel,
  { shape: 'panel-1' },
)
const chat = atom({ plugin: 'codex-handoff', key: 'chat' } as const, { tell: [] } as Chat, { shape: 'chat-1' })
const live = atom({ plugin: 'codex-handoff', key: 'live' } as const, null as Live, { shape: 'live-1' })

type $ = EngineInterface
const patch = ($: $, part: Partial<Panel>) => update($, panel, now => ({ ...now, ...part }))

async function folder($: $): Promise<string> {
  const set = await $.env.get('CODEX_HANDOFF_HOME')
  if (set) return native(set)
  return `${native((await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || '')}/codex-handoff`
}

/** A file's text, or null when there is none. Of a very large log, its head line and its end. */
async function text($: $, path: string): Promise<string | null> {
  try {
    const { size } = await $.fs.stat(path)
    if (size <= 3_000_000) return await $.fs.read(path)
    const head = await $.fs.read(path, { offset: 0, length: 2000 })
    const tail = await $.fs.read(path, { offset: size - 3_000_000 })
    return `${head.split('\n')[0]}\n${tail.slice(tail.indexOf('\n') + 1)}`
  } catch {
    return null
  }
}

async function records($: $): Promise<Records> {
  const home = await folder($)
  const [plans, runs, reviews, stopped] = await Promise.all(
    ['plans.md', 'runs-log.csv', 'review-results.csv', 'codex-stopped.md'].map(name => text($, `${home}/${name}`)),
  )
  const files = { plans: plans ?? '', runs: runs ?? '', reviews: reviews ?? '', stopped: stopped ?? null }
  return readRecords(files, await $.clock.now())
}

/** The Codex folders of both accounts. */
async function codexHomes($: $): Promise<string[]> {
  const user = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
  const main = native((await $.env.get('CODEX_HOME')) || `${user}/.codex`)
  const { codex_backup: second } = parsePlans((await text($, `${await folder($)}/plans.md`)) ?? '')
  return [...new Set([main, ...(second ? [native(second)] : [])].map(path => path.replace(/\/+$/, '')))]
}

const seen: Known = new Map()
let looking: Promise<void> | null = null
/** Looks what Codex is working on. Two looks never overlap. */
function lookNow($: $): Promise<void> {
  looking ??= (async () => {
    try {
      const at = await $.clock.now()
      const files: Files = { list: path => $.fs.list(path), read: (path, range = {}) => $.fs.read(path, range), stat: path => $.fs.stat(path) }
      const jobs = await findJobs(files, await codexHomes($), at, seen)
      const before = await read($, live)
      if (before === null || jobs.length > 0 || before.jobs.length > 0) await update($, live, now => ({ jobs, at, isHidden: now?.isHidden ?? false }))
    } finally {
      looking = null
    }
  })()
  return looking
}

async function bash($: $): Promise<string> {
  if ((await $.env.get('OS')) !== 'Windows_NT') return 'bash'
  const set = await $.env.get('CLAUDE_CODE_GIT_BASH_PATH')
  if (set) return set
  const { stdout } = await $.process.run(['git', '--exec-path'])
  const found = gitBash(stdout)
  if (!found) throw new Error('Git Bash was not found')
  return found
}

/** Runs cx.sh. Resolves to what it printed, or throws its own message. */
async function cx($: $, args: string[]): Promise<string> {
  const script = `${$.plugin.root}/skills/codex-handoff/cx.sh`.replaceAll('\\', '/')
  const { exitCode, stdout, stderr } = await $.process.run([await bash($), script, ...args], { timeoutMs: 2 * MINUTE })
  if (exitCode !== 0) throw new Error(stderr.trim().replace(/^cx: /, '') || `exit ${exitCode}`)
  return stdout
}
const said = (error: unknown) => (error instanceof Error ? error.message : String(error)).slice(0, 300)

async function check($: $): Promise<void> {
  await patch($, { isChecking: true, problem: null })
  try {
    const usage = parseUsage(await cx($, ['panel']), await $.clock.now())
    if (!usage) throw new Error('no answer from cx.sh')
    await patch($, { usage, records: await records($), isChecking: false })
  } catch (error) {
    await patch($, { isChecking: false, problem: said(error) })
  }
}

/** A button that changes something: the script does it, then the panel reads everything again. */
async function change($: $, args: string[], done: { note?: string; tell?: string }): Promise<void> {
  if ((await read($, panel)).isChecking) return
  await patch($, { isChecking: true, isConfirming: false, note: null, problem: null })
  try {
    await cx($, args)
  } catch (error) {
    await patch($, { isChecking: false, problem: said(error) })
    return
  }
  const { tell } = done
  if (tell) await update($, chat, now => ({ ...now, tell: [...now.tell, tell] }))
  await patch($, { note: done.note ?? null, records: await records($) })
  await check($)
}

const accountTold = (one: string) =>
  one === 'auto'
    ? 'The user pressed Automatic for the ChatGPT accounts: plans.md decides again which one Codex runs use first (cx.sh account auto was run).'
    : `The user chose that Codex runs use the ${one} ChatGPT account first (cx.sh account ${one} was run).`
const chosen = (kind: string, mode: string) =>
  `The user pressed "${mode}" as the ${kind} mode for this conversation. Treat it as if they had said so, and apply it as the codex-handoff skill describes.`

async function pick($: $, kind: 'budget' | 'lead', mode: string): Promise<void> {
  const { isEverywhere, lang } = await read($, panel)
  const w = words[lang]
  if (isEverywhere) {
    await change($, ['set', kind, mode], {
      note: w.saved(mode),
      tell: `The user saved "${mode}" as the ${kind} mode in plans.md, for every project.`,
    })
    return
  }
  await update($, chat, now => ({ ...now, [kind]: mode, tell: [...now.tell.filter(t => !t.includes(`as the ${kind} mode for this`)), chosen(kind, mode)] }))
  await patch($, { note: w.set(mode) })
}

async function firstLang($: $): Promise<Lang> {
  const stored = await $.store.get('panel-lang')
  if (stored === 'ko' || stored === 'en') return stored
  const setting = await $.settings.read({ key: 'language' })
  const hint = typeof setting === 'string' && setting ? setting : ((await $.env.get('LANG')) ?? '')
  return /^ko|한국/i.test(hint) ? 'ko' : 'en'
}

async function speak($: $, lang: Lang): Promise<void> {
  await $.store.set('panel-lang', lang)
  await patch($, { lang, note: null })
}

/** Which mode holds: this chat's, or the saved one. */
const mode = (list: readonly string[], here: string | undefined, saved: string | undefined, isEverywhere: boolean) =>
  known(list, (isEverywhere ? undefined : here) ?? saved)

const line = (w: Words, one: UsageWindow) =>
  `${w.window(one.minutes)}: ${one.isOld ? w.old : [w.used(one.used), one.gone === null ? '' : w.gone(one.gone)].filter(Boolean).join(' · ')}`

const minutes = (ms: number) => Math.max(0, Math.floor(ms / MINUTE))
/** How long a job runs, who started it and its helpers, and since when it is silent. */
function facts(w: Words, job: Job, time: number): { text: string; quiet: string } {
  const silent = time - job.lastAt
  return {
    text: [w.lasts(minutes(time - job.startedAt)), w.via[job.via], job.helpers.length ? w.helpers(job.helpers.length) : ''].filter(Boolean).join(' · '),
    quiet: silent >= QUIET ? w.quiet(minutes(silent)) : '',
  }
}
const what = (job: Job) => [job.project, job.title ?? job.task].filter(Boolean).join(': ')

/** The panel as text, for where no panel is drawn: a phone, or a chat on the web. */
function summary(now: Panel, here: Chat, jobs: Job[], time: number): string {
  const w = words[now.lang]
  const { usage, records: kept } = now
  const accounts = usage?.accounts ?? []
  const stoppedLine = kept && kept.stopped !== null ? [`${w.stopped}. ${kept.stopped}`] : []
  const lines = accounts.flatMap(one => [
    ...(accounts.length > 1 ? [`${w.account[one.account]}${one.account === usage?.account ? ` (${w.inUse})` : ''}`] : []),
    ...one.windows.map(x => line(w, x) + (x.resets && !x.isOld ? ` · ${w.resets(when(now.lang, x.resets, usage?.zone ?? 0))}` : '')),
    status(w, one, usage, kept?.plans.tighter),
  ])
  const modes = [mode(BUDGETS, here.budget, kept?.plans.budget, false), mode(LEADS, here.lead, kept?.plans.lead, false)]
  const working = jobs.map(job => {
    const { text: how, quiet } = facts(w, job, time)
    return `- ${what(job)} (${[how, quiet].filter(Boolean).join(' · ')})`
  })
  return [
    ...(working.length ? [`${w.running}:`, ...working] : [w.idle]),
    ...stoppedLine,
    ...(now.problem ? [`${w.failedScript}: ${now.problem}`] : lines),
    ...(modes.some(Boolean) ? [`${w.modes}: ${modes.filter(Boolean).join(' · ')}`] : []),
    ...(kept ? [`${w.week}: ${w.runs(kept.week.runs)} · ${w.tokens(kept.week.tokens)}`] : []),
  ].filter(Boolean).join('\n')
}

const tone = (step: string): string =>
  step === '0' ? 'success' : step === '1' || step === '2' || step === 'resumed' ? 'warning' : step === '3' || step === '4' ? 'error' : 'inactive'

async function openPanel($: $, lang: Lang): Promise<boolean> {
  await patch($, { lang, isOpen: true, isConfirming: false, note: null, isChecking: false, records: await records($) })
  const { isPlaced } = await $.ui.open({ id: PANE, title: 'Codex', rows: 40, columns: 62 })
  if (isPlaced) {
    void lookNow($)
    void check($)
  }
  return isPlaced
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: PANE,
      description: 'Codex usage, modes and accounts in a panel (Codex 사용량과 모드)',
      argumentHint: '[en|ko]',
      immediate: true,
    })
    await patch($, { lang: await firstLang($) })
    // What Codex works on, in every chat somebody looks at: a few small reads, no program and no tokens.
    if (e.isInteractive) {
      void lookNow($)
      $.clock.every(LOOK, () => lookNow($))
    }
    // While the panel is open: the files each minute, and the script when a run has ended since, at most every 5 minutes.
    $.clock.every(MINUTE, async () => {
      const now = await read($, panel)
      if (!now.isOpen || now.isChecking) return
      const fresh = await records($)
      await patch($, { records: fresh })
      const age = (await $.clock.now()) - (now.usage?.checkedAt ?? 0)
      const isBusy = fresh.lastRun !== now.records?.lastRun || ((await read($, live))?.jobs.length ?? 0) > 0
      if (age >= 15 * MINUTE || (isBusy && age >= 5 * MINUTE)) await check($)
    })
    return next(e)
  })

  on('command.run', { command: PANE }, async ($, e) => {
    const asked = e.args.trim().toLowerCase()
    const lang = asked === 'ko' || asked === 'en' ? asked : await firstLang($)
    if (asked === lang) await $.store.set('panel-lang', lang)
    if (await openPanel($, lang)) return { text: words[lang].opened }
    await Promise.all([lookNow($), check($)])
    await patch($, { isOpen: false })
    return { text: summary(await read($, panel), await read($, chat), (await read($, live))?.jobs ?? [], await $.clock.now()) }
  })

  on('ui.close', async ($, e, next) => {
    if (e.id === PANE) await patch($, { isOpen: false, isConfirming: false })
    return next(e)
  })

  // What the user pressed reaches Claude with their next message, once, and again after the chat was compacted.
  on('prompt.submit', async ($, e, next) => {
    const { tell } = await read($, chat)
    if (e.command || tell.length === 0) return next(e)
    const entered = await next({ ...e, context: [...(e.context ?? []), `codex-handoff panel: ${tell.join(' ')}`] })
    if (entered.drop === undefined) await update($, chat, now => ({ ...now, tell: now.tell.filter(t => !tell.includes(t)) }))
    return entered
  })
  on('session.compact', async ($, e, next) => {
    const done = await next(e)
    if (e.agentId === undefined)
      await update($, chat, now => ({
        ...now,
        tell: [
          ...now.tell.filter(t => !t.includes('mode for this conversation')),
          ...(now.budget ? [chosen('budget', now.budget)] : []),
          ...(now.lead ? [chosen('lead', now.lead)] : []),
        ],
      }))
    return done
  })

  // One line above the message box while Codex works on anything, in whatever project.
  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const now = await read($, live)
    const first = now?.jobs[0]
    if (!now || !first || now.isHidden || e.props.hasSurvey) return next(e)
    const { Box, Text, Button } = $.ui.resolve(e)
    const { lang } = await read($, panel)
    const w = words[lang]
    const { text: how, quiet } = facts(w, first, now.at)
    return (
      <Box justifyContent="space-between" columnGap={1}>
        <Text wrap="truncate-end">
          <Text color="success">●</Text> <Text bold>{w.working(now.jobs.length)}</Text> · {what(first)} <Text dimColor>({how})</Text>
          {quiet !== '' && <Text color="warning"> · {quiet}</Text>}
          {now.jobs.length > 1 && <Text dimColor> · {w.more(now.jobs.length - 1)}</Text>}
        </Text>
        <Box columnGap={1} flexShrink={0}>
          <Button key="live-open" onPress={() => openPanel($, lang)}>{w.details}</Button>
          <Button key="live-hide" onPress={() => update($, live, old => old && { ...old, isHidden: true })}>{w.hide}</Button>
        </Box>
      </Box>
    )
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Text, Button } = $.ui.resolve(e)
    const now = await read($, panel)
    const here = await read($, chat)
    const time = await $.clock.now()
    const w = words[now.lang]
    const { usage, records: kept } = now
    const plans = kept?.plans ?? {}
    const isTerminal = e.surface === 'terminal'
    const working = await read($, live)

    const bar = (used: number, color: string) => (
      <Box width="100%" height={isTerminal ? 1 : 0.3} backgroundColor="promptBorder">
        <Box width={`${Math.max(1, Math.min(100, Math.round(used)))}%`} height={isTerminal ? 1 : 0.3} backgroundColor={color} />
      </Box>
    )
    const level = (one: AccountUsage) => (
      <Box flexDirection="column">
        {one.windows.map(x => (
          <Box flexDirection="column">
            <Box justifyContent="space-between" gap={1} flexWrap="wrap">
              <Text>
                {w.window(x.minutes)} <Text bold>{x.isOld ? '?' : w.used(x.used)}</Text>
              </Text>
              {x.gone !== null && <Text dimColor>{w.gone(x.gone)}</Text>}
            </Box>
            {!x.isOld && bar(x.used, tone(one.step))}
            {x.isOld ? <Text dimColor>{w.old}</Text> : x.resets !== null && <Text dimColor>{w.resets(when(now.lang, x.resets, usage?.zone ?? 0))}</Text>}
          </Box>
        ))}
        {status(w, one, usage, plans.tighter) !== '' && <Text color={one.hasRoom ? tone(one.step) : 'error'}>{status(w, one, usage, plans.tighter)}</Text>}
        {one.hasCredits && <Text color="warning">{w.credits}</Text>}
      </Box>
    )

    if (e.props.placement === 'widget') {
      const one = usage?.accounts.find(a => a.account === usage.account)
      return (
        <Box flexDirection="column">
          <Text bold>{kept && kept.stopped !== null ? w.stopped : 'Codex'}</Text>
          {one ? level(one) : <Text dimColor>{now.isChecking ? w.checking : w.steps.unknown}</Text>}
        </Box>
      )
    }

    const modes = (kind: 'budget' | 'lead', list: readonly string[], label: string) => {
      const current = mode(list, here[kind], plans[kind], now.isEverywhere)
      return (
        <Box flexDirection="column">
          <Text dimColor>{label}</Text>
          <Box flexWrap="wrap" columnGap={1}>
            {list.map(one => (
              <Button key={`${kind}-${one}`} variant={one === current ? 'primary' : 'secondary'} onPress={() => pick($, kind, one)}>
                {one === current ? `✓ ${one}` : one}
              </Button>
            ))}
          </Box>
          {current && <Text>{w.about[current]}</Text>}
        </Box>
      )
    }

    return (
      <Box flexDirection="column" gap={1}>
        <Box justifyContent="space-between">
          <Text bold>{w.title}</Text>
          <Button key="lang" onPress={() => speak($, now.lang === 'en' ? 'ko' : 'en')}>{w.other}</Button>
        </Box>

        {kept && kept.stopped !== null && (
          <Box flexDirection="column" borderStyle="round" borderColor="error" paddingX={1}>
            <Text bold color="error">{w.stopped}</Text>
            {kept.stopped !== '' && <Text>{kept.stopped}</Text>}
            <Text dimColor>{w.stoppedWhy}</Text>
            {now.isConfirming ? (
              <Box columnGap={1}>
                <Button
                  key="resume-sure"
                  variant="primary"
                  onPress={() => change($, ['resume'], { tell: 'The user pressed "Let Codex run again" and confirmed it, and cx.sh resume was run. Codex may run again.' })}
                >
                  {w.sure}
                </Button>
                <Button key="resume-cancel" onPress={() => patch($, { isConfirming: false })}>{w.cancel}</Button>
              </Box>
            ) : (
              <Button key="resume" onPress={() => patch($, { isConfirming: true })}>{w.resume}</Button>
            )}
          </Box>
        )}

        <Box flexDirection="column">
          <Text bold>{w.running}</Text>
          {!working && <Text dimColor>{w.checking}</Text>}
          {working?.jobs.length === 0 && <Text dimColor>{w.idle}</Text>}
          {working?.jobs.map(job => {
            const { text: how, quiet } = facts(w, job, time)
            return (
              <Box flexDirection="column">
                <Text wrap="truncate-end">
                  <Text color={quiet ? 'warning' : 'success'}>●</Text> <Text bold>{job.project}</Text>{job.title ?? job.task ? `: ${job.title ?? job.task}` : ''}
                </Text>
                <Text dimColor>{how}</Text>
                {job.helpers.length > 0 && <Text dimColor wrap="truncate-end">{job.helpers.join(', ')}</Text>}
                {quiet !== '' && <Text color="warning">{quiet}</Text>}
              </Box>
            )
          })}
        </Box>

        <Box flexDirection="column">
          <Box justifyContent="space-between">
            <Text bold>{w.usage}</Text>
            <Button key="check" onPress={async () => { if (!(await read($, panel)).isChecking) void check($) }}>
              {now.isChecking ? w.checking : w.check}
            </Button>
          </Box>
          {usage?.accounts.map(one => (
            <Box flexDirection="column">
              {usage.accounts.length > 1 && (
                <Text>{w.account[one.account]}{one.account === usage.account ? ` · ${w.inUse}` : ''}</Text>
              )}
              {level(one)}
            </Box>
          ))}
          {usage && usage.accounts.length > 1 && (
            <Box flexDirection="column">
              <Text dimColor>{w.first}</Text>
              <Box flexWrap="wrap" columnGap={1}>
                {(['auto', 'main', 'backup'] as const).map(one => {
                  const isNow = one === (usage.isChosen ? usage.first : 'auto')
                  const label = one === 'auto' ? `${w.auto}${usage.isChosen ? '' : `: ${w.account[usage.first]}`}` : w.account[one]
                  return (
                    <Button key={`account-${one}`} variant={isNow ? 'primary' : 'secondary'} onPress={() => change($, ['account', one], { tell: accountTold(one) })}>
                      {isNow ? `✓ ${label}` : label}
                    </Button>
                  )
                })}
              </Box>
              <Text dimColor>{usage.isChosen ? w.firstChosen : w.firstAuto}</Text>
            </Box>
          )}
          {!usage && !now.problem && <Text dimColor>{w.checking}</Text>}
          {usage && usage.backup !== 'none' && usage.backup !== 'ok' && <Text color="warning">{w.backupProblem(usage.backup)}</Text>}
          {now.problem && <Text color="error">{w.failedScript}: {now.problem}</Text>}
          {usage && <Text dimColor>{w.checked(ago(w, time - usage.checkedAt))}</Text>}
        </Box>

        <Box flexDirection="column">
          <Box justifyContent="space-between" flexWrap="wrap" columnGap={1}>
            <Text bold>{w.modes}</Text>
            <Box columnGap={1}>
              <Button key="scope-chat" variant={now.isEverywhere ? 'secondary' : 'primary'} onPress={() => patch($, { isEverywhere: false, note: null })}>
                {now.isEverywhere ? w.chat : `✓ ${w.chat}`}
              </Button>
              <Button key="scope-all" variant={now.isEverywhere ? 'primary' : 'secondary'} onPress={() => patch($, { isEverywhere: true, note: null })}>
                {now.isEverywhere ? `✓ ${w.everywhere}` : w.everywhere}
              </Button>
            </Box>
          </Box>
          <Text dimColor>{now.isEverywhere ? w.everyNote : w.chatNote}</Text>
          {modes('budget', BUDGETS, w.spend)}
          {modes('lead', LEADS, w.lead)}
          {!now.isEverywhere && (here.budget || here.lead) && (
            <Button
              key="reset"
              onPress={async () => {
                await update($, chat, old => ({
                  tell: [...old.tell.filter(t => !t.includes('mode for this conversation')), 'The user dropped the modes chosen for this conversation. The saved ones apply again.'],
                }))
                await patch($, { note: null })
              }}
            >
              {w.reset}
            </Button>
          )}
          {now.note && <Text color="success">{now.note}</Text>}
          <Text dimColor>{w.always}</Text>
        </Box>

        {kept && (plans.claude_plan ? (
          <Box flexDirection="column">
            <Text bold>{w.plans}</Text>
            <Text>Claude {plans.claude_plan} ({plans.claude_model}) · ChatGPT {plans.chatgpt_plan}</Text>
            <Text dimColor>{plans.codex_out?.toLowerCase() === 'carry-on' ? w.carryOn : w.waits}</Text>
          </Box>
        ) : <Text color="warning">{w.noPlans}</Text>)}

        {kept && (
          <Box flexDirection="column">
            <Text bold>{w.recent}</Text>
            {kept.runs.length === 0 && <Text dimColor>{w.none}</Text>}
            {kept.runs.map(r => (
              <Text wrap="truncate-middle">
                {r.task} / {r.name} <Text dimColor>{w.kinds[r.mode] ?? r.mode} · {w.took(r.minutes)} · {ago(w, time - r.at)}</Text>
                {r.result !== 'ok' && <Text color="warning"> · {w.failed}</Text>}
              </Text>
            ))}
          </Box>
        )}

        {kept && kept.week.runs > 0 && (
          <Box flexDirection="column">
            <Text bold>{w.week}</Text>
            <Text>{w.runs(kept.week.runs)} · {w.tokens(kept.week.tokens)}</Text>
            {kept.week.reviews > 0 && <Text>{w.reviews(kept.week.reviews, kept.week.found, kept.week.confirmed)}</Text>}
          </Box>
        )}
      </Box>
    )
  })
}
