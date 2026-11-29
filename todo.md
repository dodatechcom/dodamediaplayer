# Doda Media Player — Future Roadmap & TODO

## 1. Windows 10/11 File Associations & Default Apps (Next Release)
- **Context:** Windows 10/11 protects file-type defaults via a cryptographic `UserChoice` hash under `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.<ext>\UserChoice`. Writing `HKCU\Software\Classes\.<ext>` and `Capabilities` registers Doda Media Player in *Open With* and *Windows Default Apps*, but cannot silently override an already-assigned default player (e.g., Windows Media Player / Groove Music).
- **Action Items for Next Version:**
  - Move `assocConfirmDialog` out of `settingsDialog` to the root `ApplicationWindow` level so QtQuick Controls modal z-ordering never hides it behind `settingsDialog`.
  - Use Windows' native `IApplicationAssociationRegistrationUI::LaunchAdvancedAssociationUI("Doda Media Player")` (via `ctypes`/COM) or `ms-settings:defaultapps?registeredAppUser=Doda%20Media%20Player` to open Windows Default Apps directly to Doda Media Player's association page.
  - Re-verify end-to-end default opening for `.mp3`, `.mp4`, `.mkv`, `.flac`, and `.wav` on a clean Windows 10/11 user profile.

---

## 2. Multi-Platform Releases
- Package and test **Linux** (`.deb` / `.AppImage`) and **macOS** (`.dmg` universal Intel + Apple Silicon) builds.

---

## 3. Future Pro / Differentiating Features (Post-v2.0 Free Release)
- **Scheduled IPTV DVR & One-Click Stream Saving:** Scheduled recording for live IPTV/radio feeds and streamlined MP4/MP3 offline saving.
- **Offline AI Features:** Local speech-to-text auto-subtitles (Whisper), subtitle translation, and real-time vocal isolation / karaoke mode.
- **Casting & Cross-Device Sync:** Chromecast / DLNA / Smart TV casting with subtitle support.
