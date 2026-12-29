// The panel's words in each language. Mode names stay in English in both: they are what plans.md holds and what a
// user types.
import type { AccountUsage, Lang, Usage } from '../types'

const DAYS = { en: ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'], ko: ['일', '월', '화', '수', '목', '금', '토'] }
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
const two = (n: number) => String(n).padStart(2, '0')

/** A time on the user's clock. `zone` is minutes ahead of UTC. */
export function when(lang: Lang, seconds: number, zone: number): string {
  const d = new Date((seconds + zone * 60) * 1000)
  const clock = `${two(d.getUTCHours())}:${two(d.getUTCMinutes())}`
  const day = DAYS[lang][d.getUTCDay()]
  return lang === 'ko'
    ? `${d.getUTCMonth() + 1}월 ${d.getUTCDate()}일(${day}) ${clock}`
    : `${day} ${d.getUTCDate()} ${MONTHS[d.getUTCMonth()]}, ${clock}`
}

const compact = (n: number): string =>
  n >= 1e9 ? `${(n / 1e9).toFixed(1)}B` : n >= 1e6 ? `${Math.round(n / 1e6)}M` : n >= 1e3 ? `${Math.round(n / 1e3)}K` : `${n}`
const compactKo = (n: number): string =>
  n >= 1e8 ? `${(n / 1e8).toFixed(1)}억` : n >= 1e4 ? `${Math.round(n / 1e4).toLocaleString('en-US')}만` : `${n}`

const en = {
  title: 'Codex',
  other: '한국어',
  usage: 'Usage',
  window: (minutes: number) =>
    minutes === 10080 ? 'Week' : minutes === 300 ? '5 hours' : minutes ? `${Math.round(minutes / 60)} hours` : 'Limit',
  used: (n: number) => `${n}% used`,
  gone: (n: number) => `${n}% of the time gone`,
  resets: (t: string) => `Resets ${t}`,
  old: 'The last record is older than its reset time, so the real figure is not known until Codex runs again.',
  steps: {
    '0': 'On pace.',
    '1': 'Ahead of pace. Claude takes over more of the ordinary work.',
    '2': 'Far ahead of pace. Codex is kept for Max quality work.',
    '3': '85% or more used. Claude asks you before any Codex run.',
    '4': 'Limit reached.',
    resumed: 'The last record shows the limit, but you let Codex run again.',
    unknown: 'Usage is not known.',
  } as Record<string, string>,
  paceAsk: 'Ahead of pace. Claude is your tighter plan, so it asks you before taking work over.',
  credits: 'Extra credits are on: Codex can go past the plan and spend them.',
  checking: 'Checking…',
  check: 'Check now',
  checked: (ago: string) => `Checked ${ago}`,
  now: 'just now',
  minutes: (n: number) => `${n} min ago`,
  hours: (n: number) => `${n} h ago`,
  days: (n: number) => `${n} d ago`,
  account: { main: 'Main account', backup: 'Backup account' },
  inUse: 'in use',
  first: 'Which account runs use first',
  auto: 'Automatic',
  firstAuto: 'Your saved plan decides. When one account is out, runs use the other.',
  firstChosen: 'Your choice, until you press Automatic. When it is out, runs use the other.',
  otherFree: 'The other account has plenty left, so nothing changes yet.',
  noRoom: 'Out for now.',
  backupProblem: (why: string) => `The backup account can't be used: ${why}`,
  stopped: 'Codex is stopped',
  stoppedWhy: 'Nothing starts until you say so. Only press this if Codex should run again.',
  resume: 'Let Codex run again',
  sure: 'Yes, let it run',
  cancel: 'Cancel',
  modes: 'Modes',
  chat: 'This chat',
  everywhere: 'Every project',
  chatNote: 'Claude gets a change with your next message.',
  everyNote: "Saved as your default. A project's own rules still come first.",
  spend: 'What to spend',
  lead: 'Who leads',
  reset: 'Use the saved modes',
  about: {
    'Codex-first': 'Codex plans and builds. Easiest on your Claude plan.',
    'Claude-first': 'Claude plans and builds. Spares your ChatGPT plan.',
    'Best value': 'Less effort, one round of fixes.',
    'Two lanes': 'Both build separate pieces at once. The other one reviews.',
    'Max quality': 'The most thinking, and reviews from both models.',
    Auto: 'Follows the choice above.',
    Supervisor: 'Claude plans and builds. Codex reviews and can veto.',
    Planner: "Codex plans what isn't obvious and reviews. Claude builds and tests.",
    Lead: 'Codex plans a longer project and builds it in batches. Claude checks each one.',
  } as Record<string, string>,
  always: 'Big, risky and creative work always runs in Max quality.',
  noPlans: 'Your plans are not saved yet. Type /codex-handoff:plans to set them up.',
  plans: 'Your plans',
  carryOn: 'When Codex is out, Claude carries on with ordinary work.',
  waits: 'When Codex is out, work waits for you.',
  running: 'Working now',
  idle: "Codex isn't working on anything right now.",
  working: (n: number) => (n === 1 ? 'Codex is working' : `Codex is working on ${n} things`),
  via: { handoff: 'codex-handoff', app: 'Codex app', other: '' },
  lasts: (m: number) => (m < 1 ? 'just started' : m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${m % 60} min`),
  helpers: (n: number) => (n === 1 ? '1 helper' : `${n} helpers`),
  quiet: (m: number) => `no sign of life for ${m} min`,
  more: (n: number) => `${n} more`,
  details: 'Details',
  hide: 'Hide',
  recent: 'Latest runs',
  none: 'No Codex runs yet.',
  week: 'Last 7 days',
  runs: (n: number) => `${n} runs`,
  tokens: (n: number) => `${compact(n)} tokens`,
  reviews: (n: number, found: number, confirmed: number) =>
    `${n} reviews recorded: ${found} problems found, ${confirmed} confirmed`,
  kinds: { build: 'build', read: 'read', fix: 'fix' } as Record<string, string>,
  took: (n: string) => `${n} min`,
  failed: 'failed',
  saved: (mode: string) => `Saved: ${mode}`,
  set: (mode: string) => `${mode}, from your next message`,
  failedScript: 'The check did not work',
  opened: 'The Codex panel is open.',
}

const ko: typeof en = {
  title: 'Codex',
  other: 'English',
  usage: '사용량',
  window: minutes =>
    minutes === 10080 ? '주간' : minutes === 300 ? '5시간' : minutes ? `${Math.round(minutes / 60)}시간` : '한도',
  used: n => `${n}% 사용`,
  gone: n => `기간의 ${n}% 지남`,
  resets: t => `${t} 초기화`,
  old: '마지막 기록이 초기화 시각보다 오래되어, Codex가 다시 실행되기 전에는 실제 사용량을 알 수 없습니다.',
  steps: {
    '0': '적정 속도입니다.',
    '1': '적정 속도보다 빠릅니다. 일반 작업은 Claude가 더 많이 맡습니다.',
    '2': '적정 속도보다 훨씬 빠릅니다. Codex는 Max quality 작업에만 씁니다.',
    '3': '85% 이상 사용했습니다. Codex를 실행하기 전에 Claude가 먼저 묻습니다.',
    '4': '한도에 도달했습니다.',
    resumed: '마지막 기록은 한도 도달이지만, 다시 실행하도록 허용하셨습니다.',
    unknown: '사용량을 알 수 없습니다.',
  },
  paceAsk: '적정 속도보다 빠릅니다. 아껴야 할 플랜이 Claude 쪽이라, 작업을 넘겨받기 전에 Claude가 먼저 묻습니다.',
  credits: '추가 크레딧이 켜져 있어, 플랜 한도를 넘으면 크레딧이 사용될 수 있습니다.',
  checking: '확인 중…',
  check: '지금 확인',
  checked: ago => `${ago} 확인`,
  now: '방금',
  minutes: n => `${n}분 전`,
  hours: n => `${n}시간 전`,
  days: n => `${n}일 전`,
  account: { main: '기본 계정', backup: '예비 계정' },
  inUse: '사용 중',
  first: '먼저 쓸 계정',
  auto: '자동',
  firstAuto: '저장된 설정을 따릅니다. 한 계정이 바닥나면 다른 계정을 씁니다.',
  firstChosen: '직접 고른 계정입니다. 자동을 누를 때까지 유지되고, 바닥나면 다른 계정을 씁니다.',
  otherFree: '다른 계정에 여유가 있어 아직 달라지는 것은 없습니다.',
  noRoom: '지금은 한도가 남아 있지 않습니다.',
  backupProblem: why => `예비 계정을 사용할 수 없습니다: ${why}`,
  stopped: 'Codex가 정지되었습니다',
  stoppedWhy: '허락하시기 전에는 아무것도 실행되지 않습니다. Codex를 다시 실행해도 될 때만 누르세요.',
  resume: 'Codex 다시 실행 허용',
  sure: '네, 허용합니다',
  cancel: '취소',
  modes: '모드',
  chat: '이 대화',
  everywhere: '모든 프로젝트',
  chatNote: '바꾼 내용은 다음 메시지를 보낼 때 Claude에게 전달됩니다.',
  everyNote: '기본값으로 저장됩니다. 프로젝트에 따로 정한 규칙이 있으면 그 규칙이 우선합니다.',
  spend: '사용량 조절',
  lead: '누가 이끌지',
  reset: '저장된 모드 사용',
  about: {
    'Codex-first': 'Codex가 계획하고 만듭니다. Claude 사용량을 가장 아낄 수 있습니다.',
    'Claude-first': 'Claude가 계획하고 만듭니다. ChatGPT 사용량을 아낄 수 있습니다.',
    'Best value': '사용량을 줄입니다. 수정은 한 번만 합니다.',
    'Two lanes': 'Claude와 Codex가 서로 다른 부분을 동시에 만들고, 만들지 않은 쪽이 검토합니다.',
    'Max quality': '가장 깊이 생각하고, 두 모델이 모두 검토합니다.',
    Auto: '위에서 고른 모드를 따릅니다.',
    Supervisor: 'Claude가 계획하고 만듭니다. Codex는 검토하고, 문제가 있으면 막을 수 있습니다.',
    Planner: '방법이 분명하지 않은 일은 Codex가 계획하고 검토합니다. Claude가 만들고 테스트합니다.',
    Lead: 'Codex가 긴 프로젝트를 계획하고 나누어 만듭니다. Claude가 단계마다 확인합니다.',
  },
  always: '크거나 위험한 작업과 창작 작업은 항상 Max quality로 진행합니다.',
  noPlans: '아직 플랜이 저장되지 않았습니다. /codex-handoff:plans 를 입력해 설정하세요.',
  plans: '내 플랜',
  carryOn: 'Codex가 바닥나면 일반 작업은 Claude가 계속합니다.',
  waits: 'Codex가 바닥나면 작업이 멈추고 결정을 기다립니다.',
  running: '지금 작업 중',
  idle: 'Codex가 지금 하고 있는 작업이 없습니다.',
  working: n => (n === 1 ? 'Codex 작업 중' : `Codex 작업 ${n}개 진행 중`),
  via: { handoff: 'codex-handoff', app: 'Codex 앱', other: '' },
  lasts: m => (m < 1 ? '방금 시작' : m < 60 ? `${m}분째` : `${Math.floor(m / 60)}시간 ${m % 60}분째`),
  helpers: n => `도우미 ${n}개`,
  quiet: m => `${m}분 동안 응답 없음`,
  more: n => `외 ${n}개`,
  details: '자세히',
  hide: '숨기기',
  recent: '최근 실행',
  none: '아직 Codex 실행 기록이 없습니다.',
  week: '최근 7일',
  runs: n => `실행 ${n}회`,
  tokens: n => `토큰 ${compactKo(n)}`,
  reviews: (n, found, confirmed) => `기록된 검토 ${n}회: 문제 ${found}개 발견, ${confirmed}개 확인`,
  kinds: { build: '제작', read: '읽기', fix: '수정' },
  took: n => `${n}분`,
  failed: '실패',
  saved: mode => `저장됨: ${mode}`,
  set: mode => `다음 메시지부터 ${mode}`,
  failedScript: '확인하지 못했습니다',
  opened: 'Codex 패널을 열었습니다.',
}

export type Words = typeof en
export const words: Record<Lang, Words> = { en, ko }

export function ago(w: Words, ms: number): string {
  const m = Math.floor(ms / 60_000)
  return m < 1 ? w.now : m < 60 ? w.minutes(m) : m < 2880 ? w.hours(Math.floor(m / 60)) : w.days(Math.floor(m / 1440))
}

/** What an account's usage means now. */
export function status(w: Words, one: AccountUsage, usage: Usage | null, tighter: string | undefined): string {
  if (usage && usage.accounts.length > 1) {
    if (!one.hasRoom) return w.noRoom
    if (one.account === usage.account && usage.isOtherFree && ['1', '2', '3'].includes(one.step)) return w.otherFree
    if (one.account !== usage.account && one.step !== 'unknown') return ''
  }
  return pace(w, one.step, tighter)
}

function pace(w: Words, step: string, tighter: string | undefined): string {
  if ((step === '1' || step === '2') && tighter?.toLowerCase() === 'claude') return w.paceAsk
  return w.steps[step] ?? w.steps.unknown ?? ''
}
