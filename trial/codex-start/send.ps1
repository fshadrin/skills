# Pushes a finished job's branch. Kept apart from job.ps1: this one asks every time.
$env:START_SEND = 'yes'
& "$env:ProgramFiles\Git\bin\bash.exe" "$PSScriptRoot/job.sh" send @args
exit $LASTEXITCODE
