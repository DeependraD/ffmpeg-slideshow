@echo off
rem ===========================================================================
rem config.bat - all settings with their defaults.
rem Don't edit this file for each project: copy it (e.g. trip_2023.bat), keep only
rem the lines you change, and run:   slideshow.bat --config trip_2023.bat
rem No spaces around "=". Durations in seconds (decimals OK, e.g. 4.5).
rem ===========================================================================

rem ---- Input / output -------------------------------------------------------
if not defined INPUT_DIR set "INPUT_DIR="
rem   folder with the photos; empty = asked at start (or --input DIR)
set "OUTPUT_FILE=slideshow.mp4"
rem   relative names go into INPUT_DIR
set "WORK_DIR="
rem   cache + logs + report; empty = INPUT_DIR\.slideshow_work
set "CARD_DIR="
rem   where description cards are written; empty = INPUT_DIR\_cards
set "IMAGE_EXTS=jpg jpeg png tif tiff webp heic bmp"

rem ---- Image list ---------------------------------------------------------------
set "LIST_MODE=ask"
rem   ask    : ask after the cards are made (A = auto, M = manual)
rem   auto   : build the list for you (like your im_filelist.R), no R needed
rem   manual : you make the list file yourself
set "LIST_FILE=im_filelist.txt"
rem   name of the list (inside the photo folder unless a full path)
set "LIST_SORT=name"
rem   auto mode order: name (file name, like your R script) or date (capture time)
rem   Cards: in auto mode they are inserted for you. In manual mode you may leave
rem   them out (each card is then inserted right before its photo) or list them
rem   yourself (then your placement is used exactly as written).

rem ---- Description cards ----------------------------------------------------
set "DESC_SUFFIX=_description.txt"
rem   IMG_20231012_081500_description.txt  (".jpg" before the suffix is optional)
set "CARD_SUFFIX=_card.png"
rem   card for IMG_20231012_081500.jpg -> _cards\IMG_20231012_081500_card.png
set "DESC_BACKGROUND=blur"
rem   blur (blurred, darkened event photo) | gradient | solid
set "DESC_BG_COLOR=#15171c"
set "DESC_BG_COLOR2=#2b3140"
set "DESC_BLUR=30"
set "DESC_DIM=55"
set "TITLE_FONT="
set "DATE_FONT="
set "BODY_FONT="
rem   empty = best installed match; or a font name from "magick -list font", or a .ttf path
set "TITLE_SIZE=92"
set "DATE_SIZE=44"
set "BODY_SIZE=38"
rem   point sizes at 1080p (scaled automatically for other heights)
set "TITLE_COLOR=#ffffff"
set "DATE_COLOR=#e8c987"
set "BODY_COLOR=#eeeeee"
set "TEXT_BOX_PCT=66"
rem   width of the text block, % of frame width
set "SHOW_DATE_RANGE=1"
rem   1 = date line covers every photo up to the next described photo
set "SHOW_PHOTO_COUNT=0"

rem ---- Output video ---------------------------------------------------------
set "WIDTH=1920"
set "HEIGHT=1080"
set "FPS=30"
rem   whole numbers only
set "BACKGROUND_COLOR=black"
rem   letterbox colour around photos (photos are never cropped)

rem ---- Timing (seconds) -----------------------------------------------------
set "IMAGE_DURATION=4"
set "CARD_DURATION=7"
set "TRANSITION_DURATION=1"
set "FADE_IN_OUT=1"
set "FADE_DURATION=1"

rem ---- Motion (smooth Ken Burns on an oversampled canvas) --------------------
set "MOTION=1"
set "MOTION_TYPES=zoom_in zoom_out pan_left pan_right pan_up pan_down"
set "MOTION_MAX_ZOOM=1.10"
set "MOTION_EASING=1"
rem   (OVERSAMPLE, the canvas size factor that removes zoom jitter, is set by QUALITY below;
rem    it is capped automatically so the canvas never exceeds 7680 px wide)

rem ---- Transitions (ffmpeg xfade names, chosen at random) ---------------------
rem Between two photos only the smooth ones are used. Next to a card (into or out
rem of it) a calm one is used, or - ACCENT_PERCENT of the time - an abrupt "accent".
set "TRANSITIONS=fade dissolve fadegrays hblur smoothleft smoothright smoothup smoothdown"
set "CARD_TRANSITIONS=fadeblack fade dissolve"
set "ACCENT_TRANSITIONS=pixelize radial zoomin circleopen squeezeh hlslice"
set "ACCENT_PERCENT=30"
rem   0 = never use accents; 100 = every card edge gets one
set "RANDOM_SEED=2024"
rem   same seed = same choices on every run (so cached segments are reused)

rem ---- Data checks / report -----------------------------------------------------
set "GAP_HOURS=6"
set "SKIP_BAD_FILES=0"
rem   1 = leave out missing/corrupt files instead of stopping

rem ---- Quality ----------------------------------------------------------------------
set "QUALITY=medium"
rem   very_high | high | medium | alright   (also asked before encoding, or --quality NAME)
rem               CRF  x264 preset  oversample  canvas JPEG   relative time / size
rem   very_high   14   veryslow     4           98            ~4x / ~2.5x
rem   high        16   slower       4           96            ~2.5x / ~1.6x
rem   medium      18   slow         3           94            1x / 1x   (previous default)
rem   alright     22   medium       2           90            ~0.4x / ~0.5x
rem Set any of these to override the preset value:
set "CRF="
set "PRESET="
set "OVERSAMPLE="
set "CANVAS_JPEG_QUALITY="

rem ---- Encoder ------------------------------------------------------------------
set "VIDEO_CODEC=libx264"
set "TUNE="
set "PIX_FMT=yuv420p"
set "EXTRA_FFMPEG_ARGS="

rem ---- Audio (hook only for now; see modules\audio.bat) -----------------------
set "AUDIO_FILE="

rem ---- Execution ------------------------------------------------------------------
set "WORKERS=0"
rem   parallel ffmpeg jobs; 0 = half the CPU cores
set "KEEP_WORK=1"
set "FFMPEG="
set "MAGICK="
rem   empty = found on PATH; or full path to ffmpeg.exe / magick.exe (ImageMagick 7)
