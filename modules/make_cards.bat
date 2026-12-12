@echo off
rem ===========================================================================
rem make_cards.bat - turn every "<photo>_description.txt" in INPUT_DIR into a
rem description card PNG in CARD_DIR (default INPUT_DIR\_cards):
rem   title  centred, large serif      date  centred, italic, accent colour
rem   body   left-aligned paragraphs   background: blurred event photo / gradient / solid
rem
rem Description file (UTF-8):
rem   Title: Morning in Pokhara        (optional key; otherwise first line = title)
rem   Date: 12-13 October 2023         (optional; otherwise automatic from photo dates)
rem   <blank line>
rem   Free text. Hard-wrapped lines are joined; a blank line starts a new paragraph;
rem   lines starting with "- " or "* " stay on their own line.
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 2. Description cards ===="
if not exist "%CARD_DIR%" mkdir "%CARD_DIR%"
set "CT=%WORK_DIR%\cardtmp"
if not exist "%CT%" mkdir "%CT%"

rem ---- 1. date index of every photo in the folder (for automatic event dates) --
rem lines "datetime?file" sorted with sort.exe
type nul >"%CT%\idx_unsorted.txt"
set NPH=0
pushd "%INPUT_DIR%"
for %%E in (%IMAGE_EXTS%) do call :glob_ext %%E
popd
set NP=0
sort "%CT%\idx_unsorted.txt" /o "%CT%\idx.txt"
for /f "usebackq tokens=1* delims=?" %%a in ("%CT%\idx.txt") do call :add_sorted "%%a" "%%b"

rem ---- 2. description files and the photo each one introduces --------------------
call "%LIB%" :strlen "%DESC_SUFFIX%" SUFLEN
set "DESCRIBED=?"
set NCARD=0
set NORPH=0
pushd "%INPUT_DIR%"
for %%D in (*%DESC_SUFFIX%) do call :add_desc "%%~fD" "%%~nxD"
popd
call "%LIB%" :log INFO "%NPH% photo(s) in folder, %NCARD% description file(s), %NORPH% without a matching photo"
if %NCARD%==0 (endlocal & exit /b 0)

rem ---- 3. render ---------------------------------------------------------------------
set /a BW=WIDTH*TEXT_BOX_PCT/100
set /a TS=TITLE_SIZE*HEIGHT/1080, DSZ=DATE_SIZE*HEIGHT/1080, BS0=BODY_SIZE*HEIGHT/1080
set /a MAXH=HEIGHT*86/100
set NEW=0
set SAME=0
set "CFAIL="
for /l %%k in (1,1,%NCARD%) do call :card_wrap %%k
if defined CFAIL (endlocal & exit /b 1)
call "%LIB%" :log INFO "Cards: %NEW% new or changed, %SAME% unchanged -- in %CARD_DIR%"
endlocal
exit /b 0

rem ===========================================================================
:glob_ext
for %%F in (*.%1) do call :index_photo "%%~fF" "%%~nxF" "%%~xF" "%1"
exit /b 0

