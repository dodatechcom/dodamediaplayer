import os
import pytest
from src.core.config import Config, DEFAULTS
from src.core.playlist import Playlist
from src.core.subtitles import _parse_srt_timecode, _parse_ass_timecode, _parse_srt, _parse_ass
from src.core.visualizer import AudioVisualizer


def test_config_defaults(tmp_path, monkeypatch):
    test_conf = tmp_path / "settings.json"
    monkeypatch.setattr("src.core.config.CONFIG_FILE", str(test_conf))
    monkeypatch.setattr("src.core.config.CONFIG_DIR", str(tmp_path))

    cfg = Config()
    assert cfg.get("volume") == 50
    assert cfg.get("theme") == "dark"
    assert cfg.get("recent_files") == []

    cfg.set("volume", 80)
    assert cfg.get("volume") == 80

    cfg.add_recent_file("/path/to/video1.mp4")
    assert "/path/to/video1.mp4" in cfg.get("recent_files")


def test_config_robustness(tmp_path, monkeypatch):
    test_conf = tmp_path / "settings.json"
    monkeypatch.setattr("src.core.config.CONFIG_FILE", str(test_conf))
    monkeypatch.setattr("src.core.config.CONFIG_DIR", str(tmp_path))

    # Test non-dict JSON (BUG-CFG-02)
    test_conf.write_text("[1, 2, 3]", encoding="utf-8")
    cfg = Config()
    assert cfg.get("volume") == 50

    # Test int/float geometry restoration (BUG-CFG-03)
    cfg.set("window_x", 120.0)
    assert cfg.get("window_x", -1) == 120.0

    # Test deepcopy isolation across instances (BUG-CFG-01)
    cfg.add_recent_file("/file/a.mp4")
    cfg2 = Config()
    assert cfg2.get("recent_files") == ["/file/a.mp4"]
    # Check module defaults wasn't contaminated
    assert DEFAULTS["recent_files"] == []


def test_playlist(qapp):
    pl = Playlist()
    assert len(pl.items) == 0
    assert pl.currentIndex == -1

    pl.add("track1.mp3")
    pl.add("track2.mp3")
    pl.add("track3.mp3")

    assert len(pl.items) == 3
    assert pl.currentIndex == 0

    assert pl.nextIndex() == 1

    pl.repeatMode = Playlist.ITEM_ONE
    assert pl.nextIndex() == 0

    pl.repeatMode = Playlist.ITEM_NONE
    pl.moveItem(0, 2)
    assert pl.items == ["track2.mp3", "track3.mp3", "track1.mp3"]

    pl.remove(0)
    assert pl.items == ["track3.mp3", "track1.mp3"]

    pl.clear()
    assert len(pl.items) == 0
    assert pl.currentIndex == -1


def test_subtitles_timecode_parsing():
    assert _parse_srt_timecode("00:01:23,456") == (1 * 60 + 23) * 1000 + 456
    assert _parse_srt_timecode("01:00:00.000") == 3600000

    assert _parse_ass_timecode("0:01:23.45") == (1 * 60 + 23) * 1000 + 450


def test_i18n():
    from src.core.i18n import I18nManager, LANGUAGES
    assert len(LANGUAGES) >= 90
    i18n = I18nManager("en")
    assert i18n.current_lang == "en"
    assert i18n.translate("file") == "File"

    i18n.current_lang = "es"
    assert i18n.translate("file") == "Archivo"

    i18n.current_lang = "hi"
    assert i18n.translate("file") == "फ़ाइल"

    # Fallback to English for unmapped keys
    assert i18n.translate("unknown_key_xyz") == "unknown_key_xyz"


def test_srt_parsing(tmp_path):
    srt_file = tmp_path / "test.srt"
    srt_file.write_text(
        "1\n00:00:01,000 --> 00:00:04,000\nHello World\n\n2\n00:00:05,500 --> 00:00:08,000\nSecond Line\n",
        encoding="utf-8"
    )
    cues = _parse_srt(str(srt_file))
    assert len(cues) == 2
    assert cues[0]["start_ms"] == 1000
    assert cues[0]["end_ms"] == 4000
    assert cues[0]["text"] == "Hello World"
    assert cues[1]["start_ms"] == 5500
    assert cues[1]["end_ms"] == 8000
    assert cues[1]["text"] == "Second Line"


def test_ass_parsing(tmp_path):
    # Tests a real ASS file with [V4+ Styles] section before [Events]
    ass_file = tmp_path / "test.ass"
    ass_content = (
        "[Script Info]\n"
        "Title: Test Subtitle\n\n"
        "[V4+ Styles]\n"
        "Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour\n"
        "Style: Default,Arial,20,&H00FFFFFF,&H000000FF\n\n"
        "[Events]\n"
        "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
        "Dialogue: 0,0:00:01.00,0:00:03.00,Default,,0,0,0,,Hello ASS\n"
    )
    ass_file.write_text(ass_content, encoding="utf-8")
    cues = _parse_ass(str(ass_file))
    assert len(cues) == 1
    assert cues[0]["start_ms"] == 1000
    assert cues[0]["end_ms"] == 3000
    assert cues[0]["text"] == "Hello ASS"


def test_visualizer():
    vis = AudioVisualizer()
    assert not vis.active
    assert vis.get_spectrum(100.0) == [0.0] * 32
    vis.clear()


def test_i18n_extended():
    from src.core.i18n import LANGUAGES, TRANSLATIONS, DEFAULT_STRINGS, get_translation, get_translations
    assert len(LANGUAGES) == 95
    assert len(TRANSLATIONS) == 95

    # English default
    assert get_translation("en", "file") == "File"
    assert get_translation("en", "non_existent_key") == "non_existent_key"

    # Spanish translation
    es_trans = get_translations("es")
    assert es_trans["file"] == "Archivo"
    assert es_trans["settings"] == "Configuración"

    # Hindi translation
    hi_trans = get_translations("hi")
    assert hi_trans["file"] == "फ़ाइल"
    assert hi_trans["settings"] == "सेटिंग्स"


def test_playlist_set_current_index(qapp):
    pl = Playlist()
    pl.add("track1.mp3")
    pl.add("track2.mp3")
    assert pl.currentIndex == 0

    emitted = []
    pl.currentIndexChanged.connect(emitted.append)

    pl.setCurrentIndex(1)
    assert pl.currentIndex == 1
    assert emitted == [1]

    # Out of bounds sets to -1
    pl.setCurrentIndex(99)
    assert pl.currentIndex == -1
    assert emitted == [1, -1]

    # Property setter works
    pl.currentIndex = 0
    assert pl.currentIndex == 0
    assert emitted == [1, -1, 0]


def test_app_close_media_and_stats(qapp, tmp_path, monkeypatch):
    from src.app import AppController
    test_conf = tmp_path / "settings.json"
    monkeypatch.setattr("src.core.config.CONFIG_FILE", str(test_conf))
    monkeypatch.setattr("src.core.config.CONFIG_DIR", str(tmp_path))

    cfg = Config()
    app = AppController(config=cfg)

    # Calling closeMedia should cleanly emit signals without AttributeError
    app.closeMedia()
    assert app.currentTitle == ""

    # Test statsData robustness with corrupted config
    app.setStatsEnabled(True)
    cfg.set("stats_data", {"total_ms": "invalid", "daily": None, "files": "not_a_dict"})
    stats = app.statsData
    assert stats["total_ms"] == 0
    assert stats["today_ms"] == 0
    assert stats["top_files"] == []


