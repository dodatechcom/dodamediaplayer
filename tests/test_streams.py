from src.core.streams import StreamManager, is_direct_stream, CURATED_IPTV, CURATED_RADIO
from src.core.config import Config
from src.app import AppController


def test_is_direct_stream():
    assert is_direct_stream("https://example.com/live/stream.m3u8") is True
    assert is_direct_stream("http://ice1.somafm.com/groovesalad-128-mp3") is True
    assert is_direct_stream("https://stream.radioparadise.com/aac-320") is True
    assert is_direct_stream("https://www.youtube.com/watch?v=dQw4w9WgXcQ") is False
    assert is_direct_stream("https://vimeo.com/123456") is False
    assert is_direct_stream("") is False


def test_stream_manager_defaults(tmp_path, monkeypatch):
    test_conf = tmp_path / "settings.json"
    monkeypatch.setattr("src.core.config.CONFIG_FILE", str(test_conf))
    monkeypatch.setattr("src.core.config.CONFIG_DIR", str(tmp_path))

    cfg = Config()
    sm = StreamManager(config=cfg)

    assert len(sm.radioStations) >= len(CURATED_RADIO)
    assert len(sm.iptvChannels) == len(CURATED_IPTV)
    assert len(sm.favorites) > 0


def test_stream_favorites(tmp_path, monkeypatch):
    test_conf = tmp_path / "settings.json"
    monkeypatch.setattr("src.core.config.CONFIG_FILE", str(test_conf))
    monkeypatch.setattr("src.core.config.CONFIG_DIR", str(tmp_path))

    cfg = Config()
    sm = StreamManager(config=cfg)

    test_url = "https://custom.stream/radio.mp3"
    assert sm.isFavorite(test_url) is False
    assert test_url not in sm.favoriteUrls

    # Test 4-arg overload with category
    sm.toggleFavorite("Test Station", test_url, "radio", "Indie Rock")
    assert sm.isFavorite(test_url) is True
    assert test_url in sm.favoriteUrls
    fav_item = [f for f in sm.favorites if f.get("url") == test_url][0]
    assert fav_item["category"] == "Indie Rock"

    # Calling toggle again removes it (testing 2-arg overload)
    sm.toggleFavorite("Test Station", test_url)
    assert sm.isFavorite(test_url) is False
    assert test_url not in sm.favoriteUrls

    # Test None/null safety (BUG-STREAM-03)
    assert sm.isFavorite(None) is False
    assert sm.isFavorite("") is False
    sm.toggleFavorite("None Test", None)
    sm.toggleFavorite("Empty Test", "")


def test_filter_iptv(tmp_path, monkeypatch):
    test_conf = tmp_path / "settings.json"
    monkeypatch.setattr("src.core.config.CONFIG_FILE", str(test_conf))
    monkeypatch.setattr("src.core.config.CONFIG_DIR", str(tmp_path))
    cfg = Config()
    sm = StreamManager(config=cfg)

    sm.filterIptvCategory("News")
    for ch in sm.iptvChannels:
        assert "news" in ch["category"].lower()

    sm.filterIptvCategory("All")
    assert len(sm.iptvChannels) == len(CURATED_IPTV)


def test_app_controller_streams_integration(qapp, tmp_path, monkeypatch):
    test_conf = tmp_path / "settings.json"
    monkeypatch.setattr("src.core.config.CONFIG_FILE", str(test_conf))
    monkeypatch.setattr("src.core.config.CONFIG_DIR", str(tmp_path))

    cfg = Config()
    app = AppController(config=cfg)

    assert hasattr(app, "streams")
    assert len(app.streams.radioStations) > 0

    # Test adding stream to playlist
    app.addStreamToPlaylist("https://stream.com/test.mp3", "Test Track")
    assert "https://stream.com/test.mp3" in app.playlist.items
