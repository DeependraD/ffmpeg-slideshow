@echo off
rem ===========================================================================
rem encode.bat - render the movie as short segments, then join them without
rem re-encoding:
rem
rem   body(1) | trans(1-2) | body(2) | trans(2-3) | ... | body(N)
rem
rem body(i)     : the part of item i shown alone, with its pan/zoom
rem trans(i-i+1): last T frames of i + first T frames of i+1, mixed by xfade
rem
rem Video clips are read straight from the source file (seeked to the segment
rem start), converted to FPS, shown upright, letterboxed to WIDTHxHEIGHT without
rem cropping (HDR tone-mapped if needed) and encoded with the same settings, so
rem every segment is identical in format and the join needs no re-encoding.
rem A "cut" transition (trans_frames 0) has no trans segment.
rem
rem Motion is a function of the item's frame number, so it is continuous across
rem segment cuts. Segments render in parallel and are cached: a segment is
rem re-rendered only when its inputs or settings change.
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 8. Encoding ===="
set "SD=%WORK_DIR%\segments"
set "JD=%WORK_DIR%\jobs_segments"
if not exist "%SD%" mkdir "%SD%"
if exist "%JD%" rmdir /s /q "%JD%"
mkdir "%JD%"
call "%LIB%" :sec2frames %FADE_DURATION% %FPS% FADEF
set /a GOP=FPS*2
set "TONEMAP="
if /i "%CLIP_HDR%"=="tonemap" if defined HAS_ZSCALE set "TONEMAP=1"

rem ---- encoder settings shared by every segment (identical = joinable without re-encoding)
set "ENC=-c:v %VIDEO_CODEC% -preset %PRESET% -crf %CRF% -pix_fmt %PIX_FMT% -r %FPS% -g %GOP% -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv -video_track_timescale 90000 -an"
if /i "%VIDEO_CODEC%"=="libx264" set "ENC=!ENC! -profile:v high"
if /i "%VIDEO_CODEC%"=="libx265" set "ENC=!ENC! -tag:v hvc1"
if defined TUNE set "ENC=!ENC! -tune %TUNE%"
if defined EXTRA_FFMPEG_ARGS set "ENC=!ENC! %EXTRA_FFMPEG_ARGS%"

rem ---- load plan + canvases ----------------------------------------------------------
set N=0
for /f "usebackq tokens=1-11* delims=?" %%a in ("%WORK_DIR%\timeline.txt") do call :load %%a %%b %%c %%d %%e %%f %%g %%h %%i
for /f "usebackq tokens=1* delims=?" %%a in ("%WORK_DIR%\canvas.txt") do set "CV%%a=%%b"

rem ---- one job per segment ---------------------------------------------------------------
set /a NSEG=0, NCACHED=0, NNEW=0
set "LIST=%WORK_DIR%\concat_list.txt"
>"%LIST%" echo ffconcat version 1.0
for /l %%i in (1,1,%N%) do call :item %%i
call "%LIB%" :log INFO "%NSEG% segments: %NCACHED% cached, %NNEW% to render"
call "%MOD%\run_jobs.bat" "%JD%" %WORKERS% "Segments"
if errorlevel 1 (endlocal & exit /b 1)

rem ---- join ---------------------------------------------------------------------------------
rem sound needed? (background music, or clips with their own sound)
set "NEED_AUDIO="
if defined AUDIO_FILE set "NEED_AUDIO=1"
if exist "%WORK_DIR%\clipaudio.txt" for %%F in ("%WORK_DIR%\clipaudio.txt") do if %%~zF GTR 0 set "NEED_AUDIO=1"
set "VIDEO=%OUTPUT_FILE%"
if defined NEED_AUDIO set "VIDEO=%OUTPUT_FILE:~0,-4%.video.mp4"
call "%LIB%" :log INFO "Joining segments..."
"%FFMPEG%" -hide_banner -loglevel error -nostdin -y -f concat -safe 0 -i "%LIST%" -c copy -movflags +faststart "%VIDEO%" 2>"%WORK_DIR%\concat.log"
if errorlevel 1 (
  call "%LIB%" :log ERROR "Joining failed:"
  type "%WORK_DIR%\concat.log"
  endlocal & exit /b 1
)

