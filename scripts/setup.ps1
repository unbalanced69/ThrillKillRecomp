# One-command setup: build the recompiler, extract and verify the game's
# executables from YOUR disc image, recompile them, and build the game.
#
#   powershell -ExecutionPolicy Bypass -File scripts\setup.ps1 "C:\path\Thrill Kill (USA).cue"
#
# Environment:
#   PSXRECOMP_TOOLCHAIN_DIR  RetroPorting cmake-clang toolchain (default %USERPROFILE%\retcomm-toolchain)
#   PSXRECOMP_FRAMEWORK      use another psxrecomp tree instead of the psxrecomp/ submodule
#   JOBS                     build parallelism (default: one job per 4 GB of RAM, capped at cores)
#   TK_SKIP_VERIFY=1        skip SHA-1 checks (other disc revisions; untested)
#   BUILD_DIR                build directory (default build-release; gitignored)
[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$Cue)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
# CMake writes long build commands to UTF-8 .bat files, and cmd reads those in the
# console's code page: without this the build fails in folders with accented letters.
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }

# Known release: Thrill Kill (USA), SLUS-00752 (unreleased; the widely
# circulated build). SLUS_007.52 is the boot loader, GAME.EXE the main
# program, PSXDATA/KILLS/*/K*.BIN the per-character kill-move code overlays.
$KnownTrackSha1 = "413bc43ac24740ff17d96a64be7d16a79b909a5a"
$KnownExeSha1 = @{
    "SLUS_007.52" = "e1b52feb6e7d6f649f1936d8e6ab250dbaae9a53"
    "GAME.EXE" = "0b605d136b734e82bf699ca48f019f052d616da8"
    "PSXDATA/KILLS/APE/KAPE.BIN" = "40e6311467d2025868dee944e8d42957f9598290"
    "PSXDATA/KILLS/CANIBAL/KCAN.BIN" = "8e483ca48a70856457b240383abc76fbe7fd35d1"
    "PSXDATA/KILLS/CONTORT/KCNT.BIN" = "d8a4a570b3678ff9ed75257ce7b60c34e41ca90d"
    "PSXDATA/KILLS/DEMON/KDMN.BIN" = "491bce260d39ee7103fa805c256cfbc6ed5eff4f"
    "PSXDATA/KILLS/DOCTOR/KDOC.BIN" = "03d33dc14bebf595c2a7f9f43c820957cede4b03"
    "PSXDATA/KILLS/DOMINA/KDOM.BIN" = "dc3df26c896837ca1332127a3c6850fa0c7cb300"
    "PSXDATA/KILLS/FIRE/KFIR.BIN" = "1d3d9f615a1439f570b04121e6453eb2a6d4a304"
    "PSXDATA/KILLS/HAFFHAFF/KHAF.BIN" = "109ab1691aab867a1bbca9a3993db9bc3e5d4ae9"
    "PSXDATA/KILLS/IMP/KIMP.BIN" = "fd6a6b45d4f58a0781c1d6003d19e179d9996228"
    "PSXDATA/KILLS/JESTER/KJES.BIN" = "26ca4dbf6d3b6b9a5ebaaefc97dcb5e7e1a3975f"
    "PSXDATA/KILLS/TORTURE/KTOR.BIN" = "953f80399dde8de4ecc753cad9a6f72d0e338ce0"
}

function Step([string]$m) { Write-Host "== $m ==" -ForegroundColor Cyan }
# Exit 3 = the disc image is wrong or incomplete (install.ps1 -RecompLauncher
# reports it as the player's pick); anything else is 1.
function Fail([string]$m, [int]$code = 1) { Write-Host "setup: $m" -ForegroundColor Red; exit $code }
function Run([string]$exe, [string[]]$argv) {
    & $exe @argv
    if ($LASTEXITCODE -ne 0) { Fail "$exe $($argv -join ' ') exited $LASTEXITCODE" }
}

