@echo off
rem ===========================================================================
rem audio.bat VIDEO FRAMES - HOOK for the soundtrack (to be designed later).
rem
rem Called by encode.bat after the silent video is joined.
rem AUDIO_FILE empty : nothing to do (the video already is OUTPUT_FILE).
rem AUDIO_FILE set   : simple placeholder mux - loops the track if short, cuts it
rem                    at the video's end, 3 s fade-out, AAC 192k, video copied.
rem Replace this when the audio design is decided.
rem ===========================================================================
setlocal EnableDelayedExpansion
if not defined AUDIO_FILE (endlocal & exit /b 0)
call "%LIB%" :log STEP "==== 9. Audio (placeholder) ===="
if not exist "%AUDIO_FILE%" (call "%LIB%" :log ERROR "AUDIO_FILE not found: %AUDIO_FILE%" & endlocal & exit /b 1)
set /a MS=%~2*1000/FPS, FST=MS-3000
if %FST% LSS 0 set FST=0
set /a S=MS/1000, R=1000+MS%%1000, FS=FST/1000, FR=1000+FST%%1000
"%FFMPEG%" -hide_banner -loglevel error -nostdin -y -i "%~1" -stream_loop -1 -i "%AUDIO_FILE%" -map 0:v:0 -map 1:a:0 -c:v copy -af afade=t=out:st=%FS%.%FR:~1%:d=3 -c:a aac -b:a 192k -t %S%.%R:~1% -movflags +faststart "%OUTPUT_FILE%"
if errorlevel 1 (call "%LIB%" :log ERROR "Audio mux failed." & endlocal & exit /b 1)
del "%~1"
endlocal
exit /b 0
