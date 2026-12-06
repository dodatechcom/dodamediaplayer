import hashlib
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time

from PyQt6.QtCore import QObject, pyqtSlot, pyqtSignal, pyqtProperty, QUrl, QProcess, QTimer
from PyQt6.QtGui import QDesktopServices
from PyQt6.QtMultimedia import QMediaPlayer, QAudioOutput, QMediaMetaData
from PyQt6.QtWidgets import QFileDialog, QInputDialog, QMessageBox, QProgressDialog

from src.core.playlist import Playlist
from src.core.visualizer import AudioVisualizer
from src.core.subtitles import SubtitleManager
from src.core.streams import StreamManager, is_direct_stream
from src.core.recorder import StreamRecorder
from src.core.i18n import I18nManager, LANGUAGES
from src.core.config import APP_VERSION, UPDATE_URL
from src.core.updater import fetch_latest_release, is_newer_version
from src.core.associations import (
    SUPPORTED_FORMATS,
    get_format_status_list,
    apply_associations,
    is_ext_associated,
    open_windows_default_apps,
)

MEDIA_FILE_FILTER = (
    "All Supported Media (" + " ".join(f"*.{f['ext']}" for f in SUPPORTED_FORMATS if f['category'] in ('Video', 'Audio', 'Playlist')) + ");;"
    "Video Files (" + " ".join(f"*.{f['ext']}" for f in SUPPORTED_FORMATS if f['category'] == 'Video') + ");;"
    "Audio Files (" + " ".join(f"*.{f['ext']}" for f in SUPPORTED_FORMATS if f['category'] == 'Audio') + ");;"
    "Playlist Files (" + " ".join(f"*.{f['ext']}" for f in SUPPORTED_FORMATS if f['category'] == 'Playlist') + ");;"
    "Subtitle Files (" + " ".join(f"*.{f['ext']}" for f in SUPPORTED_FORMATS if f['category'] == 'Subtitle') + ");;"
    "All Files (*)"
)
AUDIO_EXTENSIONS = tuple(f".{f['ext']}" for f in SUPPORTED_FORMATS if f['category'] == 'Audio')

EQ_BANDS = 10
EQ_LABELS = ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
EQ_DEFAULT = [1.0] * EQ_BANDS


def _quiet_av(av):
    try:
        av.logging.set_level(av.logging.ERROR)
    except Exception:
        pass
    def _open(path, *args, **kwargs):
        kwargs.pop("metadata_encoding", None)
        kwargs.pop("metadata_errors", None)
        return av.open(path, *args, **kwargs)
    return _open


ALBUM_ART_DIR = os.path.join(tempfile.gettempdir(), "doda-album-art")


_CACHED_YTDLP = None


def _find_ytdlp():
    global _CACHED_YTDLP
    if _CACHED_YTDLP:
        return _CACHED_YTDLP
    candidates = [
        os.path.join(os.path.dirname(sys.executable), "yt-dlp.exe"),
        os.path.join(os.path.dirname(sys.executable), "yt-dlp"),
        "yt-dlp.exe",
        "yt-dlp",
    ]
    for c in candidates:
        if os.path.isfile(c) or shutil.which(c):
            _CACHED_YTDLP = c
            return c
    _CACHED_YTDLP = shutil.which("yt-dlp") or ("yt-dlp.exe" if sys.platform == "win32" else "yt-dlp")
    return _CACHED_YTDLP


def _resolve_url(url):
    """Resolve YouTube/streaming URL to a direct media URL via yt-dlp."""
    if not url.startswith("http"):
        return url
    if is_direct_stream(url):
        return url
    ytdlp = _find_ytdlp()
    try:
        kwargs = {"capture_output": True, "text": True, "timeout": 30}
        if sys.platform == "win32":
            kwargs["creationflags"] = subprocess.CREATE_NO_WINDOW
        result = subprocess.run(
            [ytdlp, "-g", "--format", "best[height<=1080]", url],
            **kwargs,
        )
        if result.returncode == 0:
            direct = result.stdout.strip().split("\n")[0]
            if direct:
                return direct
    except Exception:
        pass
    return url