# --- toolchain ------------------------------------------------------------
$tc = if ($env:PSXRECOMP_TOOLCHAIN_DIR) { $env:PSXRECOMP_TOOLCHAIN_DIR } else { "$env:USERPROFILE\retcomm-toolchain" }
if (-not (Test-Path "$tc\bin\cmake.exe")) {
    Fail "toolchain not found at $tc. Download cmake-clang-v1-windows-x64.zip from https://github.com/RetroPortingToolKit/RetroPorting-Toolchains/releases and unzip it there (or set PSXRECOMP_TOOLCHAIN_DIR)."
}
$env:PSXRECOMP_TOOLCHAIN_DIR = $tc; $env:RETCOMM_TOOLCHAIN_DIR = $tc
$gitBin = @("C:\Program Files\Git\cmd", "C:\Program Files\Git\bin") -join ";"
# Toolchain bin first: a foreign libstdc++ earlier on PATH breaks the tools
# (psxrecomp/docs/WINDOWS_TOOLCHAIN_TRAPS.md).
$env:Path = "$tc\bin;$tc\python;$gitBin;$env:Path"
$env:CC = "$tc\bin\clang.exe"; $env:CXX = "$tc\bin\clang++.exe"
$env:AR = "$tc\bin\llvm-ar.exe"; $env:RANLIB = "$tc\bin\llvm-ranlib.exe"
$env:RETCOMM_PYTHON = "$tc\python\python.exe"
$env:PYTHONHOME = $null; $env:PYTHONPATH = $null; $env:PYTHONNOUSERSITE = "1"
$env:ZLIB_ROOT = "$tc\deps"; $env:SDL3_DIR = "$tc\deps\lib\cmake\SDL3"
$Python = "$tc\python\python.exe"

