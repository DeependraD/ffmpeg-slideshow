@echo off
rem ===========================================================================
rem check_data.bat - read your list file and check every entry:
rem   exists? readable by ImageMagick (photos) or ffprobe (video clips)?
rem   duplicate? card, photo or clip? size, EXIF
rem   orientation, capture date (file name > EXIF), smaller than the frame,
rem   out of date order, card not right before its photo, unused cards.
rem Writes  WORK_DIR\items.txt   type?width?height?orientation?datetime?source?path
rem                               (type = image | card | video)
rem         WORK_DIR\clips.txt   item?duration_ms?has_audio?hdr?fps_x100?rotation
rem         WORK_DIR\clipcuts.txt item?in|out?ms   (inpoint/outpoint lines of the list)
rem         WORK_DIR\issues.txt  severity?check?item?message
rem Cards in the list are optional: if the list names no *_card.png at all, the
rem card of each photo (CARD_DIR\<photo>_card.png) is inserted right before it.
rem If the list names any card, the list is used exactly as written.
rem Errors stop the run (SKIP_BAD_FILES=1 leaves bad files out instead).
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 4. Data checks ===="
set "ITEMS=%WORK_DIR%\items.txt"
set "ISS=%WORK_DIR%\issues.txt"
set "TMPF=%WORK_DIR%\tmp\id.txt"
type nul >"%ITEMS%"
type nul >"%ISS%"
set /a NE=0, NW=0, NI=0, NPHOTO=0, NCARDS=0, NLINES=0
set /a NAUTO=0, NVIDEO=0, NITEM=0
set "CLIPS=%WORK_DIR%\clips.txt"
set "CUTS=%WORK_DIR%\clipcuts.txt"
type nul >"%CLIPS%"
type nul >"%CUTS%"
set "LASTVID="
call "%LIB%" :sec2frames %TRANSITION_DURATION% 1000 TRMS
call "%LIB%" :sec2frames %TRANSITION_DURATION% %FPS% TRFC
set "SEENF=%WORK_DIR%\tmp\seen.txt"
if not exist "%WORK_DIR%\tmp" mkdir "%WORK_DIR%\tmp"
type nul >"%SEENF%"
set "PREV_TYPE=" & set "PREV_CARD_BASE=" & set "PREV_DT="
for %%L in ("%LIST_FILE%") do set "LIST_DIR=%%~dpL"
call "%LIB%" :strlen "%CARD_SUFFIX%" CSL
set "BADSEV=error"
if "%SKIP_BAD_FILES%"=="1" set "BADSEV=warning"

rem does the list name any card?  none -> insert cards automatically
set "AUTOCARDS=1"
for /f "usebackq eol=# delims=" %%a in ("%LIST_FILE%") do set "raw=%%a" & call :scan_card
if defined AUTOCARDS (call "%LIB%" :log INFO "The list names no cards: each photo's card from %CARD_DIR% is inserted before it.") else (call "%LIB%" :log INFO "The list names cards: they are placed exactly as listed.")

for /f "usebackq eol=# delims=" %%a in ("%LIST_FILE%") do set "raw=%%a" & call :entry
if %NAUTO% GTR 0 call "%LIB%" :log INFO "%NAUTO% card(s) inserted automatically"

rem cards that exist but are not in the list
if exist "%CARD_DIR%\" (
  pushd "%CARD_DIR%"
  for %%C in (*%CARD_SUFFIX%) do call :unused "%%~fC" "%%~nxC"
  popd
)

call "%LIB%" :log INFO "%NLINES% list entries: %NPHOTO% photo(s), %NVIDEO% clip(s), %NCARDS% card(s) usable"
call :show error ERROR 50
call :show warning WARN 20
call :show info INFO 8
set /a NUSE=NPHOTO+NVIDEO
if %NUSE%==0 (call "%LIB%" :log ERROR "No usable photos or clips in the list." & endlocal & exit /b 1)
if %NE% GTR 0 (
  call "%LIB%" :log ERROR "%NE% error(s) -- fix them and run again, or set SKIP_BAD_FILES=1 to leave bad files out."
  endlocal & exit /b 1
)
endlocal
exit /b 0

