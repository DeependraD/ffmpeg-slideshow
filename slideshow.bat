@echo off
rem ===========================================================================
rem slideshow.bat - photo folder -> MP4 slideshow with description cards,
rem smooth pan/zoom, random transitions and video clips with their own sound.  (Windows cmd; ffmpeg + ImageMagick 7)
rem
rem   slideshow.bat                                     asks for everything
rem   slideshow.bat --input "D:\Photos\Pokhara"
rem   slideshow.bat --input "D:\Photos\Pokhara" --auto-list --quality high --yes
rem   slideshow.bat --config trip.bat --list my_order.txt --yes
rem
rem Options:
rem   --input DIR       photo folder (or INPUT_DIR in the config)
rem   --config FILE     your settings (copy of config.bat with only the lines you change)
rem   --auto-list       build the image list automatically (no R needed)
rem   --list FILE       use the list file you made (manual mode)
rem   --quality Q       very_high | high | medium | alright   (default medium)
rem   --step S          cards | list | check | report | all   (stop after that step)
rem   --yes             don't ask questions; use config/command-line values
rem   --help            this text
rem
rem Steps (each a module in modules\):
rem   1 check_tools    ffmpeg/ImageMagick 7 present? filters, encoder, transitions, fonts
rem   2 make_cards     *_description.txt -> card PNGs in _cards\
rem   3 make_list      list of photos + clips: automatic, or the one you made (cards optional)
rem   4 check_data     entries exist/readable, sizes, EXIF orientation, dates, duplicates;
rem                    clips: size, rotation, fps, length, sound, HDR (ffprobe)
rem   5 timeline       frame plan, seeded random motion + transitions
rem   6 report         variation report (sizes, dates, gaps, events)
rem   7 prepare_canvas cached letterboxed, auto-oriented canvases (originals untouched)
rem   8 encode         parallel segment rendering (clips letterboxed), lossless join, frame check
rem   9 audio          clip sound placed on the timeline (+ optional ducked music), mux
rem ===========================================================================
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul
set "HERE=%~dp0"
set "MOD=%HERE%modules"
set "LIB=%MOD%\lib.bat"
call "%HERE%config.bat"

set "USER_CONFIG=" & set "ARG_INPUT=" & set "ARG_LIST=" & set "ARG_MODE=" & set "ARG_QUALITY="
set "STEP=all" & set "YES="
:args
if "%~1"=="" goto args_done
if /i "%~1"=="--config"    (set "USER_CONFIG=%~2" & shift & shift & goto args)
if /i "%~1"=="--input"     (set "ARG_INPUT=%~2" & shift & shift & goto args)
if /i "%~1"=="--list"      (set "ARG_LIST=%~2" & set "ARG_MODE=manual" & shift & shift & goto args)
if /i "%~1"=="--auto-list" (set "ARG_MODE=auto" & shift & goto args)
if /i "%~1"=="--quality"   (set "ARG_QUALITY=%~2" & shift & shift & goto args)
if /i "%~1"=="--step"      (set "STEP=%~2" & shift & shift & goto args)
if /i "%~1"=="--yes"       (set "YES=1" & shift & goto args)
if /i "%~1"=="--help"      (findstr /b "rem" "%~f0" & exit /b 0)
echo Unknown option: %~1   (try --help)
exit /b 2
:args_done
if defined USER_CONFIG (
  if not exist "%USER_CONFIG%" (echo Config file not found: %USER_CONFIG% & exit /b 2)
  call "%USER_CONFIG%"
)
rem command line beats config files
if defined ARG_INPUT set "INPUT_DIR=%ARG_INPUT%"
if defined ARG_LIST set "LIST_FILE=%ARG_LIST%"
if defined ARG_MODE set "LIST_MODE=%ARG_MODE%"
if defined ARG_QUALITY set "QUALITY=%ARG_QUALITY%"
call :check_quality_name
if errorlevel 1 exit /b 2

