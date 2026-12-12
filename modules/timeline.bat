@echo off
rem ===========================================================================
rem timeline.bat - exact frame plan for every item of items.txt:
rem   frames on screen, motion (pan/zoom), focus point, transition to the next item.
rem Choices are pseudo-random but seeded from RANDOM_SEED and each file's size,
rem so a re-run makes the same choices (cached segments stay valid) and adding
rem one photo doesn't reshuffle the others.
rem Writes WORK_DIR\timeline.txt:
rem   idx?type?frames?in_frames?trans_frames?motion?fx?fy?transition?width?height?path
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 5. Timeline ===="
set "TL=%WORK_DIR%\timeline.txt"
type nul >"%TL%"
call "%LIB%" :sec2frames %IMAGE_DURATION% %FPS% IMGF
call "%LIB%" :sec2frames %CARD_DURATION% %FPS% CARDF
call "%LIB%" :sec2frames %TRANSITION_DURATION% %FPS% TRF
set /a minf=2*TRF+2
if %IMGF% LSS %minf% (call "%LIB%" :log ERROR "IMAGE_DURATION must be more than twice TRANSITION_DURATION." & endlocal & exit /b 1)
if %CARDF% LSS %minf% (call "%LIB%" :log ERROR "CARD_DURATION must be more than twice TRANSITION_DURATION." & endlocal & exit /b 1)
if %TRF% LSS 2 (call "%LIB%" :log ERROR "TRANSITION_DURATION is shorter than 2 frames." & endlocal & exit /b 1)

set "ZOOMS="
for %%m in (%MOTION_TYPES%) do call :zoomonly %%m
call "%LIB%" :count "%TRANSITIONS%" NTR
call "%LIB%" :count "%CARD_TRANSITIONS%" NCTR
set NACC=0
if defined ACCENT_TRANSITIONS call "%LIB%" :count "%ACCENT_TRANSITIONS%" NACC
if not defined ACCENT_PERCENT set ACCENT_PERCENT=0
if %NTR% LSS 1 (call "%LIB%" :log ERROR "TRANSITIONS is empty." & endlocal & exit /b 1)
if %NCTR% LSS 1 (call "%LIB%" :log ERROR "CARD_TRANSITIONS is empty." & endlocal & exit /b 1)

rem ---- load items --------------------------------------------------------------
set N=0
for /f "usebackq tokens=1-6* delims=?" %%a in ("%WORK_DIR%\items.txt") do call :load "%%a" "%%b" "%%c" "%%g"
rem ---- choose ---------------------------------------------------------------------
set "PREV_TR="
set /a TOTAL=0
for /l %%i in (1,1,%N%) do call :plan %%i
call "%LIB%" :hms %TOTAL% %FPS% LEN
>"%WORK_DIR%\timeline_total.txt" echo %TOTAL%
call "%LIB%" :log INFO "%N% items, %TOTAL% frames, length %LEN%"
endlocal
exit /b 0

rem ===========================================================================
:zoomonly
if "%1"=="zoom_in" set "ZOOMS=!ZOOMS! %1"
if "%1"=="zoom_out" set "ZOOMS=!ZOOMS! %1"
exit /b 0

:load
set /a N+=1
set "T%N%=%~1"
set "W%N%=%~2"
set "H%N%=%~3"
set "P%N%=%~4"
set "SZ=%~z4"
if not defined SZ set SZ=0
rem file size -> stable per-file seed (kept below 2^31)
set /a S%N%=SZ%%1000003+%~2*7+%~3*13+RANDOM_SEED
exit /b 0

:plan
set /a i=%1, nx=%1+1
set "TYPE=!T%i%!"
if "!TYPE!"=="card" (set /a FR=CARDF) else (set /a FR=IMGF)
set /a INF=0
if %i% GTR 1 set /a INF=TRF
set /a TF=TRF
if %i%==%N% set /a TF=0
rem ---- motion
set "MO=static"
set "FX=0.50" & set "FY=0.50"
if "!TYPE!"=="card" goto pl_trans
if not "%MOTION%"=="1" goto pl_trans
set "POOL=%MOTION_TYPES%"
rem pans on heavily letterboxed photos (portrait in 16:9) only slide the black bars: use zooms
set /a w=!W%i%!, h=!H%i%!
set /a lhs=h*WIDTH, rhs=w*HEIGHT
set /a dr=rhs/100+1, dl=lhs/100+1
set /a fill=lhs/dr
if !lhs! GTR !rhs! set /a fill=rhs/dl
if !fill! LSS 70 if defined ZOOMS set "POOL=!ZOOMS!"
call "%LIB%" :count "!POOL!" NP
call "%LIB%" :rand !S%i%! !NP! s1 v
call "%LIB%" :pick "!POOL!" !v! MO
call "%LIB%" :rand !s1! 31 s2 v
set /a fxv=35+v
call "%LIB%" :rand !s2! 31 s3 v
set /a fyv=35+v
set "FX=0.!fxv!" & set "FY=0.!fyv!"
:pl_trans
set "TR=-"
if %i%==%N% goto pl_write
rem Photo to photo: always a smooth transition (TRANSITIONS).
rem Next to a card: usually CARD_TRANSITIONS; in ACCENT_PERCENT of cases an
rem abrupt accent (pixelize, radial, slices...) from ACCENT_TRANSITIONS.
set "POOLT=%TRANSITIONS%"
set /a NPT=NTR
set "NEARCARD="
if "!T%i%!"=="card" set "NEARCARD=1"
if "!T%nx%!"=="card" set "NEARCARD=1"
set /a ts=S%i% + S%nx% * 3
if not defined NEARCARD goto pl_pick
set "POOLT=%CARD_TRANSITIONS%"
set /a NPT=NCTR
if %NACC% LSS 1 goto pl_pick
if %ACCENT_PERCENT% LSS 1 goto pl_pick
call "%LIB%" :rand !ts! 100 ts v
if !v! GEQ %ACCENT_PERCENT% goto pl_pick
set "POOLT=%ACCENT_TRANSITIONS%"
set /a NPT=NACC
:pl_pick
call "%LIB%" :rand !ts! !NPT! s1 v
call "%LIB%" :pick "!POOLT!" !v! TR
if !NPT! GTR 1 if "!TR!"=="!PREV_TR!" (
  set /a v=v+1
  set /a v=v%%NPT
  call "%LIB%" :pick "!POOLT!" !v! TR
)
set "PREV_TR=!TR!"
:pl_write
set /a TOTAL+=FR-TF
>>"%TL%" echo(%i%?!TYPE!?!FR!?!INF!?!TF!?!MO!?!FX!?!FY!?!TR!?!W%i%!?!H%i%!?!P%i%!
exit /b 0
