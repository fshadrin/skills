// Windows only: finds Git Bash as the control panel does, outside Git Bash, and runs the script with it.
// Run from PowerShell: node --experimental-strip-types tests/panel-bash.mjs
import { spawnSync } from 'node:child_process'
import { gitBash, parseUsage } from '../hooks/panel-data.ts'

const run = (file, ...args) => spawnSync(file, args, { encoding: 'utf8', timeout: 120_000 })
const where = run('git', '--exec-path').stdout
const bash = gitBash(where)
console.log(`${where.trim()} -> ${bash}`)
if (!bash) process.exit(1)
const start = Date.now()
const { status, stdout, stderr } = run(bash, 'skills/codex-handoff/cx.sh', 'panel')
console.log(`${stdout}${stderr}exit ${status}, ${Date.now() - start} ms`)
process.exit(status === 0 && parseUsage(stdout, start) ? 0 : 1)
