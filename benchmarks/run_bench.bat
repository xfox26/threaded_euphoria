@echo off
REM ===========================================================================
REM Threaded Euphoria Benchmark Suite — Windows CMD Wrapper
REM Delegates all arguments to run_bench.ps1 with ExecutionPolicy Bypass.
REM
REM Examples:
REM   run_bench.bat
REM   run_bench.bat -Mode eui -Suite parallel -Quick
REM   run_bench.bat -Mode both -Suite all -Heavy -Sweep
REM ===========================================================================
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_bench.ps1" %*
exit /b %ERRORLEVEL%