:index_photo
rem skip 8.3 short-name false matches (*.jpg also matching .jpeg)
if /i "%~3"==".%~4" (set "_ok=1") else (exit /b 0)
set "dt="
call "%LIB%" :parse_dt "%~n2" dt
if defined dt goto ip_have
%IM_ID% -format "%%[EXIF:DateTimeOriginal]" "%~1[0]" >"%CT%\exif.txt" 2>nul
call "%LIB%" :firstline "%CT%\exif.txt" ex
if defined ex call "%LIB%" :parse_dt "!ex!" dt
:ip_have
if not defined dt set "dt=99999999999999"
set /a NPH+=1
>>"%CT%\idx_unsorted.txt" echo(%dt%?%~2
exit /b 0

:add_sorted
set /a NP+=1
set "PD%NP%=%~1"
set "PF%NP%=%~2"
exit /b 0

:add_desc
set "IMG="
set "pre=%~2"
set "pre=!pre:~0,-%SUFLEN%!"
if exist "%INPUT_DIR%\!pre!" call :not_dir "%INPUT_DIR%\!pre!" "!pre!"
if not defined IMG for %%E in (%IMAGE_EXTS%) do call :try_ext "!pre!" %%E
if not defined IMG (
  set /a NORPH+=1
  call "%LIB%" :log WARN "No photo found for %~2 -- skipped"
  exit /b 0
)
set /a NCARD+=1
set "CARD_DESC%NCARD%=%~1"
set "CARD_IMG%NCARD%=!IMG!"
set "DESCRIBED=!DESCRIBED!!IMG!?"
exit /b 0

:not_dir
set "attr=%~a1"
if not "!attr:~0,1!"=="d" set "IMG=%~2"
exit /b 0

:try_ext
if defined IMG exit /b 0
if exist "%INPUT_DIR%\%~1.%2" set "IMG=%~1.%2"
exit /b 0

rem ===========================================================================
:card_wrap
if defined CFAIL exit /b 0
call :card %1
if errorlevel 1 set CFAIL=1
exit /b 0

:card
set "DESC=!CARD_DESC%1!"
set "IMG=!CARD_IMG%1!"
call :set_base "!IMG!"
set "OUT=%CARD_DIR%\!IBASE!%CARD_SUFFIX%"
set "T=%CT%\%1"
if not exist "!T!" mkdir "!T!"
call :parse_desc "!DESC!" "!T!"

rem -- automatic date line: this photo up to the photo before the next described one
if not defined DATE_SET call :event_dates
set "HAS_DATE="
call :fsize "!T!\date.txt" DSIZE
if !DSIZE! GTR 2 set HAS_DATE=1

rem -- text block; the body shrinks until it fits
set /a BS=BS0
set "FIT="
set "SFAIL="
for /l %%a in (1,1,6) do call :stack_wrap
if defined SFAIL exit /b 1

rem -- background + shadowed text block
set "CARET=^"
set /a QW=WIDTH/4, QH=HEIGHT/4, QB=DESC_BLUR/4
set BG=-size %WIDTH%x%HEIGHT% "xc:%DESC_BG_COLOR%"
if /i "%DESC_BACKGROUND%"=="gradient" set BG=-size %WIDTH%x%HEIGHT% "gradient:%DESC_BG_COLOR%-%DESC_BG_COLOR2%"
if /i "%DESC_BACKGROUND%"=="blur" set BG="%INPUT_DIR%\!IMG![0]" -auto-orient -colorspace sRGB -alpha remove -thumbnail !QW!x!QH!!CARET! -gravity center -extent !QW!x!QH! -blur 0x!QB! -resize 400%% -extent %WIDTH%x%HEIGHT% -fill black -colorize %DESC_DIM%%%
%IM_CONV% !BG! ( "!T!\stack.png" ( +clone -background black -shadow 75x10+0+3 ) +swap -background none -layers merge +repage ) -gravity center -composite -alpha off -strip -define png:exclude-chunks=date,time "!T!\card.png" 2>"!T!\im.log"
if not exist "!T!\card.png" (
  call "%LIB%" :log ERROR "Card for !IMG! failed:"
  type "!T!\im.log"
  exit /b 1
)
rem keep the old file (and its timestamp) when nothing changed, so cached video segments stay valid
if not exist "!OUT!" goto card_new
if not "%FC_WORKS%"=="1" goto card_new
fc /b "!T!\card.png" "!OUT!" >nul 2>&1
if errorlevel 1 goto card_new
set /a SAME+=1
del "!T!\card.png"
exit /b 0
:card_new
move /y "!T!\card.png" "!OUT!" >nul
set /a NEW+=1
call "%LIB%" :log INFO "Card written: !IBASE!%CARD_SUFFIX%"
exit /b 0

:set_base
set "IBASE=%~n1"
exit /b 0

:fsize
set "%~2=%~z1"
if not defined %~2 set "%~2=0"
exit /b 0

rem ---------------------------------------------------------------------------
:stack_wrap
if defined FIT exit /b 0
if defined SFAIL exit /b 0
call :stack
if errorlevel 1 set SFAIL=1
exit /b 0

:stack
set "FONTARG_T="
set "FONTARG_D="
set "FONTARG_B="
if defined TITLE_FONT set FONTARG_T=-font "%TITLE_FONT%"
if defined DATE_FONT set FONTARG_D=-font "%DATE_FONT%"
if defined BODY_FONT set FONTARG_B=-font "%BODY_FONT%"
set /a GAP=18*HEIGHT/1080, DIVH=56*HEIGHT/1080, DIVW=BW*18/100, ILS=BS*35/100
set /a X0=(BW-DIVW)/2, X1=(BW+DIVW)/2, Y0=DIVH/2-1, Y1=DIVH/2+1
set DATEPART=( -size %BW%x!GAP! xc:none ) ( -size %BW%x !FONTARG_D! -pointsize !DSZ! -fill "%DATE_COLOR%" -gravity center caption:@"!T!\date.txt" )
if not defined HAS_DATE set "DATEPART="
set BODYPART=( -size %BW%x!DIVH! xc:none -fill "%DATE_COLOR%" -draw "rectangle !X0!,!Y0! !X1!,!Y1!" ) ( -size %BW%x !FONTARG_B! -pointsize !BS! -interline-spacing !ILS! -fill "%BODY_COLOR%" -gravity west caption:@"!T!\body.txt" )
if not defined HAS_BODY set "BODYPART="
if exist "!T!\stack.png" del "!T!\stack.png"
%IM_CONV% -background none ( -size %BW%x !FONTARG_T! -pointsize !TS! -fill "%TITLE_COLOR%" -gravity center caption:@"!T!\title.txt" ) !DATEPART! !BODYPART! -gravity center -append +repage "!T!\stack.png" 2>"!T!\im.log"
if not exist "!T!\stack.png" (
  call "%LIB%" :log ERROR "Card text for !IMG! failed:"
  type "!T!\im.log"
  exit /b 1
)
%IM_ID% -format "%%h" "!T!\stack.png" >"!T!\h.txt" 2>nul
call "%LIB%" :firstline "!T!\h.txt" SH
if !SH! LEQ !MAXH! (
  set "FIT=1"
  exit /b 0
)
set /a BS=BS*85/100
call "%LIB%" :log INFO "Card !IBASE!: text too tall (!SH!px); body text reduced to !BS!pt"
exit /b 0

rem ---------------------------------------------------------------------------
:event_dates
set "DATE_TEXT="
type nul >"!T!\date.txt"
set "i0="
for /l %%i in (1,1,%NP%) do call :find_idx %%i
if not defined i0 exit /b 0
set "d0=!PD%i0%!"
if "!d0!"=="99999999999999" exit /b 0
set /a j=i0
set /a cnt=1
:ed_loop
set /a nx=j+1
if !nx! GTR !NP! goto ed_done
set "nf=!PF%nx%!"
set "chk=!DESCRIBED:?%nf%?=!"
if not "!chk!"=="!DESCRIBED!" goto ed_done
if "!PD%nx%!"=="99999999999999" goto ed_done
set /a j=nx, cnt+=1
goto ed_loop
:ed_done
set "d1=!PD%j%!"
if not "%SHOW_DATE_RANGE%"=="1" goto ed_single
if "!d0:~0,8!"=="!d1:~0,8!" goto ed_single
call "%LIB%" :fmt_date !d0! short a
call "%LIB%" :fmt_date !d1! short b
set "DATE_TEXT=!a!  -  !b!"
goto ed_write
:ed_single
call "%LIB%" :fmt_date !d0! long DATE_TEXT
:ed_write
if "%SHOW_PHOTO_COUNT%"=="1" set "DATE_TEXT=!DATE_TEXT!  -  !cnt! photos"
>"!T!\date.txt" echo(!DATE_TEXT!
exit /b 0

:find_idx
if defined i0 exit /b 0
if /i "!PF%1!"=="!IMG!" set "i0=%1"
exit /b 0

rem ---------------------------------------------------------------------------
rem :parse_desc FILE TMPDIR -> title.txt, date.txt, body.txt
rem Text goes straight into files (never through %%-expansion), so ! %% ^ & " are safe.
:parse_desc
set "TITLE_SET="
set "DATE_SET="
set "HAS_BODY="
set "PARA="
set "PENDING_BREAK="
set "KEYED="
for /f "usebackq tokens=1 delims=:" %%a in ("%~1") do call :key_check "%%a"
type nul >"%~2\body.txt"
type nul >"%~2\title.txt"
type nul >"%~2\date.txt"
rem findstr /n keeps blank lines (paragraph breaks); if this cmd's findstr can't number
rem lines, fall back to plain reading (blank lines are then lost).
findstr /n "^" "%~1" >"%~2\lines.txt" 2>nul
call "%LIB%" :firstline "%~2\lines.txt" L1
set "NUMBERED="
if "!L1:~0,2!"=="1:" set NUMBERED=1
setlocal DisableDelayedExpansion
if defined NUMBERED for /f "usebackq tokens=1* delims=:" %%a in ("%~2\lines.txt") do set "line=%%b" & call :desc_line "%~2"
if not defined NUMBERED for /f "usebackq delims=" %%a in ("%~1") do set "line=%%a" & call :desc_line "%~2"
endlocal & set "TITLE_SET=%TITLE_SET%" & set "DATE_SET=%DATE_SET%" & set "HAS_BODY=%HAS_BODY%"
if defined TITLE_SET exit /b 0
>"%~2\title.txt" echo(!IBASE!
call "%LIB%" :log WARN "!DESC! has no title; using the photo name"
exit /b 0

:key_check
set "k=%~1"
if not defined k exit /b 0
set "k=!k:﻿=!"
set "k=!k: =!"
if /i "!k!"=="title" set "KEYED=1"
exit /b 0

:desc_line
setlocal EnableDelayedExpansion
set "l=!line!"
rem strip a UTF-8 byte-order mark, then leading/trailing blanks
if defined l set "l=!l:﻿=!"
:dl_lt
if not defined l goto dl_body
if "!l:~0,1!"==" " (set "l_=!l:~1!" & (if "!l_!"=="!l!" set "l_=") & set "l=!l_!" & goto dl_lt)
if "!l:~0,1!"=="	" (set "l_=!l:~1!" & (if "!l_!"=="!l!" set "l_=") & set "l=!l_!" & goto dl_lt)
:dl_rt
if not defined l goto dl_body
if "!l:~-1!"==" " (set "l=!l:~0,-1!" & goto dl_rt)
if "!l:~-1!"=="	" (set "l=!l:~0,-1!" & goto dl_rt)
set "low=!l:~0,6!"
if /i "!low!"=="title:" goto dl_title
if /i "!low:~0,5!"=="date:" goto dl_date
if defined KEYED goto dl_body
if defined TITLE_SET goto dl_body
>"%~1\title.txt" echo(!l!
endlocal & set "TITLE_SET=1"
exit /b 0
:dl_title
set "v=!l:~6!"
call :trim_v
>"%~1\title.txt" echo(!v!
endlocal & set "TITLE_SET=1"
exit /b 0
:dl_date
set "v=!l:~5!"
call :trim_v
>"%~1\date.txt" echo(!v!
endlocal & set "DATE_SET=1"
exit /b 0
:dl_body
rem join wrapped lines; blank line = paragraph break; bullets on their own line
if defined l goto dl_text
if defined HAS_BODY (endlocal & set "PENDING_BREAK=1" & exit /b 0)
endlocal & exit /b 0
:dl_text
if not defined TITLE_SET if not defined KEYED goto dl_skip
set "bullet="
if "!l:~0,2!"=="- " set bullet=1
if "!l:~0,2!"=="* " set bullet=1
if defined PENDING_BREAK >>"%~1\body.txt" echo(
if defined PENDING_BREAK >>"%~1\body.txt" echo(
if not defined PENDING_BREAK if defined bullet if defined PARA >>"%~1\body.txt" echo(
>>"%~1\body.txt" <nul set /p "=!l! "
endlocal & set "HAS_BODY=1" & set "PARA=1" & set "PENDING_BREAK="
exit /b 0
:dl_skip
endlocal & exit /b 0

:trim_v
if not defined v exit /b 0
if "!v:~0,1!"==" " (set "v_=!v:~1!" & (if "!v_!"=="!v!" set "v_=") & set "v=!v_!" & goto trim_v)
exit /b 0
