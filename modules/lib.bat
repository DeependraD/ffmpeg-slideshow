@echo off
rem ===========================================================================
rem lib.bat - helper functions shared by all modules.
rem Usage:  call "%LIB%" :function args...
rem Results are returned in the variable named by the last argument.
rem ===========================================================================
goto %~1

rem ---------------------------------------------------------------------------
rem :log LEVEL "message"   - print and append to %LOG%
:log
setlocal EnableDelayedExpansion
set "lvl=%~2      "
set "msg=%~3"
set "t=%time:~0,8%"
echo [!t!] !lvl:~0,5! !msg!
if defined LOG >>"%LOG%" echo [!t!] !lvl:~0,5! !msg!
endlocal & exit /b 0

rem ---------------------------------------------------------------------------
rem :sec2frames SECONDS FPS OUTVAR    "4.5" 30 -> 135   (up to 3 decimals)
:sec2frames
setlocal EnableDelayedExpansion
set "v=%~2"
set "ip=" & set "fp="
for /f "tokens=1,2 delims=." %%a in ("%~2") do call :s2f_parts "%%a" "%%b"
if not defined ip set "ip=0"
set "fp=!fp!000"
set "fp=!fp:~0,3!"
set /a ms=ip*1000 + 1!fp! - 1000
set /a fr=(ms * %~3 + 500) / 1000
endlocal & set "%~4=%fr%" & exit /b 0


:s2f_parts
set "ip=%~1"
set "fp=%~2"
exit /b 0

rem ---------------------------------------------------------------------------
rem :digits "text" OUTVAR    keep only 0-9 characters
:digits
setlocal EnableDelayedExpansion
set "s=%~2"
set "o="
:dg_loop
if not defined s goto dg_done
set "c=!s:~0,1!"
set "s_=!s:~1!" & (if "!s_!"=="!s!" set "s_=") & set "s=!s_!"
for %%D in (0 1 2 3 4 5 6 7 8 9) do if "!c!"=="%%D" set "o=!o!%%D"
goto dg_loop
:dg_done
endlocal & set "%~3=%o%" & exit /b 0

rem ---------------------------------------------------------------------------
rem :parse_dt "file name or EXIF date" OUTVAR
rem Finds the first valid YYYYMMDDhhmmss in the digits of the text
rem (IMG_20231012_081500, PXL_20231012_154233871, 2023-10-12 14.30.05,
rem  Screenshot_2023-10-12-14-30-05, EXIF "2023:10:12 08:15:00").
rem Falls back to a date-only YYYYMMDD (time 12:00:00). Empty if none.
:parse_dt
setlocal EnableDelayedExpansion
call :digits :digits "%~2" d
set "res="
if not defined d goto pd_end
set "tmp=!d!"
set /a len=0
:pd_len
if defined tmp (set "tmp_=!tmp:~1!" & (if "!tmp_!"=="!tmp!" set "tmp_=") & set "tmp=!tmp_!" & set /a len+=1 & goto pd_len)
set /a last=len-14
for /l %%i in (0,1,%last%) do call :pd_try %%i 14
if defined res goto pd_end
set /a last=len-8
for /l %%i in (0,1,%last%) do call :pd_try %%i 8
:pd_end
endlocal & set "%~3=%res%" & exit /b 0

:pd_try
if defined res exit /b 0
set "c=!d:~%1,%2!"
if "%2"=="8" set "c=!c!120000"
call :valid_dt "!c!"
if not errorlevel 1 set "res=!c!"
exit /b 0

:valid_dt
setlocal
set "c=%~1"
set /a Y=1%c:~0,4%-10000, M=1%c:~4,2%-100, D=1%c:~6,2%-100, h=1%c:~8,2%-100, n=1%c:~10,2%-100, s=1%c:~12,2%-100
if %Y% LSS 1990 exit /b 1
if %Y% GTR 2099 exit /b 1
if %M% LSS 1 exit /b 1
if %M% GTR 12 exit /b 1
if %D% LSS 1 exit /b 1
if %D% GTR 31 exit /b 1
if %h% GTR 23 exit /b 1
if %n% GTR 59 exit /b 1
if %s% GTR 59 exit /b 1
exit /b 0

