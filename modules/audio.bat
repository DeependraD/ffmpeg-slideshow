@echo off
rem ===========================================================================
rem audio.bat VIDEO FRAMES - build the sound track and add it to the silent video.
rem
rem Called by encode.bat when clips have sound (clipaudio.txt) or AUDIO_FILE is set.
rem   1. Each clip's sound is cut to exactly the frames the clip is on screen
rem      (sample-exact: 48000 / FPS samples per frame), faded in/out over its
rem      transitions, and written as a WAV.
rem   2. The clip WAVs are laid on two tracks with silence between them (clips
rem      alternate tracks, so the crossfade between two neighbouring clips works),
rem      joined with the concat demuxer, and mixed. Photos and cards are silent.
rem   3. Optional music (AUDIO_FILE): looped, MUSIC_VOLUME, turned down to
rem      MUSIC_DUCK while a clip with sound plays (0.5 s ramps), MUSIC_FADE_OUT at
rem      the end.
rem   4. Mux: video copied, AAC AUDIO_BITRATE, 48 kHz stereo.
rem Work files: WORK_DIR\audio\
rem ===========================================================================
setlocal EnableDelayedExpansion
call "%LIB%" :log STEP "==== 9. Audio ===="
if defined AUDIO_FILE if not exist "%AUDIO_FILE%" (call "%LIB%" :log ERROR "AUDIO_FILE not found: %AUDIO_FILE%" & endlocal & exit /b 1)
set /a AR=48000
set /a SPF=AR/FPS, SPR=AR%%FPS
if %SPR% NEQ 0 call "%LIB%" :log WARN "48000 is not a multiple of FPS=%FPS%: clip sound may drift by a few ms."
set /a TOTS=%~2*SPF, TOTMS=%~2*1000/FPS
set "AD=%WORK_DIR%\audio"
if exist "%AD%" rmdir /s /q "%AD%"
mkdir "%AD%"
set "LA=%AD%\track_a.txt"
set "LB=%AD%\track_b.txt"
set "DUCK=%AD%\duck.txt"
>"%LA%" echo ffconcat version 1.0
>"%LB%" echo ffconcat version 1.0
type nul >"%DUCK%"
set /a NCA=0, NA=0, NB=0, CURA=0, CURB=0, NGAP=0
if not defined CLIP_VOLUME set "CLIP_VOLUME=1.0"
if not defined AUDIO_BITRATE set "AUDIO_BITRATE=192k"

rem ---- 1+2. clip sound on two tracks ---------------------------------------------------
if exist "%WORK_DIR%\clipaudio.txt" for /f "usebackq tokens=1-6* delims=?" %%a in ("%WORK_DIR%\clipaudio.txt") do (
  call :clipwav %%a %%b %%c %%d %%e %%f "%%g"
  if errorlevel 1 (endlocal & exit /b 1)
)
if %NCA% GTR 0 call "%LIB%" :log INFO "%NCA% clip sound(s) placed on the timeline"
set "TA=" & set "TB="
if %NA% GTR 0 (
  call :finish A
  if errorlevel 1 (endlocal & exit /b 1)
  set "TA=1"
)
if %NB% GTR 0 (
  call :finish B
  if errorlevel 1 (endlocal & exit /b 1)
  set "TB=1"
)