if not defined INPUT_DIR set /p "INPUT_DIR=Photo folder: "
if not defined INPUT_DIR (echo No photo folder given. & exit /b 2)
set "INPUT_DIR=%INPUT_DIR:"=%"
if not exist "%INPUT_DIR%\" (echo Photo folder not found: "%INPUT_DIR%" & exit /b 2)
for %%I in ("%INPUT_DIR%") do set "INPUT_DIR=%%~fI"
if "%INPUT_DIR:~-1%"=="\" set "INPUT_DIR=%INPUT_DIR:~0,-1%"
if not defined WORK_DIR set "WORK_DIR=%INPUT_DIR%\.slideshow_work"
if not defined CARD_DIR set "CARD_DIR=%INPUT_DIR%\_cards"
if not defined LIST_FILE set "LIST_FILE=im_filelist.txt"
call :abspath OUTPUT_FILE "%OUTPUT_FILE%"
call :abspath WORK_DIR "%WORK_DIR%"
call :abspath CARD_DIR "%CARD_DIR%"
call :abspath LIST_FILE "%LIST_FILE%"
if not exist "%WORK_DIR%" mkdir "%WORK_DIR%"
set "LOG=%WORK_DIR%\slideshow.log"
type nul >"%LOG%"
set /a "W2=WIDTH %% 2, H2=HEIGHT %% 2"
if not "%W2%%H2%"=="00" (echo WIDTH and HEIGHT must be even numbers. & exit /b 2)

call "%LIB%" :log STEP "==== Slideshow pipeline ===="
call "%LIB%" :log INFO "Photos: %INPUT_DIR%"
call "%LIB%" :log INFO "Output: %OUTPUT_FILE%  (%WIDTH%x%HEIGHT% @ %FPS% fps)"

call "%MOD%\check_tools.bat"
if errorlevel 1 goto fail
call "%MOD%\make_cards.bat"
if errorlevel 1 goto fail
if /i "%STEP%"=="cards" goto stopped

rem ---- image list: automatic or yours -------------------------------------------
if /i "%LIST_MODE%"=="auto" goto list_auto
if /i "%LIST_MODE%"=="manual" goto list_manual
if defined YES goto list_auto
echo.
echo ============================================================================
echo  Description cards are ready in:
echo     %CARD_DIR%
echo  Open them and check the text. Edit a *_description.txt and re-run to redo one.
echo.
echo  Image list -- choose how to make it:
echo    A = automatic: every photo in the folder, sorted by %LIST_SORT%,
echo        each card placed right before its photo. Written to:
echo        %LIST_FILE%
echo    M = manual: you write the list yourself (e.g. in R), then press Enter here.
echo        Cards may be left out (they are then inserted before their photos)
echo        or listed explicitly (your placement is then used as written).
echo ============================================================================
set /a ASKS=0
:ask_mode
set /a ASKS+=1
if %ASKS% GTR 10 goto stopped
set "ANS="
set /p "ANS=Automatic or manual list? [A/m, Q to quit]: "
if /i "%ANS%"=="q" goto stopped
if /i "%ANS%"=="m" goto list_manual
if /i "%ANS%"=="manual" goto list_manual
if not defined ANS goto list_auto
if /i "%ANS%"=="a" goto list_auto
if /i "%ANS%"=="auto" goto list_auto
goto ask_mode

:list_auto
set "LIST_MODE=auto"
call "%MOD%\make_list.bat"
if errorlevel 1 goto fail
goto have_list

:list_manual
set "LIST_MODE=manual"
if exist "%LIST_FILE%" if defined YES goto have_list
if exist "%LIST_FILE%" if defined ARG_LIST goto have_list
if defined YES (call "%LIB%" :log ERROR "List file not found: %LIST_FILE%" & goto fail)
echo.
echo  Manual list format: one image per line in playing order; full paths or paths
echo  relative to the photo folder; blank lines and # comments ignored;
echo  ffmpeg lines like  file 'IMG_1.jpg'  are fine too.
set /a ASKS=0
:ask_list
set /a ASKS+=1
if %ASKS% GTR 20 (echo No list file given. & goto stopped)
set "ANS="
set /p "ANS=List file [Enter = %LIST_FILE%, Q to quit]: "
if /i "%ANS%"=="q" goto stopped
if defined ANS call :abspath LIST_FILE "%ANS:"=%"
if not exist "%LIST_FILE%" (
  echo Not found: "%LIST_FILE%"
  goto ask_list
)

