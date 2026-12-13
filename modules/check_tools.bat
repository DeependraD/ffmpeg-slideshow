@echo off
rem ===========================================================================
rem check_tools.bat - find ffmpeg / ImageMagick, verify filters, encoder,
rem transitions and fonts. Exports: FFMPEG FFPROBE IM_CONV IM_ID FC_OPT
rem FF_MAJOR TITLE_FONT DATE_FONT BODY_FONT WORKERS FC_WORKS HAS_ZSCALE
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 1. Tools ===="

rem ---- ffmpeg ----------------------------------------------------------------
if not defined FFMPEG for /f "delims=" %%p in ('where ffmpeg.exe 2^>nul') do if not defined FFMPEG set "FFMPEG=%%p"
if not defined FFMPEG (call "%LIB%" :log ERROR "ffmpeg.exe not found. Add it to PATH or set FFMPEG in your config." & exit /b 1)
if not exist "%FFMPEG%" (call "%LIB%" :log ERROR "FFMPEG=%FFMPEG% does not exist." & exit /b 1)
for %%Q in ("%FFMPEG%") do set "FFPROBE=%%~dpQffprobe.exe"
if not exist "%FFPROBE%" (call "%LIB%" :log ERROR "ffprobe.exe not found next to ffmpeg.exe (%FFPROBE%). It is needed for video clips and the final frame check." & exit /b 1)
set "TMPD=%WORK_DIR%\tmp"
if not exist "%TMPD%" mkdir "%TMPD%"
"%FFMPEG%" -hide_banner -version >"%TMPD%\ffver.txt" 2>nul
call "%LIB%" :firstline "%TMPD%\ffver.txt" VL
set "VER="
for /f "tokens=3" %%v in ("%VL%") do set "VER=%%v"
call "%LIB%" :log INFO "ffmpeg version !VER!"
rem How to read a filter graph from a file (graphs are too long for the command line):
rem   ffmpeg 7+    : -/filter_complex FILE   (-filter_complex_script is deprecated there)
rem   ffmpeg 4-6   : -filter_complex_script FILE   (-/filter_complex is "unrecognized")
rem Version strings differ per build: "7.1-full_build-www.gyan.dev", "n5.1.6-16-g...",
rem "5.1.6-0+deb12u1", or "N-118000-g..." (git builds, no number). So the major number
rem only picks which option to try first; a tiny test run decides.
set "VNUM=!VER!"
if /i "!VNUM:~0,1!"=="n" set "VNUM=!VNUM:~1!"
set "MAJN=0"
set "MAJ="
for /f "tokens=1 delims=.-+_ " %%m in ("!VNUM!") do set "MAJ=%%m"
set "MAJCHK=!MAJ!"
for /l %%d in (0,1,9) do if defined MAJCHK set "MAJCHK=!MAJCHK:%%d=!"
if defined MAJ if not defined MAJCHK set /a MAJN=MAJ 2>nul
set "FC_TRY=-/filter_complex -filter_complex_script"
if !MAJN! GTR 0 if !MAJN! LSS 7 set "FC_TRY=-filter_complex_script -/filter_complex"
>"%TMPD%\fcprobe.txt" echo [0:v]null[v]
set "FC_OPT="
for %%o in (!FC_TRY!) do if not defined FC_OPT (
  "%FFMPEG%" -hide_banner -loglevel error -nostdin -f lavfi -i color=c=black:s=16x16:r=1:d=1 %%o "%TMPD%\fcprobe.txt" -map "[v]" -frames:v 1 -f null - >"%TMPD%\fcprobe.log" 2>&1
  if not errorlevel 1 set "FC_OPT=%%o"
)
if not defined FC_OPT (
  call "%LIB%" :log ERROR "This ffmpeg (!VER!) accepts neither -/filter_complex nor -filter_complex_script. Use a build of version 5 or newer."
  type "%TMPD%\fcprobe.log"
  exit /b 1
)
call "%LIB%" :log INFO "Filter graphs are passed with !FC_OPT!"

