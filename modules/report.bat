@echo off
rem ===========================================================================
rem report.bat - variation report -> WORK_DIR\report.md
rem   counts, sizes and aspect ratios, how much of the frame each size fills,
rem   upscaled / EXIF-rotated photos, date sources, date range, photos per day,
rem   gaps longer than GAP_HOURS (with or without a card), events, check
rem   results, video clips (size, fps, length, sound, HDR), transition and
rem   motion mix, estimated length.
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 6. Variation report ===="
set "R=%WORK_DIR%\report.md"
set /a NV=0, SME=0, NPH=0, NC=0, LAND=0, PORT=0, SQ=0, UPS=0, ROT=0, SFN=0, SEX=0, SNO=0, NG=0, NSIZES=0
set "MIN=" & set "MAX=" & set "PREVM=" & set "PREVT="
set /a GAPMIN=GAP_HOURS*60
set "GAPS=%WORK_DIR%\tmp\gaps.txt"
set "EVENTS=%WORK_DIR%\tmp\events.txt"
type nul >"%GAPS%"
type nul >"%EVENTS%"
set "CUR_EV="
for %%k in (sizes days trans motion) do type nul >"%WORK_DIR%\tmp\k_%%k.txt"
set "CLIPROWS=%WORK_DIR%\tmp\cliprows.txt"
type nul >"%CLIPROWS%"
if exist "%WORK_DIR%\clips.txt" for /f "usebackq tokens=1-6 delims=?" %%a in ("%WORK_DIR%\clips.txt") do (set "CL_D%%a=%%b" & set "CL_A%%a=%%c" & set "CL_H%%a=%%d" & set "CL_F%%a=%%e" & set "CL_R%%a=%%f")
for /f "usebackq tokens=1-6* delims=?" %%a in ("%WORK_DIR%\items.txt") do call :item "%%a" "%%b" "%%c" "%%d" "%%e" "%%f" "%%g"
call :close_event
for /f "usebackq tokens=1-11* delims=?" %%a in ("%WORK_DIR%\timeline.txt") do call :tl "%%f" "%%i" "%%a" "%%b" "%%c" "%%j" "%%k" "%%l"
call "%LIB%" :firstline "%WORK_DIR%\timeline_total.txt" TOTAL
call "%LIB%" :hms %TOTAL% %FPS% LEN
set /a NSEG=0
for /f "usebackq tokens=5 delims=?" %%x in ("%WORK_DIR%\timeline.txt") do call :segcount %%x