rem ---- frame-count check -----------------------------------------------------------------
call "%LIB%" :firstline "%WORK_DIR%\timeline_total.txt" EXPECT
set "GOT="
if exist "%FFPROBE%" "%FFPROBE%" -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of csv=p=0 "%VIDEO%" >"%WORK_DIR%\tmp\frames.txt" 2>nul
if exist "%FFPROBE%" call "%LIB%" :firstline "%WORK_DIR%\tmp\frames.txt" GOT
if defined GOT (
  if "!GOT!"=="!EXPECT!" (call "%LIB%" :log INFO "Frame count check OK: !GOT! frames") else (call "%LIB%" :log WARN "Frame count check: expected !EXPECT!, got !GOT!")
)

rem ---- audio hook --------------------------------------------------------------------------
if defined NEED_AUDIO call "%MOD%\audio.bat" "%VIDEO%" %EXPECT%
if errorlevel 1 (endlocal & exit /b 1)
if "%KEEP_WORK%"=="0" rmdir /s /q "%SD%"
endlocal
exit /b 0

rem ===========================================================================
:load
set /a N+=1
set "IT_TYPE%N%=%2" & set "IT_FR%N%=%3" & set "IT_IN%N%=%4" & set "IT_TF%N%=%5"
set "IT_MO%N%=%6" & set "IT_FX%N%=%7" & set "IT_FY%N%=%8" & set "IT_TR%N%=%9"
exit /b 0

:item
set /a i=%1, nx=%1+1
set /a A=IT_IN%i%, B=IT_FR%i%-IT_TF%i%, CNT=B-A
set "EXTRA="
if "%FADE_IN_OUT%"=="1" if %i%==1 (
  set /a fn=FADEF
  if !fn! GTR !CNT! set /a fn=CNT
  set "EXTRA=fade=t=in:s=0:n=!fn!"
)
if "%FADE_IN_OUT%"=="1" if %i%==%N% (
  set /a fn=FADEF
  if !fn! GTR !CNT! set /a fn=CNT
  set /a fs=CNT-fn
  if defined EXTRA (set "EXTRA=!EXTRA!,fade=t=out:s=!fs!:n=!fn!") else (set "EXTRA=fade=t=out:s=!fs!:n=!fn!")
)
call :anychain %i% !A! !CNT! "0:v" m
set "SEEKA=!VSEEK!" & set "SEEKB="
set "G=!CHAIN!"
if defined EXTRA (set "G=!G!;[m]!EXTRA![v]") else (set "G=!G!;[m]null[v]")
call :segment body %i% "!CV%i%!" "" !CNT!
if %i%==%N% exit /b 0
set /a TF=IT_TF%i%, AS=IT_FR%i%-TF
rem hard cut: nothing to mix
if !TF! LSS 1 exit /b 0
call :anychain %i% !AS! !TF! "0:v" a
set "SEEKA=!VSEEK!"
set "G=!CHAIN!"
call :anychain %nx% 0 !TF! "1:v" b
set "SEEKB=!VSEEK!"
set /a ms=TF*1000/FPS, sec=ms/1000, rem3=1000+ms%%1000
set "G=!G!;!CHAIN!;[a][b]xfade=transition=!IT_TR%i%!:duration=!sec!.!rem3:~1!:offset=0[v]"
call :segment trans %i% "!CV%i%!" "!CV%nx%!" !TF!
exit /b 0

rem :anychain ITEM START COUNT INPUT OUTLABEL -> CHAIN, VSEEK (input seek; clips only)
:anychain
set "VSEEK="
if "!IT_TYPE%1!"=="video" (call :vchain %1 %2 %3 %4 %5) else (call :chain %1 %2 %3 %4 %5)
exit /b 0

rem :vchain ITEM START COUNT INPUT OUTLABEL -> CHAIN, VSEEK
rem   video clip -> COUNT frames from clip frame START (after its inpoint), letterboxed
:vchain
set /a it=%1, st=%2, cnt=%3
set /a sms=IT_FX%it% + st*1000/FPS
set /a ssec=sms/1000, sr=1000+sms%%1000
set "VSEEK=!ssec!.!sr:~1!"
set "HDRF="
if defined TONEMAP if "!IT_FY%it%!"=="1" set "HDRF=,zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv,format=yuv420p"
set "CHAIN=[%~4]setpts=PTS-STARTPTS,fps=%FPS%!HDRF!,scale=iw*sar:ih,setsar=1,scale=%WIDTH%:%HEIGHT%:force_original_aspect_ratio=decrease:force_divisible_by=2:flags=lanczos:out_color_matrix=bt709:out_range=tv,format=yuv420p,pad=%WIDTH%:%HEIGHT%:(ow-iw)/2:(oh-ih)/2:color=%BACKGROUND_COLOR%,setsar=1,tpad=stop_mode=clone:stop=!cnt!,trim=end_frame=!cnt!,setpts=PTS-STARTPTS,settb=1/%FPS%[%5]"
exit /b 0

