<#
.SYNOPSIS
    Threaded Euphoria Cross-Platform Benchmark Matrix Runner (Windows PowerShell)

.DESCRIPTION
    Automatically discovers and compares:
      .\OldBin\windows-{x86,x64}\{bin,include}   (single-thread upstream Euphoria)
      .\NewBin\windows-{x86,x64}\{bin,include}   (Threaded Euphoria 4.2)

    Optionally invokes Linux benchmarks via WSL (`-OS all` or `-OS linux`) and
    merges all measurements into one unified CSV, Markdown comparison report,
    ranked Bottleneck Diagnostic report, and interactive HTML5 chart dashboard.

.EXAMPLE
    .\run_bench.ps1 -Mode eui -Suite single -Default

.EXAMPLE
    .\run_bench.ps1 -Mode both -Arch all -Suite all -Quick

.EXAMPLE
    .\run_bench.ps1 -OS all -Mode both -Suite all -Default
#>

[CmdletBinding()]
param(
    [string]$OldRoot = $(if ($env:OLD_BIN_ROOT) { $env:OLD_BIN_ROOT } else { "" }),
    [string]$NewRoot = $(if ($env:NEW_BIN_ROOT) { $env:NEW_BIN_ROOT } else { "" }),
    [switch]$NoOld,

    [ValidateSet("windows", "linux", "all")]
    [string]$OS      = "windows",

    [ValidateSet("x86", "x64", "all")]
    [string]$Arch    = "all",

    [ValidateSet("eui", "euc", "both")]
    [string]$Mode    = "both",

    [ValidateSet("single", "parallel", "runtime", "all")]
    [string]$Suite   = "all",

    [string]$CCPrefix32 = "",
    [string]$CCPrefix64 = "",
    [switch]$AllowQemu,

    [switch]$Quick,
    [switch]$Default,
    [switch]$Heavy,

    [double]$Scale   = 0,
    [int]$Runs       = 0,
    [int]$Warmup     = -1,
    [int]$Workers    = 0,
    [switch]$Sweep,
    [switch]$KeepBin,
    [int]$CaseTimeout = 120,
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Inv = [System.Globalization.CultureInfo]::InvariantCulture

function Show-Usage {
    @"
Usage: .\run_bench.ps1 [OPTIONS]  (or: run_bench.bat [OPTIONS])

Directory & Matrix options:
  -OldRoot <dir>    Root containing OldBin\windows-{x86,x64}\{bin,include} (default: .\OldBin)
  -NewRoot <dir>    Root containing NewBin\windows-{x86,x64}\{bin,include} (default: .\NewBin)
  -NoOld            Skip OldBin runs (run only NewBin)
  -OS <os>          Target OS: windows | linux | all (default: windows; linux/all uses WSL)
  -Arch <arch>      Target architecture: x86 | x64 | all (default: all)
  -Mode <m>         Execution mode: eui | euc | both (default: both)
  -Suite <s>        Benchmark suite: single | parallel | runtime | all (default: all)
  -CCPrefix32 <p>   Optional MinGW compiler prefix for 32-bit euc.exe (e.g. i686-w64-mingw32-)
  -CCPrefix64 <p>   Optional MinGW compiler prefix for 64-bit euc.exe (e.g. x86_64-w64-mingw32-)
  -AllowQemu        Forward --allow-qemu when running Linux via WSL

Workload options:
  -Quick            Fast preset (scale=0.25, runs=1, warmup=0)
  -Default          Balanced preset (scale=1.0, runs=3, warmup=1)
  -Heavy            Heavy preset suited for euc.exe (scale=4.0, runs=3, warmup=1)
  -Scale <num>      Explicit workload scale multiplier
  -Runs <int>       Explicit timed run count
  -Warmup <int>     Explicit warmup run count
  -Workers <int>    Explicit worker count (or max workers in PAR-02)
  -Sweep            Enable multi-point worker sweep in parallel benchmarks
  -KeepBin          Keep temporary translated euc.exe executables in build_tmp_*
  -CaseTimeout <s>  Per-benchmark execution timeout in seconds (default: 120, 0 = disabled)
  -Help             Show this help message
"@
}

if ($Help) {
    Show-Usage
    exit 0
}

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $ScriptDir

if (-not $OldRoot) { $OldRoot = Join-Path $ScriptDir "OldBin" }
if (-not $NewRoot) { $NewRoot = Join-Path $ScriptDir "NewBin" }

if (-not (Test-Path -LiteralPath $NewRoot -PathType Container)) {
    Write-Error "ERROR: NewBin root not found: $NewRoot"
    Pop-Location
    exit 1
}
$NewRoot = (Resolve-Path -LiteralPath $NewRoot).ProviderPath

$RunOld = -not $NoOld
if ($RunOld -and -not (Test-Path -LiteralPath $OldRoot -PathType Container)) {
    Write-Warning "OldBin root not found at $OldRoot; running NewBin only."
    $RunOld = $false
} elseif ($RunOld) {
    $OldRoot = (Resolve-Path -LiteralPath $OldRoot).ProviderPath
}

# Build benchmark CLI arguments
$Preset = "--default"
if ($Quick) { $Preset = "--quick" }
elseif ($Heavy) { $Preset = "--heavy" }
elseif ($Default) { $Preset = "--default" }

$BenchFlags = New-Object System.Collections.Generic.List[string]
$BenchFlags.Add($Preset)
$BenchFlags.Add("--csv")
if ($Scale -gt 0)   { $BenchFlags.Add("--scale");   $BenchFlags.Add($Scale.ToString($Inv)) }
if ($Runs -ge 1)    { $BenchFlags.Add("--runs");    $BenchFlags.Add($Runs.ToString($Inv)) }
if ($Warmup -ge 0)  { $BenchFlags.Add("--warmup");  $BenchFlags.Add($Warmup.ToString($Inv)) }
if ($Workers -ge 1) { $BenchFlags.Add("--workers"); $BenchFlags.Add($Workers.ToString($Inv)) }
if ($Sweep)         { $BenchFlags.Add("--sweep") }

$Timestamp     = Get-Date -Format "yyyyMMdd_HHmmss"
$ResultsDir    = Join-Path $ScriptDir "results"
$BuildTmpRel   = "build_tmp_$Timestamp"
$BuildTmp      = Join-Path $ScriptDir $BuildTmpRel
$RawCsvRel     = "results\results_$Timestamp.csv"
$ReportMdRel   = "results\report_$Timestamp.md"
$BnMdRel       = "results\bottlenecks_$Timestamp.md"
$ReportHtmlRel = "results\report_$Timestamp.html"
$RawCsv        = Join-Path $ScriptDir $RawCsvRel
$ReportMd      = Join-Path $ScriptDir $ReportMdRel
$BnMd          = Join-Path $ScriptDir $BnMdRel
$ReportHtml    = Join-Path $ScriptDir $ReportHtmlRel

New-Item -ItemType Directory -Force -Path $ResultsDir | Out-Null
New-Item -ItemType Directory -Force -Path $BuildTmp   | Out-Null

$CsvLines = New-Object System.Collections.Generic.List[string]
$CsvLines.Add("target,os,arch,exec_env,mode,suite,case,variant,workers,median_s,min_s,mean_s,metric_val,metric_unit,checksum")

# Auto-detect MinGW GCC capabilities on Windows PATH for euc.exe
$DefaultGccArch = ""
if (Get-Command "gcc" -ErrorAction SilentlyContinue) {
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $gccTarget = (& gcc -dumpmachine 2>$null)
    $ErrorActionPreference = $prevEap
    if ($gccTarget -match "x86_64|amd64") { $DefaultGccArch = "x64" }
    elseif ($gccTarget -match "i686|i386|mingw32") { $DefaultGccArch = "x86" }
}
if (-not $CCPrefix64 -and (Get-Command "x86_64-w64-mingw32-gcc" -ErrorAction SilentlyContinue)) {
    $CCPrefix64 = "x86_64-w64-mingw32-"
}
if (-not $CCPrefix32 -and (Get-Command "i686-w64-mingw32-gcc" -ErrorAction SilentlyContinue)) {
    $CCPrefix32 = "i686-w64-mingw32-"
}

function Can-CompileWindowsEuc {
    param([string]$ArchName)
    if ($ArchName -eq "x64") {
        return ([bool]$CCPrefix64 -or $DefaultGccArch -eq "x64")
    } else {
        return ([bool]$CCPrefix32 -or $DefaultGccArch -eq "x86")
    }
}

function Invoke-NativeWithTimeout {
    param(
        [string]$ExePath,
        [string[]]$ArgList,
        [int]$TimeoutSec
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ExePath
    $psi.WorkingDirectory = $ScriptDir
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    $psi.CreateNoWindow = $true
    $escaped = $ArgList | ForEach-Object {
        if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ }
    }
    $psi.Arguments = $escaped -join ' '

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $proc.StandardInput.Close()

    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()

    $timedOut = $false
    if ($TimeoutSec -gt 0) {
        if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
            $timedOut = $true
            try { $proc.Kill() } catch {}
        }
    } else {
        $proc.WaitForExit()
    }
    $proc.WaitForExit()
    $stdout = $outTask.GetAwaiter().GetResult()
    $stderr = $errTask.GetAwaiter().GetResult()
    $lines = @()
    if ($stdout) { $lines += ($stdout -split "`r?`n") }
    if ($stderr) { $lines += ($stderr -split "`r?`n") }
    return [pscustomobject]@{
        TimedOut = $timedOut
        ExitCode = if ($timedOut) { 124 } else { $proc.ExitCode }
        Lines    = $lines
    }
}

