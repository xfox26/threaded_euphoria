<#
.SYNOPSIS
    Threaded Euphoria Benchmark Suite Runner (Windows PowerShell)

.DESCRIPTION
    Runs the included single-thread, parallel scaling, and runtime primitive
    benchmarks directly against the current Threaded Euphoria package or build
    (`eui.exe`, `euc.exe`, or both).

    Auto-discovers `eui.exe` / `euc.exe` in order:
      1) -BinDir <dir> (or EU_BIN_DIR env var)
      2) ..\..\bin\                           (unpacked release archive layout)
      3) ..\..\source\build-windows-x64\      (repository dev build)
      4) ..\..\source\build-windows-x86\      (repository dev 32-bit build)
      5) System PATH (`Get-Command eui.exe`)

.EXAMPLE
    .\run_bench.ps1

.EXAMPLE
    .\run_bench.ps1 -Mode eui -Suite parallel -Quick

.EXAMPLE
    .\run_bench.ps1 -Mode both -Suite all -Heavy -Sweep
#>

[CmdletBinding()]
param(
    [string]$BinDir  = $env:EU_BIN_DIR,
    [string]$IncDir  = $env:EU_INC_DIR,
    [string]$LibFile = $env:EU_LIB_FILE,

    [ValidateSet("auto", "eui", "euc", "both")]
    [string]$Mode    = "auto",

    [ValidateSet("single", "parallel", "runtime", "all")]
    [string]$Suite   = "all",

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

Binary configuration (optional -- auto-detected from package/repo/PATH):
  -BinDir <dir>     Directory containing eui.exe and euc.exe (env: EU_BIN_DIR)
  -IncDir <dir>     Euphoria include directory (env: EU_INC_DIR; auto-detected)
  -LibFile <file>   Path to eu.a runtime library for euc.exe (env: EU_LIB_FILE; auto-detected)

Execution options:
  -Mode <m>         Execution mode: eui | euc | both (default: both if euc.exe+gcc found, else eui)
  -Suite <s>        Benchmark suite: single | parallel | runtime | all (default: all)
  -Quick            Fast preset (scale=0.25, runs=1, warmup=0)
  -Default          Balanced preset (scale=1.0, runs=3, warmup=1)
  -Heavy            Heavy preset suited for euc.exe (scale=4.0, runs=3, warmup=1)
  -Scale <num>      Explicit workload scale multiplier
  -Runs <int>       Explicit timed run count
  -Warmup <int>     Explicit warmup run count
  -Workers <int>    Explicit worker count (or max workers in PAR-02)
  -Sweep            Enable multi-point worker sweep in parallel benchmarks
  -CaseTimeout <s>  Per-benchmark execution timeout in seconds (default: 120, 0 = disabled)
  -KeepBin          Keep temporary translated euc.exe executables in build_tmp_*
  -Help             Show this help message
"@
}

if ($Help) {
    Show-Usage
    exit 0
}

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $ScriptDir

# Auto-detect bin directory
if (-not $BinDir) {
    foreach ($rel in @("..\..\bin", "..\..\source\build-windows-x64", "..\..\source\build-windows-x86")) {
        $cand = Join-Path $ScriptDir $rel
        if (Test-Path -LiteralPath (Join-Path $cand "eui.exe")) {
            $BinDir = (Resolve-Path -LiteralPath $cand).ProviderPath
            break
        }
    }
}
if (-not $BinDir) {
    $cmdEui = Get-Command "eui.exe" -ErrorAction SilentlyContinue
    if ($cmdEui) {
        $BinDir = Split-Path -Parent $cmdEui.Source
    }
}

if (-not $BinDir -or -not (Test-Path -LiteralPath (Join-Path $BinDir "eui.exe"))) {
    Write-Error "ERROR: Could not locate 'eui.exe'. Pass -BinDir <dir> or add Euphoria bin\ to PATH."
    Pop-Location
    exit 1
}
$BinDir = (Resolve-Path -LiteralPath $BinDir).ProviderPath

# Auto-detect include directory
if (-not $IncDir) {
    foreach ($cand in @(
        (Join-Path $ScriptDir "..\..\include"),
        (Join-Path $BinDir "..\include"),
        (Join-Path $BinDir "..\..\include")
    )) {
        if (Test-Path -LiteralPath (Join-Path $cand "std\thread.e")) {
            $IncDir = (Resolve-Path -LiteralPath $cand).ProviderPath
            break
        }
    }
}

