import sys
import pytest
from src.core.associations import (
    SUPPORTED_FORMATS,
    get_format_status_list,
    apply_associations,
    is_ext_associated,
    get_launch_command,
    get_icon_path,
)
from src.core.config import Config


def test_supported_formats_structure():
    assert len(SUPPORTED_FORMATS) >= 150
    exts = [f["ext"] for f in SUPPORTED_FORMATS]
    assert "mp4" in exts
    assert "mp3" in exts
    assert "mkv" in exts
    assert "flac" in exts
    assert "m3u" in exts
    assert "vob" in exts
    assert "m2ts" in exts
    assert "ape" in exts
    assert "dsf" in exts
    assert "lrc" in exts
    assert "iso" in exts
    assert "bik" in exts
    assert "xspf" in exts
    assert "srt" in exts
    assert "ass" in exts

    categories = {f["category"] for f in SUPPORTED_FORMATS}
    assert "Video" in categories
    assert "Audio" in categories
    assert "Playlist" in categories
    assert "Subtitle" in categories


def test_get_launch_command_and_icon():
    cmd = get_launch_command()
    assert "%1" in cmd
    icon = get_icon_path()
    assert len(icon) > 0


def test_get_format_status_list():
    config = Config()
    items = get_format_status_list(config=config)
    assert len(items) == len(SUPPORTED_FORMATS)
    for it in items:
        assert "ext" in it
        assert "name" in it
        assert "category" in it
        assert "associated" in it


def test_apply_associations_in_memory():
    config = Config()
    selected = ["mp4", "mp3", "mkv"]
    success, msg = apply_associations(selected, config=config)
    assert success is True
    assert "3 formats" in msg
    assert is_ext_associated("mp4", config=config) is True
    assert is_ext_associated("mp3", config=config) is True
    assert is_ext_associated("mkv", config=config) is True
    assert is_ext_associated("avi", config=config) is False

    # Clear
    success, msg = apply_associations([], config=config)
    assert success is True
    assert is_ext_associated("mp4", config=config) is False