rem :chain ITEM START COUNT INPUT OUTLABEL -> CHAIN
rem   still canvas -> COUNT frames of the item's motion starting at item frame START
:chain
set /a it=%1, a=%2, cnt=%3, NN=IT_FR%1-1
if !NN! LSS 1 set NN=1
set "MO=!IT_MO%it%!"
set "FX=!IT_FX%it%!"
set "FY=!IT_FY%it%!"
set "ZM=%MOTION_MAX_ZOOM%"
set "P=min(max((on+!a!)/!NN!\,0)\,1)"
set "E=!P!"
if "%MOTION_EASING%"=="1" set "E=(!P!)*(!P!)*(3-2*(!P!))"
set "Z=!ZM!"
if "!MO!"=="zoom_in" set "Z=1+(!ZM!-1)*!E!"
if "!MO!"=="zoom_out" set "Z=!ZM!-(!ZM!-1)*!E!"
if "!MO!"=="static" set "Z=1"
set "XR=(iw-iw/(!Z!))"
set "YR=(ih-ih/(!Z!))"
set "X=!XR!*!FX!"
set "Y=!YR!*!FY!"
if "!MO!"=="pan_left" set "X=!XR!*(1-!E!)"
if "!MO!"=="pan_right" set "X=!XR!*!E!"
if "!MO!"=="pan_up" set "Y=!YR!*(1-!E!)"
if "!MO!"=="pan_down" set "Y=!YR!*!E!"
if "!MO!"=="static" (set "X=0" & set "Y=0")
set "CHAIN=[%~4]format=rgb24,zoompan=z='!Z!':x='!X!':y='!Y!':d=!cnt!:s=%WIDTH%x%HEIGHT%:fps=%FPS%,scale=out_color_matrix=bt709:out_range=tv:flags=bicubic,format=yuv420p,setsar=1,settb=1/%FPS%[%5]"
exit /b 0

rem :segment KIND ITEM CANVAS_A CANVAS_B COUNT   (graph in G)
:segment
set /a NSEG+=1
set "pad=0000%2"
set "ID=!pad:~-5!_%1"
set "SZA=%~z3"
set "SZB="
if not "%~4"=="" set "SZB=%~z4"
rem cache key: everything that affects the pixels
set "KEY=%1?%~nx3?!SZA!?!SEEKA!?%~nx4?!SZB!?!SEEKB!?!G!?!ENC!"
set "SEG=%SD%\seg_!ID!.mp4"
set "KF=%SD%\seg_!ID!.key"
>>"%LIST%" echo file '!SEG:\=/!'
if not exist "!SEG!" goto seg_new
call "%LIB%" :firstline "!KF!" OLDKEY
if not "!OLDKEY!"=="!KEY!" goto seg_new
set /a NCACHED+=1
exit /b 0
:seg_new
set /a NNEW+=1
set "J=%JD%\job_!ID!.bat"
set "SCRIPT=%JD%\job_!ID!.filter.txt"
>"!SCRIPT!" echo(!G!
>"%JD%\job_!ID!.key" echo(!KEY!
set "INPUTS="
if defined SEEKA set "INPUTS=-ss !SEEKA! "
set "INPUTS=!INPUTS!-i "%~3""
if "%~4"=="" goto seg_inputs_done
if defined SEEKB set "INPUTS=!INPUTS! -ss !SEEKB!"
set "INPUTS=!INPUTS! -i "%~4""
:seg_inputs_done
set "PART=%SD%\seg_!ID!.part.mp4"
set L1="%FFMPEG%" -hide_banner -loglevel error -nostdin -y !INPUTS! %FC_OPT% "!SCRIPT!" -map "[v]" -frames:v %5 !ENC! "!PART!" 2^>"%JD%\job_!ID!.log"
set L2=if not exist "!PART!" (echo failed^>"%JD%\job_!ID!.err" ^& exit /b 1)
set L3=move /y "!PART!" "!SEG!" ^>nul
set L4=copy /y "%JD%\job_!ID!.key" "!KF!" ^>nul
set L5=echo ok^>"%JD%\job_!ID!.ok"
> "!J!" echo @echo off
>>"!J!" echo(!L1!
>>"!J!" echo(!L2!
>>"!J!" echo(!L3!
>>"!J!" echo(!L4!
>>"!J!" echo(!L5!
exit /b 0
