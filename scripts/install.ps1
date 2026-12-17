# Player-facing build for the release kit ("Build Thrill Kill.bat").
#
# The kit holds no game code. This script gets the RetroPorting toolchain
# (once), asks for YOUR Thrill Kill disc image, then runs scripts\setup.ps1,
# which recompiles the game from that disc and builds it on this PC.
#
#   powershell -ExecutionPolicy Bypass -File scripts\install.ps1 [-Cue "C:\path\Thrill Kill (USA).cue"]
#     -NoPause   do not wait for Enter at the end (unattended runs)
#     -RecompLauncher  RecompLauncher's setup step (recomplauncher.json
#                prepare, via scripts\recomplauncher-prepare.cmd): no window
#                or questions, "progress <0-1> <text>" lines, "wrong-input
#                game <reason>" for a wrong disc, no shortcuts, and
#                "progress 1 Already built" when this kit was already built
#                from this disc. Implies -NoPause.
#
# Environment:
#   PSXRECOMP_TOOLCHAIN_DIR  use this toolchain instead of finding or downloading one
#   JOBS                     build parallelism (setup.ps1 picks one per 4 GB of RAM)
[CmdletBinding()]
param([string]$Cue, [switch]$NoPause, [switch]$RecompLauncher)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # Invoke-WebRequest is very slow with the progress bar
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

# Pinned toolchain: RetroPorting cmake-clang-v1, the version this release was
# built and tested with.
$TcVersion = "1.0.14"
$TcUrl = "https://github.com/RetroPortingToolKit/RetroPorting-Toolchains/releases/download/v$TcVersion/cmake-clang-v1-windows-x64.zip"
$TcSha256 = "28da9742385e7ff875b3d9311e8ed89dbdc84f27b6ecba2bc0d0acc11f6d2b4d"
$TcSize = 209497009

if ($RecompLauncher) { $NoPause = $true }
function Step([string]$m, [double]$p = -1) {
    Write-Host "== $m ==" -ForegroundColor Cyan
    if ($RecompLauncher -and $p -ge 0) { [Console]::Out.WriteLine(("progress {0} {1}" -f $p.ToString([Globalization.CultureInfo]::InvariantCulture), $m)) }
}
function Fail([string]$m) {
    Write-Host "install: $m" -ForegroundColor Red
    if (-not $NoPause) { Read-Host "Press Enter to close" | Out-Null }
    exit 1
}

Write-Host ""
Write-Host "Thrill Kill Recompiled - build from your own disc" -ForegroundColor Yellow
Write-Host "This kit contains no game code or data. It needs your own Thrill Kill (USA)"
Write-Host "disc image (.cue + .bin) and builds the game on this PC (a few minutes)."
Write-Host ""

# --- already built? (RecompLauncher) ---------------------------------------
# RecompLauncher runs this step again after every release it installs. When
# ThrillKill\ was built by this kit from this same disc, there is nothing to do.
# The stamp is removed before a build starts and written only once it ends.
$Stamp = Join-Path $Root "ThrillKill\recomplauncher-build.txt"
$StampText = $null
if ($RecompLauncher) {
    if (-not $Cue -or -not (Test-Path -LiteralPath $Cue -PathType Leaf) -or $Cue -notmatch '\.cue$') {
        [Console]::Out.WriteLine("wrong-input game Pick the .cue file of your Thrill Kill (USA) disc image, with its .bin beside it.")
        exit 3
    }
    $cueItem = Get-Item -LiteralPath $Cue
    $kitVer = Join-Path $Root "kit-version.txt"
    $ver = if (Test-Path $kitVer) { (Get-Content -Raw $kitVer).Trim() } else { "no kit-version.txt" }
    $StampText = "$ver`n$($cueItem.FullName)`n$($cueItem.Length) $($cueItem.LastWriteTimeUtc.Ticks)"
    $builtExe = Join-Path $Root "ThrillKill\Thrill_Kill.exe"
    if ((Test-Path $builtExe) -and (Test-Path $Stamp) -and ((Get-Content -Raw $Stamp).Trim() -eq $StampText.Trim())) {
        [Console]::Out.WriteLine("progress 1 Already built")
        exit 0
    }
    if (Test-Path $Stamp) { Remove-Item -Force $Stamp }
}

# --- file dates -----------------------------------------------------------
# A zip made in another time zone can unpack with dates in the future; CMake
# and Ninja then re-run configure forever ("Re-running CMake..."). Bring any
# such file back to now. Skips the downloaded toolchain and the build output.
Step "File dates" 0.02
$now = Get-Date
$future = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -gt $now -and $_.FullName -notmatch '\\(toolchain|build-release|build-recompiler|ThrillKill)\\' })
foreach ($f in $future) { try { $f.LastWriteTime = $now } catch { } }
Write-Host "  $($future.Count) file(s) had future dates"