$jobs = $env:JOBS
if (-not $jobs) {
    $gb = [math]::Floor((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $jobs = [math]::Max(1, [math]::Min([math]::Floor($gb / 4), [Environment]::ProcessorCount))
}
$env:CMAKE_BUILD_PARALLEL_LEVEL = "$jobs"
$BuildDir = if ($env:BUILD_DIR) { $env:BUILD_DIR } else { "build-release" }

# --- framework ------------------------------------------------------------
Step "Framework"
if ($env:PSXRECOMP_FRAMEWORK) {
    $Fw = (Resolve-Path $env:PSXRECOMP_FRAMEWORK).Path
    Write-Host "  using PSXRECOMP_FRAMEWORK=$Fw"
} else {
    $Fw = Join-Path $Root "psxrecomp"
    if (-not (Test-Path "$Fw\runtime\runtime.cmake") -or -not (Test-Path "$Root\recomp-ui\src")) {
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Fail "git not found (install Git for Windows) and psxrecomp/ or recomp-ui/ is missing" }
        Write-Host "  fetching submodules"
        Run git @("-C", $Root, "submodule", "update", "--init", "--recursive")
    }
}
# The recompiler itself, as the framework's tools/ci/build_emitters.sh builds
# it, but without bash: players may not have Git, the toolchain's busybox bash
# cannot run that script, and Git's bash hands CMake /e/... paths when a folder
# name starts with "~".
$tcFwd = $tc.Replace("\", "/")
Run "$tc\bin\cmake.exe" @("-S", "$Fw\recompiler".Replace("\", "/"), "-B", "build-recompiler", "-G", "Ninja",
    "-DCMAKE_BUILD_TYPE=Release", "-DPSXRECOMP_STATIC_CLI=ON",
    "-DCMAKE_C_COMPILER=$tcFwd/bin/clang.exe", "-DCMAKE_CXX_COMPILER=$tcFwd/bin/clang++.exe")
Run "$tc\bin\cmake.exe" @("--build", "build-recompiler", "--target", "psxrecomp-game", "psxrecomp-bios", "-j$jobs")

# --- disc -----------------------------------------------------------------
Step "Disc"
if (-not (Test-Path -LiteralPath $Cue)) { Fail "cue not found: $Cue" 3 }
$CueAbs = (Resolve-Path -LiteralPath $Cue).Path
$trackLine = Select-String -LiteralPath $CueAbs -Pattern 'FILE\s+"(.+)"' | Select-Object -First 1
if (-not $trackLine) { Fail "no FILE line in $CueAbs" 3 }
$Bin = Join-Path (Split-Path -Parent $CueAbs) $trackLine.Matches[0].Groups[1].Value
if (-not (Test-Path -LiteralPath $Bin)) { Fail "data track missing: $Bin" 3 }

$skip = $env:TK_SKIP_VERIFY -eq "1"
if (-not $skip) {
    Write-Host "  hashing data track (SHA-1)..."
    $h = (Get-FileHash -LiteralPath $Bin -Algorithm SHA1).Hash.ToLower()
    if ($h -ne $KnownTrackSha1) { Fail "data track SHA-1 $h is not the known USA release ($KnownTrackSha1). Set TK_SKIP_VERIFY=1 to try anyway." 3 }
    Write-Host "  data track OK"
}

Step "Extract executables"
$DiscDir = Join-Path $Root "disc"
$lines = & $Python -I (Join-Path $PSScriptRoot "extract_disc.py") $CueAbs --out $DiscDir --extra "PSXDATA/KILLS/*/K*.BIN"
if ($LASTEXITCODE -ne 0) { Fail "extract_disc.py failed" }
foreach ($l in $lines) {
    Write-Host "  $l"
    $parts = $l -split ' '
    if ($parts[0] -eq "boot") { continue }
    $want = $KnownExeSha1[$parts[0]]
    if ($skip) { continue }
    if (-not $want) { Fail "unexpected executable $($parts[0]) on disc; set TK_SKIP_VERIFY=1 to continue" 3 }
    if ($parts[1] -ne $want) { Fail "$($parts[0]) SHA-1 $($parts[1]) != $want" 3 }
}

# --- recompile ------------------------------------------------------------
Step "Recompile (generate)"
Run $Python @("$Fw\psxrecomp_cli.py", "generate", "--config", "game.toml", "--project-root", ".", "--disc", $CueAbs)

# --- build ----------------------------------------------------------------
Step "Build ($jobs jobs) -> $BuildDir"
$rebuild = @("$Fw\psxrecomp_cli.py", "rebuild", "--config", "game.toml", "--project-root", ".", "--build-dir", $BuildDir, "--no-pgo")
if ($env:PSXRECOMP_FRAMEWORK) { $rebuild += @("--cmake-extra", "-DPSXRECOMP_ROOT=$Fw") }
Run $Python $rebuild

# --- ahead-of-time native code for runtime-loaded executables -----------
# SLUS_007.52 (boot loader) is recompiled above. GAME.EXE is loaded by the
# loader at run time, so it is compiled here from the disc into the runtime's
# overlay cache; without this it still runs, on the interpreter.
Step "AOT: GAME.EXE -> $BuildDir\cache"
$aot = Join-Path $Root "work\aot"
New-Item -ItemType Directory -Force $aot | Out-Null
$rec = Join-Path $Root "build-recompiler\psxrecomp-game.exe"
# -X utf8: these print paths, and -E ignores PYTHONIOENCODING / PYTHONUTF8.
Run $Python @("-X", "utf8", "-E", "-s", "$Fw\tools\aot_overlay_spike\extract_generic.py", "--game-toml", (Join-Path $Root "game.toml"),
    "--recompiler", $rec, "--disc", $CueAbs, "--out", "$aot\disc-records.json", "--tmp", "$aot\extraction")
$flavor = (Get-Content (Join-Path $BuildDir "psxrecomp_overlay_flavor-psx-runtime.txt") -TotalCount 1).Trim()
# GAME.EXE is one 94 MB C file: as one unit it is a single ~10-minute compile.
# The object cache splits it into ~400 units compiled on $jobs threads and
# keeps them for the next build; keyed by the compiler, so a new toolchain
# never reuses old objects.
$objKey = "clang-" + (Get-FileHash -Algorithm SHA256 "$tc\bin\clang.exe").Hash
# Exit code 2 = some supplementary fragment batches failed; the main shards
# still build and the rest stays interpreted. Anything else is fatal.
& $Python -X utf8 -E -s "$Fw\tools\compile_overlays.py" --captures "$aot\disc-records.json" --game-toml (Join-Path $Root "game.toml") `
    --recompiler $rec --runtime-include "$Fw\runtime\include" --out-dir (Join-Path $BuildDir "cache") `
    --compiler gcc --gcc "$tc\bin\clang.exe" --flavor $flavor --jobs $jobs `
    --release-object-cache "$aot\objects" $objKey
if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 2) { Fail "compile_overlays.py exited $LASTEXITCODE" }

# --- remember the disc so the game streams levels / XA / STR from it -----
$exe = Get-ChildItem -Path $BuildDir -Filter "Thrill_Kill*.exe" -File | Select-Object -First 1
if (-not $exe) { Fail "built executable not found in $BuildDir" }
[IO.File]::WriteAllText((Join-Path $exe.DirectoryName "disc.cfg"), $CueAbs + "`n")
[IO.File]::WriteAllText((Join-Path $Root "disc.cfg"), $CueAbs + "`n")

$left = Get-Process -Name cc1, cc1plus, clang, "clang++", ninja, cmake -ErrorAction SilentlyContinue
if ($left) { Write-Warning "compiler processes still running: $(($left | ForEach-Object { "$($_.Name)#$($_.Id)" }) -join ', ')" }

Step "Done"
Write-Host "  game: $($exe.FullName)"
Write-Host "  play: .\ThrillKill.ps1"
