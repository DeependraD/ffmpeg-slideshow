@echo off
rem ===========================================================================
rem make_list.bat - automatic image list (does what im_filelist.R did, no R):
rem   every photo (IMAGE_EXTS) and video clip (VIDEO_EXTS) in INPUT_DIR (not
rem   sub-folders, not *_card.png), sorted by LIST_SORT (name | date), each card
rem   (CARD_DIR\<photo>_card.png, or <photo>_card.png next to the photo) placed
rem   right before it.
rem Writes LIST_FILE (default INPUT_DIR\im_filelist.txt), one path per line,
rem relative to the photo folder. An existing list is kept as LIST_FILE.bak.
rem You can edit the written list and re-run in manual mode (--list FILE).
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 3. Image list (automatic) ===="
set "LT=%WORK_DIR%\tmp"
if not exist "%LT%" mkdir "%LT%"
set "UNS=%LT%\list_unsorted.txt"
set "SRT=%LT%\list_sorted.txt"
type nul >"%UNS%"
call "%LIB%" :strlen "%CARD_SUFFIX%" CSL
set /a NPH=0, NCD=0, NVID=0
set "SORTBY=name"
if /i "%LIST_SORT%"=="date" set "SORTBY=date"

rem card folder relative to the photo folder, if it is inside it
call "%LIB%" :strlen "%INPUT_DIR%\" IL
set "CREL=%CARD_DIR%\"
if /i "!CARD_DIR:~0,%IL%!"=="%INPUT_DIR%\" set "CREL=!CARD_DIR:~%IL%!\"

pushd "%INPUT_DIR%"
for %%E in (%IMAGE_EXTS%) do call :ext %%E
for %%E in (%VIDEO_EXTS%) do call :ext %%E v
popd
set /a NALL=NPH+NVID
if %NALL%==0 (call "%LIB%" :log ERROR "No photos (%IMAGE_EXTS%) or clips (%VIDEO_EXTS%) found in %INPUT_DIR%" & endlocal & exit /b 1)

sort "%UNS%" /o "%SRT%"

if exist "%LIST_FILE%" copy /y "%LIST_FILE%" "%LIST_FILE%.bak" >nul
> "%LIST_FILE%" echo # Image list written by slideshow.bat (automatic mode), sorted by %SORTBY%.
>>"%LIST_FILE%" echo # One photo or clip per line, playing order. Cards come right before their photos.
>>"%LIST_FILE%" echo # Edit it if you like and re-run with:  slideshow.bat --list "%LIST_FILE%"
for /f "usebackq tokens=1* delims=?" %%a in ("%SRT%") do call :write "%%b"
call "%LIB%" :log INFO "%NPH% photo(s), %NVID% clip(s), %NCD% card(s) -> %LIST_FILE%"
endlocal
exit /b 0

rem ===========================================================================
rem :ext EXT - add the photos with this extension (the exact extension: *.tif
rem also matches .tiff through 8.3 short names, so check it)
:ext
for %%F in (*.%1) do call :add "%%~nxF" "%%~xF" "%%~nF" "%%~aF" %1 %2
exit /b 0

:add
set "attr=%~4"
if "!attr:~0,1!"=="d" exit /b 0
if /i "%~2"==".%~5" (set "_ok=1") else (exit /b 0)
set "nm=%~1"
if /i "!nm:~-%CSL%!"=="%CARD_SUFFIX%" exit /b 0
set "key=%~1"
if "%SORTBY%"=="date" call :datekey "%~1" "%~3" %6
>>"%UNS%" echo(!key!?%~1
if "%~6"=="v" (set /a NVID+=1) else (set /a NPH+=1)
exit /b 0

rem date key: file-name date, else EXIF date (clips: creation_time, in UTC),
rem else last; then name
:datekey
set "dt="
call "%LIB%" :parse_dt "%~2" dt
if defined dt goto dk_have
if exist "%LT%\exif.txt" del "%LT%\exif.txt"
if "%~3"=="v" (
  "%FFPROBE%" -v error -show_entries format_tags=creation_time -of default=nw=1:nk=1 "%~1" >"%LT%\exif.txt" 2>nul
) else (
  %IM_ID% -format "%%[EXIF:DateTimeOriginal]" "%~1[0]" >"%LT%\exif.txt" 2>nul
)
call "%LIB%" :firstline "%LT%\exif.txt" ex
if defined ex call "%LIB%" :parse_dt "!ex!" dt
:dk_have
if not defined dt set "dt=99999999999999"
set "key=!dt! %~1"
exit /b 0

:write
set "base=%~n1"
if exist "%CARD_DIR%\!base!%CARD_SUFFIX%" (
  >>"%LIST_FILE%" echo(!CREL!!base!%CARD_SUFFIX%
  set /a NCD+=1
) else if exist "%INPUT_DIR%\!base!%CARD_SUFFIX%" (
  >>"%LIST_FILE%" echo(!base!%CARD_SUFFIX%
  set /a NCD+=1
)
>>"%LIST_FILE%" echo(%~1
exit /b 0