# Auto-detect eu.a runtime library
if (-not $LibFile) {
    foreach ($cand in @((Join-Path $BinDir "eu.a"), (Join-Path $BinDir "..\lib\eu.a"))) {
        if (Test-Path -LiteralPath $cand) {
            $LibFile = (Resolve-Path -LiteralPath $cand).ProviderPath
            break
        }
    }
}

$EuiExe = Join-Path $BinDir "eui.exe"
$EucExe = Join-Path $BinDir "euc.exe"
$HasEuc = (Test-Path -LiteralPath $EucExe) -and [bool](Get-Command "gcc" -ErrorAction SilentlyContinue)

if ($Mode -eq "auto") {
    $Mode = if ($HasEuc) { "both" } else { "eui" }
} elseif (($Mode -eq "euc" -or $Mode -eq "both") -and -not $HasEuc) {
    Write-Warning "euc.exe or MinGW-w64 gcc not found on Windows PATH; falling back to eui mode."
    $Mode = "eui"
}

$HostArch = if ($env:PROCESSOR_ARCHITECTURE -match "64") { "x64" } else { "x86" }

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

function Invoke-NativeWithTimeout {
    param([string]$ExePath, [string[]]$ArgList, [int]$TimeoutSec)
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
    param([string]$RunMode, [object[]]$OutputLines)
    foreach ($lineObj in $OutputLines) {
        $line = [string]$lineObj
        if ($line.StartsWith("BENCH_CSV|")) {
            $parts = $line.Split("|")
            if ($parts.Length -ge 11) {
                $csvRow = "threaded_eu,windows,{0},native,{1},{2},{3},{4},{5},{6},{7},{8},{9},{10},{11}" -f `
                    $HostArch, $RunMode, $parts[1], $parts[2], $parts[3], $parts[4], `
                    $parts[5], $parts[6], $parts[7], $parts[8], $parts[9], $parts[10]
                $CsvLines.Add($csvRow)
            }
        } else {
            Write-Host $line
        }
    }
}

function Run-OneEui {
    param([string]$RelScript)
    $errFile = Join-Path $ScriptDir "ex.err"
    if (Test-Path -LiteralPath $errFile) { Remove-Item -LiteralPath $errFile -Force -ErrorAction SilentlyContinue }

    $cliArgs = New-Object System.Collections.Generic.List[string]
    $cliArgs.Add("-batch")
    $cliArgs.Add("-i")
    $cliArgs.Add("lib")
    if ($IncDir) {
        $cliArgs.Add("-i")
        $cliArgs.Add($IncDir)
    }
    $cliArgs.Add($RelScript)
    foreach ($f in $BenchFlags) { $cliArgs.Add($f) }

    Write-Host ">>> [eui] $RelScript $($BenchFlags -join ' ')"
    $res = Invoke-NativeWithTimeout -ExePath $EuiExe -ArgList $cliArgs.ToArray() -TimeoutSec $CaseTimeout
    if ($res.TimedOut) {
        Write-Warning "TIMEOUT ($($CaseTimeout)s) in [eui] $RelScript -- skipping."
        return
    }
    Collect-Output -RunMode "eui" -OutputLines $res.Lines
    if ($res.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $errFile) {
            Write-Host "--- ex.err (first 25 lines) ---"
            Get-Content -LiteralPath $errFile -TotalCount 25 | ForEach-Object { Write-Host $_ }
        }
        throw "eui.exe exited with code $($res.ExitCode) on $RelScript"
    }
}