rem ---------------------------------------------------------------------------
rem :days DT OUTVAR      days since 1970-01-01 (Howard Hinnant's algorithm)
:days
setlocal
set "c=%~2"
set /a y=1%c:~0,4%-10000, m=1%c:~4,2%-100, d=1%c:~6,2%-100
if %m% LEQ 2 (set /a y-=1, mp=m+9) else (set /a mp=m-3)
set /a era=y/400, yoe=y-era*400, doy=(153*mp+2)/5+d-1
set /a doe=yoe*365+yoe/4-yoe/100+doy, r=era*146097+doe-719468
endlocal & set "%~3=%r%" & exit /b 0

rem :minutes DT OUTVAR   minutes since 1970 (fits 32-bit until 6053)
:minutes
setlocal
set "c=%~2"
call :days :days %c% dd
set /a r=dd*1440 + (1%c:~8,2%-100)*60 + 1%c:~10,2%-100
endlocal & set "%~3=%r%" & exit /b 0

rem ---------------------------------------------------------------------------
rem :fmt_date DT long|short OUTVAR
rem   long : Thursday, 12 October 2023      short: 12 Oct 2023
:fmt_date
setlocal EnableDelayedExpansion
set "c=%~2"
set /a y=1%c:~0,4%-10000, m=1%c:~4,2%-100, d=1%c:~6,2%-100
set i=0
for %%n in (January February March April May June July August September October November December) do (set /a i+=1 & set "mon!i!=%%n")
call :days :days %c% dd
set /a w=(dd+4) %% 7
set i=0
for %%n in (Sunday Monday Tuesday Wednesday Thursday Friday Saturday) do (set "wd!i!=%%n" & set /a i+=1)
set "mn=!mon%m%!"
if /i "%~3"=="short" (set "r=%d% !mn:~0,3! %y%") else (set "r=!wd%w%!, %d% !mn! %y%")
endlocal & set "%~4=%r%" & exit /b 0

rem ---------------------------------------------------------------------------
rem :hms FRAMES FPS OUTVAR   -> h:mm:ss
:hms
setlocal
set /a s=%~2/%~3, h=s/3600, mi=(s%%3600)/60, se=s%%60
if %mi% LSS 10 set mi=0%mi%
if %se% LSS 10 set se=0%se%
endlocal & set "%~4=%h%:%mi%:%se%" & exit /b 0

rem ---------------------------------------------------------------------------
rem :rand SEED MAX OUTSEED OUTVAL   Park-Miller generator (no 32-bit overflow),
rem seedable, unlike %RANDOM%, so re-runs make the same choices.
:rand
setlocal
set /a s=%~2 %% 2147483646 + 1
set /a hi=s/127773, lo=s%%127773, t=16807*lo-2836*hi
if %t% LEQ 0 set /a t+=2147483647
set /a v=t %% %~3
endlocal & set "%~4=%t%" & set "%~5=%v%" & exit /b 0

rem ---------------------------------------------------------------------------
rem :pick "a b c" INDEX OUTVAR   0-based item of a space-separated list
:pick
setlocal EnableDelayedExpansion
set i=0
set "r="
for %%x in (%~2) do (
  if !i!==%~3 set "r=%%x"
  set /a i+=1
)
endlocal & set "%~4=%r%" & exit /b 0

rem :count "a b c" OUTVAR
:count
setlocal
set n=0
for %%x in (%~2) do set /a n+=1
endlocal & set "%~3=%n%" & exit /b 0

rem ---------------------------------------------------------------------------
rem :inlist LISTVAR ITEM   errorlevel 0 if ITEM is a word of the space-padded list in LISTVAR
:inlist
setlocal EnableDelayedExpansion
set "L=!%~2!"
set "x=%~3"
set "T=!L: %x% =!"
if "!T!"=="!L!" exit /b 1
exit /b 0

rem ---------------------------------------------------------------------------
rem :strlen "text" OUTVAR  (also used by make_cards)
:strlen
setlocal EnableDelayedExpansion
set "s=%~2"
set n=0
:sl_loop
if not defined s goto sl_done
set "s_=!s:~1!" & (if "!s_!"=="!s!" set "s_=") & set "s=!s_!"
set /a n+=1
goto sl_loop
:sl_done
endlocal & set "%~3=%n%" & exit /b 0

rem ---------------------------------------------------------------------------
rem :firstline FILE OUTVAR   first line of a file (empty if none)
:firstline
set "%~3="
if not exist "%~2" exit /b 0
for /f "usebackq delims=" %%a in ("%~2") do if not defined %~3 set "%~3=%%a"
exit /b 0

rem ---------------------------------------------------------------------------
rem :infile FILE COLUMN WORD   errorlevel 0 if WORD is in column 1 or 2 of any line
rem (scans the file instead of building one long variable: cmd variables max out at 8191 chars)
:infile
setlocal
set "found="
if "%~3"=="1" for /f "usebackq tokens=1" %%a in ("%~2") do if /i "%%a"=="%~4" set found=1
if "%~3"=="2" for /f "usebackq tokens=2" %%a in ("%~2") do if /i "%%a"=="%~4" set found=1
if defined found exit /b 0
exit /b 1

rem ---------------------------------------------------------------------------
rem :sleep SECONDS   (ping works everywhere; timeout fails without a console)
:sleep
ping -n %~2 127.0.0.1 >nul 2>&1
exit /b 0
