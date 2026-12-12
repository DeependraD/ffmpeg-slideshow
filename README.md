# Photo slideshow pipeline for Windows (.bat + ffmpeg + ImageMagick)

This turns a folder of dated photos into an MP4 slideshow. It runs from the Windows command prompt. You don't need R, Python or an IDE.

- **Description cards** come from `<photo>_description.txt` files: centred title in a serif font, centred date, left-aligned description, on a blurred copy of the event's photo.
- **The image list (`im_filelist.txt`) is automatic or manual.** Automatic builds it for you like your `im_filelist.R` did, so you don't need R. Manual lets you write it yourself after the cards exist.
- Output is **1080p by default**. Photos are **letterboxed and centred, never cropped**, and EXIF rotation is respected without modifying your originals.
- **Smooth pan/zoom** (eased Ken Burns) runs on an oversampled canvas, so there is no pixel shake.
- **Calm transitions most of the time.** Abrupt "accent" transitions (pixelize/mosaic, radial swivel, slices...) appear only next to a card, and only some of the time.
- **Four quality presets**: very high, high, medium (default), alright.
- **Data checks** and a **variation report** run before the long render.

## Install

1. **ffmpeg** (a recent build, 5.x or newer; e.g. the "full" build from gyan.dev or BtbN). Put `ffmpeg.exe` and `ffprobe.exe` on PATH, or set `FFMPEG=` in your config.
2. **ImageMagick 7** (`magick.exe`). Tick "Add application directory to your system path" when installing, or set `MAGICK=` in your config.  ImageMagick 6 is not supported.
3. Unzip this folder anywhere. Keep `slideshow.bat`, `config.bat` and `modules\` together.

## Use

```bat
cd C:\path\to\slideshow_bat
slideshow.bat --input "D:\Photos\Pokhara 2023"
```

1. **Tools are checked**: ffmpeg, ImageMagick 7, filters, encoder, your transition names and fonts.
2. **Description cards are made** in `D:\Photos\Pokhara 2023\_cards\`. Open them and check them.
3. **The script asks how to make the image list**: `A` automatic (just press Enter) or `M` manual (details below).
4. **The list is checked**: missing or corrupt files, duplicates, dates, sizes, card placement. The report is written to `.slideshow_work\report.md`.
5. **The script asks for the render quality** (1 to 4, Enter = medium; `N` stops here), then renders `slideshow.mp4` into the photo folder.

Without any questions:

```bat
rem automatic list, high quality
slideshow.bat --input "D:\Photos\Pokhara 2023" --auto-list --quality high --yes

rem your own list
slideshow.bat --input "D:\Photos\Pokhara 2023" --list im_filelist.txt --yes
```

All options:

| Option | Meaning |
|---|---|
| `--input DIR` | photo folder (or `INPUT_DIR` in the config) |
| `--auto-list` | build the image list automatically |
| `--list FILE` | use your list file (manual mode). Relative names are looked up in the photo folder |
| `--quality Q` | `very_high`, `high`, `medium` or `alright` |
| `--config FILE` | your settings file (see Settings) |
| `--step S` | stop after `cards`, `list`, `check`, `report` or `all` (default) |
| `--yes` | ask nothing; with no list option this means automatic list |
| `--help` | usage |

The same choices can be set in your config: `LIST_MODE=ask|auto|manual`, `LIST_FILE=im_filelist.txt`, `LIST_SORT=name|date`, `QUALITY=medium`.

### The image list: automatic or manual

**Automatic** (`A`, `--auto-list` or `LIST_MODE=auto`) writes `im_filelist.txt` in the photo folder, the same way your R script did:

- every photo in the folder (`IMAGE_EXTS`; sub-folders and `*_card.png` are skipped),
- sorted by file name (`LIST_SORT=name`, like your R script) or by capture date (`LIST_SORT=date`: date in the file name, else EXIF),
- each photo's card placed right before it.

It is rewritten on every automatic run. A list that was already there is kept as `im_filelist.txt.bak`. To change the order, edit the file and re-run with `--list im_filelist.txt`.

**Manual** (`M`, `--list FILE` or `LIST_MODE=manual`): write the list yourself, then give its name when asked (Enter = `im_filelist.txt`).

- One image per line, in playing order. Full paths, or paths relative to the photo folder. `/` or `\` both work.
- Blank lines and `#` comment lines are ignored. ffmpeg concat lines like `file './IMG_1.jpg'` (what your R script writes) and `duration 3` are accepted too.

