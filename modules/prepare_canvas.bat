@echo off
rem ===========================================================================
rem prepare_canvas.bat - normalise each photo once, with ImageMagick, into a
rem cached canvas of (output size x OVERSAMPLE):
rem   EXIF auto-orient (in the cache only - originals are never modified),
rem   sRGB, transparency flattened, fitted and centred, never cropped.
rem Pan/zoom later runs on this larger canvas, so zoompan's whole-pixel rounding
rem is a fraction of an output pixel: no shake.
rem JPEG quality of the canvas comes from QUALITY (CANVAS_JPEG_QUALITY).
rem Writes WORK_DIR\canvas.txt  idx?canvas_path
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 7. Canvases ===="
set /a OS=OVERSAMPLE
if not "%MOTION%"=="1" set OS=1
if %OS% LSS 1 set OS=1
set /a CW=WIDTH*OS, CH=HEIGHT*OS
if not defined CANVAS_JPEG_QUALITY set CANVAS_JPEG_QUALITY=94
set "JQ=%CANVAS_JPEG_QUALITY%"
set "CD=%WORK_DIR%\canvas"
set "JD=%WORK_DIR%\jobs_canvas"
if not exist "%CD%" mkdir "%CD%"
if exist "%JD%" rmdir /s /q "%JD%"
mkdir "%JD%"
set "BGK=%BACKGROUND_COLOR:#=%"
set "MAP=%WORK_DIR%\canvas.txt"
type nul >"%MAP%"
set /a NNEED=0, NCACHED=0
for /f "usebackq tokens=1,2,12 delims=?" %%a in ("%WORK_DIR%\timeline.txt") do call :one "%%a" "%%b" "%%c"
call "%LIB%" :log INFO "Canvases %CW%x%CH%: %NCACHED% cached, %NNEED% to build"
call "%MOD%\run_jobs.bat" "%JD%" %WORKERS% "Canvases"
if errorlevel 1 (endlocal & exit /b 1)
endlocal
exit /b 0

:one
rem cards are already frame-sized; video clips are scaled/padded while encoding
if "%~2"=="card" (
  >>"%MAP%" echo(%~1?%~3
  exit /b 0
)
if "%~2"=="video" (
  >>"%MAP%" echo(%~1?%~3
  exit /b 0
)
set "SZ=%~z3"
set "C=%CD%\%~n3_%SZ%_%CW%x%CH%_q%JQ%_%BGK%.jpg"
>>"%MAP%" echo(%~1?!C!
if exist "!C!" (set /a NCACHED+=1 & exit /b 0)
set /a NNEED+=1
set "pad=0000%~1"
set "J=%JD%\job_!pad:~-5!.bat"
set "PART=!C:~0,-4!.part.jpg"
set L1=%IM_CONV% "%~3[0]" -auto-orient -colorspace sRGB -background "%BACKGROUND_COLOR%" -alpha remove -alpha off -filter Lanczos -resize %CW%x%CH% -gravity center -extent %CW%x%CH% -strip -sampling-factor 1x1 -quality %JQ% "!PART!" 2^>"%JD%\job_!pad:~-5!.log"
set L2=if not exist "!PART!" (echo failed^>"%JD%\job_!pad:~-5!.err" ^& exit /b 1)
set L3=move /y "!PART!" "!C!" ^>nul
set L4=echo ok^>"%JD%\job_!pad:~-5!.ok"
> "!J!" echo @echo off
>>"!J!" echo(!L1!
>>"!J!" echo(!L2!
>>"!J!" echo(!L3!
>>"!J!" echo(!L4!
exit /b 0