rem ---- 3. mix graph -------------------------------------------------------------------------
set "MIX=%AD%\mix.txt"
type nul >"%MIX%"
set /a IDX=0
set "AIN="
set "CLIPS="
if defined TA (
  set /a IDX+=1
  set "AIN=!AIN! -i "!AD!\track_a.wav""
  set "LBL_A=!IDX!"
)
if defined TB (
  set /a IDX+=1
  set "AIN=!AIN! -i "!AD!\track_b.wav""
  set "LBL_B=!IDX!"
)
if defined TA if defined TB (
  >>"%MIX%" echo([!LBL_A!:a][!LBL_B!:a]amix=inputs=2:duration=longest:normalize=0[clips];
  set "CLIPS=[clips]"
)
if defined TA if not defined TB set "CLIPS=[!LBL_A!:a]"
if not defined AUDIO_FILE goto mix_nomusic

set /a IDX+=1
set "AIN=!AIN! -stream_loop -1 -i "!AUDIO_FILE!""
call "%LIB%" :sec2frames %MUSIC_FADE_OUT% 1000 FOMS
set /a fst=TOTMS-FOMS
if %fst% LSS 0 set /a fst=0
call :secs %fst% FSTS
call :secs %FOMS% FODS
>>"%MIX%" echo([!IDX!:a]aresample=%AR%,aformat=sample_fmts=fltp:channel_layouts=stereo,atrim=end_sample=%TOTS%,volume=%MUSIC_VOLUME%,
if %NCA% GTR 0 (
  >>"%MIX%" echo(volume=eval=frame:volume='1-(1-%MUSIC_DUCK%^)*min(1\,0
  type "%DUCK%" >>"%MIX%"
  >>"%MIX%" echo(^)',
)
>>"%MIX%" echo(afade=t=out:st=%FSTS%:d=%FODS%[music];
if defined CLIPS (
  >>"%MIX%" echo(!CLIPS![music]amix=inputs=2:duration=first:normalize=0[mx];
  set "CLIPS=[mx]"
) else (
  set "CLIPS=[music]"
)
:mix_nomusic
if not defined CLIPS (call "%LIB%" :log WARN "No sound to add." & endlocal & exit /b 0)
>>"%MIX%" echo(!CLIPS!apad=whole_len=%TOTS%,atrim=end_sample=%TOTS%[aout]

rem ---- 4. mux -----------------------------------------------------------------------------------
call "%LIB%" :log INFO "Adding the sound track..."
"%FFMPEG%" -hide_banner -loglevel error -nostdin -y -i "%~1" !AIN! %FC_OPT% "%MIX%" -map 0:v:0 -map "[aout]" -c:v copy -c:a aac -b:a %AUDIO_BITRATE% -ar %AR% -ac 2 -movflags +faststart "%OUTPUT_FILE%" 2>"%AD%\mux.log"
if errorlevel 1 (
  call "%LIB%" :log ERROR "Adding the sound failed (graph: %MIX%):"
  type "%AD%\mux.log"
  endlocal & exit /b 1
)
del "%~1"
endlocal
exit /b 0

rem ===========================================================================
rem :clipwav IDX START_FRAME FRAMES CLIP_START_MS IN_FRAMES TRANS_FRAMES "path"
:clipwav
set /a NCA+=1
set "pad=0000%1"
set "W=%AD%\clip_!pad:~-5!.wav"
set /a ST=%2*SPF, NS=%3*SPF, FI=%5*SPF, FO=%6*SPF
rem at a hard cut still fade over 20 ms, so it doesn't click
set /a MINF=AR/50
if !FI! LSS !MINF! set /a FI=MINF
if !FO! LSS !MINF! set /a FO=MINF
set /a FOS=NS-FO
if !FOS! LSS 0 set /a FOS=0
call :secs %4 SEEK
"%FFMPEG%" -hide_banner -loglevel error -nostdin -y -ss !SEEK! -i "%~7" -vn -map 0:a:0 -af "aresample=%AR%,aformat=sample_fmts=s16:channel_layouts=stereo,asetpts=PTS-STARTPTS,apad=whole_len=!NS!,atrim=end_sample=!NS!,afade=t=in:ss=0:ns=!FI!,afade=t=out:ss=!FOS!:ns=!FO!,volume=%CLIP_VOLUME%" -c:a pcm_s16le "!W!" 2>"%AD%\clip_!pad:~-5!.log"
if not exist "!W!" (
  call "%LIB%" :log ERROR "Could not read the sound of %~nx7 (see %AD%\clip_!pad:~-5!.log)"
  exit /b 1
)
rem odd clips on track A, even on track B
set /a odd=NCA%%2
if !odd!==1 (set "T=A") else (set "T=B")
set /a gap=ST-CUR!T!
if !gap! GTR 0 (
  call :silence !gap! !T!
  if errorlevel 1 exit /b 1
)
if !gap! LSS 0 call "%LIB%" :log WARN "Clip sound overlap on track !T! at %~nx7 (!gap! samples)"
>>"%AD%\track_!T!.txt" echo file '!W:\=/!'
set /a CUR!T!=ST+NS, N!T!+=1
rem music ducking: fully down from start to end, 0.5 s ramps outside
set /a a0=%2*1000/FPS-500, b1=(%2+%3)*1000/FPS+500
if !a0! LSS 0 set /a a0=0
call :secs !a0! A0
call :secs !b1! B1
>>"%DUCK%" echo(+min(max((t-!A0!)/0.5\,0)\,1)*min(max((!B1!-t)/0.5\,0)\,1)
exit /b 0

rem :silence SAMPLES A|B  - append a silent WAV of exactly SAMPLES to that track
:silence
set /a NGAP+=1
set "S=%AD%\gap_!NGAP!.wav"
"%FFMPEG%" -hide_banner -loglevel error -nostdin -y -f lavfi -i anullsrc=r=%AR%:cl=stereo -af atrim=end_sample=%1 -c:a pcm_s16le "!S!" 2>"%AD%\gap.log"
if not exist "!S!" (call "%LIB%" :log ERROR "Could not make silence (see %AD%\gap.log)" & exit /b 1)
>>"%AD%\track_%2.txt" echo file '!S:\=/!'
exit /b 0

rem :finish A|B - pad the track to the full length and join its pieces
:finish
set /a gap=TOTS-CUR%1
if !gap! GTR 0 (
  call :silence !gap! %1
  if errorlevel 1 exit /b 1
)
"%FFMPEG%" -hide_banner -loglevel error -nostdin -y -f concat -safe 0 -i "%AD%\track_%1.txt" -c copy "%AD%\track_%1.wav" 2>"%AD%\track_%1.log"
if errorlevel 1 (
  call "%LIB%" :log ERROR "Joining clip sound failed:"
  type "%AD%\track_%1.log"
  exit /b 1
)
exit /b 0

rem :secs MS OUTVAR -> "12.345"
:secs
set /a _s=%1/1000, _r=1000+%1%%1000
set "%2=!_s!.!_r:~1!"
exit /b 0