rem (lists are parsed with for /f instead of findstr regexes, which some cmd clones lack)
"%FFMPEG%" -hide_banner -filters >"%TMPD%\filters.txt" 2>nul
set "BAD="
for %%f in (zoompan xfade fade scale pad fps trim tpad setpts settb anullsrc aresample aformat atrim apad afade amix volume) do (
  call "%LIB%" :infile "%TMPD%\filters.txt" 2 %%f
  if errorlevel 1 set "BAD=!BAD! %%f"
)
if defined BAD (call "%LIB%" :log ERROR "Your ffmpeg lacks filter(s):!BAD!. Use a recent build (5.x or newer)." & exit /b 1)
"%FFMPEG%" -hide_banner -encoders >"%TMPD%\encoders.txt" 2>nul
call "%LIB%" :infile "%TMPD%\encoders.txt" 2 %VIDEO_CODEC%
if errorlevel 1 (call "%LIB%" :log ERROR "ffmpeg has no encoder '%VIDEO_CODEC%'." & exit /b 1)
call "%LIB%" :infile "%TMPD%\encoders.txt" 2 aac
if errorlevel 1 (call "%LIB%" :log ERROR "ffmpeg has no 'aac' audio encoder." & exit /b 1)
rem zscale (libzimg) tone-maps HDR phone clips; optional
set "HAS_ZSCALE="
call "%LIB%" :infile "%TMPD%\filters.txt" 2 zscale
if not errorlevel 1 set "HAS_ZSCALE=1"
if not defined HAS_ZSCALE if /i "%CLIP_HDR%"=="tonemap" call "%LIB%" :log WARN "This ffmpeg has no zscale filter: HDR clips (if any) can't be tone-mapped."
"%FFMPEG%" -hide_banner -h filter=xfade >"%TMPD%\xfade.txt" 2>nul
set "XL= "
for /f "usebackq tokens=1,2" %%a in ("%TMPD%\xfade.txt") do (
  set "num=%%b"
  if defined num if "!num:~0,1!"=="-" set "num_=!num:~1!" & (if "!num_!"=="!num!" set "num_=") & set "num=!num_!"
  set /a "chk=num" 2>nul
  if defined num if "!chk!"=="!num!" set "XL=!XL!%%a "
)
set "BAD="
for %%t in (%TRANSITIONS% %CARD_TRANSITIONS% %ACCENT_TRANSITIONS%) do (
  call "%LIB%" :inlist XL %%t
  if errorlevel 1 set "BAD=!BAD! %%t"
)
for %%t in (%CLIP_TRANSITIONS%) do call :check_trans %%t
if defined BAD (call "%LIB%" :log ERROR "Unknown transition(s) for this ffmpeg:!BAD!. See: ffmpeg -h filter=xfade" & exit /b 1)

rem ---- ImageMagick 7 (magick.exe) -------------------------------------------------
if not defined MAGICK for /f "delims=" %%p in ('where magick.exe 2^>nul') do if not defined MAGICK set "MAGICK=%%p"
if not defined MAGICK (call "%LIB%" :log ERROR "ImageMagick 7 (magick.exe) not found. Install it with 'Add application directory to your system path' or set MAGICK in your config." & exit /b 1)
if not exist "%MAGICK%" (call "%LIB%" :log ERROR "MAGICK=%MAGICK% does not exist." & exit /b 1)
for %%p in ("%MAGICK%") do set "MNAME=%%~nxp"
if /i "!MNAME!"=="magick.exe" (set "_ok=1") else (call "%LIB%" :log ERROR "MAGICK must point to ImageMagick 7's magick.exe (got !MNAME!)." & exit /b 1)
set IM_CONV="%MAGICK%"
set IM_ID="%MAGICK%" identify
!IM_CONV! -version >"%TMPD%\imver.txt" 2>nul
call "%LIB%" :firstline "%TMPD%\imver.txt" IMV
call "%LIB%" :log INFO "ImageMagick !IMV!"
set "IMV7=!IMV: 7.=!"
if "!IMV7!"=="!IMV!" call "%LIB%" :log WARN "This does not look like ImageMagick 7 -- the pipeline is written for 7.x."