**Do the cards have to be in the list? No.**

- If your list names **no** `*_card.png` at all, each photo's card is inserted right before that photo automatically. So a plain list of photos is enough, and your existing R script keeps working as is: it only scans the photo folder, while the cards live in `_cards\`.
- If your list names **any** card, the list is used exactly as written, so you control where each card goes, or can leave one out. The check step warns if a card isn't right before its photo or isn't used.

```text
# manual list, cards left out (they are inserted automatically)
IMG_20231012_081500.jpg
IMG_20231012_093012.jpg
IMG_20231020_180000.jpg
```

```text
# manual list with cards placed by hand
_cards/IMG_20231012_081500_card.png
IMG_20231012_081500.jpg
IMG_20231012_093012.jpg
_cards/IMG_20231020_180000_card.png
IMG_20231020_180000.jpg
```

### Transitions

- **Photo to photo**: always a calm transition from `TRANSITIONS` (fade, dissolve, fade through grey, blur, smooth slides).
- **Into or out of a card**: usually a calm one from `CARD_TRANSITIONS` (fade through black, fade, dissolve). In `ACCENT_PERCENT` % of these (default 30) an abrupt accent from `ACCENT_TRANSITIONS` is used instead (pixelize/mosaic, radial swivel, zoom-in, circle-open, squeeze, slices).
- `ACCENT_PERCENT=0` turns accents off. Raise it to see them more often.
- The same transition is never used twice in a row. Choices are seeded, so a re-run gives the same result; change `RANDOM_SEED` for a different mix.

### Render quality

| Choice | `QUALITY=` | CRF | x264 preset | canvas oversample | canvas JPEG | Rough time / size vs medium |
|---|---|---|---|---|---|---|
| 1 very high | `very_high` | 14 | veryslow | 4x | 98 | ~3x time, ~2x size |
| 2 high | `high` | 16 | slower | 4x | 96 | ~2x time, ~1.4x size |
| 3 medium (default) | `medium` | 18 | slow | 3x | 94 | 1x |
| 4 alright | `alright` | 22 | medium | 2x | 90 | ~0.5x time, ~0.6x size |

Lower CRF means better quality and a bigger file. A larger oversample makes slow zooms smoother at the cost of time and memory; it is capped automatically at 4K output. To fine-tune, set `CRF`, `PRESET`, `OVERSAMPLE` or `CANVAS_JPEG_QUALITY` in your config: a value you set there wins over the preset. Changing quality rebuilds the canvases and segments the first time, then they are cached again.

### Description files

Name the file after the photo that starts the event: `IMG_20231012_081500_description.txt`. A version with `.jpg` before the suffix also works. Save it as UTF-8.

```text
Title: Morning in Pokhara
Date: 12-13 October 2023          <- optional; otherwise automatic

We started early at Phewa Lake, watching the mist lift off the water.
Wrapped lines are joined into one paragraph; a blank line starts a new one.
- bullet lines stay on their own line
```

Without a `Title:` line, the first line is the title. The automatic date comes from the file names (or EXIF): "Thursday, 12 October 2023" for a single day, or "12 Oct 2023 - 13 Oct 2023" when the event (up to the next described photo) spans several days. Characters like `! % & ^ "` are safe in titles and text.

## Settings

Copy `config.bat` to e.g. `my_trip.bat`, keep only the lines you change, and pass `--config my_trip.bat`. The ones you're most likely to change:

