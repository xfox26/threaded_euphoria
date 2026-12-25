@echo off
REM ===========================================================================
REM Threaded Euphoria Cross-Platform Benchmark Matrix Runner — Windows CMD
REM Delegates all arguments to run_bench.ps1 with ExecutionPolicy Bypass.
REM
REM Examples:
REM   run_bench.bat -Help
REM   run_bench.bat -Mode eui -Suite single -Default
REM   run_bench.bat -OS all -Mode both -Suite all -Quick
REM ===========================================================================
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_bench.ps1" %*
exit /b %ERRORLEVEL%