rem ===========================================================================
:issue
rem :issue severity check item message
>>"%ISS%" echo(%~1?%~2?%~3?%~4
if "%~1"=="error" set /a NE+=1
if "%~1"=="warning" set /a NW+=1
if "%~1"=="info" set /a NI+=1
exit /b 0

:show
rem print up to N issues of one severity
set /a shown=0, total=0
for /f "usebackq tokens=1-4 delims=?" %%a in ("%ISS%") do if "%%a"=="%1" call :show1 %2 %3 "%%b" "%%c" "%%d"
if !total! GTR !shown! call "%LIB%" :log %2 "  ... !total! %1(s) in total, all listed in %ISS%"
exit /b 0
:show1
set /a total+=1
if !shown! GEQ %2 exit /b 0
set /a shown+=1
call "%LIB%" :log %1 "[%~3] %~4: %~5"
exit /b 0

rem ===========================================================================
:entry
set "p=!raw!"
:e_trim
if "!p:~0,1!"==" " (set "p_=!p:~1!" & (if "!p_!"=="!p!" set "p_=") & set "p=!p_!" & goto e_trim)
if "!p:~-1!"==" " (set "p=!p:~0,-1!" & goto e_trim)
if not defined p exit /b 0
rem ffmpeg concat syntax:  file 'x.jpg'   /  duration 3  /  ffconcat version 1.0
if /i "!p:~0,9!"=="duration " exit /b 0
if /i "!p:~0,8!"=="ffconcat" exit /b 0
rem  inpoint 5.5 / outpoint 30  right after a clip: play only that part of it
if /i "!p:~0,8!"=="inpoint " (call :cutline in "!p:~8!" & exit /b 0)
if /i "!p:~0,9!"=="outpoint " (call :cutline out "!p:~9!" & exit /b 0)
set "LASTVID="
if /i "!p:~0,5!"=="file " set "p=!p:~5!"
if "!p:~0,1!"=="'" set "p=!p:~1,-1!"
set "p=!p:"=!"
set "p=!p:'\''='!"
set "p=!p:/=\!"
rem "./IMG_1.jpg" (as R's list.files writes it) -> "IMG_1.jpg"
:e_dot
if "!p:~0,2!"==".\" (set "p=!p:~2!" & goto e_dot)
set /a NLINES+=1
rem resolve: absolute, or relative to the photo folder, or to the list's folder
set "full="
if "!p:~1,1!"==":" set "full=!p!"
if "!p:~0,2!"=="\\" set "full=!p!"
if not defined full if exist "%INPUT_DIR%\!p!" set "full=%INPUT_DIR%\!p!"
if not defined full if exist "%LIST_DIR%!p!" set "full=%LIST_DIR%!p!"
if not defined full set "full=%INPUT_DIR%\!p!"
if not exist "!full!" (
  call :issue %BADSEV% missing "!p!" "listed but file not found"
  exit /b 0
)
call :maybe_card
call :item
exit /b 0

rem ---------------------------------------------------------------------------
:scan_card
set "t=!raw:%CARD_SUFFIX%=!"
if not "!t!"=="!raw!" set "AUTOCARDS="
exit /b 0

rem :maybe_card - list without cards: put the photo's card (if any) before it
:maybe_card
if not defined AUTOCARDS exit /b 0
for %%F in ("!full!") do (set "pb=%%~nF" & set "pn=%%~nxF")
if /i "!pn:~-%CSL%!"=="%CARD_SUFFIX%" exit /b 0
if not exist "%CARD_DIR%\!pb!%CARD_SUFFIX%" exit /b 0
set "keep_p=!p!"
set "keep_full=!full!"
set "full=%CARD_DIR%\!pb!%CARD_SUFFIX%"
set "p=!pb!%CARD_SUFFIX% (auto)"
set /a NAUTO+=1
call :item
set "p=!keep_p!"
set "full=!keep_full!"
exit /b 0

rem ---------------------------------------------------------------------------
rem :item - check one resolved entry (full = path, p = name for messages)
:item
call :fileparts "!full!"
rem duplicate?
call :seen_has "!FULLN!"
if defined HAS call :issue warning duplicate "!p!" "listed more than once"
>>"%SEENF%" echo(!FULLN!
rem card or photo?
set "TYPE=image"
set "tail=!NAME!"
if /i "!tail:~-%CSL%!"=="%CARD_SUFFIX%" set "TYPE=card"
if /i "!FDIR!"=="%CARD_DIR%\" set "TYPE=card"
for %%x in (%VIDEO_EXTS%) do if /i "!EXT!"==".%%x" set "TYPE=video"
if "!TYPE!"=="video" goto e_video
rem size, orientation, EXIF date in one identify call
if exist "%TMPF%" del "%TMPF%"
%IM_ID% -format "%%w?%%h?o%%[EXIF:Orientation]?d%%[EXIF:DateTimeOriginal]" "!full![0]" >"%TMPF%" 2>nul
call "%LIB%" :firstline "%TMPF%" IDL
set "W=" & set "H=" & set "OR=" & set "EX="
if defined IDL for /f "tokens=1-4 delims=?" %%a in ("!IDL!") do call :idparts "%%a" "%%b" "%%c" "%%d"
if not defined W (
  call :issue %BADSEV% unreadable "!p!" "ImageMagick cannot read it (corrupt or unsupported)"
  exit /b 0
)
if not defined OR set "OR=1"
set "EW=!W!" & set "EH=!H!"
if !OR! GEQ 5 if !OR! LEQ 8 (set "EW=!H!" & set "EH=!W!")
rem capture time
set "DT=" & set "SRC=none"
if not "!TYPE!"=="card" goto e_photo_dt
set "cb=!NAME:~0,-%CSL%!"
call "%LIB%" :parse_dt "!cb!" DT
if defined DT set "SRC=card"
goto e_dt_done
:e_photo_dt
call "%LIB%" :parse_dt "!BASE!" DT
if defined DT (set "SRC=filename" & goto e_dt_done)
if not defined EX goto e_dt_done
call "%LIB%" :parse_dt "!EX!" DT
if defined DT set "SRC=exif"
:e_dt_done
if not defined DT set "DT=-"
>>"%ITEMS%" echo(!TYPE!?!EW!?!EH!?!OR!?!DT!?!SRC!?!full!
set /a NITEM+=1

if not "!TYPE!"=="card" goto e_photo_checks
set /a NCARDS+=1
set "PREV_TYPE=card"
set "PREV_CARD_BASE=!cb!"
exit /b 0
:e_photo_checks
set /a NPHOTO+=1
if "!SRC!"=="none" call :issue warning dates "!p!" "no date in the file name or EXIF"
if "!SRC!"=="exif" call :issue info dates "!p!" "date taken from EXIF, not the file name"
if !EW! LSS %WIDTH% if !EH! LSS %HEIGHT% call :issue info size "!p!" "smaller than %WIDTH%x%HEIGHT%: will be upscaled"
if not "!DT!"=="-" if defined PREV_DT if "d!DT!" LSS "d!PREV_DT!" call :issue info order "!p!" "earlier than the photo before it"
if "!PREV_TYPE!"=="card" if /i "!PREV_CARD_BASE!"=="!BASE!" (set "_ok=1") else (call :issue info cards "!p!" "follows the card for !PREV_CARD_BASE!")
if not "!DT!"=="-" set "PREV_DT=!DT!"
set "PREV_TYPE=image"
exit /b 0

:idparts
set "W=%~1"
set "H=%~2"
set "OR=%~3"
set "OR=!OR:o=!"
set "EX=%~4"
set "EX=!EX:d=!"
exit /b 0

:fileparts
set "EXT=%~x1"
set "FULLN=%~f1"
set "NAME=%~nx1"
set "BASE=%~n1"
set "FDIR=%~dp1"
exit /b 0

:unused
call :seen_has "%~1"
if not defined HAS call :issue warning cards "%~2" "card exists but its photo is not in the list"
exit /b 0

rem ---------------------------------------------------------------------------
rem video clip: size, rotation, frame rate, duration, sound, HDR via ffprobe
:e_video
if exist "%TMPF%" del "%TMPF%"
"%FFPROBE%" -v error -select_streams v:0 -show_streams -show_format "!full!" >"%TMPF%" 2>nul
set "VW=" & set "VH=" & set "VFPS=" & set "VTRC=" & set "VROT=0" & set "VDUR=" & set "VCT="
for /f "usebackq tokens=1* delims==" %%a in ("%TMPF%") do call :vkey "%%a" "%%b"
if not defined VW (
  call :issue %BADSEV% unreadable "!p!" "ffprobe cannot read a video stream (corrupt or unsupported)"
  exit /b 0
)
if not defined VDUR (
  call :issue %BADSEV% unreadable "!p!" "clip length unknown"
  exit /b 0
)
call :dur_ms "!VDUR!" DMS
set /a VFR=DMS*FPS/1000
if !VFR! LSS 1 (
  call :issue %BADSEV% unreadable "!p!" "clip is shorter than one frame"
  exit /b 0
)
"%FFPROBE%" -v error -select_streams a:0 -show_entries stream=codec_type -of csv=p=0 "!full!" >"%TMPF%" 2>nul
call "%LIB%" :firstline "%TMPF%" ACT
set "VAUD=0"
if "!ACT!"=="audio" set "VAUD=1"
rem display size: phones store portrait clips as landscape + a rotation flag
set /a VR=VROT
if !VR! LSS 0 set /a VR+=360
set "EW=!VW!" & set "EH=!VH!"
if !VR!==90 (set "EW=!VH!" & set "EH=!VW!")
if !VR!==270 (set "EW=!VH!" & set "EH=!VW!")
rem frame rate x100
set "F100=0"
for /f "tokens=1,2 delims=/" %%a in ("!VFPS!") do call :fps100 "%%a" "%%b"
set "VHDR=0"
if /i "!VTRC!"=="arib-std-b67" set "VHDR=1"
if /i "!VTRC!"=="smpte2084" set "VHDR=1"
rem date: file name, else the clip's creation_time (UTC)
set "DT=" & set "SRC=none"
call "%LIB%" :parse_dt "!BASE!" DT
if defined DT (set "SRC=filename" & goto ev_dt_done)
if not defined VCT goto ev_dt_done
call "%LIB%" :parse_dt "!VCT!" DT
if defined DT set "SRC=meta"
:ev_dt_done
if not defined DT set "DT=-"
>>"%ITEMS%" echo(video?!EW!?!EH!?1?!DT!?!SRC!?!full!
set /a NITEM+=1
>>"%CLIPS%" echo(!NITEM!?!DMS!?!VAUD!?!VHDR!?!F100!?!VR!
set "LASTVID=!NITEM!"
set /a NVIDEO+=1
set /a sec=DMS/1000
if "!VAUD!"=="0" call :issue info clip "!p!" "no sound track (silent clip)"
if "!VAUD!"=="1" if "%CLIP_AUDIO%"=="0" call :issue info clip "!p!" "sound muted (CLIP_AUDIO=0)"
set /a fpsx=FPS*100
if not "!F100!"=="!fpsx!" call :issue info clip "!p!" "!VFPS! fps, converted to %FPS% fps"
if not "!VR!"=="0" call :issue info clip "!p!" "rotated !VR! degrees: shown upright"
if "!VHDR!"=="1" if /i "%CLIP_HDR%"=="tonemap" if not defined HAS_ZSCALE call :issue warning clip "!p!" "HDR clip but this ffmpeg has no zscale filter: colours will look washed out"
if "!VHDR!"=="1" if /i "%CLIP_HDR%"=="tonemap" if defined HAS_ZSCALE call :issue info clip "!p!" "HDR clip: tone-mapped to normal colours"
set /a minms=2*TRMS+100
if !DMS! LSS !minms! call :issue warning clip "!p!" "shorter than two transitions: joined with hard cuts"
if !EW! LSS %WIDTH% if !EH! LSS %HEIGHT% call :issue info size "!p!" "!EW!x!EH! clip: will be upscaled"
if "!SRC!"=="none" call :issue warning dates "!p!" "no date in the file name or clip metadata"
if "!SRC!"=="meta" call :issue info dates "!p!" "date taken from the clip's creation time (UTC)"
if not "!DT!"=="-" if defined PREV_DT if "d!DT!" LSS "d!PREV_DT!" call :issue info order "!p!" "earlier than the item before it"
if not "!DT!"=="-" set "PREV_DT=!DT!"
set "PREV_TYPE=video"
exit /b 0

:vkey
if "%~1"=="width" set "VW=%~2"
if "%~1"=="height" set "VH=%~2"
if "%~1"=="avg_frame_rate" set "VFPS=%~2"
if "%~1"=="color_transfer" set "VTRC=%~2"
if "%~1"=="rotation" set "VROT=%~2"
if "%~1"=="TAG:rotate" set "VROT=%~2"
if "%~1"=="duration" if not "%~2"=="N/A" set "VDUR=%~2"
if "%~1"=="TAG:creation_time" set "VCT=%~2"
exit /b 0

:fps100
set "fa=%~1" & set "fb=%~2"
if not defined fb set "fb=1"
if "!fb!"=="0" exit /b 0
set /a F100=fa*100/fb
exit /b 0

rem :dur_ms "12.345678" OUTVAR  -> 12346 (seconds text to milliseconds)
:dur_ms
set "di=" & set "dfr="
for /f "tokens=1,2 delims=." %%a in ("%~1") do (set "di=%%a" & set "dfr=%%b")
if not defined di set "di=0"
set "dfr=!dfr!000"
set /a %2=di*1000 + 1!dfr:~0,3! - 1000
exit /b 0

rem :cutline in|out "seconds"  - inpoint/outpoint line for the clip just listed
:cutline
if not defined LASTVID (call :issue warning list "%1point %~2" "ignored: not right after a video clip" & exit /b 0)
call :dur_ms "%~2" cms
>>"%CUTS%" echo(!LASTVID!?%1?!cms!
exit /b 0

rem :seen_has "path" -> HAS=1 if the path was already listed (a file, not one
rem long variable: cmd variables max out at 8191 characters)
:seen_has
set "HAS="
for /f "usebackq delims=" %%s in ("%SEENF%") do if /i "%%s"=="%~1" set "HAS=1"
exit /b 0