| Setting | Default | Meaning |
|---|---|---|
| `WIDTH`, `HEIGHT`, `FPS` | 1920, 1080, 30 | output format (whole-number fps) |
| `IMAGE_DURATION`, `CARD_DURATION`, `TRANSITION_DURATION` | 4, 7, 1 | seconds; decimals OK |
| `MOTION`, `MOTION_TYPES`, `MOTION_MAX_ZOOM` | 1, all six, 1.10 | pan/zoom on or off, which moves, how far |
| `LIST_MODE`, `LIST_FILE`, `LIST_SORT` | ask, im_filelist.txt, name | image list mode, name, automatic sort order |
| `QUALITY` | medium | `very_high`, `high`, `medium`, `alright` |
| `TRANSITIONS`, `CARD_TRANSITIONS`, `ACCENT_TRANSITIONS`, `ACCENT_PERCENT` | calm / calm / abrupt, 30 | ffmpeg xfade names; see Transitions |
| `RANDOM_SEED` | 2024 | change it for a different random mix |
| `DESC_BACKGROUND` | blur | `blur`, `gradient` or `solid` |
| `TITLE_FONT`, `DATE_FONT`, `BODY_FONT` | auto | a name from `magick -list font`, or a .ttf path |
| `CRF`, `PRESET`, `OVERSAMPLE`, `CANVAS_JPEG_QUALITY` | from `QUALITY` | manual overrides of the preset |
| `WORKERS` | half your cores | parallel ffmpeg jobs |
| `SKIP_BAD_FILES` | 0 | 1 = leave out missing or corrupt files instead of stopping |

## Files

```
slideshow.bat              main script: runs the modules in order, asks list mode and quality
config.bat                 every setting, with defaults
modules\lib.bat            helpers: logging, date parsing, seeded random, maths
modules\check_tools.bat    ffmpeg/ImageMagick, filters, encoder, transitions, fonts
modules\make_cards.bat     *_description.txt -> _cards\*_card.png
modules\make_list.bat      automatic image list -> im_filelist.txt
modules\check_data.bat     list checks, card insertion -> items.txt, issues.txt
modules\timeline.bat       frame plan, motion and transitions -> timeline.txt
modules\report.bat         variation report -> report.md
modules\prepare_canvas.bat cached letterboxed, auto-oriented canvases
modules\encode.bat         segment rendering, join, frame-count check
modules\run_jobs.bat       runs jobs in parallel cmd windows
modules\audio.bat          soundtrack hook (placeholder)
```

Everything the run produces goes to `<photo folder>\.slideshow_work\`: `slideshow.log`, `report.md`, `issues.txt`, `items.txt`, `timeline.txt`, the canvas and segment caches, and each job's `.bat` and `.log`, so you can re-run any single step by hand.

## How it renders

`body(1) | trans(1-2) | body(2) | ... | body(N)` are rendered as separate short segments, in parallel, then joined without re-encoding. A *trans* segment is the last second of one item and the first second of the next, mixed by `xfade`.

Motion is computed from the frame number on a canvas 2-4x the output size (set by the quality). That keeps it continuous across segment cuts and removes the rounding shake of the old template.

Segments are cached. Re-running after editing one card or swapping a photo re-renders only the segments that changed. Random choices are seeded from `RANDOM_SEED` plus each file's size, so they stay the same across runs.

Output is H.264 High, yuv420p, BT.709, CRF from the quality preset, `+faststart`: it plays on TVs, phones and browsers.

## Audio

This is a hook only for now. `modules\audio.bat` runs after the silent video is joined. With `AUDIO_FILE` empty it does nothing. With a file set, it does a simple placeholder mux: the track loops if short, stops at the video's end, fades out over 3 s, AAC 192k.

## Notes and limits

- Paths containing `!` aren't supported, because cmd uses `!` for variables.
- Dates come from the file name, then EXIF. Batch can't read file times reliably across Windows locales, so photos with neither are flagged in the report and keep their list position.
- Only the photo folder itself is scanned for description files (not sub-folders). The list file can point anywhere.
- If ImageMagick says "not authorized `@...`", remove the `pattern="@*"` line from its `policy.xml`. The tool check detects this.