:have_list
for %%L in ("%LIST_FILE%") do set "LIST_FILE=%%~fL"
call "%LIB%" :log INFO "List (%LIST_MODE%): %LIST_FILE%"
if /i "%STEP%"=="list" goto stopped

call "%MOD%\check_data.bat"
if errorlevel 1 goto fail
if /i "%STEP%"=="check" goto stopped
call "%MOD%\timeline.bat"
if errorlevel 1 goto fail
call "%MOD%\report.bat"
if errorlevel 1 goto fail
if /i "%STEP%"=="report" goto stopped

rem ---- quality ------------------------------------------------------------------
if defined YES goto quality_set
if defined ARG_QUALITY goto quality_set
echo.
echo  Render quality:
echo    1 = very high   (CRF 14, slowest, largest file)
echo    2 = high        (CRF 16)
echo    3 = medium      (CRF 18, the default)
echo    4 = alright     (CRF 22, fastest, smallest file)
set "ANS="
set /p "ANS=Quality [1-4, Enter = %QUALITY%, N = stop here]: "
if /i "%ANS%"=="n" goto stopped
if "%ANS%"=="1" set "QUALITY=very_high"
if "%ANS%"=="2" set "QUALITY=high"
if "%ANS%"=="3" set "QUALITY=medium"
if "%ANS%"=="4" set "QUALITY=alright"
:quality_set
call :apply_quality
call "%LIB%" :log INFO "Quality %QUALITY%: CRF %CRF%, preset %PRESET%, oversample %OVERSAMPLE%, canvas JPEG %CANVAS_JPEG_QUALITY%"

call "%MOD%\prepare_canvas.bat"
if errorlevel 1 goto fail
call "%MOD%\encode.bat"
if errorlevel 1 goto fail
call "%LIB%" :log STEP "==== Done: %OUTPUT_FILE% ===="
endlocal
exit /b 0

:stopped
call "%LIB%" :log INFO "Stopped (step: %STEP%)."
endlocal
exit /b 0

:fail
call "%LIB%" :log ERROR "FAILED -- see messages above and %LOG%"
endlocal
exit /b 1

rem ===========================================================================
rem :abspath VAR "path"  - relative paths are taken inside INPUT_DIR
:abspath
set "p=%~2"
if "%p:~1,1%"==":" (set "%~1=%p%" & exit /b 0)
if "%p:~0,2%"=="\\" (set "%~1=%p%" & exit /b 0)
set "%~1=%INPUT_DIR%\%p%"
exit /b 0

:check_quality_name
for %%q in (very_high high medium alright) do if /i "%QUALITY%"=="%%q" exit /b 0
echo Unknown QUALITY "%QUALITY%". Use very_high, high, medium or alright.
exit /b 1

rem :apply_quality - fill CRF / PRESET / OVERSAMPLE / CANVAS_JPEG_QUALITY from the
rem preset unless you set them yourself in a config file
:apply_quality
if /i "%QUALITY%"=="very_high" (set "Q_CRF=14" & set "Q_PRESET=veryslow" & set "Q_OS=4" & set "Q_JPG=98")
if /i "%QUALITY%"=="high"      (set "Q_CRF=16" & set "Q_PRESET=slower"   & set "Q_OS=4" & set "Q_JPG=96")
if /i "%QUALITY%"=="medium"    (set "Q_CRF=18" & set "Q_PRESET=slow"     & set "Q_OS=3" & set "Q_JPG=94")
if /i "%QUALITY%"=="alright"   (set "Q_CRF=22" & set "Q_PRESET=medium"   & set "Q_OS=2" & set "Q_JPG=90")
if not defined CRF set "CRF=%Q_CRF%"
if not defined PRESET set "PRESET=%Q_PRESET%"
if not defined OVERSAMPLE set "OVERSAMPLE=%Q_OS%"
if not defined CANVAS_JPEG_QUALITY set "CANVAS_JPEG_QUALITY=%Q_JPG%"
rem keep the motion canvas at most 7680 px wide (4K output -> oversample 2)
set /a "OSMAX=7680/WIDTH"
if %OSMAX% LSS 1 set OSMAX=1
if %OVERSAMPLE% GTR %OSMAX% set "OVERSAMPLE=%OSMAX%"
exit /b 0
