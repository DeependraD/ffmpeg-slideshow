@echo off
rem ===========================================================================
rem timeline.bat - exact frame plan for every item of items.txt:
rem   frames on screen, motion (pan/zoom), focus point, transition to the next item.
rem Choices are pseudo-random but seeded from RANDOM_SEED and each file's size,
rem so a re-run makes the same choices (cached segments stay valid) and adding
rem one photo doesn't reshuffle the others.
rem Writes WORK_DIR\timeline.txt:
rem   idx?type?frames?in_frames?trans_frames?motion?fx?fy?transition?width?height?path
rem   (video clips: motion = clip, fx = start in the clip in ms, fy = 1 if HDR;
rem    transition "cut" = no overlap, trans_frames 0)
rem        WORK_DIR\clipaudio.txt  (clips whose sound is used):
rem   idx?start_frame?frames?clip_start_ms?in_frames?trans_frames?path
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 5. Timeline ===="
set "TL=%WORK_DIR%\timeline.txt"
set "CAF=%WORK_DIR%\clipaudio.txt"
type nul >"%TL%"
type nul >"%CAF%"
call "%LIB%" :sec2frames %IMAGE_DURATION% %FPS% IMGF
call "%LIB%" :sec2frames %CARD_DURATION% %FPS% CARDF
call "%LIB%" :sec2frames %TRANSITION_DURATION% %FPS% TRF
set /a minf=2*TRF+2
if %IMGF% LSS %minf% (call "%LIB%" :log ERROR "IMAGE_DURATION must be more than twice TRANSITION_DURATION." & endlocal & exit /b 1)
if %CARDF% LSS %minf% (call "%LIB%" :log ERROR "CARD_DURATION must be more than twice TRANSITION_DURATION." & endlocal & exit /b 1)
if %TRF% LSS 2 (call "%LIB%" :log ERROR "TRANSITION_DURATION is shorter than 2 frames." & endlocal & exit /b 1)
set "CLIPMAXMS=0"
if defined CLIP_MAX_SECONDS call "%LIB%" :sec2frames %CLIP_MAX_SECONDS% 1000 CLIPMAXMS

set "ZOOMS="
for %%m in (%MOTION_TYPES%) do call :zoomonly %%m
call "%LIB%" :count "%TRANSITIONS%" NTR
call "%LIB%" :count "%CARD_TRANSITIONS%" NCTR
set NACC=0
if defined ACCENT_TRANSITIONS call "%LIB%" :count "%ACCENT_TRANSITIONS%" NACC
if not defined ACCENT_PERCENT set ACCENT_PERCENT=0
if not defined CLIP_TRANSITIONS set "CLIP_TRANSITIONS=fade"
call "%LIB%" :count "%CLIP_TRANSITIONS%" NCLT
if %NTR% LSS 1 (call "%LIB%" :log ERROR "TRANSITIONS is empty." & endlocal & exit /b 1)
if %NCTR% LSS 1 (call "%LIB%" :log ERROR "CARD_TRANSITIONS is empty." & endlocal & exit /b 1)

rem ---- load items, clip facts, inpoint/outpoint, frame counts ---------------------
set N=0
for /f "usebackq tokens=1-6* delims=?" %%a in ("%WORK_DIR%\items.txt") do call :load "%%a" "%%b" "%%c" "%%g"
if exist "%WORK_DIR%\clips.txt" for /f "usebackq tokens=1-6 delims=?" %%a in ("%WORK_DIR%\clips.txt") do call :clip %%a %%b %%c %%d
if exist "%WORK_DIR%\clipcuts.txt" for /f "usebackq tokens=1-3 delims=?" %%a in ("%WORK_DIR%\clipcuts.txt") do call :cut %%a %%b %%c
for /l %%i in (1,1,%N%) do call :frames %%i
rem ---- choose ---------------------------------------------------------------------
set "PREV_TR="
set /a TOTAL=0, PREVTF=0, NCLIP=0, NCLIPA=0
for /l %%i in (1,1,%N%) do call :plan %%i
call "%LIB%" :hms %TOTAL% %FPS% LEN
>"%WORK_DIR%\timeline_total.txt" echo %TOTAL%
call "%LIB%" :log INFO "%N% items (%NCLIP% clip(s), %NCLIPA% with sound), %TOTAL% frames, length %LEN%"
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
rem file size -> stable per-file seed. Only the last 9 digits: cmd arithmetic
rem stops at 2^31, and video files are often bigger than 2 GB.
set "SZ=000000000%~z4"
set "SZ=1!SZ:~-9!"
set /a SZ=SZ-1000000000
set /a S%N%=SZ%%1000003+%~2*7+%~3*13+RANDOM_SEED
set "CD%N%=0" & set "CA%N%=0" & set "CHDR%N%=0" & set "CIN%N%=0" & set "COUT%N%=-1"
exit /b 0