function Run-OneEuc {
    param([string]$RelScript)
    $baseName = [System.IO.Path]::GetFileNameWithoutExtension($RelScript)
    $objFull  = Join-Path $BuildTmp "${baseName}_obj"
    $exeFull  = Join-Path $BuildTmp "${baseName}.exe"
    New-Item -ItemType Directory -Force -Path $objFull | Out-Null

    $eucArgs = New-Object System.Collections.Generic.List[string]
    $eucArgs.Add("-batch")
    $eucArgs.Add("-con")
    $eucArgs.Add("-silent")
    $eucArgs.Add("-i")
    $eucArgs.Add("lib")
    if ($IncDir) {
        $eucArgs.Add("-i")
        $eucArgs.Add($IncDir)
    }
    if ($LibFile) {
        $eucArgs.Add("-lib")
        $eucArgs.Add($LibFile)
    }
    $eucArgs.Add("-build-dir")
    $eucArgs.Add($objFull)
    $eucArgs.Add("-o")
    $eucArgs.Add($exeFull)
    $eucArgs.Add($RelScript)

    Write-Host ">>> [euc] Translating $RelScript..."
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $tOut = & $EucExe @eucArgs 2>&1
        $rc = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    if ($rc -ne 0 -or -not (Test-Path -LiteralPath $exeFull)) {
        Write-Host "ERROR: euc.exe failed to produce $exeFull (exit code: $rc)"
        foreach ($l in $tOut) { Write-Host ([string]$l) }
        throw "euc.exe failed on $RelScript"
    }

    Write-Host ">>> [euc] Running $exeFull $($BenchFlags -join ' ')"
    $res = Invoke-NativeWithTimeout -ExePath $exeFull -ArgList $BenchFlags.ToArray() -TimeoutSec $CaseTimeout
    if ($res.TimedOut) {
        Write-Warning "TIMEOUT ($($CaseTimeout)s) in [euc] $RelScript -- skipping."
        return
    }
    Collect-Output -RunMode "euc" -OutputLines $res.Lines
    if ($res.ExitCode -ne 0) {
        throw "$exeFull exited with code $($res.ExitCode)"
    }
}

function Run-Script {
    param([string]$RelScript)
    if ($Mode -eq "eui" -or $Mode -eq "both") { Run-OneEui -RelScript $RelScript }
    if ($Mode -eq "euc" -or $Mode -eq "both") { Run-OneEuc -RelScript $RelScript }
}

function Get-HostCpuSummary {
    try {
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -First 1
        return "$($cpu.Name.Trim()) ($($env:NUMBER_OF_PROCESSORS) logical CPUs)"
    } catch {
        return "$($env:PROCESSOR_IDENTIFIER) ($($env:NUMBER_OF_PROCESSORS) logical CPUs)"
    }
}

try {
    $HostCpuDesc = Get-HostCpuSummary
    Write-Host "========================================================================"
    Write-Host "  Threaded Euphoria Benchmark Suite (Windows)"
    Write-Host "========================================================================"
    Write-Host "Host CPU : $HostCpuDesc"
    Write-Host "Bin Dir  : $BinDir (inc=$(if ($IncDir) { $IncDir } else { 'auto' }), lib=$(if ($LibFile) { $LibFile } else { 'auto' }))"
    Write-Host "Mode     : $Mode | Suite: $Suite | Flags: $($BenchFlags -join ' ')"
    Write-Host "========================================================================"
    Write-Host ""

    if ($Suite -eq "single" -or $Suite -eq "all") {
        Get-ChildItem -LiteralPath "single" -Filter "*.ex" | Sort-Object Name | ForEach-Object {
            Run-Script -RelScript "single\$($_.Name)"
        }
    }
    if ($Suite -eq "parallel" -or $Suite -eq "all") {
        Get-ChildItem -LiteralPath "parallel" -Filter "*.ex" | Sort-Object Name | ForEach-Object {
            Run-Script -RelScript "parallel\$($_.Name)"
        }
    }
    if ($Suite -eq "runtime" -or $Suite -eq "all") {
        Get-ChildItem -LiteralPath "runtime" -Filter "*.ex" | Sort-Object Name | ForEach-Object {
            Run-Script -RelScript "runtime\$($_.Name)"
        }
    }

    [System.IO.File]::WriteAllLines($RawCsv, $CsvLines, [System.Text.UTF8Encoding]::new($false))

    $genIncArgs = @()
    if ($IncDir) { $genIncArgs = @("-i", $IncDir) }
    $HostLabel = "Windows ($($env:PROCESSOR_ARCHITECTURE))"

    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        & $EuiExe -batch @genIncArgs "lib\gen_md_report.ex" $RawCsvRel $ReportMdRel $BnMdRel $HostCpuDesc $HostLabel "none (standalone run)" $BinDir $Mode $Suite ($BenchFlags -join " ") | Out-Null
        & $EuiExe -batch @genIncArgs "lib\gen_html_report.ex" $RawCsvRel $ReportHtmlRel $HostCpuDesc $HostLabel "none (standalone run)" $BinDir $Mode $Suite ($BenchFlags -join " ") | Out-Null
    } finally {
        $ErrorActionPreference = $prevEap
    }

    Write-Host ""
    Write-Host "========================================================================"
    Write-Host "  Done! Reports generated:"
    Write-Host "    CSV         : $RawCsv"
    Write-Host "    Report MD   : $ReportMd"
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