function Collect-Output {
    param(
        [string]$Target,
        [string]$TargetOS,
        [string]$TargetArch,
        [string]$ExecEnv,
        [string]$RunMode,
        [object[]]$OutputLines
    )
    foreach ($lineObj in $OutputLines) {
        $line = [string]$lineObj
        if ($line.StartsWith("BENCH_CSV|")) {
            $parts = $line.Split("|")
            if ($parts.Length -ge 11) {
                $csvRow = "{0},{1},{2},{3},{4},{5},{6},{7},{8},{9},{10},{11},{12},{13},{14}" -f `
                    $Target, $TargetOS, $TargetArch, $ExecEnv, $RunMode, `
                    $parts[1], $parts[2], $parts[3], $parts[4], $parts[5], `
                    $parts[6], $parts[7], $parts[8], $parts[9], $parts[10]
                $CsvLines.Add($csvRow)
            }
        } else {
            Write-Host $line
        }
    }
}

function Run-WinEui {
    param(
        [string]$Target,
        [string]$RootDir,
        [string]$TargetArch,
        [string]$RelScript
    )
    $plat    = "windows-$TargetArch"
    $platDir = Join-Path $RootDir $plat
    $euiBin  = Join-Path $platDir "bin\eui.exe"
    $incDir  = Join-Path $platDir "include"
    if (-not (Test-Path -LiteralPath $euiBin)) {
        Write-Warning "Missing $euiBin, skipping."
        return
    }

    $errFile = Join-Path $ScriptDir "ex.err"
    if (Test-Path -LiteralPath $errFile) { Remove-Item -LiteralPath $errFile -Force -ErrorAction SilentlyContinue }

    $cliArgs = New-Object System.Collections.Generic.List[string]
    $cliArgs.Add("-batch")
    $cliArgs.Add("-eudir")
    $cliArgs.Add($platDir)
    $cliArgs.Add("-i")
    $cliArgs.Add("lib")
    $cliArgs.Add("-i")
    $cliArgs.Add($incDir)
    $cliArgs.Add($RelScript)
    foreach ($f in $BenchFlags) { $cliArgs.Add($f) }

    Write-Host ">>> [$Target | $plat | eui] $RelScript $($BenchFlags -join ' ')"
    $res = Invoke-NativeWithTimeout -ExePath $euiBin -ArgList $cliArgs.ToArray() -TimeoutSec $CaseTimeout
    if ($res.TimedOut) {
        Write-Warning "TIMEOUT ($($CaseTimeout)s) in [$Target | $plat | eui] $RelScript -- skipping."
        return
    }
    Collect-Output -Target $Target -TargetOS "windows" -TargetArch $TargetArch -ExecEnv "native" -RunMode "eui" -OutputLines $res.Lines
    if ($res.ExitCode -ne 0) {
        Write-Host "Command: $euiBin $($cliArgs -join ' ')"
        if (Test-Path -LiteralPath $errFile) {
            Write-Host "--- ex.err (first 25 lines) ---"
            Get-Content -LiteralPath $errFile -TotalCount 25 | ForEach-Object { Write-Host $_ }
        }
        throw "eui.exe exited with code $($res.ExitCode) on $RelScript ($plat)"
    }
}

function Run-WinEuc {
    param(
        [string]$Target,
        [string]$RootDir,
        [string]$TargetArch,
        [string]$RelScript
    )
    $plat    = "windows-$TargetArch"
    $platDir = Join-Path $RootDir $plat
    $eucBin  = Join-Path $platDir "bin\euc.exe"
    $incDir  = Join-Path $platDir "include"
    $libFile = Join-Path $platDir "bin\eu.a"
    if (-not (Test-Path -LiteralPath $eucBin)) {
        Write-Warning "Missing $eucBin, skipping."
        return
    }
    if (-not (Can-CompileWindowsEuc -ArchName $TargetArch)) {
        Write-Warning "No $TargetArch MinGW-w64 gcc found on Windows PATH for $plat euc.exe; skipping $Target $plat euc (pass -CCPrefix32/-CCPrefix64 or add MinGW to PATH)."
        return
    }

    $baseName = [System.IO.Path]::GetFileNameWithoutExtension($RelScript)
    $objFull  = Join-Path $BuildTmp "${Target}_windows_${TargetArch}_${baseName}_obj"
    $exeFull  = Join-Path $BuildTmp "${Target}_windows_${TargetArch}_${baseName}.exe"
    New-Item -ItemType Directory -Force -Path $objFull | Out-Null

    $archFlag = if ($TargetArch -eq "x86") { "ix86" } else { "ix86_64" }
    $ccPref   = if ($TargetArch -eq "x86") { $CCPrefix32 } else { $CCPrefix64 }

    $eucArgs = New-Object System.Collections.Generic.List[string]
    $eucArgs.Add("-batch")
    $eucArgs.Add("-silent")
    $eucArgs.Add("-eudir")
    $eucArgs.Add($platDir)
    $eucArgs.Add("-com")
    $eucArgs.Add($platDir)
    $eucArgs.Add("-i")
    $eucArgs.Add("lib")
    $eucArgs.Add("-i")
    $eucArgs.Add($incDir)
    $eucArgs.Add("-lib")
    $eucArgs.Add($libFile)
    $eucArgs.Add("-arch")
    $eucArgs.Add($archFlag)
    $eucArgs.Add("-plat")
    $eucArgs.Add("WINDOWS")
    $eucArgs.Add("-gcc")
    $eucArgs.Add("-con")
    if ($ccPref) {
        $eucArgs.Add("-cc-prefix")
        $eucArgs.Add($ccPref)
    }
    if ($Target -eq "old_st") {
        $eucArgs.Add("-extra-cflags")
        $eucArgs.Add("-Wno-implicit-function-declaration -Wno-incompatible-pointer-types -Wno-int-conversion")
    }
    $eucArgs.Add("-build-dir")
    $eucArgs.Add($objFull)
    $eucArgs.Add("-o")
    $eucArgs.Add($exeFull)
    $eucArgs.Add($RelScript)

    Write-Host ">>> [$Target | $plat | euc] Translating $RelScript..."
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $tOut = & $eucBin @eucArgs 2>&1
        $rc = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    if ($rc -ne 0 -or -not (Test-Path -LiteralPath $exeFull)) {
        Write-Host "ERROR: euc.exe failed to produce $exeFull (exit code: $rc)"
        foreach ($l in $tOut) { Write-Host ([string]$l) }
        throw "euc.exe failed for $Target $plat on $RelScript"
    }

    Write-Host ">>> [$Target | $plat | euc] Running $exeFull $($BenchFlags -join ' ')"
    $res = Invoke-NativeWithTimeout -ExePath $exeFull -ArgList $BenchFlags.ToArray() -TimeoutSec $CaseTimeout
    if ($res.TimedOut) {
        Write-Warning "TIMEOUT ($($CaseTimeout)s) in [$Target | $plat | euc] $RelScript -- skipping."
        return
    }
    Collect-Output -Target $Target -TargetOS "windows" -TargetArch $TargetArch -ExecEnv "native" -RunMode "euc" -OutputLines $res.Lines
    if ($res.ExitCode -ne 0) {
        throw "$exeFull exited with code $($res.ExitCode)"
    }
}

function Run-WinTarget {
    param([string]$Target, [string]$RootDir, [string]$TargetArch, [string]$RelScript)
    if ($Mode -eq "eui" -or $Mode -eq "both") {
        Run-WinEui -Target $Target -RootDir $RootDir -TargetArch $TargetArch -RelScript $RelScript
    }
    if ($Mode -eq "euc" -or $Mode -eq "both") {
        Run-WinEuc -Target $Target -RootDir $RootDir -TargetArch $TargetArch -RelScript $RelScript
    }
}

function Get-HostCpuSummary {
    try {
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -First 1
        return "$($cpu.Name.Trim()) ($($env:NUMBER_OF_PROCESSORS) logical CPUs)"
    } catch {
        return "$($env:PROCESSOR_IDENTIFIER) ($($env:NUMBER_OF_PROCESSORS) logical CPUs)"
    }
}

function Invoke-WslLinuxSuite {
    param([string]$WslCsvRel)
    if (-not (Get-Command "wsl.exe" -ErrorAction SilentlyContinue)) {
        Write-Warning "wsl.exe not found; skipping Linux targets."
        return
    }
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $wslPath = (& wsl.exe wslpath -a ($ScriptDir -replace '\\', '/') 2>$null | Select-Object -First 1)
    $ErrorActionPreference = $prevEap
    if (-not $wslPath) {
        Write-Warning "Unable to resolve WSL path for $ScriptDir; skipping Linux targets."
        return
    }
    $wslFlags = @("./run_bench.sh", "--os", "linux", "--arch", $Arch, "--mode", $Mode, "--suite", $Suite, $Preset)
    if (-not $RunOld) { $wslFlags += "--no-old" }
    if ($AllowQemu)   { $wslFlags += "--allow-qemu" }
    if ($Scale -gt 0) { $wslFlags += @("--scale", $Scale.ToString($Inv)) }
    if ($Runs -ge 1)  { $wslFlags += @("--runs", $Runs.ToString($Inv)) }
    if ($Warmup -ge 0){ $wslFlags += @("--warmup", $Warmup.ToString($Inv)) }
    if ($Workers -ge 1){ $wslFlags += @("--workers", $Workers.ToString($Inv)) }
    if ($Sweep)       { $wslFlags += "--sweep" }

    Write-Host ">>> Delegating Linux targets to WSL: $($wslFlags -join ' ')"
    $cmdLine = "cd '$($wslPath.Trim())' && " + ($wslFlags -join " ")
    & wsl.exe bash -lc $cmdLine
    if ($LASTEXITCODE -ne 0) {
        throw "WSL run_bench.sh failed with exit code $LASTEXITCODE"
    }
    $latestLinuxCsv = Get-ChildItem -LiteralPath $ResultsDir -Filter "results_*.csv" | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($latestLinuxCsv) {
        $linuxRows = Get-Content -LiteralPath $latestLinuxCsv.FullName | Select-Object -Skip 1
        foreach ($lr in $linuxRows) {
            if ($lr.Trim()) { $CsvLines.Add($lr) }
        }
    }
}

try {
    $HostCpuDesc = Get-HostCpuSummary
    $ArchList = @()
    if ($Arch -eq "x86" -or $Arch -eq "all") { $ArchList += "x86" }
    if ($Arch -eq "x64" -or $Arch -eq "all") { $ArchList += "x64" }

    Write-Host "========================================================================"
    Write-Host "  Threaded Euphoria Cross-Platform Benchmark Matrix Runner (Windows)"
    Write-Host "========================================================================"
    Write-Host "Host CPU : $HostCpuDesc"
    Write-Host "Matrix   : OS=$OS | Arch=$($ArchList -join ',') | Mode=$Mode | Suite=$Suite"
    Write-Host "Flags    : $($BenchFlags -join ' ')"
    Write-Host "NewBin   : $NewRoot"
    Write-Host "OldBin   : $(if ($RunOld) { $OldRoot } else { '(disabled)' })"
    Write-Host "========================================================================"
    Write-Host ""

    if ($OS -eq "windows" -or $OS -eq "all") {
        if ($Suite -eq "single" -or $Suite -eq "all") {
            $scripts = Get-ChildItem -LiteralPath "single" -Filter "*.ex" | Sort-Object Name
            foreach ($s in $scripts) {
                $rel = "single\$($s.Name)"
                foreach ($a in $ArchList) {
                    if ($RunOld -and (Test-Path -LiteralPath (Join-Path $OldRoot "windows-$a\bin"))) {
                        Run-WinTarget -Target "old_st" -RootDir $OldRoot -TargetArch $a -RelScript $rel
                    }
                    if (Test-Path -LiteralPath (Join-Path $NewRoot "windows-$a\bin")) {
                        Run-WinTarget -Target "new_mt" -RootDir $NewRoot -TargetArch $a -RelScript $rel
                    }
                }
            }
        }

        if ($Suite -eq "parallel" -or $Suite -eq "all") {
            $scripts = Get-ChildItem -LiteralPath "parallel" -Filter "*.ex" | Sort-Object Name
            foreach ($s in $scripts) {
                $rel = "parallel\$($s.Name)"
                foreach ($a in $ArchList) {
                    if (Test-Path -LiteralPath (Join-Path $NewRoot "windows-$a\bin")) {
                        Run-WinTarget -Target "new_mt" -RootDir $NewRoot -TargetArch $a -RelScript $rel
                    }
                }
            }
        }

        if ($Suite -eq "runtime" -or $Suite -eq "all") {
            $scripts = Get-ChildItem -LiteralPath "runtime" -Filter "*.ex" | Sort-Object Name
            foreach ($s in $scripts) {
                $rel = "runtime\$($s.Name)"
                foreach ($a in $ArchList) {
                    if (Test-Path -LiteralPath (Join-Path $NewRoot "windows-$a\bin")) {
                        Run-WinTarget -Target "new_mt" -RootDir $NewRoot -TargetArch $a -RelScript $rel
                    }
                }
            }
        }
    }

    if ($OS -eq "linux" -or $OS -eq "all") {
        Invoke-WslLinuxSuite -WslCsvRel $RawCsvRel
    }

    [System.IO.File]::WriteAllLines($RawCsv, $CsvLines, [System.Text.UTF8Encoding]::new($false))

    # Pick an available eui.exe to generate Markdown, Bottlenecks, and Interactive HTML reports
    $GenPlat = if (Test-Path -LiteralPath (Join-Path $NewRoot "windows-x64\bin\eui.exe")) { "windows-x64" } else { "windows-x86" }
    $GenEui  = Join-Path $NewRoot "$GenPlat\bin\eui.exe"
    $GenInc  = Join-Path $NewRoot "$GenPlat\include"
    $OldLabel = if ($RunOld) { $OldRoot } else { "disabled" }
    $HostLabel = "Windows ($($env:PROCESSOR_ARCHITECTURE))"

    if (Test-Path -LiteralPath $GenEui) {
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        try {
            & $GenEui -batch -i $GenInc "lib\gen_md_report.ex" $RawCsvRel $ReportMdRel $BnMdRel $HostCpuDesc $HostLabel $OldLabel $NewRoot $Mode $Suite ($BenchFlags -join " ") | Out-Null
            & $GenEui -batch -i $GenInc "lib\gen_html_report.ex" $RawCsvRel $ReportHtmlRel $HostCpuDesc $HostLabel $OldLabel $NewRoot $Mode $Suite ($BenchFlags -join " ") | Out-Null
        } finally {
            $ErrorActionPreference = $prevEap
        }
    }

    Write-Host ""
    Write-Host "========================================================================"
    Write-Host "  Done! Reports generated:"
    Write-Host "    CSV         : $RawCsv"
    Write-Host "    Report MD   : $ReportMd"
    Write-Host "    Bottlenecks : $BnMd"
    Write-Host "    HTML Charts : $ReportHtml"
    Write-Host "========================================================================"
} finally {
    $errFile = Join-Path $ScriptDir "ex.err"
    if (Test-Path -LiteralPath $errFile) { Remove-Item -LiteralPath $errFile -Force -ErrorAction SilentlyContinue }
    if (-not $KeepBin -and (Test-Path -LiteralPath $BuildTmp)) {
        Remove-Item -LiteralPath $BuildTmp -Recurse -Force -ErrorAction SilentlyContinue
    }
    Pop-Location
}
