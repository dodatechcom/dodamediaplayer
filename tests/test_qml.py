import os
from PyQt6.QtCore import QUrl
from PyQt6.QtMultimedia import QMediaPlayer, QAudioOutput
from PyQt6.QtQml import QQmlApplicationEngine
from src.app import AppController
from src.core.config import Config


def test_qml_loads(qapp, monkeypatch, tmp_path):
    monkeypatch.setenv("QT_QPA_PLATFORM", "offscreen")
    test_conf = tmp_path / "settings.json"
    monkeypatch.setattr("src.core.config.CONFIG_FILE", str(test_conf))
    monkeypatch.setattr("src.core.config.CONFIG_DIR", str(tmp_path))
    config = Config()
    controller = AppController(config=config)
    player = QMediaPlayer()
    audio = QAudioOutput()
    player.setAudioOutput(audio)
    controller.set_player(player, audio)

    engine = QQmlApplicationEngine()
    qml_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "src", "ui"))
    engine.addImportPath(qml_dir)
    engine.rootContext().setContextProperty("app", controller)

    qml_file = os.path.join(qml_dir, "main.qml")
    engine.load(QUrl.fromLocalFile(qml_file))

    assert len(engine.rootObjects()) > 0
    window = engine.rootObjects()[0]
    assert window is not None

    # Test language change dynamically
    controller.setLanguage("es")
    qapp.processEvents()
    assert controller.currentLanguage == "es"
    assert controller.translations["file"] == "Archivo"

    controller.setLanguage("hi")
    qapp.processEvents()
    assert controller.currentLanguage == "hi"
    assert controller.translations["file"] == "फ़ाइल"

    # Test update checker bindings and toggle
    assert controller.autoCheckUpdates is True
    controller.setAutoCheckUpdates(False)
    qapp.processEvents()
    assert controller.autoCheckUpdates is False
    assert controller.updateStatus in ["idle", "checking", "up_to_date", "available", "error"]
    assert controller.appVersion == "2.0.2"