> "%R%" echo # Slideshow variation report
>>"%R%" echo(
>>"%R%" echo Photos: `%INPUT_DIR%`  
>>"%R%" echo List: `%LIST_FILE%`  
>>"%R%" echo Output: `%OUTPUT_FILE%` at %WIDTH%x%HEIGHT%, %FPS% fps
>>"%R%" echo(
>>"%R%" echo ## Summary
>>"%R%" echo(
>>"%R%" echo - Photos: **%NPH%**, video clips: **%NV%**, description cards: **%NC%**
if defined MIN call "%LIB%" :fmt_date %MIN% short A
if defined MAX call "%LIB%" :fmt_date %MAX% short B
if defined MIN >>"%R%" echo - Date range: !A! %MIN:~8,2%:%MIN:~10,2% to !B! %MAX:~8,2%:%MAX:~10,2%
>>"%R%" echo - Estimated length: **%LEN%** (%NSEG% segments to render)
>>"%R%" echo(
>>"%R%" echo ## Dimensions
>>"%R%" echo(
call :uniq sizes
for /f "usebackq" %%v in ("%WORK_DIR%\tmp\u_sizes.txt") do set /a NSIZES+=1
>>"%R%" echo - %NSIZES% distinct sizes; landscape %LAND%, portrait %PORT%, square %SQ%
>>"%R%" echo - Smaller than the frame on both sides (upscaled): %UPS%
>>"%R%" echo - EXIF-rotated (rotated in the cache; originals untouched): %ROT%
>>"%R%" echo(
>>"%R%" echo ^| size ^| photos ^| frame fill ^|
>>"%R%" echo ^|---^|---^|---^|
for /f "usebackq tokens=1,2 delims=?" %%a in ("%WORK_DIR%\tmp\u_sizes.txt") do call :sizerow "%%a" "%%b"
>>"%R%" echo(
>>"%R%" echo _frame fill = share of the %WIDTH%x%HEIGHT% frame covered by the photo after letterboxing._
>>"%R%" echo(
>>"%R%" echo ## Dates
>>"%R%" echo(
>>"%R%" echo - Date source: file name %SFN%, EXIF %SEX%, clip metadata %SME%, none %SNO%
>>"%R%" echo(
>>"%R%" echo ^| day ^| photos ^|
>>"%R%" echo ^|---^|---^|
call :uniq days
for /f "usebackq tokens=1,2 delims=?" %%a in ("%WORK_DIR%\tmp\u_days.txt") do call :dayrow "%%a" "%%b"
>>"%R%" echo(
>>"%R%" echo ### Gaps longer than %GAP_HOURS% h (likely event boundaries)
>>"%R%" echo(
>>"%R%" echo ^| before photo ^| gap ^| card? ^|
>>"%R%" echo ^|---^|---^|---^|
type "%GAPS%" >>"%R%"
>>"%R%" echo(
>>"%R%" echo _A gap without a card is a good spot for a new photo_description.txt._
>>"%R%" echo(
>>"%R%" echo ## Events (cards)
>>"%R%" echo(
>>"%R%" echo ^| card ^| photos until next card ^|
>>"%R%" echo ^|---^|---^|
type "%EVENTS%" >>"%R%"
>>"%R%" echo(
>>"%R%" echo ## Video clips
>>"%R%" echo(
if %NV%==0 >>"%R%" echo _No video clips in the list._
if %NV% GTR 0 >>"%R%" echo ^| # ^| clip ^| size ^| fps ^| clip length ^| shown ^| sound ^| HDR ^| rotated ^|
if %NV% GTR 0 >>"%R%" echo ^|---^|---^|---^|---^|---^|---^|---^|---^|---^|
type "%CLIPROWS%" >>"%R%"
>>"%R%" echo(
if %NV% GTR 0 >>"%R%" echo _Clips are letterboxed to %WIDTH%x%HEIGHT% (never cropped) and converted to %FPS% fps. "shown" is after inpoint/outpoint and CLIP_MAX_SECONDS._
>>"%R%" echo(
>>"%R%" echo ## Check results
>>"%R%" echo(
>>"%R%" echo ^| severity ^| check ^| item ^| message ^|
>>"%R%" echo ^|---^|---^|---^|---^|
for /f "usebackq tokens=1-4 delims=?" %%a in ("%WORK_DIR%\issues.txt") do >>"%R%" echo ^| %%a ^| %%b ^| %%c ^| %%d ^|
>>"%R%" echo(
>>"%R%" echo ## Render plan
>>"%R%" echo(
set "L="
call :uniq trans
for /f "usebackq tokens=1,2 delims=?" %%a in ("%WORK_DIR%\tmp\u_trans.txt") do call :mix L "%%a" "%%b"
>>"%R%" echo - Transitions:!L!
set "L="
call :uniq motion
for /f "usebackq tokens=1,2 delims=?" %%a in ("%WORK_DIR%\tmp\u_motion.txt") do call :mix L "%%a" "%%b"
>>"%R%" echo - Motion:!L!
>>"%R%" echo - Full plan: `timeline.txt`; per-file facts: `items.txt`
call "%LIB%" :log INFO "Report: %R%"
call "%LIB%" :log INFO "%NPH% photos, %NV% clips, %NC% cards, %NSIZES% sizes, %NG% long gaps, length %LEN%"
endlocal
exit /b 0

rem ===========================================================================
rem :uniq NAME  - sort tmp\k_NAME.txt and count repeats -> tmp\u_NAME.txt  (value?count)
:uniq
sort "%WORK_DIR%\tmp\k_%1.txt" /o "%WORK_DIR%\tmp\s_%1.txt"
type nul >"%WORK_DIR%\tmp\u_%1.txt"
set "uv=" & set /a uc=0
for /f "usebackq" %%x in ("%WORK_DIR%\tmp\s_%1.txt") do call :uniq1 %1 %%x
if defined uv >>"%WORK_DIR%\tmp\u_%1.txt" echo !uv!?!uc!
exit /b 0
:uniq1
if "%2"=="!uv!" (set /a uc+=1 & exit /b 0)
if defined uv >>"%WORK_DIR%\tmp\u_%1.txt" echo !uv!?!uc!
set "uv=%2"
set /a uc=1
exit /b 0

:item
set "TY=%~1" & set /a w=%~2, h=%~3, o=%~4
set "DT=%~5" & set "SRC=%~6" & set "PTH=%~7"
set "NM=%~nx7"
if "%TY%"=="card" (
  call :close_event
  set /a NC+=1
  set "CUR_EV=%~n7"
  set /a EVN=0
  set "PREVT=card"
  exit /b 0
)
if "%TY%"=="video" (set /a NV+=1, EVN+=1 & goto it_dates)
set /a NPH+=1, EVN+=1
if !w! GTR !h! (set /a LAND+=1) else if !h! GTR !w! (set /a PORT+=1) else (set /a SQ+=1)
if !w! LSS %WIDTH% if !h! LSS %HEIGHT% set /a UPS+=1
if !o! GEQ 5 set /a ROT+=1
>>"%WORK_DIR%\tmp\k_sizes.txt" echo %w%x%h%
:it_dates
if "%SRC%"=="filename" set /a SFN+=1
if "%SRC%"=="meta" set /a SME+=1
if "%SRC%"=="exif" set /a SEX+=1
if "%SRC%"=="none" set /a SNO+=1
if "%DT%"=="-" (set "PREVT=image" & exit /b 0)
>>"%WORK_DIR%\tmp\k_days.txt" echo %DT:~0,8%
if not defined MIN set "MIN=%DT%"
if not defined MAX set "MAX=%DT%"
if "d%DT%" LSS "d!MIN!" set "MIN=%DT%"
if "d%DT%" GTR "d!MAX!" set "MAX=%DT%"
call "%LIB%" :minutes %DT% M
if defined PREVM (
  set /a gap=M-PREVM
  if !gap! GTR %GAPMIN% call :gap "!NM!" !gap!
)
set "PREVM=!M!"
set "PREVT=image"
exit /b 0

:gap
set /a NG+=1
set /a gh=%2/60, gd10=%2*10/1440
set "has=**no**"
if "!PREVT!"=="card" set "has=yes"
if !gh! GEQ 48 (set /a d1=gd10/10, d2=gd10%%10 & set "txt=!d1!.!d2! days") else (set "txt=!gh! h")
>>"%GAPS%" echo ^| %~1 ^| !txt! ^| !has! ^|
exit /b 0

:close_event
if not defined CUR_EV exit /b 0
>>"%EVENTS%" echo ^| !CUR_EV! ^| !EVN! ^|
set "CUR_EV="
exit /b 0

:tl
if not "%~1"=="clip" >>"%WORK_DIR%\tmp\k_motion.txt" echo %~1
if not "%~2"=="-" >>"%WORK_DIR%\tmp\k_trans.txt" echo %~2
if not "%~4"=="video" exit /b 0
set "ci=%~3"
call "%LIB%" :hms %~5 %FPS% SHOWN
set /a cd=CL_D%ci%
set /a cs=cd/1000, cdr=cd%%1000
set /a cds=cdr/100
set /a cf=CL_F%ci%
set /a cfi=cf/100, cff=100+cf%%100
set "snd=yes"
if "!CL_A%ci%!"=="0" set "snd=**none**"
if "!CL_A%ci%!"=="1" if "%CLIP_AUDIO%"=="0" set "snd=muted"
set "hdr=-"
if "!CL_H%ci%!"=="1" set "hdr=yes"
set "rot=-"
if not "!CL_R%ci%!"=="0" set "rot=!CL_R%ci%!"
>>"%CLIPROWS%" echo ^| %~3 ^| %~nx8 ^| %~6x%~7 ^| !cfi!.!cff:~1! ^| !cs!.!cds! s ^| !SHOWN! ^| !snd! ^| !hdr! ^| !rot! ^|
exit /b 0

:segcount
rem a body per item, plus a transition segment unless it is a cut / the last item
set /a NSEG+=1
if %1 GTR 0 set /a NSEG+=1
exit /b 0

:sizerow
set "k=%~1"
for /f "tokens=1,2 delims=x" %%p in ("!k!") do set /a sw=%%p, sh=%%q
set /a lhs=sh*WIDTH, rhs=sw*HEIGHT
set /a dr=rhs/100+1, dl=lhs/100+1
set /a fill=lhs/dr
if !lhs! GTR !rhs! set /a fill=rhs/dl
>>"%R%" echo ^| !k! ^| %~2 ^| !fill!%% ^|
exit /b 0

:dayrow
set "k=%~1"
>>"%R%" echo ^| !k:~0,4!-!k:~4,2!-!k:~6,2! ^| %~2 ^|
exit /b 0

:mix
set "k=%~2"
if defined %~1 set "%~1=!%~1!,"
set "%~1=!%~1! !k! %~3"
exit /b 0
