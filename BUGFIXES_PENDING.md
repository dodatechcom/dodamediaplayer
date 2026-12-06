# Pending Bug Fixes & Changes (Post-v2.0.2)

This file tracks all fixes made since `v2.0.2` before the next installer build. When we compile the next installer, we will review and test every item below.

---

## 1. Hidden `yt-dlp.exe` Console Window When Switching Radio / Streams
- **Reported Issue:** When changing radio stations, a black command prompt window titled `yt-dlp.exe` briefly flashes on screen for a few seconds.
- **Root Cause:** `_resolve_url()` in `src/app.py` invoked `subprocess.run([ytdlp, ...])` without `subprocess.CREATE_NO_WINDOW` on Windows.
- **Fix Applied:** Added `creationflags = subprocess.CREATE_NO_WINDOW` when `sys.platform == "win32"` in `_resolve_url()` (`src/app.py`).
- **How to Test:**
  1. Launch the built Windows app.
  2. Open **Internet Radio** / **Live TV** on the right panel.
  3. Switch between multiple radio stations (including stations without `.mp3` extensions).
  4. **Expected Result:** Stations load and switch cleanly with **zero** `yt-dlp.exe` command prompt windows flashing on screen.

---

## 2. Added "New Playlist..." Option to File Menu
- **Reported Issue:** The **File** menu had `Add to Playlist...`, `Save Playlist`, and `Load Playlist`, but no option to create a new playlist.
- **Fix Applied:**
  - Added `createNewPlaylist()` in `src/app.py`, which clears the current playlist, opens a multi-file picker (`QFileDialog.getOpenFileNames`), adds all selected tracks, and starts playing the first item.
  - Added **New Playlist...** to the **File** menu in `src/ui/main.qml` and opens the right **Playlists** panel automatically.
- **How to Test:**
  1. Open **Menu → File → New Playlist...**.
  2. Select 2 or more audio/video files (or click Cancel to just start with an empty playlist).
  3. **Expected Result:** Previous playlist is cleared, the **Playlists** panel opens on the right showing your newly selected tracks, and the first track begins playing.

---

## 3. Distinct Icon for "Help & Docs" in Left Sidebar
- **Reported Issue:** **Help & Docs** and **About Doda Media Player** in the left sidebar both used the same `nav_about.png` icon.
- **Fix Applied:**
  - Created a distinct question-mark circle icon at `src/ui/icons/help.svg`.
  - Updated **Help & Docs** in `src/ui/main.qml` to use `icons/help.svg` while keeping `assets/fluent3d/nav_about.png` for **About Doda Media Player**.
- **How to Test:**
  1. Launch the app and look at the bottom of the left sidebar.
  2. **Expected Result:** **Help & Docs** shows a `?` help icon, visually distinct from **About Doda Media Player**'s `i` icon.

---

## 4. Expanded Free Radio Stations (69 Curated + 100 API Results per Query)
- **Reported Request:** Add more free internet radio stations, including popular Indian stations (`radioindia.in` / `onlineradiofm.in` style).
- **Changes Applied** (`src/core/streams.py`):
  - Expanded `CURATED_RADIO` from **26 → 69 built-in stations**, adding SomaFM channels (Space Station, Lush, Beat Blender, Secret Agent, Folk Forward, Boot Liquor, Underground 80s, Sonic Universe, Metal Detector), Radio Paradise (Rock & Global 320 kbps), Radio Swiss Jazz/Classic, BBC Radio 2 & 6 Music, NPR, Classical KUSC, 90s Eurodance, Trance/EDM, Hip-Hop, Blues, Ambient, and **21 Indian stations** (including **19 newly verified HTTP 200 Indian streams**: `Hits Of Bollywood`, `Bollywood Gaane Purane`, `Hindi Gold Radio`, `BIG 92.7 FM`, `AIR Vividh Bharati`, `AIR FM Gold Delhi`, `All India Radio News 24x7`, `Aaj Tak News Radio`, `Radio Hungama Bollywood Dil Se`, `Radio Retro Bollywood`, `Kishore Kumar Radio`, `Hits Of Lata Mangeshkar`, `Hits Of Mohammed Rafi`, `Bollywood Sad Songs`, `Radio Udaan`, `Mohabbat Radio Punjabi`, `Kalai FM Tamil`, `Radio Digital Malayali`, `Classic Radio Bhakti Sangeet`, alongside `Bollywood Hindi Hits` and `Radio Namkin`).
  - Increased Radio-Browser API fetch limits in `loadTopRadio()`, `filterRadioByGenre()`, and `searchRadio()` from `40` → **`100` stations** per query.
- **How to Test:**
  1. Open **Internet Radio** in the right panel.
  2. Browse the **Top** list, switch genre chips (`Pop`, `Rock`, `Jazz`, `Classical`, `News`), or search for `Bollywood`, `AIR`, `Punjabi`, `Kishore`, `Bhakti`, `SomaFM`.
  3. **Expected Result:** 69 curated stations appear immediately (including 21 Indian stations), expanding to 100+ live stations per category/search, and Indian stations play cleanly.

---

## 5. Spotify-Style Dynamic Window Title (Play Indicator + Live Radio Song Metadata)
- **Reported Request:** Show the active radio station / track title in the software window title with a play indicator and live radio song info.
- **Changes Applied** (`src/app.py`, `src/ui/main.qml`):
  - Connected `QMediaPlayer.metaDataChanged` in `AppController.set_player()` to `_on_metadata_changed()`, extracting live `Title` and artist (`ContributingArtist` / `Author` / `LeadPerformer`) metadata from radio streams into `streamSongTitle` (`streamMetadataChanged` signal), and resetting it on track/stream switch or `closeMedia()`.
  - Updated `ApplicationWindow.title` in `src/ui/main.qml` to show:
    - Playing: `▶ <Live Song • Station or Track> - Doda Media Player v<version>`
    - Paused/Stopped with media loaded: `<Live Song • Station or Track> - Doda Media Player v<version>`
    - No media loaded: `Doda Media Player v<version>`
- **How to Test:**
  1. Play a local audio/video file and check the Windows title bar: it shows `▶ <Track Name> - Doda Media Player v2.0.2`, and removes `▶ ` when paused.
  2. Play an internet radio station that broadcasts ICY track metadata (e.g., SomaFM Groove Salad or Radio Paradise): the title updates live to `▶ <Artist - Song> • <Station Name> - Doda Media Player v2.0.2`.
