import os
import time
from src.core.recorder import StreamRecorder, sanitize_filename, get_default_record_dir


def test_sanitize_filename():
    assert sanitize_filename("SomaFM: Groove Salad / 128k") == "SomaFM__Groove_Salad___128k"
    assert sanitize_filename("Normal Station") == "Normal_Station"
    assert sanitize_filename('Evil:*?"<>|Name') == "Evil_______Name"
    assert sanitize_filename("") == "recording"


def test_get_default_record_dir(tmp_path, monkeypatch):
    monkeypatch.setenv("USERPROFILE", str(tmp_path))
    monkeypatch.setenv("HOME", str(tmp_path))
    dir_path = get_default_record_dir(is_video=False)
    assert os.path.isdir(dir_path)
    assert "DodaRecordings" in dir_path


def test_recorder_start_stop(qapp, tmp_path, monkeypatch):
    # Set recording dir to tmp_path
    monkeypatch.setattr("src.core.recorder.get_default_record_dir", lambda is_video=False: str(tmp_path))

    rec = StreamRecorder()
    assert rec.isRecording is False
    assert rec.durationSeconds == 0
    assert rec.durationFormatted == "00:00"

    # Start recording a simulated or live stream
    test_url = "http://ice1.somafm.com/groovesalad-128-mp3"
    rec.startRecording(test_url, "Test Station", is_video=False)

    assert rec.isRecording is True
    assert rec.filePath.endswith(".mp3")
    assert "Test_Station" in rec.fileName

    # Allow it to capture for 1.5 seconds
    time.sleep(1.5)
    rec._on_timer_tick()
    assert rec.durationSeconds >= 1

    # Stop recording
    finished_called = []
    rec.recordingFinished.connect(lambda path, name: finished_called.append((path, name)))
    rec.stopRecording()

    assert rec.isRecording is False


def test_recorder_empty_url(qapp, tmp_path, monkeypatch):
    monkeypatch.setattr("src.core.recorder.get_default_record_dir", lambda is_video=False: str(tmp_path))
    rec = StreamRecorder()

    errors = []
    rec.recordingError.connect(errors.append)
    rec.startRecording("", "Empty")

    assert rec.isRecording is False
    assert len(errors) == 1
