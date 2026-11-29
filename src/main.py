import os
import sys
import traceback

# Ensure project root directory is in sys.path
_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _ROOT not in sys.path:
    sys.path.insert(0, _ROOT)

os.environ.setdefault("QT_LOGGING_RULES", "qt.multimedia.ffmpeg*=false")
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Fusion")

from PyQt6.QtCore import Qt, QUrl
from PyQt6.QtGui import QGuiApplication, QPalette, QColor
from PyQt6.QtMultimedia import QMediaPlayer, QAudioOutput, QMediaDevices
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuick import QQuickItem, QQuickWindow
from PyQt6.QtWidgets import QApplication, QMessageBox

from src.app import AppController
from src.core.config import Config

CRASH_LOG = os.path.join(os.path.expanduser("~"), ".config", "doda-player", "crash.log")

_QT_AV_NAMES = {
    "linux": (["libQt6FFmpegStub-ssl.so.3", "libQt6FFmpegStub-crypto.so.3"],
              "libavutil.so.59"),
    "win32": ([], "avutil-59.dll"),
    "darwin": ([], "libavutil.59.dylib"),
}


def _quiet_qt_ffmpeg():
    """Lower the log level of the FFmpeg bundled with Qt Multimedia.

    Qt ships its own FFmpeg (separate from PyAV's) whose av_log messages
    bypass both PyAV's logging settings and Qt logging categories. In
    particular it emits an AV_LOG_ERROR about CUDA hardware setup or Media
    Foundation Transform encoder probes (av1_mf, hevc_mf).
    We silence anything below FATAL from that copy of FFmpeg.
    """
    try:
        import ctypes
        from PyQt6.QtCore import QLibraryInfo
        paths_to_check = [
            QLibraryInfo.path(QLibraryInfo.LibraryPath.LibrariesPath),
            QLibraryInfo.path(QLibraryInfo.LibraryPath.BinariesPath),
        ]
        stubs, default_avutil = _QT_AV_NAMES.get(sys.platform, ([], "libavutil.so.59"))
        for libdir in paths_to_check:
            if not os.path.exists(libdir):
                continue
            for stub in stubs:
                p = os.path.join(libdir, stub)
                if os.path.exists(p):
                    try:
                        ctypes.CDLL(p, mode=ctypes.RTLD_GLOBAL)
                    except Exception:
                        pass
            # Find any avutil library file (avutil-61.dll, avutil-59.dll, etc.)
            try:
                candidates = [f for f in os.listdir(libdir) if "avutil" in f.lower() and (f.endswith(".dll") or f.endswith(".so") or ".so." in f or f.endswith(".dylib"))]
            except Exception:
                candidates = []
            if not candidates and os.path.exists(os.path.join(libdir, default_avutil)):
                candidates = [default_avutil]
            for avutil_file in candidates:
                p = os.path.join(libdir, avutil_file)
                try:
                    lib = ctypes.CDLL(p, mode=ctypes.RTLD_GLOBAL)
                    lib.av_log_set_level(8)  # AV_LOG_FATAL
                except Exception:
                    pass
    except Exception:
        pass


def _crash_handler(exctype, value, tb):
    msg = "".join(traceback.format_exception(exctype, value, tb))
    try:
        os.makedirs(os.path.dirname(CRASH_LOG), exist_ok=True)
        with open(CRASH_LOG, "w", encoding="utf-8") as f:
            f.write(msg)
    except Exception:
        pass
    try:
        app = QGuiApplication.instance()
        if app:
            mb = QMessageBox()
            mb.setWindowTitle("Doda Media Player - Error")
            mb.setText("An unexpected error occurred.\n\nThe application will now exit.")
            mb.setDetailedText(msg)
            mb.setIcon(QMessageBox.Icon.Critical)
            mb.exec()
    except Exception:
        pass
    sys.__excepthook__(exctype, value, tb)


sys.excepthook = _crash_handler