# --- toolchain ------------------------------------------------------------
Step "Toolchain" 0.05
function Test-Toolchain([string]$d) { $d -and (Test-Path "$d\bin\cmake.exe") -and (Test-Path "$d\python\python.exe") }
$tc = $null
foreach ($cand in @($env:PSXRECOMP_TOOLCHAIN_DIR, (Join-Path $Root "toolchain"), "$env:USERPROFILE\retcomm-toolchain")) {
    if (Test-Toolchain $cand) { $tc = $cand; break }
}
if ($tc) {
    Write-Host "  using $tc"
} else {
    $tc = Join-Path $Root "toolchain"
    $zip = Join-Path $Root "toolchain-download.zip"
    Write-Host "  downloading cmake-clang-v1 $TcVersion ($([math]::Round($TcSize / 1MB)) MB)..."
    Write-Host "  from $TcUrl"
    try {
        # curl.exe ships with Windows 10 1803+ and shows progress; fall back to Invoke-WebRequest.
        if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
            & curl.exe -L --fail --retry 3 -o $zip $TcUrl
            if ($LASTEXITCODE -ne 0) { throw "curl exited $LASTEXITCODE" }
        } else {
            Invoke-WebRequest -Uri $TcUrl -OutFile $zip -UseBasicParsing
        }
    } catch { Fail "toolchain download failed: $_" }
    Write-Host "  checking SHA-256..."
    $h = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
    if ($h -ne $TcSha256) { Remove-Item $zip -Force; Fail "toolchain download is corrupt (SHA-256 $h). Run again." }
    Write-Host "  unpacking..."
    $tmp = Join-Path $Root "toolchain-unpack"
    if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
    Expand-Archive -LiteralPath $zip -DestinationPath $tmp
    # The zip holds either the toolchain itself or one top-level folder.
    $inner = $tmp
    $kids = @(Get-ChildItem $tmp)
    if ($kids.Count -eq 1 -and $kids[0].PSIsContainer) { $inner = $kids[0].FullName }
    if (Test-Path $tc) { Remove-Item -Recurse -Force $tc }
    Move-Item $inner $tc
    if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
    Remove-Item $zip -Force
    if (-not (Test-Toolchain $tc)) { Fail "toolchain unpacked to $tc but cmake.exe / python.exe are missing" }
    Write-Host "  installed to $tc"
}
$env:PSXRECOMP_TOOLCHAIN_DIR = $tc

# --- disc -----------------------------------------------------------------
Step "Disc" 0.2
if (-not $Cue) {
    $remembered = Join-Path $Root "disc.cfg"
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = "Choose your Thrill Kill (USA) disc image (.cue)"
    $dlg.Filter = "CUE sheet (*.cue)|*.cue"
    if (Test-Path $remembered) {
        $prev = (Get-Content $remembered -TotalCount 1).Trim()
        if ($prev -and (Test-Path -LiteralPath $prev)) { $dlg.InitialDirectory = Split-Path -Parent $prev; $dlg.FileName = Split-Path -Leaf $prev }
    }
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { Fail "no disc image chosen" }
    $Cue = $dlg.FileName
}
Write-Host "  $Cue"

# --- recompile and build ------------------------------------------------
if ($RecompLauncher) { [Console]::Out.WriteLine("progress 0.25 Recompiling and building the game (several minutes)") }
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "setup.ps1") $Cue
if ($LASTEXITCODE -eq 3 -and $RecompLauncher) {
    [Console]::Out.WriteLine("wrong-input game This is not the Thrill Kill (USA) disc image this build needs, or its .bin is missing.")
    exit 3
}
if ($LASTEXITCODE -ne 0) { Fail "the build stopped (see the messages above)" }

# --- tidy play folder -----------------------------------------------------
# Only what the game needs, away from build-release's clutter. Rerunning keeps
# the player's settings and memory cards there.
Step "Play folder" 0.95
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "make_play_folder.ps1") -Dest (Join-Path $Root "ThrillKill")
if ($LASTEXITCODE -ne 0) { Fail "could not make the ThrillKill play folder" }

if ($RecompLauncher) {
    if (-not (Test-Path (Join-Path $Root "ThrillKill\Thrill_Kill.exe"))) { Fail "Thrill_Kill.exe not found in the ThrillKill play folder" }
    [IO.File]::WriteAllText($Stamp, $StampText + "`n")
    [Console]::Out.WriteLine("progress 1 Thrill Kill is built")
    exit 0
}

# --- shortcuts to the game ------------------------------------------------
# The exe finds its disc (disc.cfg) and game.toml beside itself, so a plain
# shortcut starting in the play folder is all a player needs.
Step "Shortcuts"
$exe = Get-ChildItem -Path (Join-Path $Root "ThrillKill") -Filter "Thrill_Kill*.exe" -File | Select-Object -First 1
if (-not $exe) { Fail "Thrill_Kill.exe not found in the ThrillKill play folder" }
function New-GameShortcut([string]$lnkPath) {
    # Shell.Application, not WScript.Shell: that one fails on letters outside the
    # PC's own code page. It fills in an existing (here empty) .lnk file.
    [IO.File]::WriteAllBytes($lnkPath, [byte[]]@())
    $dir = (New-Object -ComObject Shell.Application).NameSpace([string](Split-Path -Parent $lnkPath))
    $l = $dir.ParseName([string](Split-Path -Leaf $lnkPath)).GetLink
    $l.Path = $exe.FullName
    $l.WorkingDirectory = $exe.DirectoryName
    $l.SetIconLocation($exe.FullName, 0)
    $l.Description = "Thrill Kill Recompiled"
    $l.Save($lnkPath)
    Write-Host "  $lnkPath"
}
New-GameShortcut (Join-Path $Root "Thrill Kill.lnk")
if (-not $NoPause) {
    $ans = Read-Host "  Add a Thrill Kill shortcut to your desktop too? [Y/n]"
    if ($ans -notmatch '^\s*[nN]') {
        New-GameShortcut (Join-Path ([Environment]::GetFolderPath("Desktop")) "Thrill Kill.lnk")
    }
}

Write-Host ""
Write-Host "Thrill Kill is built. Start it with the 'Thrill Kill' shortcut" -ForegroundColor Green
Write-Host "(or ThrillKill\$($exe.Name)). Your memory cards are in ThrillKill\saves." -ForegroundColor Green
if (-not $NoPause) { Read-Host "Press Enter to close" | Out-Null }
