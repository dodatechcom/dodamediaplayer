import os
import sys
import time
import shutil
import logging
import datetime
import subprocess
import threading
from typing import Optional
from PyQt6.QtCore import QObject, pyqtSignal, pyqtProperty, pyqtSlot, QTimer

logger = logging.getLogger(__name__)


def sanitize_filename(name: str) -> str:
    """Clean filename by removing invalid filesystem characters."""
    invalid = '<>:"/\\|?*\'`$#@!%^&()+=~'
    clean = "".join(c if c not in invalid and ord(c) >= 32 else "_" for c in name)
    clean = clean.replace(" ", "_").strip("._")
    return clean[:60] or "recording"


def get_default_record_dir(is_video: bool = False) -> str:
    """Return user's default Music or Videos folder."""
    home = os.path.expanduser("~")
    folder = os.path.join(home, "Videos" if is_video else "Music")
    record_dir = os.path.join(folder, "DodaRecordings")
    os.makedirs(record_dir, exist_ok=True)
    return record_dir


class StreamRecorder(QObject):
    recordingChanged = pyqtSignal(bool)
    durationChanged = pyqtSignal()
    recordingFinished = pyqtSignal(str, str)  # (file_path, display_name)
    recordingError = pyqtSignal(str)

    def __init__(self, config=None, parent=None):
        super().__init__(parent)
        self._config = config
        self._is_recording = False
        self._duration_sec = 0
        self._file_path = ""
        self._display_name = ""
        self._current_url = ""
        self._file_size = 0
        self._process: Optional[subprocess.Popen] = None
        self._stop_event = threading.Event()
        self._thread: Optional[threading.Thread] = None

        self._timer = QTimer(self)
        self._timer.setInterval(1000)
        self._timer.timeout.connect(self._on_timer_tick)

    @pyqtProperty(bool, notify=recordingChanged)
    def isRecording(self) -> bool:
        return self._is_recording

    @pyqtProperty(int, notify=durationChanged)
    def durationSeconds(self) -> int:
        return self._duration_sec

    @pyqtProperty(str, notify=durationChanged)
    def durationFormatted(self) -> str:
        m, s = divmod(self._duration_sec, 60)
        h, m = divmod(m, 60)
        if h > 0:
            return f"{h:02d}:{m:02d}:{s:02d}"
        return f"{m:02d}:{s:02d}"

    @pyqtProperty(str, notify=recordingChanged)
    def filePath(self) -> str:
        return self._file_path

    @pyqtProperty(str, notify=recordingChanged)
    def fileName(self) -> str:
        return os.path.basename(self._file_path) if self._file_path else ""

    @pyqtProperty(int, notify=durationChanged)
    def fileSize(self) -> int:
        return self._file_size

    @pyqtProperty(str, notify=durationChanged)
    def fileSizeFormatted(self) -> str:
        if self._file_size < 1024:
            return f"{self._file_size} B"
        elif self._file_size < 1024 * 1024:
            return f"{self._file_size / 1024:.1f} KB"
        return f"{self._file_size / (1024 * 1024):.1f} MB"

    def _on_timer_tick(self):
        if not self._is_recording:
            return
        if self._process and self._process.poll() is not None:
            ret = self._process.poll()
            logger.warning(f"ffmpeg recording process exited prematurely with code {ret}")
            self.stopRecording()
            if ret != 0:
                self.recordingError.emit("Recording stopped: encoder exited unexpectedly.")
            return
        if self._thread and not self._thread.is_alive():
            logger.warning("recording thread finished or exited prematurely")
            self.stopRecording()
            return

        self._duration_sec += 1
        if self._file_path and os.path.exists(self._file_path):
            try:
                self._file_size = os.path.getsize(self._file_path)
            except Exception:
                pass
        self.durationChanged.emit()

    @pyqtSlot(str, str, bool)
    def startRecording(self, url: str, title: str = "", is_video: bool = False):
        """Start capturing the live stream to a file."""
        if self._is_recording:
            logger.info("Already recording, stopping previous session first.")
            self.stopRecording()

        stream_url = (url or "").strip()
        if not stream_url:
            self.recordingError.emit("No active stream URL to record.")
            return

        clean_name = sanitize_filename(title or "stream")
        timestamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        ext = ".mp4" if is_video else ".mp3"
        filename = f"{clean_name}_{timestamp}{ext}"

        # Choose record folder
        out_dir = get_default_record_dir(is_video)
        out_path = os.path.join(out_dir, filename)

        self._file_path = out_path
        self._display_name = clean_name
        self._current_url = stream_url
        self._duration_sec = 0
        self._file_size = 0
        self._stop_event.clear()

        ffmpeg = shutil.which("ffmpeg")
        started = False
        if ffmpeg:
            started = self._start_ffmpeg_recorder(ffmpeg, stream_url, out_path, is_video)
        else:
            started = self._start_python_recorder(stream_url, out_path)

        if not started:
            self._is_recording = False
            self.recordingChanged.emit(False)
            return

        self._is_recording = True
        self.recordingChanged.emit(True)
        self._timer.start()
        logger.info(f"Started recording '{clean_name}' to {out_path}")

    def _start_ffmpeg_recorder(self, ffmpeg_bin: str, url: str, out_path: str, is_video: bool) -> bool:
        """Record using ffmpeg lossless stream copy."""
        if is_video:
            cmd = [
                ffmpeg_bin, "-y",
                "-i", url,
                "-c", "copy",
                out_path
            ]
        else:
            cmd = [
                ffmpeg_bin, "-y",
                "-i", url,
                "-c", "copy",
                out_path
            ]

        try:
            creationflags = 0
            if sys.platform == "win32":
                creationflags = subprocess.CREATE_NO_WINDOW

            self._process = subprocess.Popen(
                cmd,
                stdin=subprocess.PIPE,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                creationflags=creationflags
            )
            return True
        except Exception as e:
            logger.error(f"Failed to spawn ffmpeg: {e}")
            self.recordingError.emit(f"Failed to start recording: {e}")
            return False

    def _start_python_recorder(self, url: str, out_path: str) -> bool:
        """Fallback chunk-based recorder for direct HTTP audio streams."""
        def worker():
            import urllib.request
            try:
                req = urllib.request.Request(
                    url,
                    headers={"User-Agent": "DodaMediaPlayer/2.0.2"}
                )
                with urllib.request.urlopen(req, timeout=10) as resp:
                    if resp.status >= 400:
                        raise RuntimeError(f"HTTP response error {resp.status}")
                    with open(out_path, "wb") as f:
                        while not self._stop_event.is_set():
                            chunk = resp.read(8192)
                            if not chunk:
                                break
                            f.write(chunk)
            except Exception as e:
                logger.error(f"Stream download error: {e}")
                self.recordingError.emit(f"Stream error: {e}")

        try:
            self._thread = threading.Thread(target=worker, daemon=True)
            self._thread.start()
            return True
        except Exception as e:
            self.recordingError.emit(f"Failed to start worker: {e}")
            return False

    @pyqtSlot()
    def stopRecording(self):
        """Stop active recording session and finalize output file."""
        if not self._is_recording:
            return

        self._timer.stop()
        self._stop_event.set()

        if self._process:
            try:
                if self._process.stdin:
                    try:
                        self._process.stdin.write(b"q\n")
                        self._process.stdin.flush()
                        self._process.stdin.close()
                    except (OSError, ValueError):
                        pass
                self._process.wait(timeout=4)
            except Exception:
                try:
                    self._process.terminate()
                    self._process.wait(timeout=2)
                except Exception:
                    pass
            self._process = None

        if self._thread and self._thread.is_alive():
            self._thread.join(timeout=2)
            self._thread = None

        self._is_recording = False
        self.recordingChanged.emit(False)

        saved_path = self._file_path
        file_name = os.path.basename(saved_path) if saved_path else ""

        if saved_path and os.path.exists(saved_path) and os.path.getsize(saved_path) > 0:
            self._file_size = os.path.getsize(saved_path)
            self.durationChanged.emit()
            self.recordingFinished.emit(saved_path, file_name)
            logger.info(f"Recording finalized: {saved_path} ({self._file_size} bytes)")
        else:
            if saved_path and os.path.exists(saved_path):
                try:
                    os.remove(saved_path)
                except Exception:
                    pass
            self.recordingError.emit("Recording file was empty or could not be created.")

    @pyqtSlot(str, str, bool)
    def toggleRecording(self, url: str, title: str = "", is_video: bool = False):
        """Toggle recording on or off."""
        if self._is_recording:
            self.stopRecording()
        else:
            self.startRecording(url, title, is_video)

    @pyqtSlot()
    @pyqtSlot(bool)
    def openRecordingFolder(self, is_video: bool = False):
        """Open the recordings directory in the native file manager."""
        if self._file_path and os.path.exists(self._file_path):
            folder = os.path.dirname(self._file_path)
        else:
            folder = get_default_record_dir(is_video)
        os.makedirs(folder, exist_ok=True)

        if sys.platform == "win32":
            os.startfile(folder)
        elif sys.platform == "darwin":
            subprocess.Popen(["open", folder])
        else:
            subprocess.Popen(["xdg-open", folder])

    @pyqtSlot(str)
    def highlightInFolder(self, file_path: str):
        """Show specific recorded file in Windows Explorer or file manager."""
        target = file_path or self._file_path
        if not target:
            self.openRecordingFolder()
            return
        p = os.path.abspath(target)
        if not os.path.exists(p):
            self.openRecordingFolder()
            return

        if sys.platform == "win32":
            subprocess.Popen(["explorer.exe", f"/select,{p}"])
        elif sys.platform == "darwin":
            subprocess.Popen(["open", "-R", p])
        else:
            subprocess.Popen(["xdg-open", os.path.dirname(p)])