def main():
    QQuickWindow.setDefaultAlphaBuffer(True)

    try:
        import av
        av.logging.set_level(av.logging.ERROR)
    except Exception:
        pass

    _quiet_qt_ffmpeg()

    app = QApplication(sys.argv)
    app.setApplicationName("Doda Media Player")
    app.setOrganizationName("DodaMedia")
    app.setOrganizationDomain("dodamedia.local")

    from PyQt6.QtGui import QIcon
    _icon_candidates = [
        os.path.join(getattr(sys, "_MEIPASS", ""), "ui", "assets", "logo_header.png"),
        os.path.join(getattr(sys, "_MEIPASS", ""), "ui", "assets", "logo.png"),
        os.path.join(os.path.dirname(__file__), "ui", "assets", "logo_header.png"),
        os.path.join(os.path.dirname(__file__), "..", "build", "installer", "windows", "icon.ico"),
    ]
    for _ic in _icon_candidates:
        if _ic and os.path.isfile(_ic):
            app.setWindowIcon(QIcon(_ic))
            break

    palette = QPalette()
    palette.setColor(QPalette.ColorRole.Window, QColor("#ffffff"))
    palette.setColor(QPalette.ColorRole.WindowText, QColor("#0f172a"))
    palette.setColor(QPalette.ColorRole.Base, QColor("#ffffff"))
    palette.setColor(QPalette.ColorRole.AlternateBase, QColor("#f8fafc"))
    palette.setColor(QPalette.ColorRole.ToolTipBase, QColor("#0f172a"))
    palette.setColor(QPalette.ColorRole.ToolTipText, QColor("#ffffff"))
    palette.setColor(QPalette.ColorRole.Text, QColor("#0f172a"))
    palette.setColor(QPalette.ColorRole.Button, QColor("#f1f5f9"))
    palette.setColor(QPalette.ColorRole.ButtonText, QColor("#0f172a"))
    palette.setColor(QPalette.ColorRole.BrightText, QColor("#dc2626"))
    palette.setColor(QPalette.ColorRole.Link, QColor("#2563eb"))
    palette.setColor(QPalette.ColorRole.Highlight, QColor("#2563eb"))
    palette.setColor(QPalette.ColorRole.HighlightedText, QColor("#ffffff"))
    app.setPalette(palette)

    config_dir = os.path.join(os.path.expanduser("~"), ".config", "doda-player")
    os.makedirs(config_dir, exist_ok=True)

    config = Config()
    controller = AppController(config=config)

    player = QMediaPlayer()
    audio_output = QAudioOutput()

    # Explicitly set the default audio device or restore user-saved choice
    default_dev = QMediaDevices.defaultAudioOutput()
    audio_output.setDevice(default_dev)
    saved_dev = config.get("audio_device")
    if saved_dev:
        for dev in QMediaDevices.audioOutputs():
            if dev.description() == saved_dev:
                audio_output.setDevice(dev)
                break

    player.setAudioOutput(audio_output)
    controller.set_player(player, audio_output)

    engine = QQmlApplicationEngine()

    qml_errors = []
    def _on_qml_warning(warnings):
        for w in warnings:
            msg = w.toString()
            qml_errors.append(msg)
            print(f"[QML Warning] {msg}", file=sys.stderr)

    engine.warnings.connect(_on_qml_warning)

    # Resolve QML directory robustly across dev, frozen onedir (_internal), and frozen onefile (_MEIPASS)
    candidates = []
    if getattr(sys, "frozen", False):
        exe_dir = os.path.dirname(sys.executable)
        if hasattr(sys, "_MEIPASS"):
            candidates.append(os.path.join(sys._MEIPASS, "ui"))
            meipass_qml = os.path.join(sys._MEIPASS, "PyQt6", "Qt6", "qml")
            if os.path.isdir(meipass_qml):
                engine.addImportPath(meipass_qml)
        candidates.append(os.path.join(exe_dir, "_internal", "ui"))
        candidates.append(os.path.join(exe_dir, "ui"))
        qml_sys_import = os.path.join(exe_dir, "_internal", "PyQt6", "Qt6", "qml")
        if os.path.isdir(qml_sys_import):
            engine.addImportPath(qml_sys_import)

    candidates.append(os.path.join(os.path.dirname(__file__), "ui"))
    candidates.append(os.path.join(os.path.dirname(os.path.dirname(__file__)), "src", "ui"))
    candidates.append(os.path.abspath("ui"))

    qml_dir = next((c for c in candidates if os.path.isdir(c)), candidates[0])
    engine.addImportPath(qml_dir)

    engine.rootContext().setContextProperty("app", controller)

    qml_file = os.path.join(qml_dir, "main.qml")
    engine.load(QUrl.fromLocalFile(qml_file))

    if not engine.rootObjects():
        err_details = "\n".join(qml_errors) if qml_errors else f"Could not load '{qml_file}' (exists: {os.path.exists(qml_file)})"
        try:
            with open(CRASH_LOG, "a", encoding="utf-8") as f:
                f.write(f"\n[QML Load Failure]\nSearched path: {qml_file}\nQML Details:\n{err_details}\n")
        except Exception:
            pass
        raise RuntimeError(f"Failed to load QML from '{qml_file}':\n{err_details}")

    window = engine.rootObjects()[0]
    controller.set_window(window)
    window.showMaximized()

    video_item = window.findChild(QQuickItem, "videoOutput")
    if video_item:
        video_sink = video_item.property("videoSink")
        if video_sink:
            player.setVideoSink(video_sink)

    vol = config.get("volume")
    if vol is not None:
        try:
            audio_output.setVolume(float(vol) / 100.0)
        except (ValueError, TypeError):
            audio_output.setVolume(0.5)

    # Auto-play file passed as command line argument (e.g. from Windows file associations)
    if len(sys.argv) > 1:
        initial_file = sys.argv[1].strip('"\'')
        if os.path.isfile(initial_file):
            from PyQt6.QtCore import QTimer
            QTimer.singleShot(300, lambda f=initial_file: controller.openPath(f))

    sys.exit(app.exec())


if __name__ == "__main__":
    main()