:clip
set "CD%1=%2"
set "CA%1=%3"
set "CHDR%1=%4"
exit /b 0

:cut
if "%2"=="in" set "CIN%1=%3"
if "%2"=="out" set "COUT%1=%3"
exit /b 0

rem :frames I - frames on screen for item I (clips: from duration, cuts, CLIP_MAX_SECONDS)
:frames
set /a i=%1
if "!T%i%!"=="card" (set /a FR%i%=CARDF & exit /b 0)
if not "!T%i%!"=="video" (set /a FR%i%=IMGF & exit /b 0)
set /a cd=CD%i%, cin=CIN%i%, cout=COUT%i%
if !cout! LSS 0 set /a cout=cd
if !cout! GTR !cd! set /a cout=cd
if !cin! LSS 0 set /a cin=0
if !cin! GEQ !cout! (
  call "%LIB%" :log WARN "inpoint/outpoint of !P%i%! leave nothing to show: playing the whole clip"
  set /a cin=0, cout=cd
)
set /a len=cout-cin
if %CLIPMAXMS% GTR 0 if !len! GTR %CLIPMAXMS% set /a len=CLIPMAXMS
set /a FR%i%=len*FPS/1000
if !FR%i%! LSS 1 set /a FR%i%=1
set /a CIN%i%=cin
exit /b 0

:plan
set /a i=%1, nx=%1+1
set "TYPE=!T%i%!"
set /a FR=FR%i%
set /a INF=PREVTF
set /a TF=TRF
if %i%==%N% set /a TF=0
rem ---- motion
set "MO=static"
set "FX=0.50" & set "FY=0.50"
if "!TYPE!"=="video" (set "MO=clip" & set "FX=!CIN%i%!" & set "FY=!CHDR%i%!" & goto pl_trans)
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
rem Next to a video clip: CLIP_TRANSITIONS (calm, or "cut"); always a cut when
rem the clip is too short to give up frames to two transitions.
set "POOLT=%TRANSITIONS%"
set /a NPT=NTR
set "NEARCARD=" & set "NEARCLIP="
if "!T%i%!"=="card" set "NEARCARD=1"
if "!T%nx%!"=="card" set "NEARCARD=1"
if "!T%i%!"=="video" set "NEARCLIP=1"
if "!T%nx%!"=="video" set "NEARCLIP=1"
set /a ts=S%i% + S%nx% * 3
if defined NEARCLIP goto pl_clip
if not defined NEARCARD goto pl_pick
set "POOLT=%CARD_TRANSITIONS%"
set /a NPT=NCTR
if %NACC% LSS 1 goto pl_pick
if %ACCENT_PERCENT% LSS 1 goto pl_pick
call "%LIB%" :rand !ts! 100 ts v
if !v! GEQ %ACCENT_PERCENT% goto pl_pick
set "POOLT=%ACCENT_TRANSITIONS%"
set /a NPT=NACC
goto pl_pick
:pl_clip
set "POOLT=%CLIP_TRANSITIONS%"
set /a NPT=NCLT
set /a fa=FR%i%, fb=FR%nx%
if !fa! LSS %minf% (set "TR=cut" & set /a TF=0 & goto pl_write)
if !fb! LSS %minf% (set "TR=cut" & set /a TF=0 & goto pl_write)
:pl_pick
call "%LIB%" :rand !ts! !NPT! s1 v
call "%LIB%" :pick "!POOLT!" !v! TR
if !NPT! GTR 1 if "!TR!"=="!PREV_TR!" (
  set /a v=v+1
  set /a v=v%%NPT
  call "%LIB%" :pick "!POOLT!" !v! TR
)
if /i "!TR!"=="cut" (set "TR=cut" & set /a TF=0)
set "PREV_TR=!TR!"
:pl_write
if not "!TYPE!"=="video" goto pl_line
set /a NCLIP+=1
if "%CLIP_AUDIO%"=="0" goto pl_line
if not "!CA%i%!"=="1" goto pl_line
set /a NCLIPA+=1
>>"%CAF%" echo(%i%?!TOTAL!?!FR!?!CIN%i%!?!INF!?!TF!?!P%i%!
:pl_line
set /a TOTAL+=FR-TF
set /a PREVTF=TF
>>"%TL%" echo(%i%?!TYPE!?!FR!?!INF!?!TF!?!MO!?!FX!?!FY!?!TR!?!W%i%!?!H%i%!?!P%i%!
exit /b 0
