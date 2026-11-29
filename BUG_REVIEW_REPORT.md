# Doda Media Player — Source Code Bug Review Report

**Review date:** 2026-11-21
**Project root:** `D:\projects\DodaMediaPlayer`
**Scope:** Every first-party source file in the project (Python, QML, HTML, JSON, INI/Inno Setup). The virtual environment (`.venv-win`), `__pycache__`, and binary assets (PNG/JPG/ICO/SVG) were excluded from line-by-line review.
**Method:** Six independent, full-file line-by-line review passes (one per file group), followed by targeted verification of the high-severity findings against the actual source. Automated read-only checks were also run (see "Automated verification" below).
**Total findings:** 139 (10 High, 48 Medium, 81 Low)

> **Important:** This document is a report only. **No source code file was modified, fixed, or created** during this review. The report itself is the only new file.

---

## Table of contents

1. [src/app.py](#1-srcapppy)
2. [src/main.py](#2-srcmainpy)
3. [src/core/config.py](#3-srccoreconfigpy)
4. [src/core/playlist.py](#4-srccoreplaylistpy)
5. [src/core/recorder.py](#5-srccorerecorderpy)
6. [src/core/subtitles.py](#6-srccoresubtitlespy)
7. [src/core/updater.py](#7-srccoreupdaterpy)
8. [src/core/visualizer.py](#8-srccorevisualizerpy)
9. [src/core/streams.py](#9-srccorestreamspy)
10. [src/core/i18n.py](#10-srccorei18npy)
11. [src/ui/main.qml](#11-srcuimainqml)
12. [tests/](#12-tests)
13. [build/](#13-build)
14. [Website files](#14-website-files)
15. [Automated verification checks](#15-automated-verification-checks)
16. [Highest-priority bugs](#16-highest-priority-bugs)

---

## Automated verification checks (read-only)

These checks were run in addition to the manual review:

| Check | Result |
|---|---|
| `ast.parse()` on all 20 first-party `.py` files | All OK — no syntax errors |
| JSON validation of `dodamediaplayer/latest.json` | Valid |
| Duplicate literal dict keys across all Python files | None found |
| Asset references in `main.qml` / HTML files actually exist | All 31 QML asset refs and all HTML asset refs resolve |
| `self.<attr>` used-but-never-defined analysis | No real issues (only inherited `unittest.TestCase` assertions, which are false positives) |
| Programmatic i18n consistency check | 95 languages, 81 keys each; no missing keys or structural defects; **77 languages have 79/81 values identical to English** (see BUG-I18N-01) |
| Programmatic QML `t()` key check | 59 distinct keys used; 15 are absent from `i18n.py` (see BUG-QML-16) |

Note: `pyflakes`, `flake8`, `pylint`, and `ruff` are not installed in the project virtualenv, so no external linter was used.

---

## Highest-priority bugs (quick reference)

| ID | Severity | File / lines | One-line summary |
|---|---|---|---|
| BUG-APP-01 | High | `app.py:203-211` | Resume position is saved with the *end* position when a track finishes, so replay jumps to the end |
| BUG-APP-03 | High | `app.py:67-72,148` | 30-second synchronous yt-dlp subprocess blocks the Qt GUI thread |
| BUG-S-01 | High | `subtitles.py:66-79` | Standard ASS files never load — first `Format:` line belongs to `[V4+ Styles]` |
| BUG-R-01 | High | `recorder.py:133-141` | Failed ffmpeg launch is immediately overwritten to "recording" state |
| BUG-CFG-02 | High | `config.py:30-33` | Non-dict JSON in `settings.json` crashes the app at startup |
| BUG-STREAM-03 | High | `streams.py:612,631` | `.strip()` on a persisted `null` favorite URL crashes a QML-invoked slot |
| BUG-I18N-01 | High | `i18n.py:2159-8549` | 77 of 95 languages are ~98% untranslated (English UI) |
| BUG-QML-01 | High | `main.qml:1667-1693` | Playlist panel treats path strings as objects — clicks, favorites and adds are broken |
| BUG-QML-02 | High | `main.qml:1495-1511` | Subtitle overlay is never populated; subtitles never display |
| BUG-QML-03 | High | `main.qml:3759-3808` | Single-key shortcuts fire while typing in text inputs |

---

## 1. src/app.py

### BUG-APP-01 — Resume position is saved at the end of every track
- **Lines:** 203–211
- **Severity:** High
- **Category:** Logic error / stale state
- **Issue:** When playback ends, `QMediaPlayer` emits `StoppedState` with `position() ≈ duration()`. This code stores that end position as the resume point. `_play()` then seeks to it on the next open, so playback instantly ends and auto-advances. There is no `pos_ms < dur_ms - threshold` guard.
```python
if pos_ms > 30000:
    saved = self._config.get("resume_positions", {})
    if isinstance(saved, dict):
        saved[self._playlist.currentPath()] = pos_ms
```

### BUG-APP-02 — Auto-advance triggers on any Stopped transition near the end
- **Lines:** 212–213
- **Severity:** Medium
- **Category:** Logic error / race condition
- **Issue:** `playNext` is scheduled whenever state becomes Stopped and position is near duration. This also fires after a manual stop near the end and when `_play()` swaps sources (the old source's Stopped transition may still report old position/duration), potentially skipping the requested track. No flag distinguishes natural end-of-media from intentional stop.

### BUG-APP-03 — Blocking subprocess calls run on the GUI thread
- **Lines:** 67–72 (`_resolve_url`), 148 (`_find_ytdlp` in `__init__`); callers at 241, 573, 710, 1299, 1347
- **Severity:** High
- **Category:** Threading / UI freeze
- **Issue:** `_resolve_url()` calls `subprocess.run(..., timeout=30)` synchronously, freezing the entire Qt UI for up to 30 seconds on every URL open. `_find_ytdlp()` additionally spawns up to four `--version` subprocesses synchronously at startup and again on every resolution.
```python
result = subprocess.run(
    [ytdlp, "-g", "--format", "best[height<=1080]", url],
    capture_output=True, text=True, timeout=30,
)
```

### BUG-APP-04 — PyAV containers are leaked whenever probing raises
- **Lines:** 328–431 (`_probe_media`), 493–521 (`_extract_album_art`), 593–606 (`_is_real_video`)
- **Severity:** Medium
- **Category:** Resource leak
- **Issue:** `container.close()` is only reached on the success path. Any exception during stream iteration, metadata reading, demux, or chapter parsing leaves the container open. `_is_real_video()` runs for every local file, so corrupt/unsupported files accumulate file descriptors.

### BUG-APP-05 — QImage constructed from a temporary bytes buffer
- **Lines:** 507–510
- **Severity:** Medium (possible)
- **Category:** Memory safety
- **Issue:** `QImage(data, ...)` is a non-owning constructor in the underlying Qt API. `arr.tobytes()` creates a temporary that may be freed before `img.save()` reads it, depending on PyQt6 version. Fragile even if currently working.
```python
img = QImage(arr.tobytes(), w, h, w * 3, QImage.Format.Format_RGB888)
img.save(out_path, "JPEG")
```

### BUG-APP-06 — A-B repeat points are never cleared when media changes
- **Lines:** `_play()` 228–267 (no reset); `_on_position_changed()` 216–218
- **Severity:** Medium
- **Category:** Stale state
- **Issue:** `_ab_repeat_a` / `_ab_repeat_b` persist across tracks. Starting a new track keeps looping over an arbitrary millisecond range inherited from the previous track.

### BUG-APP-07 — Album-art cache key uses process-randomized `hash()`
- **Line:** 502
- **Severity:** Low
- **Category:** Path/cache issue
- **Issue:** `hash(str)` is randomized by `PYTHONHASHSEED`, so the cache filename changes each launch. The on-disk cache never hits across sessions and stale JPEGs accumulate in `%TEMP%\doda-album-art`.
```python
out_path = os.path.join(ALBUM_ART_DIR, f"{abs(hash(path))}.jpg")
```

### BUG-APP-08 — Album-art disposition flag logic is fragile
- **Lines:** 499–500, 598–599
- **Severity:** Low
- **Category:** Incorrect API usage (possible)
- **Issue:** `bool(d & type(d).attached_pic)` assumes the disposition object supports bitwise-and with a class-level enum member. Depending on PyAV version this may misclassify cover-art-only files as video and prevent art extraction.

### BUG-APP-09 — Corrupted `eq_gains` config crashes startup
- **Lines:** 157–160
- **Severity:** Low
- **Category:** Unhandled exception
- **Issue:** `float(v)` has no `try`. A malformed entry (`null`, non-numeric string) raises `ValueError`/`TypeError` while constructing the controller.

### BUG-APP-10 — HTTP URLs passed to `openPath()` skip metadata/recent handling
- **Lines:** 568–579
- **Severity:** Low
- **Category:** Logic inconsistency
- **Issue:** Unlike `_play()` and `playStream()`, this branch never sets `_current_title`, never probes media, never scans subtitles, and never calls `_add_recent()`. The URL is absent from "Recent items" and stale metadata from the previous file remains visible.

### BUG-APP-11 — `@pyqtSlot` methods with Python default arguments
- **Lines:** 674, 903, 1070
- **Severity:** Low (possible)
- **Category:** Signal/slot
- **Issue:** `playStream(url, name="", is_video=False)`, `addStreamToPlaylist(url, name="")`, `trackPlayStop(path="")` register slots with the full argument count. QML calls with fewer arguments may fail with "no matching signal" on some PyQt6 builds.
```python
@pyqtSlot(str, str, bool)
def playStream(self, url: str, name: str = "", is_video: bool = False):
```

### BUG-APP-12 — `"QVariant"` string type in slot decorators
- **Lines:** 282, 292
- **Severity:** Low (possible)
- **Category:** Incorrect API usage
- **Issue:** PyQt5-style string type names in `@pyqtSlot(str, "QVariant", result="QVariant")` can cause "slot not found" failures in QML on some PyQt6 builds.

### BUG-APP-13 — `list()` on a possibly-`None` config value
- **Line:** 731
- **Severity:** Low (possible)
- **Category:** Unhandled exception
- **Issue:** If JSON contains `"recent_items": null`, `list(None)` raises `TypeError` inside `_add_recent()`, which runs on every play action.
```python
items = list(self._config.get("recent_items", []))
```

### BUG-APP-14 — `recentItems` mutates the config's list in memory without saving
- **Lines:** 747–763
- **Severity:** Low
- **Category:** Stale state
- **Issue:** `Config.get()` returns a reference to its internal list. When `recent_items` is empty, synthesized entries are appended in place but `Config.save()` is never called, so they disappear on restart.

### BUG-APP-15 — `savePlaylistAs` / `loadPlaylistFrom` have no error handling
- **Lines:** 1214–1220
- **Severity:** Medium
- **Category:** Unhandled exception
- **Issue:** Unlike `savePlaylist()`/`loadPlaylist()` (1195–1212), these slots let `OSError` propagate into PyQt's handler, triggering the global excepthook's fatal "application will exit" dialog for a simple bad path.
```python
@pyqtSlot(str)
def savePlaylistAs(self, path):
    self._playlist.save_m3u(path)
```

### BUG-APP-16 — Off-by-one in radio "previous" fallback
- **Lines:** 1267–1275
- **Severity:** Low
- **Category:** Logic error
- **Issue:** When the current URL is not in the radio list (`cur_idx == -1`), previous jumps to `len-2` (second-to-last) instead of the last station. `playNext()` correctly yields index 0 in the same situation.

### BUG-APP-17 — Concurrent downloads overwrite process/dialog references
- **Lines:** 1370–1393
- **Severity:** Medium
- **Category:** Race condition / resource leak
- **Issue:** Every `_download_media()` call replaces `self._dl_proc` / `self._dl_progress` without checking for an active download. The old `QProcess` keeps running with its signal connections attached but loses its reference; its completion handler mutates the new download's state.

### BUG-APP-18 — Cancelled download is reported as failure
- **Lines:** 1392, 1446–1449
- **Severity:** Low
- **Category:** Logic / UX
- **Issue:** `canceled.connect(self._dl_proc.kill)` causes a non-zero exit, and `_on_dl_finished()` unconditionally shows a "Download Failed" critical message even for deliberate cancellation.

### BUG-APP-19 — `closeMedia()` leaves stale track metadata
- **Lines:** 1451–1458
- **Severity:** Low
- **Category:** Stale state
- **Issue:** Clears only `_current_url` and the player source. `_current_title`, `_current_artist`, `_current_genre`, `_current_logo`, `_album_art_path` and A-B repeat points survive, so the UI still shows the closed track and favorites/logo checks stay wrong.

### BUG-APP-20 — `downloadCurrentMedia()` is a no-op for local files
- **Lines:** 1359–1362
- **Severity:** Low
- **Category:** Logic error
- **Issue:** It acts only when `_current_url` is non-empty, but `_play()` sets `_current_url = ""` for local paths (line 231). Downloading the current media silently does nothing for any local file.

### BUG-APP-21 — Malformed stats config can raise in the QML-facing getter
- **Lines:** 1037, 1043, 1053–1054
- **Severity:** Low (possible)
- **Category:** Unhandled exception
- **Issue:** Nested `.get()` chains and `total_ms` arithmetic assume well-shaped data. A partially written `stats_data` raises `AttributeError`/`TypeError` directly in a property getter called from QML.

### BUG-APP-22 — `_on_update_result()` assumes a dict
- **Line:** 1000
- **Severity:** Low (possible)
- **Category:** Unhandled exception
- **Issue:** `res.get("success")` assumes `fetch_latest_release()` always returns a dict. An early `return None` or a mocked worker yields `AttributeError` in a slot invoked from the update thread's signal.

### BUG-APP-23 — Duplicate `sourceChanged` emissions
- **Lines:** 180, 252 (also 579, 717, 1304, 1352)
- **Severity:** Low
- **Category:** Signal/slot
- **Issue:** The signal is connected to `player.sourceChanged` in `set_player()` and also emitted manually at the end of several play methods, causing double re-evaluation of QML bindings per open.

### BUG-APP-24 — Metadata key misclassification
- **Lines:** 359–371
- **Severity:** Low
- **Category:** Logic error
- **Issue:** `album_artist` matches the first `"album" in k_lower` branch and is stored as album, losing the artist. The `elif` chain also lets `date`/`year` ordering drop one value.
```python
if "album" in k_lower and "album" not in info:
    info["album"] = str(v)
elif ("date" in k_lower or "year" in k_lower) and "year" not in info:
```

### BUG-APP-25 — Playlist index mutated directly instead of via `Playlist` API
- **Lines:** 550–552, 564–566, 1235–1237, 1262–1264
- **Severity:** Low
- **Category:** Encapsulation / stale state
- **Issue:** `self._playlist._current = idx` bypasses the playlist object's `currentIndexChanged`; shuffle history is not updated for these operations.

### BUG-APP-26 — Resume position applied after `play()` has already started
- **Lines:** 245, 262–267
- **Severity:** Low
- **Category:** Logic / UX
- **Issue:** `_player.play()` runs at 245 but the saved position is applied at 267 after probing, art extraction and bookkeeping. Playback briefly starts at zero then jumps, emitting a burst of position changes.

---

## 2. src/main.py

### BUG-MAIN-27 — Incorrect QML fallback path
- **Line:** 156
- **Severity:** Low
- **Category:** Path issue
- **Issue:** `__file__` is `.../src/main.py`, so joining `"src", "ui"` produces `.../src/src/ui`, which never exists. The fallback is dead/wrong.
```python
qml_dir = os.path.join(os.path.dirname(__file__), "ui")
if not os.path.isdir(qml_dir):
    qml_dir = os.path.join(os.path.dirname(__file__), "src", "ui")
```

### BUG-MAIN-28 — Unconditional numeric division on config volume
- **Line:** 181
- **Severity:** Low (possible)
- **Category:** Unhandled exception
- **Issue:** `config.get("volume")` returns a stored string or `null` verbatim; `vol / 100.0` then raises `TypeError` during startup outside any `try`.
```python
vol = config.get("volume")
if vol is not None:
    audio_output.setVolume(vol / 100.0)
```

### BUG-MAIN-29 — Crash log write is outside its own `try`
- **Lines:** 80–82
- **Severity:** Low
- **Category:** Unhandled exception in error handler
- **Issue:** On a read-only profile or full disk, `os.makedirs()` / `open()` raise inside the excepthook itself, so neither the log nor the informative message box is shown.

### BUG-MAIN-30 — Crash handler is installed after imports that can fail
- **Lines:** 20–21 vs 98
- **Severity:** Low
- **Category:** Error handling
- **Issue:** `sys.excepthook = _crash_handler` is set inside `main()`, but `from src.app import AppController` executes at module import time. Import failures bypass the crash handler.

### BUG-MAIN-31 — Hardcoded `~/.config` path on all platforms
- **Lines:** 23, 130 (also `app.py:1193`, `config.py:4`)
- **Severity:** Low
- **Category:** Platform-specific assumption
- **Issue:** On Windows/macOS config, crash logs and playlists go to `~/.config/doda-player` instead of `%APPDATA%` / `~/Library/Application Support`.

---

## 3. src/core/config.py

### BUG-CFG-01 — Shared mutable defaults leak across `Config` instances
- **Lines:** 13, 16, 24 (impact at 52–55; `app.py:120`)
- **Severity:** Medium
- **Category:** Mutable shared state
- **Issue:** `dict(DEFAULTS)` is a shallow copy, so `recent_files` and `stats_data` remain the exact module-level objects. `add_recent_file()` mutates the list in place, permanently contaminating `DEFAULTS`; every later `Config()` inherits another instance's recents/stats.
```python
self._data = dict(DEFAULTS)
...
recents = self._data.get("recent_files", [])
recents.insert(0, path)   # mutates DEFAULTS["recent_files"]
```

### BUG-CFG-02 — Corrupt-but-valid JSON crashes startup
- **Lines:** 30–33
- **Severity:** High
- **Category:** Unhandled exception
- **Issue:** Only `JSONDecodeError` and `OSError` are caught. Valid JSON that is not a dict (`42`, `["oops"]`, `null`) makes `_data.update(loaded)` raise `TypeError`/`ValueError` at construction.
```python
loaded = json.load(f)
self._data.update(loaded)
except (json.JSONDecodeError, OSError):
```

### BUG-CFG-03 — Exact type check breaks float/int values (window position never restored)
- **Lines:** 41–45
- **Severity:** Medium
- **Category:** Logic error
- **Issue:** `type(value) is not type(default)` rejects compatible types. QML saves `window_x`/`window_y` as floats while `loadConfig("window_x", -1)` passes an int default, so stored positions are discarded.

### BUG-CFG-04 — `add_recent_file` assumes list type
- **Lines:** 52–55
- **Severity:** Low
- **Category:** Unhandled exception
- **Issue:** If `recent_files` is stored as a string/int, `recents.remove()` / `insert()` raise `AttributeError`/`TypeError`.

### BUG-CFG-05 — No explicit encoding / non-atomic save
- **Lines:** 30, 38–39
- **Severity:** Low
- **Category:** File handling
- **Issue:** `open()` without `encoding=` is locale-dependent on Windows. Direct write to the live config (no temp+rename) leaves a truncated `settings.json` on a crash mid-write, which then triggers BUG-CFG-02.

### BUG-CFG-06 — Non-standard config path on Windows
- **Line:** 4
- **Severity:** Low
- **Category:** Path handling
- **Issue:** Uses `~/.config` on all platforms instead of `%APPDATA%` on Windows.

---

## 4. src/core/playlist.py

### BUG-PL-01 — Shuffle ignores "no repeat": playback never ends
- **Lines:** 97–103
- **Severity:** Medium
- **Category:** Logic error
- **Issue:** In shuffle mode `nextIndex()` never returns `-1`, even when `_repeat == ITEM_NONE`. The end-of-playlist check present in the sequential path (line 108) is missing.
```python
if self._shuffle:
    candidates = [i for i in range(n) if i != self._current]
    if candidates:
        idx = random.choice(candidates)
        self._history.append(self._current)
        return idx   # never returns -1
```

### BUG-PL-02 — M3U relative paths and URLs are silently dropped
- **Lines:** 141–146
- **Severity:** Medium
- **Category:** Wrong path handling
- **Issue:** Relative M3U entries must resolve against the playlist file's directory, but `os.path.exists(line)` resolves against the CWD. Stream URLs are also discarded because `os.path.exists()` is false for them.
```python
if line and not line.startswith("#"):
    if os.path.exists(line):
        items.append(line)
```

### BUG-PL-03 — `set_items` tests the wrong object
- **Lines:** 153–155
- **Severity:** Low
- **Category:** Logic error
- **Issue:** `if items` checks the original argument, not `list(items)`. An empty generator is truthy, producing `_current = 0` with zero items; a NumPy array raises an ambiguous-truth-value error.

### BUG-PL-04 — Stale shuffle history / `-1` pushed into history
- **Lines:** 35–38, 101, 118–119
- **Severity:** Low
- **Category:** Stale data
- **Issue:** The `shuffle` setter never clears `_history`, so indices from a previous shuffle session can be revisited. `nextIndex()` can append `-1`.

### BUG-PL-05 — Unvalidated `repeatMode` value
- **Lines:** 44–47
- **Severity:** Low
- **Category:** Input validation
- **Issue:** Any integer is accepted; out-of-range values silently behave as `ITEM_NONE`.

### BUG-PL-06 — No encoding / error handling in M3U I/O
- **Lines:** 134, 141
- **Severity:** Low
- **Category:** File handling
- **Issue:** `open()` without `encoding=` and no `try/except`; missing file, permission error or non-UTF-8 path raises into the QSlot.

---

## 5. src/core/recorder.py

### BUG-REC-01 — Failed ffmpeg spawn is immediately overwritten to "recording"
- **Lines:** 133–141, 175–179
- **Severity:** High
- **Category:** Logic error / state corruption
- **Issue:** `_start_ffmpeg_recorder()` sets `_is_recording = False` and emits an error when `Popen` fails, but `startRecording()` then unconditionally sets `_is_recording = True`, emits `recordingChanged(True)` and starts the timer. UI shows an active recording with no process.
```python
self._start_ffmpeg_recorder(ffmpeg, stream_url, out_path, is_video)
...
self._is_recording = True
self.recordingChanged.emit(True)
```

### BUG-REC-02 — ffmpeg failures are completely silent
- **Lines:** 168–174
- **Severity:** Medium
- **Category:** Silent failure
- **Issue:** `stdout`/`stderr` are `DEVNULL` and the process is never polled. If ffmpeg exits instantly (bad URL, codec issue), nothing detects it; the timer keeps running and the user believes recording is active.

### BUG-REC-03 — `aac_adtstoasc` applied unconditionally to all video streams
- **Lines:** 146–153
- **Severity:** Medium
- **Category:** Incorrect subprocess arguments
- **Issue:** The bitstream filter is valid only for AAC-in-ADTS (HLS). Video with MP3/other audio or no audio makes ffmpeg fail — invisibly due to BUG-REC-02.
```python
"-c", "copy",
"-bsf:a", "aac_adtstoasc",
```

### BUG-REC-04 — Python fallback writes raw HTTP bytes as `.mp4` and never checks status
- **Lines:** 137, 186–195
- **Severity:** Medium
- **Category:** Logic error
- **Issue:** Without ffmpeg, video recording dumps raw bytes into a `.mp4` file — not a valid container. No `resp.raise_for_status()`, so a 404 HTML page is saved as a "recording".

### BUG-REC-05 — Thread stop race: worker keeps writing after finalization
- **Lines:** 190–201, 226–228
- **Severity:** Medium
- **Category:** Threading / race condition
- **Issue:** `_stop_event` is checked only between 8192-byte reads; `resp.read()` can block up to the 10 s timeout. `stopRecording()` joins for only 2 s then sets `_thread = None` even if alive; the daemon can keep appending to a file already reported finalized.
```python
self._thread.join(timeout=2)
self._thread = None    # may still be running
```

### BUG-REC-06 — `terminate()` without `wait()` leaves zombie process; stdin never closed
- **Lines:** 215–224
- **Severity:** Medium
- **Category:** Resource leak
- **Issue:** On the exception path the process is terminated but never reaped with `wait()` (zombie on POSIX). The `stdin` pipe is also never closed.

### BUG-REC-07 — Empty/partial file reported as successful recording
- **Lines:** 236–242
- **Severity:** Medium
- **Category:** Logic error / TOCTOU
- **Issue:** Validity is decided solely by `os.path.exists()`. A 0-byte or truncated file passes and emits `recordingFinished`, despite the message claiming "empty". `exists()` + `getsize()` is also a TOCTOU race.

### BUG-REC-08 — Identical `if`/`else` branches in `get_default_record_dir`
- **Lines:** 26–29
- **Severity:** Low
- **Category:** Dead code / copy-paste
- **Issue:** Both platform branches compute the same path; the check is pointless.
```python
if sys.platform == "win32":
    folder = os.path.join(home, "Videos" if is_video else "Music")
else:
    folder = os.path.join(home, "Videos" if is_video else "Music")
```

### BUG-REC-09 — Stale hardcoded version in User-Agent
- **Line:** 188
- **Severity:** Low
- **Category:** Stale data
- **Issue:** Sends `"DodaMediaPlayer/0.1.1"` while `APP_VERSION` is `"2.0.0"`.

### BUG-REC-10 — `openRecordingFolder` always opens the audio folder
- **Lines:** 252–255
- **Severity:** Low
- **Category:** Logic error
- **Issue:** No `is_video` parameter; video recordings open `~/Music/DodaRecordings` rather than `~/Videos/DodaRecordings`.

### BUG-REC-11 — `highlightInFolder` fragile command + empty-path fallback to CWD
- **Lines:** 269, 274–275
- **Severity:** Low
- **Category:** Path handling / unhandled exception
- **Issue:** With both paths empty, `abspath("")` opens the current working directory. Raw-string `Popen` (no list args) can raise `FileNotFoundError` into the QSlot; Explorer commonly expects `/select, "path"` with a space.

---

## 6. src/core/subtitles.py

### BUG-SUB-01 — Standard ASS files fail to parse (wrong `Format:` section)
- **Lines:** 66–79
- **Severity:** High
- **Category:** Logic error
- **Issue:** The loop takes the **first** `Format:` line. In real ASS files that belongs to `[V4+ Styles]` (`Name, Fontname, Fontsize, …`), not `[Events]`. `fields.index("Start")` raises `ValueError` and zero cues are returned. The test uses a synthetic `[Events]`-only file, hiding the bug.
```python
for line in lines:
    if line.startswith("Format:"):
        fmt_line = line.strip()
        break           # grabs Styles format, not Events format
...
start_idx = fields.index("Start")   # ValueError for standard files
```

### BUG-SUB-02 — SRT millisecond regex too strict
- **Lines:** 4, 9–11
- **Severity:** Low
- **Category:** Parsing bug
- **Issue:** Requires exactly three fractional digits; valid `00:00:01,5` silently becomes timestamp 0.

### BUG-SUB-03 — ASS centisecond regex too strict
- **Lines:** 5, 17–19
- **Severity:** Low
- **Category:** Parsing bug
- **Issue:** Requires exactly two fractional digits; one-digit values parse as 0.

### BUG-SUB-04 — Bare filename yields no subtitle scan
- **Lines:** 140–143
- **Severity:** Medium
- **Category:** Path handling
- **Issue:** `os.path.dirname(media_path)` is `""` for a relative filename with no directory component; `os.path.isdir("")` is `False`, so sidecar subtitles are never loaded.

### BUG-SUB-05 — Only exact stem matching; misses language-tagged and case-variant subtitles
- **Lines:** 149–151
- **Severity:** Medium
- **Category:** Functional bug
- **Issue:** Only `movie.srt` matches `movie.mkv`. Common conventions `movie.en.srt`, `movie_eng.srt`, and case variants are ignored.

### BUG-SUB-06 — Over-broad/case-sensitive HTTP check
- **Line:** 138
- **Severity:** Low
- **Category:** Logic error
- **Issue:** `media_path.startswith("http")` is case-sensitive and skips legitimate local paths in directories beginning with "http".

### BUG-SUB-07 — `get_text` is O(n) per call and assumes sorted, non-overlapping cues
- **Lines:** 104–108
- **Severity:** Low
- **Category:** Performance / logic
- **Issue:** Scans every cue on every playback frame; overlapping cues always return only the first.

### BUG-SUB-08 — Limited formats and non-int `active_index` crash
- **Lines:** 123–129, 164–166
- **Severity:** Low
- **Category:** Robustness
- **Issue:** `.ssa`/`.vtt` are rejected. The `active_index` setter uses `<`, so passing `None` or a string raises `TypeError`.

---

## 7. src/core/updater.py

### BUG-UPD-01 — `parse_version` treats prerelease/build numbers as newer
- **Lines:** 9–15, 24–27
- **Severity:** Medium
- **Category:** Logic error
- **Issue:** `re.findall(r"\d+", clean)` includes prerelease/build groups. `"2.0.0-beta.1"` becomes `(2,0,0,1)` and compares newer than `"2.0.0"`, producing a false update notice.

### BUG-UPD-02 — Hardcoded Windows/x64 User-Agent
- **Line:** 38
- **Severity:** Low
- **Category:** Hardcoded data
- **Issue:** Always reports `(Windows; x64)` even on macOS/Linux.

### BUG-UPD-03 — Request construction outside try block
- **Lines:** 42–43
- **Severity:** Low
- **Category:** Unhandled exception
- **Issue:** `urllib.request.Request(...)` and `ssl.create_default_context()` run before the `try`. A malformed URL or `None` raises instead of returning the documented error dict.

### BUG-UPD-04 — No validation of remote JSON field types / Windows-only platform fallback
- **Lines:** 55–66
- **Severity:** Low
- **Category:** Input validation
- **Issue:** `version`, `downloadUrl`, `notes` accept arbitrary types; a dict/list `downloadUrl` can break the downloader. Platform fallback only checks `"windows"`.

### BUG-UPD-05 — Broad exception masks programming errors and leaks internals
- **Lines:** 80–90
- **Severity:** Low
- **Category:** Error handling
- **Issue:** `except Exception` catches comparison bugs too and returns `str(e)` to the UI as a "network error".

---

## 8. src/core/visualizer.py

### BUG-VIS-01 — Concurrent `load_file` calls race; stale track data can win
- **Lines:** 17–19, 74–83
- **Severity:** Medium
- **Category:** Threading / stale data
- **Issue:** Every `load_file()` starts a new daemon thread without cancelling the previous one. Fast track switches can leave the old track's data winning, and the exception handler calls `clear()` unconditionally, wiping a newer load.

### BUG-VIS-02 — PyAV container leaked on decode errors
- **Lines:** 21–41, 80–83
- **Severity:** Medium
- **Category:** Resource leak
- **Issue:** `container.close()` is only on the success path; corrupt files leak file descriptors on repeated failed loads.

### BUG-VIS-03 — Resampler never flushed
- **Lines:** 32–41
- **Severity:** Low
- **Category:** Data loss
- **Issue:** `resample(None)` is never called, so trailing audio (and the last spectrum window) is lost.

### BUG-VIS-04 — `get_spectrum` exposes the internal cached list
- **Lines:** 96–107
- **Severity:** Low
- **Category:** Encapsulation
- **Issue:** Returns `self._cache[lo][1]` directly; a caller mutating it permanently corrupts the spectrum cache. Latent — current `app.py` builds a new list.

### BUG-VIS-05 — Odd-length PCM buffer raises `ValueError`
- **Lines:** 44–45
- **Severity:** Low
- **Category:** Unhandled exception
- **Issue:** `np.frombuffer(raw, dtype=np.int16)` raises if the concatenated output has an odd byte count (possible with truncated streams), triggering the broad `clear()` path.

---

## 9. src/core/streams.py

### BUG-STREAM-01 — Duplicate station `id` in curated radio data
- **Lines:** 238 and 322
- **Severity:** Medium
- **Category:** Data / stale data
- **Issue:** Two `CURATED_RADIO` entries share `"bbc-world-service"` (one HTTP, one HTTPS). Any consumer keying stations by `id` silently shadows one entry.
```python
# line 238
"id": "bbc-world-service",
"url": "http://stream.live.vc.bbcmedia.co.uk/bbc_world_service",
# line 322
"id": "bbc-world-service",
"url": "https://stream.live.vc.bbcmedia.co.uk/bbc_world_service",
```

### BUG-STREAM-02 — Nine curated radio entries are missing the `logo` key
- **Lines:** 268, 277, 286, 295, 304, 313, 322, 331, 340
- **Severity:** Medium
- **Category:** Data inconsistency / potential `KeyError`
- **Issue:** Every entry from line 268 onward lacks `"logo"` while earlier entries define it. UI code using `station["logo"]` raises `KeyError` (an unhandled exception in a PyQt6 slot can abort the app); with `.get()` these stations still render without artwork.

### BUG-STREAM-03 — `.strip()` on possibly-`None` favorite URLs can crash the application
- **Lines:** 612, 631 (compare 465, 467)
- **Severity:** High
- **Category:** Unhandled exception / input validation
- **Issue:** `fav.get("url", "")` returns `None` if a persisted favorite contains `"url": null`. `.strip()` then raises `AttributeError` in a `@pyqtSlot` invoked from QML with no `try/except`, which can terminate the process.
```python
if fav.get("url", "").strip() == target:
...
return any(fav.get("url", "").strip() == target for fav in self._favorites)
```

### BUG-STREAM-04 — No guard against concurrent network loads
- **Lines:** 475–506 (`loadTopRadio`), 513–557 (`filterRadioByGenre`), 559–589 (`searchRadio`)
- **Severity:** Medium
- **Category:** Threading / race condition
- **Issue:** Each public load method unconditionally spawns a daemon thread. Rapid interaction launches overlapping 6 s requests; older results can overwrite newer ones and clear the loading flag prematurely. `_cached_api_host` is written from workers without synchronization.
```python
threading.Thread(target=worker, daemon=True).start()
```

### BUG-STREAM-05 — User's intentionally-empty favorites list is silently discarded
- **Lines:** 371–397
- **Severity:** Medium
- **Category:** Logic error / persisted state
- **Issue:** `_load_favorites()` restores hardcoded defaults whenever the saved list is empty. Removing all favorites is a legitimate state, but the next start re-adds defaults against the user's intent.
```python
saved = self._config.get("favorite_streams", [])
if isinstance(saved, list):
    self._favorites = saved
if not self._favorites:
    self._favorites = [ ...defaults... ]
```

### BUG-STREAM-06 — Keyword search uses the wrong Radio-Browser endpoint
- **Lines:** 571–572
- **Severity:** Medium
- **Category:** Wrong API usage
- **Issue:** `searchRadio()` uses `stations/byname/{query}`, which matches station names, not a general keyword/tag search (`stations/search?name=...`). Searches for tags/genres return few or no results.
```python
stations = self._fetch_radio_browser(f"stations/byname/{encoded}?limit=40")
```

### BUG-STREAM-07 — Misleading status message when a genre filter finds nothing
- **Lines:** 544–549
- **Severity:** Low
- **Category:** Incorrect UI data
- **Issue:** Falls back to the full `CURATED_RADIO` list but reports `Loaded N {genre} stations` using the fallback count, falsely implying the genre matched.

### BUG-STREAM-08 — `addCustomStream` duplicate detection is inconsistent
- **Line:** 644 (compare 612, 628, 631)
- **Severity:** Low
- **Category:** Input normalization
- **Issue:** Favorites comparisons use `.strip()`, but `addCustomStream` compares and stores raw strings. Whitespace-padded duplicates are created and `isFavorite()` will not recognize them.

### BUG-STREAM-09 — API `name`/`country` may be `None`, causing per-station `AttributeError`
- **Lines:** 465, 467
- **Severity:** Low
- **Category:** Unhandled exception
- **Issue:** `.strip()` on possibly-null API fields raises; the worker's broad `except` then drops the entire response instead of just the malformed station.

### BUG-STREAM-10 — `is_direct_stream()` does not strip URL fragments and over-matches keywords
- **Lines:** 28–37 (especially 32, 35)
- **Severity:** Low
- **Category:** URL parsing
- **Issue:** Only `?...` is removed, not `#...`, so `stream.mp3#live` is misclassified. Substring matching on the whole URL also matches hosts mentioned in paths.
```python
clean = url.split("?")[0].lower()
...
if any(k in clean for k in DIRECT_STREAM_KEYWORDS):
```

### BUG-STREAM-11 — `.capitalize()` mangles acronyms in derived genre names
- **Line:** 466
- **Severity:** Low
- **Category:** String formatting
- **Issue:** `"BBC, news"` becomes `"Bbc"`, `"Lo-Fi, chill"` becomes `"Lo-fi"`, inconsistent with curated entries.
```python
"genre": (item.get("tags", "") or item.get("genre", "Radio")).split(",")[0].capitalize(),
```

### BUG-STREAM-12 — Blocking DNS resolution performed on every API fetch
- **Lines:** 434–446 (called at 450)
- **Severity:** Low
- **Category:** Performance / network robustness
- **Issue:** `getaddrinfo` + `gethostbyaddr` with no timeout run on every fetch even when a cached host exists. `ips[0]` comes from an unordered set (nondeterministic mirror), and reverse-DNS may not be the canonical TLS hostname.

### BUG-STREAM-13 — Redundant/imprecise condition in IPTV category filter
- **Line:** 594
- **Severity:** Low
- **Category:** Dead logic
- **Issue:** `category.lower() in ("all", "")` can never match `""` because `not category` already handles it.
```python
if not category or category.lower() in ("all", ""):
```

### BUG-STREAM-14 — Dead import and dead helper
- **Lines:** 3 (`import os`), 28–37 (`is_direct_stream`)
- **Severity:** Low
- **Category:** Dead code
- **Issue:** `os` is never referenced; `is_direct_stream()` is never called inside the module. If intended as a resolver bypass gate, the logic is not wired up.

### BUG-STREAM-15 — Persisted favorite list is aliased, not copied
- **Lines:** 362–363, 375, 493, 526, 543, 574
- **Severity:** Low
- **Category:** State management
- **Issue:** `self._favorites = saved` aliases the config's list; in-place `append`/`pop` mutates config state before saving. `list(CURATED_RADIO)` is only a shallow copy, so UI mutation corrupts the module-level defaults for the session.

---

## 10. src/core/i18n.py

Structural checks were clean: valid syntax, no duplicate keys, all 95 languages have exactly the same 81 keys, no placeholder tokens, no invalid language codes. All findings are translation *content*.

### BUG-I18N-01 — 77 of 95 languages are effectively untranslated
- **Lines:** 2159–8549 (every dictionary from `"zh-TW"` through `"tg"`)
- **Severity:** High
- **Category:** Untranslated strings / copy-paste
- **Issue:** In 77 dictionaries, 79 of 81 values are verbatim copies of English `DEFAULT_STRINGS`; only `language` and `choose_language` are localized. Users selecting Swedish, Ukrainian, Hebrew, Greek, etc. see an almost entirely English UI, despite the module docstring claiming "full reactive translation dictionaries". Verified programmatically: the distribution of "values identical to English" is `{79: 77 languages, 81: 1 (en), 0-6: 17 languages}`. ~6,000 untranslated strings.
```python
"zh-TW": {
    "file": "File",
    "playback": "Playback",
    ...
    "language": "繁體中文",
    "choose_language": "Choose Interface Language (繁體中文)",
```

### BUG-I18N-02 — Russian `tv_tab` is a wrong translation
- **Line:** 1227 (`ru` → `tv_tab`)
- **Severity:** Medium
- **Category:** Semantically incorrect translation
- **Issue:** English source is `"Live TV"`; all other fully translated languages use a "Live TV" equivalent. Russian alone says `"ТВ / Фильмы"` = "TV / Movies", changing the tab's meaning.

### BUG-I18N-03 — Polish `eq_preset` is a copy-paste of the Indonesian value
- **Lines:** 1790 (Polish), 2039 (Indonesian)
- **Severity:** Low
- **Category:** Copy-paste error
- **Issue:** `"Preset EQ"` is not Polish, and is byte-identical to the Indonesian entry. Every other translated language uses a language-specific term.

### BUG-I18N-04 — Dutch `choose_language` typo
- **Line:** 1713 (`nl` → `choose_language`)
- **Severity:** Low
- **Category:** Typo
- **Issue:** `"Kies interfacetal"` literally means "Choose interface number" (`tal` = number); almost certainly intended `"Kies interfacetaal"`. Appears in the prominent language-selection UI.

### BUG-I18N-05 — Dutch `tv_tab` left in English
- **Line:** 1725 (`nl` → `tv_tab`)
- **Severity:** Low
- **Category:** Untranslated string
- **Issue:** The otherwise fully translated Dutch block retains `"Live TV"`.

### BUG-I18N-06 — Italian `pip` left in English
- **Line:** 1527 (`it` → `pip`)
- **Severity:** Low
- **Category:** Untranslated string
- **Issue:** Retains `"Picture-in-Picture"` while other languages localize the term. Lower confidence — technical terms are sometimes intentionally left in English.

---

## 11. src/ui/main.qml

### BUG-QML-01 — Playlists panel model type mismatch breaks clicks, favorites and adds
- **Lines:** 1667, 1677, 1686–1693, 1726–1735, 1789, 1799, 1808
- **Severity:** High
- **Category:** Functional / model type mismatch
- **Issue:** `app.playlist.items` is a `QVariantList` of **path strings** (`playlist.py:49-55`), but the delegate treats each item as an object/dictionary. `modelData.url`, `.name`, `.genre` are `undefined`: clicking a row does nothing, rows show fake values ("Station", "Pop — France — 128 kbps"), "Add" calls `app.playlist.add(undefined)`, and the star calls `app.streams.isFavorite(undefined)`.
```qml
if (modelData.url && modelData.url.indexOf("http") === 0) {
    app.playStream(modelData.url, modelData.name, isVideo)
} else if (modelData.url) {
    app.openPath(modelData.url)
```

### BUG-QML-02 — Subtitle overlay is never populated
- **Lines:** 1495–1511, 1477–1485, 2129–2131
- **Severity:** High
- **Category:** Functional / subtitles
- **Issue:** `subtitleLabel` is never assigned text anywhere. There is no `subtitleTimer` and no `app.getSubtitleText(app.position)` call; the backup file had that timer (`main.qml.backup:3147-3167`). The overlay also lives inside `videoViewContainer`, so audio-only playback cannot show subtitles. Toggling subtitles only changes `app.subtitleVisible` on an empty `Text`.
```qml
wrapMode: Text.WordWrap
color: "#ffffff"
font.pixelSize: 22
visible: app && app.subtitleVisible
```

### BUG-QML-03 — Keyboard shortcuts fire while typing in text inputs
- **Lines:** 3759–3808 (inputs at 178–186, 2661–2686)
- **Severity:** High
- **Category:** Input conflict
- **Issue:** All shortcuts use `Qt.ApplicationShortcut` with no `enabled` guard. Single-key shortcuts (`Space`, `P`, `N`, `V`, `H`, `F`, `M`, `O`, `E`, `L`, `R`) activate while the user types in the global search or URL input, toggling playback, opening dialogs, or closing panels instead of entering text.
```qml
Shortcut { sequence: "Space"; context: Qt.ApplicationShortcut; onActivated: { if (app) app.playPause() } }
Shortcut { sequence: "P"; context: Qt.ApplicationShortcut; onActivated: { if (app) app.playPrevious() } }
```

### BUG-QML-04 — Direct audio URLs are forced into the video view
- **Lines:** 521, 1477–1485, 202, 2682, 2819, 3739, 3747, 2808
- **Severity:** Medium
- **Category:** Functional / view state
- **Issue:** View selection depends on `app.isAudioSource`, but `openDirectUrl()` forces `_is_audio_source = False` in `app.py:1295`. Audio-only URLs (SomaFM, MP3 streams) switch to the `VideoOutput` view and hide the audio hero/visualizer. The URL dialog even labels the action "Play Video".

### BUG-QML-05 — Media Info menu item is dead UI state
- **Lines:** 24, 2364–2366
- **Severity:** Medium
- **Category:** Dead feature
- **Issue:** `mediaInfoVisible` is toggled by the View menu but not read by any item in the current file (the backup had an `infoPanel` bound to it). The checkable item is cosmetic.
```qml
MenuItem { ... text: t("media_info", "Media Info") ...; checked: mediaInfoVisible; onTriggered: mediaInfoVisible = !mediaInfoVisible }
```

### BUG-QML-06 — Watch-time statistics are never recorded
- **Lines:** 2922–2993
- **Severity:** Medium
- **Category:** Broken feature
- **Issue:** The settings dialog enables statistics, but the current QML never calls `app.trackPlayStart()` / `app.trackPlayStop()` (implemented at `app.py:1059-1079` and called by the backup via `Connections.onPlaybackStateChanged`). Enabling the setting records nothing.

### BUG-QML-07 — Resume positions are never saved by the current UI
- **Lines:** 3655–3661, 3721–3723
- **Severity:** Medium
- **Category:** Broken persistence
- **Issue:** The backend still restores `resume_positions` at `app.py:262-267`, but the current QML has no `positionSaver` timer writing them (backup: `main.qml.backup:3169-3181`). The only periodic timer is the visualizer poll.

### BUG-QML-08 — Missing signal handlers for recording notifications and errors
- **Line:** 3725–3730
- **Severity:** Medium
- **Category:** Missing UI wiring
- **Issue:** The only `Connections` block handles `onEqChanged`. Backend emits `recordingNotification` (`app.py:888,897,900`) and `errorOccurred` (`app.py:226`) with no handlers, so recording statuses and playback errors are silent. The backup handled both.
```qml
Connections {
    target: app
    function onEqChanged() { syncEqGains() }
}
```

### BUG-QML-09 — `upNextTitle` getter mutates shuffle history on every read
- **Lines:** 1368–1369, 1388
- **Severity:** Medium
- **Category:** Side-effecting getter
- **Issue:** `app.upNextTitle` calls `playlist.nextIndex()` (`app.py:807-814`), which appends to shuffle history (`playlist.py:97-102`). QML reads the getter separately for `text`, `color` and `visible`, so merely rendering the card mutates playback history and changes the previewed random title.
```qml
text: (app && app.upNextTitle && app.upNextTitle.length > 0) ? app.upNextTitle : "End of Playlist Queue"
color: (app && app.upNextTitle && app.upNextTitle.length > 0) ? "#ffffff" : "#64748b"
```

### BUG-QML-10 — Slider bindings break after user interaction
- **Lines:** 2064–2072, 2491–2505
- **Severity:** Medium
- **Category:** Broken binding
- **Issue:** `Slider.value` is declaratively bound to `app.volume` / `eqGains[index]`, but user interaction writes `value` imperatively, breaking the binding. Later backend/preset changes update the property but no longer move the handle.
```qml
Slider {
    value: app ? app.volume : 0.5
    onMoved: { if (app) app.volume = value }
}
```

### BUG-QML-11 — Checkable menu items break their own `checked` bindings
- **Lines:** 2344–2345, 2366
- **Severity:** Low
- **Category:** Broken binding / menu state
- **Issue:** Qt toggles `checked` imperatively on activation, breaking `checked: eqVisible/visualizerVisible/mediaInfoVisible`. After the first click, hiding the panel via `E`, `H`, close button or Escape leaves the menu checkmark stale.

### BUG-QML-12 — Advertised shortcuts do not exist / do different things
- **Lines:** 2306, 2330–2333, 2340–2341, 2366, 3773–3808
- **Severity:** Medium
- **Category:** Shortcut mismatch
- **Issue:** Menu labels advertise `Ctrl+R` for recording, `I` for Media Info, and `Up`/`Down` for volume, but none exist. `R` actually toggles the right panel; `L` / `Ctrl+L` also toggle the panel instead of reliably showing Free Streams.

### BUG-QML-13 — "Check for Updates" does not force a refresh
- **Lines:** 2376, 3104–3107
- **Severity:** Medium
- **Category:** Functional / update flow
- **Issue:** The action only opens the dialog. `onOpened` calls `checkForUpdates()` only when `updateStatus === "idle"`. A startup auto-check leaving `up_to_date` or `error` means the menu repeatedly shows stale results.
```qml
onOpened: {
    if (app && app.updateStatus === "idle") {
        app.checkForUpdates()
    }
}
```

### BUG-QML-14 — Drag-and-drop paths are percent-encoded and fail to open
- **Lines:** 3735–3750
- **Severity:** Medium
- **Category:** Path handling
- **Issue:** `drop.urls[0].toString()` returns an encoded URL string; manual prefix stripping leaves `%20`, `%23`, etc. `QUrl.fromLocalFile()` in `app.py:244` then receives a literal `%20` path and fails.
```qml
var path = drop.urls[0].toString()
if (path.indexOf("file:///") === 0) {
    path = (Qt.platform.os === "windows") ? path.substring(8) : path.substring(7)
}
```

### BUG-QML-15 — Visualizer fabricates data for any silent/analyzer-less source
- **Lines:** 565–591
- **Severity:** Medium
- **Category:** Incorrect data
- **Issue:** The procedural "live radio" spectrum is used whenever real data has no value above `0.01`, not only for live radio. Silent passages, unsupported tracks, or sources without analyzer data display animated fake bars.

### BUG-QML-16 — Fifteen `t()` keys used by QML are absent from i18n
- **Lines:** 70–75, 140, 191, 407, 413, 419, 455, 485, 1594, 2348, 2376, 2456, 2780, 3000, 3021, 3146, 3252, 3401
- **Severity:** Low
- **Category:** i18n key mismatch
- **Issue:** Programmatically verified: 59 distinct `t()` keys are used; these 15 are missing from `DEFAULT_STRINGS`, so the English fallback is always shown: `auto_check_updates`, `cancel`, `check_for_updates`, `clear`, `home`, `menu`, `music_library`, `recently_played`, `reset`, `search_hint`, `software_updates`, `up_to_date_msg`, `updates`, `video_library`, `visualizer_mode`.
```qml
function t(key, fallback) {
    if (app && app.translations && app.translations[key]) return app.translations[key]
    return fallback
}
```

### BUG-QML-17 — i18n fallback strings disagree with translation values
- **Lines:** 276, 431, 449
- **Severity:** Low
- **Category:** i18n inconsistency
- **Issue:** `radio_tab` exists as `"Radio"` in i18n but line 431 falls back to `"Internet Radio"`; `favorites_tab` falls back to `"Saved"` in one place and `"Favorites"` in another. Missing translations produce inconsistent English labels.

### BUG-QML-18 — Many user-facing strings bypass `t()` entirely
- **Lines:** 1570–1573, 2601–2607, 2730–2733, 2808, 3026, 3043, 3146, 3227, 3362, 3460, 3644
- **Severity:** Low
- **Category:** i18n coverage
- **Issue:** Right-panel headers, URL dialog copy, sample URLs/buttons, update text, and About footer are hardcoded English and cannot be translated.
```qml
Text { text: "Open YouTube / Online Video" ... }
```

### BUG-QML-19 — Music/Video Library nav items are placeholders that strand navigation state
- **Lines:** 411–421
- **Severity:** Low
- **Category:** Placeholder / state bug
- **Issue:** Both call the same generic `app.openFile()` and set `activeNav` before the dialog result is known. There is no distinct library view; canceling leaves `activeNav` as `"music"`/`"video"` with no content.

### BUG-QML-20 — Dead `speedPresets` property; 0.25x unreachable
- **Lines:** 27, 2156–2161
- **Severity:** Low
- **Category:** Dead state / mismatch
- **Issue:** `speedPresets` includes `0.25` but is never used. The speed button hardcodes a different array without it.
```qml
var speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
```

---

## 12. tests/

### BUG-T-01 — Unused imports across test files
- **Lines:** `conftest.py:3` (`sys`), `test_core.py:1,2,3` (`os`, `pytest`, `DEFAULTS`), `test_core.py:115` (`DEFAULT_STRINGS`), `test_qml.py:2` (`pytest`), `test_recorder.py:3` (`pytest`), `test_streams.py:1` (`pytest`), `test_updater.py:3` (`io`)
- **Severity:** Low
- **Category:** Dead code / lint
- **Issue:** Imported names are never referenced. `pytest` need not be imported in test modules just to use fixtures.

### BUG-T-02 — Session-scoped `qapp` has no explicit teardown
- **Lines:** `conftest.py:5–10`
- **Severity:** Low
- **Category:** Fixture cleanup
- **Issue:** The fixture yields `QApplication` without quitting/cleaning it up; combined with tests that create Qt objects without requesting `qapp`, behavior depends on test order.

### BUG-T-03 — Duplicate `test_i18n` function silently discards a test
- **Lines:** `test_core.py:62` and `114`
- **Severity:** Medium
- **Category:** Test bug / false coverage
- **Issue:** Python keeps only the second definition, so lines 62–76 are never collected, including the `translate("unknown_key_xyz")` fallback test. The dead test expects `len(LANGUAGES) >= 90` while the live one expects `== 95`.
```python
def test_i18n():           # line 62 (never collected)
def test_i18n():           # line 114 (shadows the first)
```

### BUG-T-04 — Test mutates shared global `DEFAULTS`
- **Lines:** `test_core.py:22–23`
- **Severity:** Medium
- **Category:** Global state pollution
- **Issue:** Due to BUG-CFG-01, `add_recent_file()` mutates module-level `DEFAULTS["recent_files"]`. Every later `Config()` in the process starts with the test path pre-loaded; monkeypatching `CONFIG_FILE` does not isolate in-memory mutation.

### BUG-T-05 — Missing assertion for second SRT cue's end time
- **Lines:** `test_core.py:87–91`
- **Severity:** Low
- **Category:** Coverage gap
- **Issue:** `cues[1]["start_ms"]` and `["text"]` are checked but not `cues[1]["end_ms"]` (should be 8000).

### BUG-T-06 — `QT_QPA_PLATFORM` set too late
- **Line:** `test_qml.py:11`
- **Severity:** Low
- **Category:** Test bug
- **Issue:** The session `qapp` fixture is created before the test body runs, so `monkeypatch.setenv` here cannot affect it. Offscreen mode actually comes from `-platform offscreen` in `conftest.py:9`.

### BUG-T-07 — Tautological update-status assertion
- **Line:** `test_qml.py:50`
- **Severity:** Low
- **Category:** Weak assertion
- **Issue:** `updateStatus` is initialized to `"idle"` and never changed in the test, so `assert controller.updateStatus in [...]` can never fail.

### BUG-T-08 — No teardown for `QQmlApplicationEngine` / controller
- **Lines:** `test_qml.py:22–32`
- **Severity:** Low
- **Category:** Fixture cleanup
- **Issue:** Engine and controller are left alive until GC; no explicit `deleteLater()`.

### BUG-T-09 — Recorder test depends on a live external network stream
- **Lines:** `test_recorder.py:32–40, 52–53`
- **Severity:** Medium
- **Category:** Flaky test
- **Issue:** Records a real SomaFM stream. Network/DNS failure makes ffmpeg produce no file and the test fail for environmental reasons; also asserts non-zero size after only 1.5 s.

### BUG-T-10 — Recorder test missing `qapp` fixture and cleanup
- **Lines:** `test_recorder.py:22–53` (especially 26, 33, 47)
- **Severity:** Medium
- **Category:** Test isolation / cleanup
- **Issue:** `StreamRecorder` creates a `QTimer`, but the test never requests `qapp`, so timer behavior is order-dependent. No `try/finally`: an early assertion failure leaves the timer, process or thread running.

### BUG-T-11 — IPTV test declares unused fixtures and reads real user config
- **Lines:** `test_streams.py:54–56`
- **Severity:** Medium
- **Category:** Non-hermetic test
- **Issue:** `test_filter_iptv(tmp_path, monkeypatch)` never uses the fixtures, so `Config()` reads the developer's real `~/.config/doda-player/settings.json`.
```python
def test_filter_iptv(tmp_path, monkeypatch):
    cfg = Config()
```
*(Note: `test_updater.py` had no functional test-logic bugs; only the unused `io` import above.)*

### BUG-T-12 — `AppController` loads a hardcoded real playlist during tests
- **Lines:** `test_streams.py:66–72`, `test_qml.py:16`
- **Severity:** Low
- **Category:** Test isolation
- **Issue:** Tests monkeypatch `CONFIG_FILE`/`CONFIG_DIR` but not `PLAYLIST_FILE` (`app.py:1193`), so the real user's playlist is loaded into the controller under test.

---

## 13. build/

### BUG-B-01 — `@2x` iconset images are upscaled from smaller renders
- **Lines:** `generate_icons.py:84–90`
- **Severity:** Low
- **Category:** Image quality
- **Issue:** `icon_16x16@2x.png` is a 16×16 image scaled up to 32×32 even though a native 32×32 render exists. macOS `@2x` assets should be native high-resolution artwork; all `@2x` icons are blurry.
```python
img2 = img.scaled(size * 2, size * 2, ...)
```

### BUG-B-02 — Headless `QApplication` can abort icon generation
- **Line:** `generate_icons.py:94`
- **Severity:** Low
- **Category:** Portability
- **Issue:** `QApplication(sys.argv)` requires a GUI platform plugin. On headless CI without `QT_QPA_PLATFORM=offscreen`, the script fails before generating icons.

### BUG-B-03 — `QBuffer` never closed
- **Lines:** `generate_icons.py:64–67`
- **Severity:** Low
- **Category:** Resource handling
- **Issue:** Each buffer is opened `WriteOnly` but never closed, and `img.save()`'s return value is ignored.

### BUG-B-04 — Installer version conflicts with the application/CDN version
- **Line:** `setup.iss:5`
- **Severity:** Medium
- **Category:** Version mismatch
- **Issue:** `MyAppVersion` is `0.1.1`, but `APP_VERSION = "2.0.0"`, `latest.json:2` is `2.0.0`, and `index.html:32` advertises 2.0.0. Installed "Programs and Features" shows 0.1.1 while the app claims 2.0.0, and the updater compares against 2.0.0, so upgrades cannot be offered correctly.

### BUG-B-05 — Installer output filename does not match published download filename
- **Line:** `setup.iss:20`
- **Severity:** Medium
- **Category:** Broken distribution
- **Issue:** Builds `DodaMediaPlayer-0.1.1-Setup.exe`, but all published endpoints reference `DodaMediaPlayer-Setup-v2.0.0.exe`. Both the version and naming convention differ.
```iss
OutputBaseFilename=DodaMediaPlayer-{#MyAppVersion}-Setup
```

### BUG-B-06 — Wrong GitHub repository URL in installer
- **Line:** `setup.iss:7`
- **Severity:** Medium
- **Category:** Broken link
- **Issue:** Uses `https://github.com/doda/media-player`; every other reference uses `https://github.com/dodatechcom/dodamediaplayer`.

### BUG-B-07 — Uninstall cleanup deletes the wrong directory
- **Line:** `setup.iss:44`
- **Severity:** Medium
- **Category:** Uninstaller bug
- **Issue:** Removes `{userappdata}\doda-player` but the app stores config in `~/.config/doda-player`. On Windows that is `C:\Users\<user>\.config\doda-player`, so settings, favorites, stats and playlists are left behind.
```iss
Parameters: "/c rmdir /s /q ""{userappdata}\doda-player"""
```

### BUG-B-08 — `OutputDir` inconsistent with `Source` depth
- **Lines:** `setup.iss:19` vs `33`
- **Severity:** Low
- **Category:** Path inconsistency
- **Issue:** `..\..\` resolves to `build\`, while `Source: ..\..\..\dist\doda-player\*` resolves to the project-root `dist`. Output lands in `build\` instead of the project root.

### BUG-B-09 — Generated `icon.ico` is never referenced
- **Lines:** `setup.iss:10–24` (no `SetupIconFile`)
- **Severity:** Low
- **Category:** Missing configuration
- **Issue:** `generate_icons.py:103–104` produces `build/installer/windows/icon.ico`, but the installer uses Inno Setup's default icon.

---

## 14. Website files

### BUG-W-01 — `target="_blank"` without `rel="noopener noreferrer"`
- **Lines:** `dodamediaplayer/index.html:55–60`
- **Severity:** Low
- **Category:** Security best practice
- **Issue:** Four external links open in a new tab without `noopener`/`noreferrer` (reverse-tabnabbing pattern / validation warning).

### BUG-W-02 — `download` attribute ineffective on cross-origin URL
- **Line:** `dodamediaplayer/index.html:36`
- **Severity:** Low
- **Category:** HTML behavior
- **Issue:** Browsers ignore `download` for cross-origin URLs; the link navigates instead of forcing a download.

### BUG-W-03 — Stale v0.1.1 branding and download links on landing page
- **Lines:** `doda-media-player.html:160, 230–245`
- **Severity:** Medium
- **Category:** Version mismatch / broken links
- **Issue:** The page shows `v0.1.1` and links only to v0.1.1 GitHub release artifacts, while `latest.json` and the official CDN page publish v2.0.0. Users can download an outdated build.
```html
<div class="badge">v0.1.1</div>
```

### BUG-W-04 — Unsubstantiated "SHA256 verified" claim
- **Line:** `doda-media-player.html:239`
- **Severity:** Low
- **Category:** Misleading content
- **Issue:** Claims SHA256 verification but no checksum is displayed anywhere on the page.

### BUG-W-05 — Links to AppImage/DMG artifacts not produced by the build
- **Lines:** `doda-media-player.html:231, 245`
- **Severity:** Low
- **Category:** Likely broken links
- **Issue:** Links to `...0.1.1-x86_64.AppImage` and `...0.1.1.dmg`, but `doda-player.spec` only defines an EXE, a COLLECT folder and a macOS `.app` bundle — no AppImage/DMG packaging step exists.

> `dodamediaplayer/latest.json` had no findings: valid JSON with consistent fields. Its mismatch with `setup.iss` is reported as BUG-B-04/BUG-B-05.

---

## 15. Automated verification checks

(Covered near the top of this report.) Summary: no Python syntax errors, no invalid JSON, no duplicate dict keys, all referenced assets exist, no undefined `self` attributes. Structural i18n checks passed. Programmatic checks confirmed BUG-I18N-01 (77 nearly-untranslated languages) and BUG-QML-16 (15 missing `t()` keys).

---

## 16. Closing notes

- This report lists **139 findings**; severity counts are approximate and some Low entries are hygiene/style observations rather than functional failures. Items marked "(possible)" require confirmation on the target PyQt6/PyAV version.
- Several findings are **cross-file regressions**: the current `main.qml` lost the subtitle timer, resume-position saver, stats tracking and error-notification handlers that exist in `main.qml.backup`, while the backend still expects them (BUG-QML-02, 06, 07, 08).
- The project is split between two release versions (`2.0.0` in app/CDN vs `0.1.1` in installer/spec/landing page/pyproject), which breaks the update flow and installer distribution (BUG-B-04 through BUG-B-07, BUG-W-03).
- No source files were changed. To act on any finding, apply fixes in a separate editing session.