rem Cards read their text from files (caption:@file) so any character is safe.
rem Some ImageMagick builds forbid that in policy.xml; detect it now.
>"%TMPD%\t.txt" echo test
!IM_CONV! -size 200x caption:@"%TMPD%\t.txt" "%TMPD%\t.png" >"%TMPD%\policy.log" 2>&1
if not exist "%TMPD%\t.png" (
  call "%LIB%" :log ERROR "ImageMagick refuses to read text files (caption:@file). In policy.xml next to magick.exe remove the line with pattern=\"@*\"."
  type "%TMPD%\policy.log"
  exit /b 1
)

rem ---- Fonts ---------------------------------------------------------------------
!IM_CONV! -list font >"%TMPD%\fonts.txt" 2>nul
call :font TITLE_FONT "Playfair-Display-Bold Cormorant-Garamond-Bold EB-Garamond-Bold Lora-Bold Georgia-Bold Palatino-Linotype-Bold Book-Antiqua-Bold Cambria-Bold Caladea-Bold Liberation-Serif-Bold DejaVu-Serif-Bold Times-New-Roman-Bold FreeSerif-Bold"
call :font DATE_FONT "Playfair-Display-Italic Cormorant-Garamond-Italic EB-Garamond-Italic Lora-Italic Georgia-Italic Palatino-Linotype-Italic Book-Antiqua-Italic Cambria-Italic Caladea-Italic Liberation-Serif-Italic DejaVu-Serif-Italic Times-New-Roman-Italic FreeSerif-Italic"
call :font BODY_FONT "Source-Sans-Pro Open-Sans Lato-Regular Inter-Regular Noto-Sans Segoe-UI Calibri Carlito-Regular Liberation-Sans DejaVu-Sans Arial FreeSans"
call "%LIB%" :log INFO "Card fonts: title '!TITLE_FONT!', date '!DATE_FONT!', body '!BODY_FONT!'"

rem fc /b decides whether a re-rendered card/segment changed; make sure it really compares
set "FC_WORKS="
>"%TMPD%\fc1.txt" echo a
>"%TMPD%\fc2.txt" echo b
fc /b "%TMPD%\fc1.txt" "%TMPD%\fc2.txt" >nul 2>&1
if errorlevel 1 set "FC_WORKS=1"
if not defined FC_WORKS call "%LIB%" :log WARN "fc.exe does not compare files here: caching of cards/segments is disabled."

if "%WORKERS%"=="0" set /a WORKERS=NUMBER_OF_PROCESSORS/2
if !WORKERS! LSS 1 set WORKERS=1

endlocal & set "FFMPEG=%FFMPEG%" & set "FFPROBE=%FFPROBE%" & set IM_CONV=%IM_CONV% & set IM_ID=%IM_ID% & set "FC_OPT=%FC_OPT%" & set "TITLE_FONT=%TITLE_FONT%" & set "DATE_FONT=%DATE_FONT%" & set "BODY_FONT=%BODY_FONT%" & set "WORKERS=%WORKERS%" & set "FC_WORKS=%FC_WORKS%" & set "HAS_ZSCALE=%HAS_ZSCALE%" & set "FF_MAJOR=%MAJN%"
exit /b 0

rem :check_trans NAME - add NAME to BAD unless this ffmpeg's xfade knows it
:check_trans
if /i "%1"=="cut" exit /b 0
call "%LIB%" :inlist XL %1
if errorlevel 1 set "BAD=!BAD! %1"
exit /b 0

rem :font VAR "preferences"  - keep a configured font if it exists, else first installed preference
:font
set "cur=!%~1!"
if not defined cur goto font_auto
if exist "!cur!" exit /b 0
call "%LIB%" :infile "%TMPD%\fonts.txt" 2 "!cur!"
if not errorlevel 1 exit /b 0
call "%LIB%" :log WARN "%~1 '!cur!' not found; choosing automatically."
:font_auto
set "%~1="
set "PREFS=%~2"
for %%f in (!PREFS!) do call :font_try %~1 %%f
if not defined %~1 call "%LIB%" :log WARN "No preferred %~1 installed; ImageMagick's default font will be used."
exit /b 0

:font_try
if defined %~1 exit /b 0
call "%LIB%" :infile "%TMPD%\fonts.txt" 2 %~2
if not errorlevel 1 set "%~1=%~2"
exit /b 0
