@echo off
rem ===========================================================================
rem run_jobs.bat JOBDIR WORKERS LABEL - run every JOBDIR\job_*.bat with WORKERS
rem parallel cmd processes. Each job writes job_X.ok on success or job_X.err.
rem ===========================================================================
setlocal EnableDelayedExpansion
set "JD=%~1"
set /a NW=%~2
set "LABEL=%~3"
del /q "%JD%\worker_*.*" "%JD%\*.ok" "%JD%\*.err" 2>nul
set /a NJ=0
pushd "%JD%"
for %%J in (job_*.bat) do call :assign "%%~fJ"
popd
if %NJ%==0 (endlocal & exit /b 0)
if %NW% GTR %NJ% set /a NW=NJ
set /a last=NW-1
for /l %%k in (0,1,%last%) do >>"%JD%\worker_%%k.bat" echo echo done^>"%JD%\worker_%%k.done"
call "%LIB%" :log INFO "%LABEL%: %NJ% job(s) on %NW% parallel worker(s)..."
for /l %%k in (0,1,%last%) do start "slideshow worker %%k" /b cmd /c "%JD%\worker_%%k.bat"
set /a SHOWN=-1
:wait
call "%LIB%" :sleep 3
set /a DONE=0, OK=0, ERR=0
pushd "%JD%"
for %%f in (worker_*.done) do set /a DONE+=1
for %%f in (*.ok) do set /a OK+=1
for %%f in (*.err) do set /a ERR+=1
popd
set /a FIN=OK+ERR
if not !FIN!==!SHOWN! (
  call "%LIB%" :log INFO "  !FIN!/%NJ% done"
  set /a SHOWN=FIN
)
if !DONE! LSS %NW% goto wait
if !ERR! GTR 0 (
  call "%LIB%" :log ERROR "%LABEL%: !ERR! job(s) failed. First failure:"
  pushd "%JD%"
  for %%f in (*.err) do if not defined SHOWNERR (set SHOWNERR=1 & type "%%~nf.log" 2>nul & echo   job file: %JD%\%%~nf.bat)
  popd
  endlocal & exit /b 1
)
endlocal
exit /b 0

:assign
set /a k=NJ %% NW
if %NJ% LSS %NW% >>"%JD%\worker_%k%.bat" echo @echo off
>>"%JD%\worker_%k%.bat" echo call "%~1"
set /a NJ+=1
exit /b 0
