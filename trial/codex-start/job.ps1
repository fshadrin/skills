# The command Codex calls. Plain PowerShell, so that Codex can match it to one rule.
$env:START_SEND = ''
& "$env:ProgramFiles\Git\bin\bash.exe" "$PSScriptRoot/job.sh" @args
exit $LASTEXITCODE
