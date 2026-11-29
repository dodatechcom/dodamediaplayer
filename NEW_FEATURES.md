# Doda Media Player - New Features & Improvements

This document tracks all new features, architectural enhancements, UI redesigns, and stability fixes implemented in **Doda Media Player**.

---

## 1. Free Stream Hub (Radio & Live TV)

A native, zero-configuration online media browser embedded directly into the player interface.

### Features
* **Global Internet Radio (50,000+ Stations)**:
  * Integrated with the distributed, open-source [Radio-Browser API](https://www.radio-browser.info/).
  * Automatic dynamic DNS server discovery (`all.api.radio-browser.info` DNS resolution).
  * Quick-filter genre pills: **Top**, **Lo-Fi**, **Jazz**, **Rock**, **Classical**, **Electronic**, **News**, **Ambient**, **Pop**.
  * Instant search by station name or musical tags.
  * Curated starter pack (SomaFM Groove Salad, SomaFM Drone Zone, Nightwave Plaza, Radio Paradise, Lofi Chill, BBC World Service, KEXP 90.3 FM, etc.) available offline or as instant fallback.
* **Curated Legal IPTV & Live Video Broadcasts**:
  * Curated directory of high-reliability public live streams: NASA TV Public (1080p), NASA TV Media (1080p), DW News English (720p), Bloomberg Quicktake, Red Bull TV, WildEarth Nature Safari.
  * Category filters: **All**, **News**, **Science & Space**, **Sports & Action**, **Documentary & Nature**.
* **Instant Direct-Stream Resolution**:
  * Intelligent URL detector (`is_direct_stream()`) that bypasses slow `yt-dlp` lookups for `.m3u8`, `.m3u`, `.pls`, Icecast/Shoutcast streams, and known radio domains, launching playback in milliseconds.

---

## 2. Favorites System with Persistent Storage

* **Reactive Star Toggling**: Click the star (`★` / `☆`) on any radio station or TV channel to add or remove it from your favorites.
* **Instant Visual State**:
  * **Favorited**: Amber highlighted button (`#332a15` with `#ca8a04` border) with bright gold star `★` (`#facc15`).
  * **Unfavorited**: Clean slate badge (`#222a3a`) with hollow star `☆` (`#94a3b8`).
* **Persistent Storage**: Saved streams (title, URL, media type, and category) are permanently stored in `~/.config/doda-player/settings.json` under `favorite_streams` and loaded automatically on startup.
* **Dedicated "Saved" Tab**: Access all favorited stations with single-click playback, queue addition, and direct removal.

---

## 3. High-Contrast UI & Custom Scrollbars

* **100% Opaque Solid Sidebar**: Replaced semi-transparent sidebar backgrounds with an opaque slate panel (`#0f111a`, `z: 80`), eliminating desktop wallpaper bleed-through when running with transparent window buffers (`setDefaultAlphaBuffer(True)`).
* **High-Contrast Cards**: Wrapped every stream item in a dedicated card container (`#171c28` solid background, `#23293a` border, `#242c3f` / `#3b82f6` hover).
* **Pure White Bold Typography**: Channel and station titles render in bold `#ffffff` for maximum WCAG AAA contrast and readability.
* **Custom Dark Scrollbars**: Added custom `ScrollBar.vertical` to the **Queue**, **Radio**, **Live TV**, and **Saved** list views with a subtle dark track (`#141824`) and a slate thumb (`#475569`) that lights up blue on hover and drag.

---

## 4. Audio Device Output Selector & Hot-Plug Support

* **Audio Output Device Menu**: Added a top-level **Audio → Audio Output Device** menu dynamically listing all system audio endpoints (e.g. `Headphones (Realtek(R) Audio)` vs `Speakers (Realtek(R) Audio)`) with radio checkmarks.
* **Explicit Endpoint Binding**: Binds `QAudioOutput` to the user's chosen hardware device, solving Windows Realtek driver headphone routing issues.
* **Hot-Plug Auto-Switching**: Listens to `QMediaDevices.audioOutputsChanged` and `defaultAudioOutputChanged` to automatically detect plugged-in headphones.
* **Device Preference Persistence**: Saves the chosen audio device name in `settings.json` and restores it on next launch.

---

## 5. Stability & Cross-Platform Dual-Boot Setup

* **Basic Style Enforcement**: Configured `QT_QUICK_CONTROLS_STYLE=Basic` on startup, preventing Windows native style collisions with custom QML controls.
* **Safe Delegate Sizing**: Guarded delegate sizing (`ListView.view ? ListView.view.width : 340`) and text badges (`implicitWidth`) to eliminate `Cannot read property 'width' of null` warnings.
* **PyQt6 Error Handler Fix**: Replaced fragile `int(error)` calls with `error.value` to support PyQt6 enum classes, preventing fatal app crashes on playback errors.
* **Dual-Boot (Windows + Linux) Hygiene**:
  * Configured `core.filemode = false` in `.git/config` for NTFS shared drive compatibility.
  * Added `.gitattributes` to enforce Unix LF line endings across all platforms.
  * Isolated virtual environments: `.venv` (Linux) and `.venv-win` (Windows).

---

## 6. Live Stream Audio & Video Recorder ("Stream Ripper")

A seamless 1-click live capture tool for internet radio stations, IPTV streams, and online audio/video.

### Features
* **Lossless Stream Capture**:
  * Utilizes background `ffmpeg` stream copying (`-c copy`) for zero-transcoding, zero-CPU lossy degradation.
  * Direct HTTP chunk fallback for environments without external binaries.
  * Automatically saves audio streams as `.mp3` into `~/Music/DodaRecordings/`.
  * Automatically saves video streams as `.mp4` into `~/Videos/DodaRecordings/`.
  * Sanitized timestamped filenames (e.g. `SomaFM_Groove_Salad_20261114_231000.mp3`).
* **Visual Recording Indicators**:
  * **Bottom Bar Button**: Sleek `⏺` button that animates into an active red recording pill `● REC 01:24` with live duration timer.
  * **Pulsing Animation**: Smooth pulsating red recording dot indicating active capture.
  * **Media Hub Header Badge**: Displays current recording state in the Stream Hub header.
* **Notifications & Explorer Integration**:
  * On-screen toast alert upon capture completion: `"Recording saved: [filename]"`.
  * Single-click **Open Recordings Folder** via **Playback → Open Recordings Folder...**.
* **Hotkey**:
  * Toggle recording on/off anytime using **`Ctrl+R`**.

---

## 7. Feature Roadmap

- [x] **Phase 1**: Free Stream Hub (Radio-Browser API, IPTV, Favorites, UI Redesign, Audio Menu)
- [x] **Phase 2**: Live Stream Audio/Video Recorder ("Stream Ripper")
- [ ] **Phase 3 (Next)**: Waveform Visual Seekbar & Speech Boost (Night Mode)
- [ ] **Phase 4**: Ambient Glow Lighting ("Ambilight Mode")
