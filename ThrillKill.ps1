# Launch the recompiled game. Extra arguments pass through to the runtime
# (e.g. --no-launcher, --renderer software, --headless).
#
#   TK_DISC      disc image (.cue) to stream from; default: the one scripts\setup.ps1 recorded
#   BUILD_DIR     build directory (default build-release)
#   TK_NO_LOG=1   do not save the session log
#
# Each run's diagnostic output (netplay link, input delay, rollbacks, stalls)
# is saved to <build>\logs\session-<date>-<time>.log (stderr: netplay, rollback,
# stalls) and ...-stdout.log (startup, settings). The newest 10 sessions are kept.
$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$BuildDir = if ($env:BUILD_DIR) { $env:BUILD_DIR } else { Join-Path $Root "build-release" }
$exe = Get-ChildItem -Path $BuildDir -Filter "Thrill_Kill*.exe" -File -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $exe) { Write-Error "No build found in $BuildDir. Run scripts\setup.ps1 <your .cue> first."; exit 1 }

$disc = $env:TK_DISC
if (-not $disc) {
    $cfg = Join-Path $exe.DirectoryName "disc.cfg"
    if (Test-Path $cfg) { $disc = (Get-Content $cfg -TotalCount 1).Trim() }
}
$argv = @("--game", (Join-Path $exe.DirectoryName "game.toml"))
if ($disc) { $argv += @("--disc", $disc) }
if ($env:TK_NO_LOG -eq "1") {
    & $exe.FullName @argv @args
    exit $LASTEXITCODE
}
# The game is a GUI program, so its stderr only survives when redirected.
$logDir = Join-Path $exe.DirectoryName "logs"
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir ("session-{0}.log" -f (Get-Date -Format "yyyyMMdd-HHmmss"))
$out = $log -replace '\.log$', '-stdout.log'
Get-ChildItem $logDir -Filter "session-*.log" | Sort-Object Name -Descending |
    Select-Object -Skip 18 | Remove-Item -Force -ErrorAction SilentlyContinue
$quoted = @($argv + $args) | ForEach-Object {
    $a = [string]$_
    if ($a -match '[\s"]') { '"' + ($a -replace '"', '\"') + '"' } else { $a }
}
$p = Start-Process -FilePath $exe.FullName -ArgumentList $quoted -WorkingDirectory $exe.DirectoryName `
    -RedirectStandardError $log -RedirectStandardOutput $out -NoNewWindow -PassThru -Wait
Write-Host "Session log: $log"
exit $p.ExitCode