class AppController(QObject):
    fileOpened = pyqtSignal(str)
    visualizerActiveChanged = pyqtSignal()
    eqChanged = pyqtSignal()
    playlistIndexChanged = pyqtSignal(int)
    audioSourceChanged = pyqtSignal()
    mediaInfoChanged = pyqtSignal()
    subtitlesChanged = pyqtSignal()
    statsEnabledChanged = pyqtSignal()
    statsDataChanged = pyqtSignal()
    currentUrlChanged = pyqtSignal()
    streamMetadataChanged = pyqtSignal()
    playbackStateChanged = pyqtSignal(int)
    positionChanged = pyqtSignal(int)
    durationChanged = pyqtSignal(int)
    playbackRateChanged = pyqtSignal()
    volumeChanged = pyqtSignal()
    mutedChanged = pyqtSignal()
    errorOccurred = pyqtSignal(int, str)
    sourceChanged = pyqtSignal()
    audioDevicesChanged = pyqtSignal()
    currentAudioDeviceChanged = pyqtSignal()
    albumArtChanged = pyqtSignal()
    subtitleDelayChanged = pyqtSignal(int)
    abRepeatStateChanged = pyqtSignal()
    chaptersChanged = pyqtSignal()
    recordingSaved = pyqtSignal(str, str)
    recordingNotification = pyqtSignal(str)
    languageChanged = pyqtSignal(str)
    recentItemsChanged = pyqtSignal()
    autoCheckUpdatesChanged = pyqtSignal()
    updateStatusChanged = pyqtSignal()
    updateMessageChanged = pyqtSignal()
    updateLatestVersionChanged = pyqtSignal()
    updateDownloadUrlChanged = pyqtSignal()
    updateNotesChanged = pyqtSignal()
    fileAssociationsChanged = pyqtSignal()
    _updateResultReady = pyqtSignal(dict)

    def __init__(self, parent=None, config=None):
        super().__init__(parent)
        self._window = None
        self._visualizer = AudioVisualizer()
        self._config = config
        current_lang = config.get("language", "en") if config else "en"
        self._i18n = I18nManager(current_lang=current_lang)
        self._eq_gains = list(EQ_DEFAULT)
        self._is_audio_source = True
        self._media_info = {}
        self._tracking = False
        self._track_start = 0
        self._track_path = ""
        self._subtitles = SubtitleManager()
        self._sub_visible = False
        self._subtitle_delay = 0
        self._current_url = ""
        self._current_title = ""
        self._stream_song_title = ""
        self._current_artist = "Happy Music Band"
        self._current_genre = "Pop"
        self._current_country = "France"
        self._current_bitrate = "128 kbps"
        self._current_logo = "assets/album_good_vibes.png"
        self._last_state = 0
        self._ab_repeat_a = -1
        self._ab_repeat_b = -1
        self._chapters = []
        self._player = None
        self._audio_output = None
        self._ytdlp = _find_ytdlp()
        self._album_art_path = ""
        self._update_status = "idle"  # idle, checking, up_to_date, available, error
        self._update_message = ""
        self._update_latest_version = APP_VERSION
        self._update_download_url = ""
        self._update_notes = ""
        self._updateResultReady.connect(self._on_update_result)

        if config:
            saved = config.get("eq_gains")
            if isinstance(saved, list) and len(saved) == EQ_BANDS:
                try:
                    self._eq_gains = [max(0.0, min(4.0, float(v))) for v in saved]
                except (ValueError, TypeError):
                    self._eq_gains = [1.0] * EQ_BANDS
        self._playlist = Playlist(self)
        self._playlist.currentIndexChanged.connect(self.playlistIndexChanged)
        self._playlist.itemsChanged.connect(lambda: self.playlistIndexChanged.emit(self._playlist._current))
        self._streams = StreamManager(config=config, parent=self)
        self._recorder = StreamRecorder(config=config, parent=self)
        self._recorder.recordingFinished.connect(self._on_recording_finished)
        self._recorder.recordingError.connect(self._on_recording_error)
        self.loadPlaylist()
        if self.autoCheckUpdates:
            QTimer.singleShot(3000, self.checkForUpdates)

    def set_player(self, player, audio_output):
        self._player = player
        self._audio_output = audio_output

        player.playbackStateChanged.connect(self._on_state_changed)
        player.positionChanged.connect(self._on_position_changed)
        player.durationChanged.connect(self._on_duration_changed)
        player.errorOccurred.connect(self._on_error)
        player.sourceChanged.connect(self.sourceChanged.emit)
        player.metaDataChanged.connect(self._on_metadata_changed)

        try:
            from PyQt6.QtMultimedia import QMediaDevices
            self._media_devices = QMediaDevices(self)
            self._media_devices.audioOutputsChanged.connect(self.audioDevicesChanged.emit)
            self._media_devices.defaultAudioOutputChanged.connect(self.currentAudioDeviceChanged.emit)
        except Exception:
            pass

    def set_window(self, window):
        self._window = window

    def _on_state_changed(self, state):
        mapping = {
            QMediaPlayer.PlaybackState.PlayingState: 1,
            QMediaPlayer.PlaybackState.PausedState: 2,
            QMediaPlayer.PlaybackState.StoppedState: 0,
        }
        new_state = mapping.get(state, 0)
        if new_state != self._last_state:
            self._last_state = new_state
            self.playbackStateChanged.emit(new_state)
            if new_state == 0:
                pos_ms = self._player.position()
                dur_ms = self._player.duration()
                cur_path = self._playlist.currentPath()
                # Clear resume position if playback finished naturally near the end
                if dur_ms > 0 and pos_ms >= dur_ms - 2000:
                    if self._config and cur_path:
                        saved = self._config.get("resume_positions", {})
                        if isinstance(saved, dict) and cur_path in saved:
                            saved.pop(cur_path, None)
                            self._config.set("resume_positions", saved)
                    QTimer.singleShot(0, self.playNext)
                elif pos_ms > 30000 and dur_ms > 0 and pos_ms < dur_ms - 5000:
                    # Only save resume position if stopped well before the end
                    if self._config and cur_path:
                        saved = self._config.get("resume_positions", {})
                        if isinstance(saved, dict):
                            saved[cur_path] = pos_ms
                            self._config.set("resume_positions", saved)

    def _on_position_changed(self, pos):
        if self._ab_repeat_a >= 0 and self._ab_repeat_b > self._ab_repeat_a:
            if pos >= self._ab_repeat_b:
                self._player.setPosition(self._ab_repeat_a)
        self.positionChanged.emit(pos)

    def _on_duration_changed(self, dur):
        self.durationChanged.emit(dur)

    def _on_error(self, error, error_string):
        err_val = error.value if hasattr(error, "value") else int(error)
        self.errorOccurred.emit(err_val, str(error_string))

    def _on_metadata_changed(self):
        if not self._player or not self._current_url:
            return
        md = self._player.metaData()
        title = str(md.value(QMediaMetaData.Key.Title) or "").strip()
        artist = str(
            md.value(QMediaMetaData.Key.ContributingArtist)
            or md.value(QMediaMetaData.Key.Author)
            or md.value(QMediaMetaData.Key.LeadPerformer)
            or ""
        ).strip()
        if artist and title and artist.lower() not in title.lower():
            song = f"{artist} - {title}"
        else:
            song = title
        if not song or song == self._current_title or song == self._current_url:
            return
        if song != self._stream_song_title:
            self._stream_song_title = song
            self.streamMetadataChanged.emit()

    def _play(self, path):
        if not path:
            return
        self._ab_repeat_a = -1
        self._ab_repeat_b = -1
        self._current_url = path if path.startswith("http") else ""
        self._current_title = os.path.basename(path)
        if self._stream_song_title:
            self._stream_song_title = ""
            self.streamMetadataChanged.emit()
        self._is_audio_source = not self._is_real_video(path)
        self._current_artist = "Local File"
        self._current_genre = "Audio" if self._is_audio_source else "Video"
        self._current_country = "Local"
        self._current_bitrate = "Direct"
        self._current_logo = "assets/album_good_vibes.png"
        self.audioSourceChanged.emit()
        if path.startswith("http"):
            url = _resolve_url(path)
            self._player.setSource(QUrl(url))
        else:
            self._player.setSource(QUrl.fromLocalFile(path))
        self._player.play()
        self._load_visualizer(path)
        self._probe_media(path)
        self._subtitles.scan_for_subtitles(path)
        self._extract_album_art(path)
        self.subtitlesChanged.emit()
        self.fileOpened.emit(path)
        self.sourceChanged.emit()
        self._add_recent(
            self._current_title or os.path.basename(path),
            path,
            "audio" if self._is_audio_source else "video",
            self._current_logo,
            self._current_genre,
            self._current_country,
            self._current_bitrate
        )
        if not path.startswith("http") and self._config:
            saved = self._config.get("resume_positions", {})
            if isinstance(saved, dict):
                pos = saved.get(path)
                if pos:
                    self._player.setPosition(pos)

    @pyqtSlot(str)
    def copyText(self, text):
        from PyQt6.QtGui import QGuiApplication
        cb = QGuiApplication.clipboard()
        if cb:
            cb.setText(text)

    @pyqtSlot(result=str)
    def getClipboardText(self):
        from PyQt6.QtGui import QGuiApplication
        cb = QGuiApplication.clipboard()
        return cb.text() if cb else ""

    @pyqtSlot(str, "QVariant")
    def saveConfig(self, key, value):
        if self._config:
            import json
            try:
                value = json.loads(json.dumps(value))
            except Exception:
                value = str(value)
            self._config.set(key, value)

    @pyqtSlot(str, "QVariant", result="QVariant")
    def loadConfig(self, key, default=None):
        if self._config:
            val = self._config.get(key, default)
            import json
            try:
                val = json.loads(json.dumps(val))
            except Exception:
                pass
            return val
        return default

    @pyqtSlot(bool)
    def setAlwaysOnTop(self, on_top: bool):
        from PyQt6.QtCore import Qt
        if self._window:
            if on_top:
                self._window.setFlags(self._window.flags() | Qt.WindowType.WindowStaysOnTopHint)
            else:
                self._window.setFlags(self._window.flags() & ~Qt.WindowType.WindowStaysOnTopHint)
            self._window.show()

    @pyqtSlot(result="QVariant")
    def getSupportedFormats(self):
        return get_format_status_list(config=self._config)

    @pyqtSlot("QVariantList", result=bool)
    def applyFileAssociations(self, exts):
        clean_exts = [str(e) for e in exts]
        success, _ = apply_associations(clean_exts, config=self._config)
        self.fileAssociationsChanged.emit()
        return success

    @pyqtSlot(result=bool)
    def associateAllFormats(self):
        all_exts = [f["ext"] for f in SUPPORTED_FORMATS]
        success, _ = apply_associations(all_exts, config=self._config)
        self.fileAssociationsChanged.emit()
        return success

    @pyqtSlot(result=bool)
    def disassociateAllFormats(self):
        success, _ = apply_associations([], config=self._config)
        self.fileAssociationsChanged.emit()
        return success

    @pyqtSlot(result=bool)
    def openWindowsDefaultApps(self):
        return open_windows_default_apps()

    def _load_visualizer(self, path: str):
        if path.startswith("http") or self._is_real_video(path):
            self._visualizer.clear()
            self.visualizerActiveChanged.emit()
        else:
            self._visualizer.load_file(path, callback=self.visualizerActiveChanged.emit)

    def _probe_media(self, path: str):
        self._media_info = {}
        if path.startswith("http"):
            self._media_info["filename"] = path.rsplit("/", 1)[-1] or path
            self._media_info["format"] = "Stream"
            self.mediaInfoChanged.emit()
            return
        container = None
        try:
            import av
            container = _quiet_av(av)(path, metadata_encoding="latin-1", metadata_errors="ignore")
            info = {}
            info["filename"] = os.path.basename(path)
            info["format"] = container.format.name if container.format else "Unknown"
            dur = float(container.duration) / 1_000_000 if container.duration else 0
            info["duration"] = dur
            for stream in container.streams:
                if stream.type == "video":
                    cc = stream.codec_context
                    info["video_codec"] = cc.name if cc else "Unknown"
                    info["resolution"] = f"{stream.width}x{stream.height}" if stream.width else "Unknown"
                    info["frame_rate"] = f"{float(stream.average_rate):.2f}" if stream.average_rate else "Unknown"
                    if cc and cc.bit_rate:
                        info["video_bitrate"] = f"{cc.bit_rate // 1000} kbps"
                elif stream.type == "audio":
                    cc = stream.codec_context
                    raw_codec = (cc.name or "mp3").upper().replace("FLOAT", "") if cc else "MP3"
                    info["audio_codec"] = raw_codec
                    if stream.sample_rate:
                        sr_val = stream.sample_rate / 1000.0
                        info["sample_rate"] = f"{sr_val:.1f} kHz" if sr_val != int(sr_val) else f"{int(sr_val)} kHz"
                    else:
                        info["sample_rate"] = "44.1 kHz"
                    info["channels"] = {1: "Mono 1.0", 2: "Stereo 2.0", 6: "Surround 5.1", 8: "Surround 7.1"}.get(stream.channels, str(stream.channels))
                    if stream.channels:
                        info["audio_channels"] = stream.channels
                    if cc and cc.bit_rate:
                        info["audio_bitrate"] = f"{cc.bit_rate // 1000} kbps"

            if container.metadata:
                for k, v in container.metadata.items():
                    k_lower = str(k).lower()
                    if "album_artist" in k_lower or "albumartist" in k_lower:
                        if "album_artist" not in info:
                            info["album_artist"] = str(v)
                    elif "artist" in k_lower and "artist" not in info:
                        info["artist"] = str(v)
                    elif "album" in k_lower and "album" not in info:
                        info["album"] = str(v)
                    elif ("date" in k_lower or "year" in k_lower) and "year" not in info:
                        info["year"] = str(v)
                    elif "genre" in k_lower and "genre" not in info:
                        info["genre"] = str(v)
                    elif "title" in k_lower and "title" not in info:
                        info["title"] = str(v)
                if "artist" not in info and "album_artist" in info:
                    info["artist"] = info["album_artist"]

            try:
                size_bytes = os.path.getsize(path)
                if size_bytes >= 1024 * 1024:
                    info["file_size"] = f"{size_bytes / (1024 * 1024):.1f} MB"
                elif size_bytes >= 1024:
                    info["file_size"] = f"{size_bytes / 1024:.0f} KB"
                else:
                    info["file_size"] = f"{size_bytes} B"
            except Exception:
                info["file_size"] = ""
            info["file_path"] = path
            info["file_dir"] = os.path.dirname(path)

            if info.get("artist") and self._current_artist in ("Local File", "Live Stream"):
                self._current_artist = info["artist"]
            if info.get("title") and self._current_title == os.path.basename(path):
                self._current_title = info["title"]
            if info.get("genre"):
                self._current_genre = info["genre"]
            if info.get("audio_bitrate"):
                self._current_bitrate = info["audio_bitrate"]

            chaps = []
            chapters = getattr(container, "chapters", None)
            if callable(chapters):
                chapters = chapters()
            if chapters:
                for i, ch in enumerate(chapters):
                    title = f"Chapter {i+1}"
                    start_ms = 0
                    if isinstance(ch, dict):
                        metadata = ch.get("metadata")
                        if isinstance(metadata, dict):
                            title = metadata.get("title", title)
                        start = ch.get("start")
                        tb = ch.get("time_base")
                        if start is not None and tb is not None:
                            start_ms = int(float(start * tb) * 1000)
                    else:
                        metadata = getattr(ch, "metadata", None)
                        if isinstance(metadata, dict):
                            title = metadata.get("title", title)
                        elif getattr(ch, "title", None):
                            title = ch.title
                        if hasattr(ch, "start") and hasattr(ch, "time_base"):
                            start_ms = int(float(ch.start * ch.time_base) * 1000)
                        elif hasattr(ch, "start_time"):
                            start_ms = int(ch.start_time * 1000)
                    chaps.append({"title": title, "start_ms": start_ms})
            self._chapters = chaps
            self.chaptersChanged.emit()

            self._media_info = info
        except Exception:
            pass
        finally:
            if container is not None:
                try:
                    container.close()
                except Exception:
                    pass
            self._media_info = {}
            self._chapters = []
            self.chaptersChanged.emit()
        self.mediaInfoChanged.emit()

    @pyqtProperty("QVariantList", notify=chaptersChanged)
    def chapters(self):
        return self._chapters

    @pyqtProperty(str, notify=languageChanged)
    def currentLanguage(self):
        return self._i18n.current_lang

    @pyqtProperty("QVariantList", constant=True)
    def availableLanguages(self):
        return self._i18n.languages

    @pyqtProperty("QVariantList", constant=True)
    def languageNames(self):
        return [l["display"] for l in self._i18n.languages]

    @pyqtProperty("QVariantList", constant=True)
    def languageCodes(self):
        return [l["code"] for l in self._i18n.languages]

    @pyqtProperty(int, notify=languageChanged)
    def currentLanguageIndex(self):
        codes = [l["code"] for l in self._i18n.languages]
        try:
            return codes.index(self._i18n.current_lang)
        except ValueError:
            return 0

    @pyqtProperty("QVariantMap", notify=languageChanged)
    def translations(self):
        return self._i18n.get_dict()

    @pyqtSlot(str)
    def setLanguage(self, code):
        if self._i18n.current_lang != code:
            self._i18n.current_lang = code
            if self._config:
                self._config.set("language", code)
            self.languageChanged.emit(code)

    @pyqtSlot(int)
    def setLanguageByIndex(self, index):
        if 0 <= index < len(self._i18n.languages):
            code = self._i18n.languages[index]["code"]
            self.setLanguage(code)

    @pyqtSlot(str, result=str)
    def tr(self, key):
        return self._i18n.translate(key)

    @pyqtSlot(int)
    def seekToChapter(self, index):
        if 0 <= index < len(self._chapters):
            self.position = self._chapters[index]["start_ms"]

    def _extract_album_art(self, path: str):
        self._album_art_path = ""
        if path.startswith("http"):
            self.albumArtChanged.emit()
            return
        container = None
        try:
            import av
            from PyQt6.QtGui import QImage
            container = _quiet_av(av)(path, metadata_encoding="latin-1", metadata_errors="ignore")
            for stream in container.streams:
                if stream.type == "video":
                    d = stream.disposition
                    if bool(d & type(d).attached_pic):
                        os.makedirs(ALBUM_ART_DIR, exist_ok=True)
                        h_name = hashlib.md5(path.encode("utf-8")).hexdigest()
                        out_path = os.path.join(ALBUM_ART_DIR, f"{h_name}.jpg")
                        if not os.path.exists(out_path):
                            for packet in container.demux(stream):
                                for frame in packet.decode():
                                    if frame:
                                        arr = frame.to_ndarray(format="rgb24")
                                        h, w = arr.shape[:2]
                                        img = QImage(arr.tobytes(), w, h, w * 3, QImage.Format.Format_RGB888).copy()
                                        img.save(out_path, "JPEG")
                                        break
                                if os.path.exists(out_path):
                                    break
                        if os.path.exists(out_path):
                            self._album_art_path = out_path
                            self._current_logo = QUrl.fromLocalFile(out_path).toString()
                        break
        except Exception:
            self._album_art_path = ""
        finally:
            if container is not None:
                try:
                    container.close()
                except Exception:
                    pass
        self.albumArtChanged.emit()

    @pyqtProperty(QUrl, notify=albumArtChanged)
    def albumArt(self):
        if self._album_art_path:
            return QUrl.fromLocalFile(self._album_art_path)
        return QUrl()

    @pyqtProperty("QVariantMap", notify=mediaInfoChanged)
    def mediaInfo(self):
        return dict(self._media_info)

    @pyqtSlot(result=str)
    def openFile(self):
        path, _ = QFileDialog.getOpenFileName(
            None,
            "Open Media File",
            "",
            MEDIA_FILE_FILTER,
        )
        if path:
            if self._current_url:
                self._current_url = ""
                self.currentUrlChanged.emit()
            self._playlist.add(path)
            idx = len(self._playlist._items) - 1
            self._playlist.setCurrentIndex(idx)
            self._play(path)
            return path
        return ""

    @pyqtSlot(str)
    def openPath(self, path):
        if not path:
            return
        if not path.startswith(("http://", "https://", "rtmp://", "rtsp://")):
            if self._current_url:
                self._current_url = ""
                self.currentUrlChanged.emit()
            self._playlist.add(path)
            idx = len(self._playlist._items) - 1
            self._playlist.setCurrentIndex(idx)
            self._play(path)
        else:
            self.openDirectUrl(path)

    @pyqtProperty(bool, notify=audioSourceChanged)
    def isAudioSource(self):
        return self._is_audio_source

    @pyqtProperty(str, notify=currentUrlChanged)
    def currentUrl(self):
        return self._current_url

    def _is_real_video(self, path: str) -> bool:
        if path.startswith("http"):
            return True
        container = None
        try:
            import av
            container = _quiet_av(av)(path, metadata_encoding="latin-1", metadata_errors="ignore")
            result = False
            for stream in container.streams:
                if stream.type == "video":
                    d = stream.disposition
                    is_attached = bool(d & type(d).attached_pic)
                    if not is_attached:
                        result = True
                        break
            return result
        except Exception:
            return False
        finally:
            if container is not None:
                try:
                    container.close()
                except Exception:
                    pass

    @pyqtProperty(bool, notify=visualizerActiveChanged)
    def visualizerActive(self):
        return self._visualizer.active

    @pyqtSlot(float, result=list)
    def getSpectrum(self, position_ms):
        raw = self._visualizer.get_spectrum(position_ms)
        if not raw:
            return raw
        n = len(raw)
        return [min(1.0, raw[i] * self._eq_gains[min(EQ_BANDS - 1, math.floor(i * EQ_BANDS / n))]) for i in range(n)]

    @pyqtProperty("QVariantList", notify=eqChanged)
    def eqGains(self):
        return list(self._eq_gains)

    @pyqtSlot(int, float)
    def setEqGain(self, index, value):
        if 0 <= index < EQ_BANDS:
            self._eq_gains[index] = max(0.0, min(4.0, float(value)))
            self.eqChanged.emit()
            if self._config:
                self._config.set("eq_gains", self._eq_gains)

    @pyqtSlot()
    def resetEq(self):
        self._eq_gains = list(EQ_DEFAULT)
        self.eqChanged.emit()
        if self._config:
            self._config.set("eq_gains", self._eq_gains)

    @pyqtProperty("QVariantList", constant=True)
    def eqBandLabels(self):
        return EQ_LABELS

    @pyqtSlot(int)
    def applyEqPreset(self, preset):
        presets = {
            0: [1.0]*10,                                              # Flat
            1: [1.4, 1.2, 1.0, 0.8, 0.6, 0.6, 0.8, 1.0, 1.2, 1.4],   # Rock
            2: [0.6, 0.8, 1.0, 1.2, 1.4, 1.4, 1.2, 1.0, 0.8, 0.6],   # Pop
            3: [1.2, 1.2, 1.2, 0.8, 0.6, 0.6, 0.8, 1.2, 1.4, 1.4],   # Jazz
            4: [1.6, 1.4, 1.0, 0.6, 0.4, 0.4, 0.6, 1.0, 1.4, 1.6],   # Classical
            5: [2.0, 1.8, 1.5, 1.1, 0.9, 0.8, 0.8, 0.9, 1.0, 1.0],   # Bass Boost
            6: [0.7, 0.8, 0.9, 1.3, 1.6, 1.5, 1.2, 1.0, 0.8, 0.7],   # Vocal
            7: [1.5, 1.3, 1.0, 0.8, 1.1, 1.3, 1.1, 1.2, 1.4, 1.5],   # Electronic
            8: [1.2, 1.1, 1.0, 0.9, 1.1, 1.2, 1.1, 1.2, 1.2, 1.1],   # Acoustic
            9: [1.7, 1.4, 1.1, 0.7, 0.6, 0.7, 1.1, 1.4, 1.6, 1.7],   # Metal
            10: [1.4, 1.3, 1.1, 1.0, 1.0, 1.1, 1.2, 1.3, 1.4, 1.4],  # Party
            11: [1.6, 1.4, 1.2, 0.9, 0.9, 1.1, 1.3, 1.4, 1.5, 1.5],  # Club
        }
        gains = presets.get(preset, [1.0]*10)
        self._eq_gains = list(gains)
        self.eqChanged.emit()
        if self._config:
            self._config.set("eq_gains", self._eq_gains)

    @pyqtProperty(QObject, constant=True)
    def playlist(self):
        return self._playlist

    @pyqtProperty(QObject, constant=True)
    def streams(self):
        return self._streams

    @pyqtSlot(str, str, bool)
    def playStream(self, url: str, name: str = "", is_video: bool = False):
        if not url:
            return
        self._current_url = url
        self._current_title = name if name else url.rsplit("/", 1)[-1]
        if self._stream_song_title:
            self._stream_song_title = ""
            self.streamMetadataChanged.emit()
        
        # Look up stream metadata
        found = None
        from src.core.streams import CURATED_RADIO, CURATED_IPTV
        for s in CURATED_RADIO:
            if s.get("url") == url or s.get("name") == name:
                found = s
                break
        if not found:
            for s in CURATED_IPTV:
                if s.get("url") == url or s.get("name") == name:
                    found = s
                    break
        if found:
            self._current_artist = found.get("country", "") + " • " + found.get("genre", found.get("category", ""))
            self._current_genre = found.get("genre", found.get("category", "Pop"))
            self._current_country = found.get("country", "International")
            self._current_bitrate = found.get("bitrate", found.get("quality", "128 kbps"))
            self._current_logo = found.get("logo", "assets/album_good_vibes.png")
        else:
            self._current_artist = "Live Stream"
            self._current_genre = "Live TV" if is_video else "Radio"
            self._current_country = "Online"
            self._current_bitrate = "128 kbps"
            self._current_logo = "assets/album_good_vibes.png"

        self.currentUrlChanged.emit()
        self._is_audio_source = not is_video
        self.audioSourceChanged.emit()
        if not self._player:
            return
        direct = _resolve_url(url)
        self._player.setSource(QUrl(direct))
        self._player.play()
        self._visualizer.clear()
        self.visualizerActiveChanged.emit()
        display_name = self._current_title
        self.fileOpened.emit(display_name)
        self.sourceChanged.emit()
        self._add_recent(
            self._current_title,
            url,
            "tv" if is_video else "radio",
            self._current_logo,
            self._current_genre,
            self._current_country,
            self._current_bitrate
        )

    def _add_recent(self, name: str, url: str, item_type: str = "media", logo: str = "", genre: str = "", country: str = "", bitrate: str = ""):
        if not self._config or not url:
            return
        items = list(self._config.get("recent_items", []))
        items = [i for i in items if isinstance(i, dict) and i.get("url") != url]
        item = {
            "name": name or (url.rsplit("/", 1)[-1] if "/" in url else os.path.basename(url)),
            "url": url,
            "type": item_type,
            "logo": logo or "assets/album_good_vibes.png",
            "genre": genre or "Media",
            "country": country or "",
            "bitrate": bitrate or ""
        }
        items.insert(0, item)
        self._config.set("recent_items", items[:25])
        self._config.add_recent_file(url)
        self.recentItemsChanged.emit()

    @pyqtProperty("QVariantList", notify=recentItemsChanged)
    def recentItems(self):
        if self._config:
            items = self._config.get("recent_items", [])
            if not items:
                files = self._config.get("recent_files", [])
                for f in files:
                    items.append({
                        "name": os.path.basename(f),
                        "url": f,
                        "type": "file",
                        "logo": "assets/album_good_vibes.png",
                        "genre": "Local Media",
                        "country": "Local",
                        "bitrate": "Direct"
                    })
            return items
        return []

    @pyqtSlot()
    def clearRecentItems(self):
        if self._config:
            self._config.set("recent_items", [])
            self._config.set("recent_files", [])
            self.recentItemsChanged.emit()

    @pyqtProperty(QObject, constant=True)
    def recorder(self):
        return self._recorder

    @pyqtProperty(str, notify=fileOpened)
    def currentTitle(self):
        return self._current_title or (self._current_url.rsplit("/", 1)[-1] if self._current_url else "")

    @pyqtProperty(str, notify=streamMetadataChanged)
    def streamSongTitle(self):
        return self._stream_song_title

    @pyqtProperty(str, notify=fileOpened)
    def currentArtist(self):
        return self._current_artist or "Happy Music Band"

    @pyqtProperty(str, notify=fileOpened)
    def currentGenre(self):
        return self._current_genre or "Pop"

    @pyqtProperty(str, notify=fileOpened)
    def currentCountry(self):
        return self._current_country or "France"

    @pyqtProperty(str, notify=fileOpened)
    def currentBitrate(self):
        return self._current_bitrate or "128 kbps"

    @pyqtProperty(str, notify=fileOpened)
    def currentLogo(self):
        return self._current_logo or "assets/album_good_vibes.png"

    @pyqtProperty(bool, notify=fileOpened)
    def isCurrentFavorite(self):
        if self._streams and self._current_url:
            return self._streams.isFavorite(self._current_url)
        return False

    @pyqtProperty(str, notify=playlistIndexChanged)
    def upNextTitle(self):
        if self._playlist and self._playlist._items:
            idx = self._playlist.peekNextIndex()
            if 0 <= idx < len(self._playlist._items):
                p = self._playlist._items[idx]
                return os.path.splitext(os.path.basename(p))[0]
        return ""

    @pyqtProperty(str, notify=playlistIndexChanged)
    def upNextPath(self):
        if self._playlist and self._playlist._items:
            idx = self._playlist.peekNextIndex()
            if 0 <= idx < len(self._playlist._items):
                return self._playlist._items[idx]
        return ""

    @pyqtProperty(int, notify=playlistIndexChanged)
    def queueRemainingCount(self):
        if self._playlist and self._playlist._items:
            idx = self._playlist._current
            if 0 <= idx < len(self._playlist._items):
                return max(0, len(self._playlist._items) - 1 - idx)
        return 0

    @pyqtProperty(int, notify=playlistIndexChanged)
    def queueTotalCount(self):
        if self._playlist and self._playlist._items:
            return len(self._playlist._items)
        return 0

    @pyqtProperty(int, notify=playlistIndexChanged)
    def queueCurrentIndex(self):
        if self._playlist and self._playlist._items:
            return self._playlist._current + 1
        return 0

    @pyqtSlot()
    def openCurrentFolder(self):
        """Open the folder containing the currently playing file in Windows Explorer."""
        path = self._playlist.currentPath()
        if not path and self._player:
            src = self._player.source()
            if src and not src.isEmpty() and src.isLocalFile():
                path = src.toLocalFile()
        if path and os.path.exists(path):
            if os.name == "nt":
                import subprocess
                try:
                    subprocess.Popen(["explorer.exe", f"/select,{os.path.abspath(path)}"])
                except Exception:
                    pass
            else:
                import subprocess
                try:
                    subprocess.Popen(["xdg-open", os.path.dirname(path)])
                except Exception:
                    pass

    @pyqtSlot()
    def toggleCurrentFavorite(self):
        if self._streams and self._current_url:
            stype = "tv" if not self._is_audio_source else "radio"
            self._streams.toggleFavorite(self._current_title, self._current_url, stype, self._current_genre)
            self.fileOpened.emit(self._current_title)

    @pyqtSlot()
    def toggleRecording(self):
        if self._recorder.isRecording:
            self._recorder.stopRecording()
            return

        url = self._current_url
        if not url and self._player:
            src = self._player.source()
            if src and not src.isEmpty():
                url = src.toString()
                if url.startswith("file:///"):
                    url = src.toLocalFile()

        if not url:
            self.recordingNotification.emit("No active stream or media playing")
            return

        title = self._current_title or "stream"
        is_video = not self._is_audio_source
        self._recorder.startRecording(url, title, is_video)

    def _on_recording_finished(self, file_path, name):
        self.recordingSaved.emit(file_path, name)
        self.recordingNotification.emit(f"Recording saved: {name}")

    def _on_recording_error(self, err_msg):
        self.recordingNotification.emit(f"Record error: {err_msg}")

    @pyqtSlot(str, str)
    def addStreamToPlaylist(self, url: str, name: str = ""):
        if url:
            self._playlist.add(url)

    def _stats_data(self) -> dict:
        if not self._config:
            return {"files": {}, "daily": {}, "total_ms": 0}
        raw = self._config.get("stats_data", {})
        if not isinstance(raw, dict):
            raw = {}
        raw.setdefault("files", {})
        raw.setdefault("daily", {})
        raw.setdefault("total_ms", 0)
        return raw

    def _save_stats(self, data: dict):
        if self._config:
            self._config.set("stats_data", data)

    @pyqtProperty(bool, notify=statsEnabledChanged)
    def statsEnabled(self):
        if not self._config:
            return False
        return bool(self._config.get("stats_enabled", False))

    @pyqtSlot(bool)
    def setStatsEnabled(self, enabled: bool):
        if self._config:
            self._config.set("stats_enabled", bool(enabled))
            self.statsEnabledChanged.emit()
            self.statsDataChanged.emit()

    @pyqtSlot()
    def resetStats(self):
        self._tracking = False
        self._track_start = 0
        self._track_path = ""
        if self._config:
            self._config.set("stats_data", {"files": {}, "daily": {}, "total_ms": 0})
            self.statsDataChanged.emit()

    # -------------------------------------------------------------------------
    # Software Updates (Cloudflare R2 CDN)
    # -------------------------------------------------------------------------
    @pyqtProperty(str, constant=True)
    def appVersion(self):
        return APP_VERSION

    @pyqtProperty(bool, notify=autoCheckUpdatesChanged)
    def autoCheckUpdates(self):
        if not self._config:
            return True
        return bool(self._config.get("auto_check_updates", True))

    @pyqtProperty(str, notify=updateStatusChanged)
    def updateStatus(self):
        return self._update_status

    @pyqtProperty(str, notify=updateMessageChanged)
    def updateMessage(self):
        return self._update_message

    @pyqtProperty(str, notify=updateLatestVersionChanged)
    def updateLatestVersion(self):
        return self._update_latest_version

    @pyqtProperty(str, notify=updateDownloadUrlChanged)
    def updateDownloadUrl(self):
        return self._update_download_url

    @pyqtProperty(str, notify=updateNotesChanged)
    def updateNotes(self):
        return self._update_notes

    @pyqtSlot(bool)
    def setAutoCheckUpdates(self, enabled: bool):
        if self._config:
            self._config.set("auto_check_updates", bool(enabled))
        self.autoCheckUpdatesChanged.emit()

    @pyqtSlot()
    def checkForUpdates(self):
        if self._update_status == "checking":
            return
        self._update_status = "checking"
        self._update_message = "Checking for updates..."
        self.updateStatusChanged.emit()
        self.updateMessageChanged.emit()

        def _worker():
            res = fetch_latest_release(UPDATE_URL, APP_VERSION)
            self._updateResultReady.emit(res)

        t = threading.Thread(target=_worker, daemon=True)
        t.start()

    def _on_update_result(self, res: dict):
        if not isinstance(res, dict) or not res.get("success"):
            self._update_status = "error"
            err = res.get("error", "Network error") if isinstance(res, dict) else "Invalid update response"
            self._update_message = f"Check failed: {err}"
        elif res.get("update_available"):
            self._update_status = "available"
            self._update_latest_version = res.get("latest_version", "")
            self._update_download_url = res.get("download_url", "")
            self._update_notes = res.get("notes", "")
            self._update_message = f"Version {self._update_latest_version} available"
        else:
            self._update_status = "up_to_date"
            self._update_latest_version = res.get("latest_version", APP_VERSION)
            self._update_download_url = res.get("download_url", "")
            self._update_notes = res.get("notes", "")
            self._update_message = f"You are running the latest version (v{APP_VERSION})"

        self.updateStatusChanged.emit()
        self.updateMessageChanged.emit()
        self.updateLatestVersionChanged.emit()
        self.updateDownloadUrlChanged.emit()
        self.updateNotesChanged.emit()

    @pyqtSlot()
    def downloadLatestUpdate(self):
        url_str = self._update_download_url or f"https://download.dodatech.com/dodamediaplayer/"
        if url_str:
            QDesktopServices.openUrl(QUrl(url_str))

    @pyqtProperty("QVariantMap", notify=statsDataChanged)
    def statsData(self):
        if not self.statsEnabled:
            return {}
        data = self._stats_data()
        if not isinstance(data, dict):
            return {}
        total_ms = data.get("total_ms", 0)
        if not isinstance(total_ms, (int, float)):
            total_ms = 0
        from datetime import date
        today = date.today().isoformat()
        daily = data.get("daily") if isinstance(data.get("daily"), dict) else {}
        today_ms = daily.get(today, 0)
        if not isinstance(today_ms, (int, float)):
            today_ms = 0
        session_ms = 0
        if self._tracking and self._track_start > 0:
            session_ms = int((time.time() - self._track_start) * 1000)

        files = data.get("files") if isinstance(data.get("files"), dict) else {}
        valid_files = [(k, v) for k, v in files.items() if isinstance(v, dict)]
        sorted_files = sorted(valid_files, key=lambda x: x[1].get("total_ms", 0) if isinstance(x[1].get("total_ms"), (int, float)) else 0, reverse=True)
        top = []
        for path, info in sorted_files[:5]:
            top.append({
                "name": os.path.basename(path),
                "count": info.get("play_count", 0) if isinstance(info.get("play_count"), (int, float)) else 0,
                "total_ms": info.get("total_ms", 0) if isinstance(info.get("total_ms"), (int, float)) else 0,
            })

        return {
            "total_ms": total_ms + session_ms,
            "today_ms": today_ms + session_ms,
            "session_ms": session_ms,
            "top_files": top,
        }

    @pyqtSlot(str)
    def trackPlayStart(self, path: str):
        if not self.statsEnabled or not path:
            return
        self._flush_track()
        self._tracking = True
        import time
        self._track_start = time.time()
        self._track_path = path

    @pyqtSlot(str)
    def trackPlayStop(self, path: str = ""):
        if not self._tracking:
            return
        if path and path != self._track_path:
            return
        self._flush_track()
        self._tracking = False
        self._track_start = 0
        self._track_path = ""

    def _flush_track(self):
        if not self._tracking or self._track_start <= 0 or not self._track_path:
            return
        import time
        elapsed_ms = int((time.time() - self._track_start) * 1000)
        if elapsed_ms < 500:
            return
        data = self._stats_data()
        data["total_ms"] = data.get("total_ms", 0) + elapsed_ms
        from datetime import date
        day = date.today().isoformat()
        daily = data.setdefault("daily", {})
        daily[day] = daily.get(day, 0) + elapsed_ms
        files = data.setdefault("files", {})
        f = files.setdefault(self._track_path, {"play_count": 0, "total_ms": 0})
        f["play_count"] = f.get("play_count", 0) + 1
        f["total_ms"] = f.get("total_ms", 0) + elapsed_ms
        self._save_stats(data)
        self.statsDataChanged.emit()

    # ---- end Stats ----

    # ---- Subtitles ----

    @pyqtProperty("QVariantList", notify=subtitlesChanged)
    def subtitleTrackNames(self):
        return list(self._subtitles.track_names)

    @pyqtProperty(int, notify=subtitlesChanged)
    def activeSubtitleIndex(self):
        return self._subtitles.active_index

    @pyqtProperty(bool, notify=subtitlesChanged)
    def subtitleVisible(self):
        return self._sub_visible

    @pyqtSlot(int)
    def setActiveSubtitle(self, idx: int):
        self._subtitles.active_index = idx
        self.subtitlesChanged.emit()

    @pyqtSlot(bool)
    def setSubtitleVisible(self, v: bool):
        self._sub_visible = bool(v)
        self.subtitlesChanged.emit()

    @pyqtSlot(bool)
    def toggleSubtitles(self):
        if self._sub_visible:
            self._sub_visible = False
        elif self._subtitles.track_names:
            self._subtitles.active_index = 0
            self._sub_visible = True
        self.subtitlesChanged.emit()

    @pyqtProperty(int, notify=abRepeatStateChanged)
    def abRepeatA(self):
        return self._ab_repeat_a

    @pyqtProperty(int, notify=abRepeatStateChanged)
    def abRepeatB(self):
        return self._ab_repeat_b

    @pyqtSlot(result=str)
    def toggleABRepeat(self):
        if not self._player:
            return "Off"
        if self._ab_repeat_a < 0:
            self._ab_repeat_a = self._player.position()
            self.abRepeatStateChanged.emit()
            return "Set A"
        elif self._ab_repeat_b < 0:
            pos = self._player.position()
            if pos > self._ab_repeat_a:
                self._ab_repeat_b = pos
                self.abRepeatStateChanged.emit()
                return "Active"
            else:
                self._ab_repeat_a = -1
                self.abRepeatStateChanged.emit()
                return "Off"
        else:
            self._ab_repeat_a = -1
            self._ab_repeat_b = -1
            self.abRepeatStateChanged.emit()
            return "Off"

    @pyqtProperty(int, notify=subtitleDelayChanged)
    def subtitleDelay(self):
        return self._subtitle_delay

    @subtitleDelay.setter
    def subtitleDelay(self, val: int):
        if self._subtitle_delay != val:
            self._subtitle_delay = int(val)
            self.subtitleDelayChanged.emit(self._subtitle_delay)

    @pyqtSlot(int, result=str)
    def getSubtitleText(self, position_ms: int):
        return self._subtitles.get_text(position_ms - self._subtitle_delay)

    @pyqtSlot()
    def openSubtitleFile(self):
        path, _ = QFileDialog.getOpenFileName(
            None, "Open Subtitle File", "",
            "Subtitle Files (*.srt *.ass);;All Files (*)"
        )
        if path:
            self._subtitles.add_file(path)
            self.subtitlesChanged.emit()

    # ---- end Subtitles ----

    PLAYLIST_FILE = os.path.join(os.path.expanduser("~"), ".config", "doda-player", "playlist.m3u8")

    @pyqtSlot(result=bool)
    def savePlaylist(self):
        try:
            os.makedirs(os.path.dirname(self.PLAYLIST_FILE), exist_ok=True)
            self._playlist.save_m3u(self.PLAYLIST_FILE)
            return True
        except Exception:
            return False

    @pyqtSlot(result=bool)
    def loadPlaylist(self):
        try:
            if os.path.exists(self.PLAYLIST_FILE):
                self._playlist.load_m3u(self.PLAYLIST_FILE)
                return True
        except Exception:
            pass
        return False

    @pyqtSlot(str, result=bool)
    def savePlaylistAs(self, path):
        try:
            self._playlist.save_m3u(path)
            return True
        except Exception:
            return False

    @pyqtSlot(str, result=bool)
    def loadPlaylistFrom(self, path):
        try:
            self._playlist.load_m3u(path)
            return True
        except Exception:
            return False

    @pyqtSlot()
    def playPause(self):
        if self._player:
            if self._player.playbackState() == QMediaPlayer.PlaybackState.PlayingState:
                self._player.pause()
            else:
                self._player.play()

    @pyqtSlot()
    def playNext(self):
        if self._playlist and self._playlist._items:
            idx = self._playlist.nextIndex()
            if idx >= 0:
                self._playlist.setCurrentIndex(idx)
                self._play(self._playlist.currentPath())
                return
        # If playlist is empty, cycle forward through curated radio stations
        if self._streams and getattr(self._streams, "_radio_stations", None):
            stations = self._streams._radio_stations
            cur_idx = -1
            for i, st in enumerate(stations):
                if st.get("url") == self._current_url:
                    cur_idx = i
                    break
            next_idx = (cur_idx + 1) % len(stations)
            next_st = stations[next_idx]
            self.playStream(next_st.get("url"), next_st.get("name"), False)

    @pyqtSlot()
    def playPrevious(self):
        if not self._player:
            return
        pos = self._player.position()
        if pos > 3000:
            self._player.setPosition(0)
            return
        if self._playlist and self._playlist._items:
            idx = self._playlist.previousIndex()
            if idx >= 0:
                self._playlist.setCurrentIndex(idx)
                self._play(self._playlist.currentPath())
                return
        # If playlist is empty, cycle backward through curated radio stations
        if self._streams and getattr(self._streams, "_radio_stations", None):
            stations = self._streams._radio_stations
            cur_idx = -1
            for i, st in enumerate(stations):
                if st.get("url") == self._current_url:
                    cur_idx = i
                    break
            prev_idx = len(stations) - 1 if cur_idx == -1 else (cur_idx - 1) % len(stations)
            prev_st = stations[prev_idx]
            self.playStream(prev_st.get("url"), prev_st.get("name"), False)

    @pyqtSlot()
    def nextTrack(self):
        self.playNext()

    @pyqtSlot()
    def previousTrack(self):
        self.playPrevious()

    @pyqtSlot(str)
    def openDirectUrl(self, url: str):
        if not url:
            return
        url = url.strip()
        if not url.startswith("http://") and not url.startswith("https://"):
            url = "https://" + url
        self._current_url = url
        self.currentUrlChanged.emit()
        url_lower = url.lower().split("?")[0]
        self._is_audio_source = any(url_lower.endswith(ext) for ext in AUDIO_EXTENSIONS)
        self.audioSourceChanged.emit()
        if not self._player:
            return
        direct = _resolve_url(url)
        self._player.setSource(QUrl(direct))
        self._player.play()
        self._visualizer.clear()
        self.visualizerActiveChanged.emit()
        self.fileOpened.emit(url)

    @pyqtSlot()
    def createNewPlaylist(self):
        self._playlist.clear()
        paths, _ = QFileDialog.getOpenFileNames(
            None, "Select Files for New Playlist", "",
            MEDIA_FILE_FILTER
        )
        if paths:
            for p in paths:
                self._playlist.add(p)
            self._play_index(0)

    @pyqtSlot()
    def playlistAddFile(self):
        path, _ = QFileDialog.getOpenFileName(
            None, "Add to Playlist", "",
            MEDIA_FILE_FILTER
        )
        if path:
            self._playlist.add(path)

    @pyqtSlot(result=str)
    def openUrl(self):
        url, ok = QInputDialog.getText(None, "Open URL", "Enter YouTube or media URL:")
        if not ok or not url:
            return ""

        msg = QMessageBox()
        msg.setWindowTitle("URL Options")
        msg.setText("What would you like to do?")
        msg.setInformativeText(url)
        stream_btn = msg.addButton("▶  Stream", QMessageBox.ButtonRole.ActionRole)
        dl_mp4_btn = msg.addButton("⬇  Download MP4", QMessageBox.ButtonRole.ActionRole)
        dl_mp3_btn = msg.addButton("⬇  Download MP3", QMessageBox.ButtonRole.ActionRole)
        cancel_btn = msg.addButton("Cancel", QMessageBox.ButtonRole.RejectRole)
        msg.setDefaultButton(stream_btn)
        msg.exec()

        clicked = msg.clickedButton()
        if clicked == cancel_btn:
            return ""
        if clicked in (dl_mp4_btn, dl_mp3_btn):
            fmt = "mp3" if clicked == dl_mp3_btn else "mp4"
            self._download_media(url, fmt)
            return ""

        self._current_url = url
        self.currentUrlChanged.emit()
        self._is_audio_source = False
        self.audioSourceChanged.emit()
        if not self._player:
            return
        direct = _resolve_url(url)
        self._player.setSource(QUrl(direct))
        self._player.play()
        self._visualizer.clear()
        self.visualizerActiveChanged.emit()
        self.fileOpened.emit(url)
        return url

    @pyqtSlot(str, str)
    def downloadMedia(self, url, fmt):
        self._download_media(url, fmt)

    @pyqtSlot(str)
    def downloadCurrentMedia(self, fmt):
        if not self._current_url or not self._current_url.startswith("http"):
            QMessageBox.information(None, "Download", "No online streaming media is currently playing to download.")
            return
        self._download_media(self._current_url, fmt)

    def _download_media(self, url, fmt):
        if hasattr(self, '_dl_proc') and self._dl_proc and self._dl_proc.state() != QProcess.ProcessState.NotRunning:
            QMessageBox.warning(None, "Download in Progress", "A download is already in progress. Please wait for it to complete.")
            return
        output_dir = os.path.expanduser(
            "~/Videos/DodaPlayer" if fmt == "mp4" else "~/Music/DodaPlayer"
        )
        os.makedirs(output_dir, exist_ok=True)

        self._dl_progress = QProgressDialog(
            f"Downloading {fmt.upper()}...", "Cancel", 0, 100
        )
        self._dl_progress.setWindowTitle("Download")
        self._dl_progress.setAutoClose(True)
        self._dl_progress.setMinimumDuration(0)
        self._dl_progress.show()

        self._dl_output_path = None

        cmd = [self._ytdlp, "--no-playlist", "--newline"]
        if fmt == "mp4":
            cmd += ["--format", "best[ext=mp4]/best"]
            cmd += ["-o", os.path.join(output_dir, "%(title)s.%(ext)s")]
        else:
            cmd += ["-x", "--audio-format", "mp3", "--audio-quality", "0"]
            cmd += ["-o", os.path.join(output_dir, "%(title)s.%(ext)s")]
        cmd.append(url)

        self._dl_proc = QProcess(self)
        self._dl_proc.readyReadStandardOutput.connect(self._on_dl_stdout)
        self._dl_proc.finished.connect(self._on_dl_finished)
        self._dl_progress.canceled.connect(self._dl_proc.kill)
        self._dl_proc.start(cmd[0], cmd[1:])

    def _on_dl_stdout(self):
        if not hasattr(self, '_dl_proc'):
            return
        data = self._dl_proc.readAllStandardOutput().data().decode('utf-8', errors='replace')
        for line in data.split('\n'):
            line = line.strip()
            if not line:
                continue
            m = re.search(r'\[download\]\s+(\d+\.?\d*)%', line)
            if m:
                pct = float(m.group(1))
                if hasattr(self, '_dl_progress') and self._dl_progress:
                    self._dl_progress.setValue(min(99, int(pct)))
            detected = None
            for pat in [
                r'^\[download\] Destination: (.+)',
                r'\[Merger\] Merging formats into "(.+)"',
                r'\[ExtractAudio\] Destination: (.+)',
                r'\[VideoConvertor\] Not converting video file (.+)',
            ]:
                m2 = re.search(pat, line)
                if m2:
                    detected = m2.group(1).strip().strip('"')
                    break
            if detected:
                self._dl_output_path = detected

    def _on_dl_finished(self, exit_code, exit_status):
        self._on_dl_stdout()
        was_canceled = hasattr(self, '_dl_progress') and self._dl_progress and self._dl_progress.wasCanceled()
        if hasattr(self, '_dl_progress') and self._dl_progress:
            self._dl_progress.close()
            self._dl_progress = None
        if exit_code == 0 and self._dl_output_path and os.path.exists(self._dl_output_path):
            self._dl_progress = None
            msg = QMessageBox()
            msg.setWindowTitle("Download Complete")
            msg.setText(f"Saved to:\n{self._dl_output_path}")
            play_btn = msg.addButton("▶  Play", QMessageBox.ButtonRole.AcceptRole)
            open_btn = msg.addButton("📂  Open Folder", QMessageBox.ButtonRole.ActionRole)
            msg.addButton("Close", QMessageBox.ButtonRole.RejectRole)
            msg.exec()
            if msg.clickedButton() == play_btn:
                self._play(self._dl_output_path)
            elif msg.clickedButton() == open_btn:
                folder = os.path.dirname(self._dl_output_path)
                if sys.platform == "win32":
                    os.startfile(folder)
                elif sys.platform == "darwin":
                    subprocess.run(["open", folder], check=False)
                else:
                    subprocess.run(["xdg-open", folder], check=False)
        elif was_canceled:
            logger.info("Download cancelled by user.")
        else:
            if hasattr(self, '_dl_progress'):
                self._dl_progress = None
            QMessageBox.critical(None, "Download Failed", "Download failed or was cancelled.")

    @pyqtSlot()
    def closeMedia(self):
        if self._current_url:
            self._current_url = ""
            self.currentUrlChanged.emit()
        self._current_title = ""
        self._current_artist = ""
        if self._stream_song_title:
            self._stream_song_title = ""
            self.streamMetadataChanged.emit()
        self._current_genre = ""
        self._current_logo = ""
        self._album_art_path = ""
        self._ab_repeat_a = -1
        self._ab_repeat_b = -1
        self._is_audio_source = False
        self._media_info = {}
        self.fileOpened.emit("")
        self.albumArtChanged.emit()
        self.audioSourceChanged.emit()
        self.abRepeatStateChanged.emit()
        self.mediaInfoChanged.emit()
        if self._player:
            self._player.stop()
            self._player.setSource(QUrl())

    @pyqtProperty(int, notify=playbackStateChanged)
    def playbackState(self):
        return self._last_state

    @pyqtProperty(int, notify=positionChanged)
    def position(self):
        return self._player.position() if self._player else 0

    @position.setter
    def position(self, pos_ms):
        if self._player:
            self._player.setPosition(max(0, pos_ms))

    @pyqtProperty(int, notify=durationChanged)
    def duration(self):
        return self._player.duration() if self._player else 0

    @pyqtProperty(float, notify=playbackRateChanged)
    def playbackRate(self):
        return self._player.playbackRate() if self._player else 1.0

    @playbackRate.setter
    def playbackRate(self, rate):
        if self._player:
            self._player.setPlaybackRate(max(0.25, min(2.0, float(rate))))
            self.playbackRateChanged.emit()

    @pyqtProperty(float, notify=volumeChanged)
    def volume(self):
        return self._audio_output.volume() if self._audio_output else 1.0

    @volume.setter
    def volume(self, val):
        if self._audio_output:
            self._audio_output.setVolume(max(0.0, min(1.0, float(val))))
            self.volumeChanged.emit()

    @pyqtProperty(bool, notify=mutedChanged)
    def muted(self):
        return self._audio_output.isMuted() if self._audio_output else False

    @muted.setter
    def muted(self, val):
        if self._audio_output:
            self._audio_output.setMuted(bool(val))
            self.mutedChanged.emit()

    @pyqtProperty("QVariantList", notify=audioDevicesChanged)
    def audioDevices(self):
        try:
            from PyQt6.QtMultimedia import QMediaDevices
            return [d.description() for d in QMediaDevices.audioOutputs()]
        except Exception:
            return []

    @pyqtProperty(str, notify=currentAudioDeviceChanged)
    def currentAudioDevice(self):
        try:
            if self._audio_output and not self._audio_output.device().isNull():
                return self._audio_output.device().description()
            from PyQt6.QtMultimedia import QMediaDevices
            return QMediaDevices.defaultAudioOutput().description()
        except Exception:
            return "Default"

    @pyqtSlot(str)
    def setAudioDevice(self, description: str):
        if not self._audio_output or not description:
            return
        try:
            from PyQt6.QtMultimedia import QMediaDevices
            for dev in QMediaDevices.audioOutputs():
                if dev.description() == description:
                    self._audio_output.setDevice(dev)
                    self.currentAudioDeviceChanged.emit()
                    if self._config:
                        self._config.set("audio_device", description)
                    break
        except Exception:
            pass
