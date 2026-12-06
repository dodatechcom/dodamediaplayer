import copy
import json
import logging
import os
import socket
import threading
import urllib.parse
import urllib.request
from typing import Optional

from PyQt6.QtCore import QObject, pyqtProperty, pyqtSignal, pyqtSlot

logger = logging.getLogger(__name__)

# Direct media stream extensions that do not need yt-dlp resolution
DIRECT_STREAM_EXTENSIONS = (
    ".m3u8", ".mp3", ".aac", ".ogg", ".flac", ".wav",
    ".m4a", ".mp4", ".mkv", ".ts", ".opus", ".pls",
    "-mp3", "-aac", "-ogg"
)

DIRECT_STREAM_KEYWORDS = (
    "icecast", "somafm.com", "laut.fm", "/live.aac", "/live.mp3", "radioparadise.com",
    "musicradio.com", "nrjaudio.fm", "bbci.co.uk", "akamaized.net", "skyrock.net",
    "ntslive.net", "srg-ssr.ch"
)


def is_direct_stream(url: str) -> bool:
    """Check if a URL points directly to an audio/video stream."""
    if not url or not url.startswith("http"):
        return False
    clean = url.split("?")[0].lower()
    if any(clean.endswith(ext) for ext in DIRECT_STREAM_EXTENSIONS):
        return True
    if any(k in clean for k in DIRECT_STREAM_KEYWORDS):
        return True
    return False

CURATED_IPTV = [
    {
        "id": "nasa-tv-public",
        "name": "NASA TV Public",
        "category": "Science & Space",
        "country": "USA",
        "quality": "1080p HD",
        "url": "https://ntv1.akamaized.net/hls/live/2014075/NASA-NTV1-HLS/master.m3u8",
        "description": "Live coverage of rocket launches, spacewalks, and ISS views.",
    },
    {
        "id": "nasa-tv-media",
        "name": "NASA TV Media",
        "category": "Science & Space",
        "country": "USA",
        "quality": "1080p HD",
        "url": "https://ntv2.akamaized.net/hls/live/2014076/NASA-NTV2-HLS/master.m3u8",
        "description": "Raw mission feeds, press conferences, and space operations.",
    },
    {
        "id": "dw-news-en",
        "name": "DW News (English)",
        "category": "News",
        "country": "Germany",
        "quality": "720p HD",
        "url": "https://dwamdstream102.akamaized.net/hls/live/2015525/dwstream102/index.m3u8",
        "description": "24/7 global news and in-depth international reports from Deutsche Welle.",
    },
    {
        "id": "bloomberg-quicktake",
        "name": "Bloomberg Quicktake",
        "category": "News",
        "country": "USA",
        "quality": "1080p HD",
        "url": "https://bloomberg.com/media-manifest/streams/us.m3u8",
        "description": "Global business, financial markets, and breaking tech news.",
    },
    {
        "id": "redbull-tv",
        "name": "Red Bull TV",
        "category": "Sports & Action",
        "country": "Austria",
        "quality": "1080p HD",
        "url": "https://rbmn-live.akamaized.net/hls/live/590964/BoRB-AT/master.m3u8",
        "description": "Extreme sports, live action, documentary films, and music festivals.",
    },
    {
        "id": "wildearth",
        "name": "WildEarth Live Safaris",
        "category": "Documentary & Nature",
        "country": "South Africa",
        "quality": "720p HD",
        "url": "https://cdn-wildearth.tulix.tv/wildearth/wildearth.m3u8",
        "description": "LIVE safari drives from the African wilderness with expert rangers.",
    },
]

CURATED_RADIO = [
    {
        "id": "hit-fm",
        "name": "Hit FM",
        "genre": "Pop",
        "country": "France",
        "bitrate": "128 kbps",
        "logo": "assets/radio_hitfm.png",
        "url": "https://stream.laut.fm/hitfm",
        "tags": "pop, top40, hits, france",
    },
    {
        "id": "radio-melody",
        "name": "Radio Melody",
        "genre": "Pop",
        "country": "France",
        "bitrate": "128 kbps",
        "logo": "assets/radio_melody.png",
        "url": "https://stream.laut.fm/melody",
        "tags": "pop, melody, french, chanson",
    },
    {
        "id": "bbc-radio-1",
        "name": "BBC Radio 1",
        "genre": "Pop",
        "country": "UK",
        "bitrate": "128 kbps",
        "logo": "assets/radio_bbc.png",
        "url": "http://as-hls-ww-live.akamaized.net/pool_01505109/live/ww/bbc_radio_one/bbc_radio_one.isml/bbc_radio_one-audio%3d128000.norewind.m3u8",
        "tags": "pop, hits, bbc, uk",
    },
    {
        "id": "radio-sunshine",
        "name": "Radio Sunshine",
        "genre": "Pop",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/radio_sunshine.png",
        "url": "https://stream.laut.fm/sunshine",
        "tags": "pop, sunshine, hits, usa",
    },
    {
        "id": "nrj-france",
        "name": "NRJ",
        "genre": "Pop",
        "country": "France",
        "bitrate": "128 kbps",
        "logo": "assets/radio_pop.png",
        "url": "https://scdn.nrjaudio.fm/adwz2/fr/30001/mp3_128.mp3",
        "tags": "pop, nrj, hits, france",
    },
    {
        "id": "radio-swiss-pop",
        "name": "Radio Swiss Pop",
        "genre": "Pop",
        "country": "Switzerland",
        "bitrate": "128 kbps",
        "logo": "assets/album_pop.png",
        "url": "http://stream.srg-ssr.ch/m/rsp/mp3_128",
        "tags": "pop, swiss, hits, europe",
    },
    {
        "id": "pop-radio",
        "name": "Pop Radio",
        "genre": "Pop",
        "country": "International",
        "bitrate": "128 kbps",
        "logo": "assets/radio_pop.png",
        "url": "https://ice1.somafm.com/poptron-128-mp3",
        "tags": "pop, dance, electro, hits",
    },
    {
        "id": "rock-radio",
        "name": "Rock Radio",
        "genre": "Rock",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/radio_rock.png",
        "url": "https://ice1.somafm.com/indiepop-128-mp3",
        "tags": "rock, guitar, modern, usa",
    },
    {
        "id": "jazz-radio",
        "name": "Jazz Radio",
        "genre": "Jazz",
        "country": "France",
        "bitrate": "128 kbps",
        "logo": "assets/radio_jazz.png",
        "url": "https://stream.laut.fm/jazz",
        "tags": "jazz, saxophone, smooth, blues",
    },
    {
        "id": "radio-swiss-jazz",
        "name": "Radio Swiss Jazz",
        "genre": "Jazz",
        "country": "Switzerland",
        "bitrate": "128 kbps",
        "logo": "assets/radio_jazz.png",
        "url": "http://stream.srg-ssr.ch/m/rsj/mp3_128",
        "tags": "jazz, swiss, smooth, blues",
    },
    {
        "id": "tsf-jazz",
        "name": "TSF Jazz Paris",
        "genre": "Jazz",
        "country": "France",
        "bitrate": "128 kbps",
        "logo": "assets/radio_jazz.png",
        "url": "http://tsfjazz.ice.infomaniak.ch/tsfjazz-high.mp3",
        "tags": "jazz, paris, france, swing",
    },
    {
        "id": "classic-fm",
        "name": "Classic FM",
        "genre": "Classical",
        "country": "UK",
        "bitrate": "128 kbps",
        "logo": "assets/radio_classic.png",
        "url": "https://media-ice.musicradio.com/ClassicFMMP3",
        "tags": "classical, orchestra, piano, violin, uk",
    },
    {
        "id": "radio-swiss-classic",
        "name": "Radio Swiss Classic",
        "genre": "Classical",
        "country": "Switzerland",
        "bitrate": "128 kbps",
        "logo": "assets/radio_classic.png",
        "url": "http://stream.srg-ssr.ch/m/rsc_de/mp3_128",
        "tags": "classical, orchestra, symphony, swiss",
    },
    {
        "id": "france-info",
        "name": "France Info",
        "genre": "News",
        "country": "France",
        "bitrate": "128 kbps",
        "logo": "assets/album_good_vibes.png",
        "url": "http://icecast.radiofrance.fr/franceinfo-midfi.mp3",
        "tags": "news, france, actualite, information",
    },
    {
        "id": "bbc-world-service",
        "name": "BBC World Service",
        "genre": "News",
        "country": "UK",
        "bitrate": "128 kbps",
        "logo": "assets/radio_bbc.png",
        "url": "http://stream.live.vc.bbcmedia.co.uk/bbc_world_service",
        "tags": "news, bbc, world, uk, talk",
    },
    {
        "id": "somafm-groovesalad",
        "name": "SomaFM: Groove Salad",
        "genre": "Ambient / Chillout",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "http://ice1.somafm.com/groovesalad-128-mp3",
        "tags": "ambient, chillout, downtempo",
    },
    {
        "id": "somafm-dronezone",
        "name": "SomaFM: Drone Zone",
        "genre": "Deep Ambient",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "http://ice1.somafm.com/dronezone-128-mp3",
        "tags": "ambient, space, drone",
    },
    {
        "id": "somafm-defcon",
        "name": "SomaFM: DEF CON Radio",
        "genre": "Hacker / Chillout",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "http://ice1.somafm.com/defcon-128-mp3",
        "tags": "electronic, chill, defcon",
    },
    {
        "id": "somafm-indiepop",
        "name": "SomaFM: Indie Pop Rocks!",
        "genre": "Indie Rock",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "http://ice1.somafm.com/indiepop-128-mp3",
        "tags": "indie, alternative, rock",
    },
    {
        "id": "lofi-stream",
        "name": "Lofi Chill Beats",
        "genre": "Lo-Fi Hip Hop",
        "country": "Germany",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://stream.laut.fm/lofi",
        "tags": "lofi, study, chillhop, relax",
    },
    {
        "id": "nightwave-plaza",
        "name": "Nightwave Plaza",
        "genre": "Vaporwave / Future Funk",
        "country": "International",
        "bitrate": "192 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://radio.plaza.one/mp3",
        "tags": "vaporwave, synthwave, aesthetic",
    },
    {
        "id": "radio-paradise-main",
        "name": "Radio Paradise (Main Mix)",
        "genre": "Eclectic Rock",
        "country": "USA",
        "bitrate": "320 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://stream.radioparadise.com/aac-320",
        "tags": "rock, eclectic, indie, mellow",
    },
    {
        "id": "radio-paradise-mellow",
        "name": "Radio Paradise (Mellow Mix)",
        "genre": "Chill & Mellow",
        "country": "USA",
        "bitrate": "320 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://stream.radioparadise.com/mellow-320",
        "tags": "acoustic, ambient, quiet",
    },
    {
        "id": "bbc-world-service-https",
        "name": "BBC World Service (Secure)",
        "genre": "News & Talk",
        "country": "UK",
        "bitrate": "128 kbps",
        "logo": "assets/radio_bbc.png",
        "url": "https://stream.live.vc.bbcmedia.co.uk/bbc_world_service",
        "tags": "news, talk, current affairs",
    },
    {
        "id": "classic-vinyl-hd",
        "name": "Classic Vinyl HD",
        "genre": "Classic Rock",
        "country": "USA",
        "bitrate": "192 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://icecast.walmradio.com:8443/classic",
        "tags": "classic rock, 70s, 80s",
    },
    {
        "id": "smooth-jazz",
        "name": "101 Smooth Jazz",
        "genre": "Jazz",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "http://jking.cdnstream1.com/b22139_128mp3",
        "tags": "jazz, smooth jazz, saxophone",
    },
    {
        "id": "somafm-space-station",
        "name": "SomaFM Space Station",
        "genre": "Ambient / Space",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://ice1.somafm.com/spacestation-128-mp3",
        "tags": "ambient, space, electronic, chillout",
    },
    {
        "id": "somafm-lush",
        "name": "SomaFM Lush",
        "genre": "Chill / Vocal",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://ice1.somafm.com/lush-128-mp3",
        "tags": "chill, vocal, ambient, electronic",
    },
    {
        "id": "somafm-beat-blender",
        "name": "SomaFM Beat Blender",
        "genre": "Electronic / Downtempo",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_edm.png",
        "url": "https://ice1.somafm.com/beatblender-128-mp3",
        "tags": "electronic, house, downtempo, chill",
    },
    {
        "id": "somafm-secret-agent",
        "name": "SomaFM Secret Agent",
        "genre": "Lounge / Spy Jazz",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_jazz.png",
        "url": "https://ice1.somafm.com/secretagent-128-mp3",
        "tags": "lounge, jazz, downtempo, retro",
    },
    {
        "id": "somafm-folk-forward",
        "name": "SomaFM Folk Forward",
        "genre": "Folk / Indie",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_country.png",
        "url": "https://ice1.somafm.com/folkfwd-128-mp3",
        "tags": "folk, indie, acoustic, americana",
    },
    {
        "id": "somafm-boot-liquor",
        "name": "SomaFM Boot Liquor",
        "genre": "Country / Americana",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_country.png",
        "url": "https://ice1.somafm.com/bootliquor-128-mp3",
        "tags": "country, americana, roots, rock",
    },
    {
        "id": "somafm-underground-80s",
        "name": "SomaFM Underground 80s",
        "genre": "80s / Synthpop",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_pop.png",
        "url": "https://ice1.somafm.com/u80s-128-mp3",
        "tags": "80s, synthpop, new wave, retro",
    },
    {
        "id": "somafm-sonic-universe",
        "name": "SomaFM Sonic Universe",
        "genre": "Jazz / Fusion",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_jazz.png",
        "url": "https://ice1.somafm.com/sonicuniverse-128-mp3",
        "tags": "jazz, avant-garde, fusion",
    },
    {
        "id": "somafm-metal-detector",
        "name": "SomaFM Metal Detector",
        "genre": "Rock / Metal",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_rock.png",
        "url": "https://ice1.somafm.com/metal-128-mp3",
        "tags": "rock, metal, heavy",
    },
    {
        "id": "radio-paradise-rock",
        "name": "Radio Paradise (Rock Mix)",
        "genre": "Rock",
        "country": "USA",
        "bitrate": "320 kbps",
        "logo": "assets/album_rock.png",
        "url": "https://stream.radioparadise.com/rock-320",
        "tags": "rock, classic rock, indie rock",
    },
    {
        "id": "radio-paradise-global",
        "name": "Radio Paradise (Global Mix)",
        "genre": "World / Eclectic",
        "country": "USA",
        "bitrate": "320 kbps",
        "logo": "assets/album_good_vibes.png",
        "url": "https://stream.radioparadise.com/global-320",
        "tags": "world, eclectic, global",
    },
    {
        "id": "radio-swiss-jazz",
        "name": "Radio Swiss Jazz",
        "genre": "Jazz",
        "country": "Switzerland",
        "bitrate": "128 kbps",
        "logo": "assets/album_jazz.png",
        "url": "https://stream.srg-ssr.ch/m/rsj/mp3_128",
        "tags": "jazz, swing, blues, switzerland",
    },
    {
        "id": "radio-swiss-classic",
        "name": "Radio Swiss Classic",
        "genre": "Classical",
        "country": "Switzerland",
        "bitrate": "128 kbps",
        "logo": "assets/album_classical.png",
        "url": "https://stream.srg-ssr.ch/m/rsc_de/mp3_128",
        "tags": "classical, symphony, piano, switzerland",
    },
    {
        "id": "bbc-radio-2",
        "name": "BBC Radio 2",
        "genre": "Pop / Adult",
        "country": "UK",
        "bitrate": "128 kbps",
        "logo": "assets/radio_bbc.png",
        "url": "http://as-hls-ww-live.akamaized.net/pool_01505109/live/ww/bbc_radio_two/bbc_radio_two.isml/bbc_radio_two-audio%3d128000.norewind.m3u8",
        "tags": "pop, classics, bbc, uk",
    },
    {
        "id": "bbc-radio-6",
        "name": "BBC Radio 6 Music",
        "genre": "Indie / Alternative",
        "country": "UK",
        "bitrate": "128 kbps",
        "logo": "assets/radio_bbc.png",
        "url": "http://as-hls-ww-live.akamaized.net/pool_01505109/live/ww/bbc_6music/bbc_6music.isml/bbc_6music-audio%3d128000.norewind.m3u8",
        "tags": "indie, alternative, rock, bbc, uk",
    },
    {
        "id": "npr-news-live",
        "name": "NPR Program Stream",
        "genre": "News & Talk",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_good_vibes.png",
        "url": "https://npr-ice.streamguys1.com/live.mp3",
        "tags": "news, talk, usa, npr",
    },
    {
        "id": "kusc-classical",
        "name": "Classical KUSC",
        "genre": "Classical",
        "country": "USA",
        "bitrate": "128 kbps",
        "logo": "assets/album_classical.png",
        "url": "https://playerservices.streamtheworld.com/api/livestream-redirect/KUSCMP128.mp3",
        "tags": "classical, orchestra, opera, usa",
    },
    {
        "id": "laut-fm-90s",
        "name": "90s Eurodance & Hits",
        "genre": "90s / Pop",
        "country": "Germany",
        "bitrate": "128 kbps",
        "logo": "assets/album_pop.png",
        "url": "https://stream.laut.fm/90er",
        "tags": "90s, pop, dance, retro",
    },
    {
        "id": "laut-fm-trance",
        "name": "Trance & EDM Club",
        "genre": "Electronic / Trance",
        "country": "Germany",
        "bitrate": "128 kbps",
        "logo": "assets/album_edm.png",
        "url": "https://stream.laut.fm/trance",
        "tags": "trance, edm, electronic, club",
    },
    {
        "id": "laut-fm-hiphop",
        "name": "Hip-Hop & Rap Beats",
        "genre": "Hip-Hop",
        "country": "Germany",
        "bitrate": "128 kbps",
        "logo": "assets/album_edm.png",
        "url": "https://stream.laut.fm/hiphop",
        "tags": "hiphop, rap, urban, beats",
    },
    {
        "id": "laut-fm-bollywood",
        "name": "Bollywood Hindi Hits",
        "genre": "Bollywood / Hindi",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_pop.png",
        "url": "https://stream.laut.fm/bollywood",
        "tags": "bollywood, hindi, india, pop",
    },
    {
        "id": "radio-namkin-hindi",
        "name": "Radio Namkin (Hindi)",
        "genre": "Bollywood / Hindi",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_pop.png",
        "url": "https://stream.zeno.fm/4mbfcn42n18uv",
        "tags": "hindi, bollywood, india, desi",
    },
    {
        "id": "laut-fm-blues",
        "name": "Blues & Soul Station",
        "genre": "Blues",
        "country": "Germany",
        "bitrate": "128 kbps",
        "logo": "assets/album_blues.png",
        "url": "https://stream.laut.fm/blues",
        "tags": "blues, soul, guitar",
    },
    {
        "id": "laut-fm-ambient",
        "name": "Ambient & Meditation",
        "genre": "Ambient / Chill",
        "country": "Germany",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://stream.laut.fm/ambient",
        "tags": "ambient, meditation, sleep, relax",
    },
    # ─── Indian Radio Stations (Hindi, Bollywood, AIR, Regional & Devotional) ─
    {
        "id": "in-hits-of-bollywood",
        "name": "Hits Of Bollywood",
        "genre": "Bollywood / Hindi",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_pop.png",
        "url": "https://stream.zeno.fm/8ty8szwpwfeuv",
        "tags": "bollywood, hindi, desi, hits, india",
    },
    {
        "id": "in-bollywood-gaane-purane",
        "name": "Bollywood Gaane Purane",
        "genre": "Retro Bollywood",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_good_vibes.png",
        "url": "https://stream.zeno.fm/6n6ewddtad0uv",
        "tags": "bollywood, retro, oldies, hindi, classics",
    },
    {
        "id": "in-hindi-gold-radio",
        "name": "Hindi Gold Radio",
        "genre": "Retro Bollywood",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_good_vibes.png",
        "url": "https://azuracast.vibesounds.in:8010/radio.mp3",
        "tags": "hindi, gold, retro, bollywood, classics",
    },
    {
        "id": "in-big-927-fm",
        "name": "BIG 92.7 FM",
        "genre": "Bollywood / Pop",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/radio_hitfm.png",
        "url": "https://stream.zeno.fm/dbstwo3dvhhtv",
        "tags": "big fm, bollywood, hindi, pop, india",
    },
    {
        "id": "in-air-vividh-bharati",
        "name": "AIR Vividh Bharati",
        "genre": "Bollywood / Classics",
        "country": "India",
        "bitrate": "64 kbps",
        "logo": "assets/album_good_vibes.png",
        "url": "https://airhlspush.pc.cdn.bitgravity.com/httppush/hlspbaudio011/hlspbaudio011_Auto.m3u8",
        "tags": "all india radio, vividh bharati, hindi, classics",
    },
    {
        "id": "in-air-fm-gold-delhi",
        "name": "AIR FM Gold Delhi",
        "genre": "News / Music",
        "country": "India",
        "bitrate": "64 kbps",
        "logo": "assets/radio_bbc.png",
        "url": "https://airhlspush.pc.cdn.bitgravity.com/httppush/hlspbaudio005/hlspbaudio00564kbps.m3u8",
        "tags": "all india radio, fm gold, delhi, news, hindi",
    },
    {
        "id": "in-air-news-24x7",
        "name": "All India Radio News 24x7",
        "genre": "News / Talk",
        "country": "India",
        "bitrate": "32 kbps",
        "logo": "assets/radio_bbc.png",
        "url": "https://airhlspush.pc.cdn.bitgravity.com/httppush/hlspbaudio002/hlspbaudio002_Auto.m3u8",
        "tags": "all india radio, news, india, talk",
    },
    {
        "id": "in-aaj-tak-news",
        "name": "Aaj Tak News Radio",
        "genre": "News / Hindi",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/radio_bbc.png",
        "url": "https://feeds.intoday.in/aajtak/api/master.m3u8",
        "tags": "aaj tak, hindi news, india, live",
    },
    {
        "id": "in-radio-hungama-dil-se",
        "name": "Radio Hungama Bollywood Dil Se",
        "genre": "Bollywood / Romantic",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://stream.zeno.fm/143d7gty24zuv",
        "tags": "hungama, bollywood, romantic, hindi, love",
    },
    {
        "id": "in-radio-retro-bollywood",
        "name": "Radio Retro Bollywood",
        "genre": "Retro Bollywood",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_good_vibes.png",
        "url": "https://stream.zeno.fm/v2zfmxef798uv",
        "tags": "retro, bollywood, 90s, 80s, hindi",
    },
    {
        "id": "in-kishore-kumar",
        "name": "Kishore Kumar Radio",
        "genre": "Retro Bollywood",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_good_vibes.png",
        "url": "https://stream.zeno.fm/0ghtfp8ztm0uv",
        "tags": "kishore kumar, retro, bollywood, hindi, classics",
    },
    {
        "id": "in-lata-mangeshkar",
        "name": "Hits Of Lata Mangeshkar",
        "genre": "Retro Bollywood",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_classical.png",
        "url": "https://stream.zeno.fm/g95zm67prfhvv",
        "tags": "lata mangeshkar, bollywood, hindi, classics",
    },
    {
        "id": "in-mohammed-rafi",
        "name": "Hits Of Mohammed Rafi",
        "genre": "Retro Bollywood",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_good_vibes.png",
        "url": "https://stream.zeno.fm/0zkr7x8ztm0uv",
        "tags": "mohammed rafi, bollywood, hindi, classics",
    },
    {
        "id": "in-bollywood-sad-songs",
        "name": "Bollywood Sad Songs",
        "genre": "Bollywood / Hindi",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://stream.zeno.fm/yvqymrxdxi7vv",
        "tags": "bollywood, sad, romantic, hindi",
    },
    {
        "id": "in-radio-udaan",
        "name": "Radio Udaan",
        "genre": "Bollywood / Talk",
        "country": "India",
        "bitrate": "256 kbps",
        "logo": "assets/album_pop.png",
        "url": "https://stream.radioudaan.com/listen/radio_udaan/radio.mp3",
        "tags": "radio udaan, bollywood, hindi, infotainment",
    },
    {
        "id": "in-mohabbat-punjabi",
        "name": "Mohabbat Radio Punjabi",
        "genre": "Punjabi",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_pop.png",
        "url": "https://stream.zeno.fm/t2ekq8zsgtzuv",
        "tags": "punjabi, bhangra, india, pop",
    },
    {
        "id": "in-kalai-fm-tamil",
        "name": "Kalai FM Tamil",
        "genre": "Tamil / Regional",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_pop.png",
        "url": "https://stream.zenolive.com/2vghnwshsqzuv.aac",
        "tags": "tamil, kollywood, india, regional",
    },
    {
        "id": "in-radio-digital-malayali",
        "name": "Radio Digital Malayali",
        "genre": "Malayalam / Lo-Fi",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_chill.png",
        "url": "https://radio.digitalmalayali.in/listen/stream/radio.mp3",
        "tags": "malayalam, tamil, hindi, lofi, india",
    },
    {
        "id": "in-bhakti-sangeet",
        "name": "Classic Radio Bhakti Sangeet",
        "genre": "Devotional / Bhakti",
        "country": "India",
        "bitrate": "128 kbps",
        "logo": "assets/album_classical.png",
        "url": "https://stream.zeno.fm/epylmeu4zf7vv",
        "tags": "bhakti, devotional, spiritual, india",
    },
]



class StreamManager(QObject):
    radioStationsChanged = pyqtSignal()
    iptvChannelsChanged = pyqtSignal()
    favoritesChanged = pyqtSignal()
    loadingChanged = pyqtSignal(bool)
    statusChanged = pyqtSignal(str)

    def __init__(self, config=None, parent=None):
        super().__init__(parent)
        self._config = config
        self._radio_stations = copy.deepcopy(CURATED_RADIO)
        self._iptv_channels = copy.deepcopy(CURATED_IPTV)
        self._favorites = []
        self._is_loading = False
        self._status = ""
        self._cached_api_host = "de1.api.radio-browser.info"
        self._radio_gen = 0

        self._load_favorites()

    def _load_favorites(self):
        loaded = False
        if self._config:
            saved = self._config.get("favorite_streams", None)
            if isinstance(saved, list):
                self._favorites = copy.deepcopy(saved)
                loaded = True
        if not loaded:
            # Default with top starter favorites on first launch
            self._favorites = [
                {
                    "name": "SomaFM: Groove Salad",
                    "url": "http://ice1.somafm.com/groovesalad-128-mp3",
                    "type": "radio",
                    "category": "Ambient / Chillout",
                },
                {
                    "name": "NASA TV Public",
                    "url": "https://ntv1.akamaized.net/hls/live/2014075/NASA-NTV1-HLS/master.m3u8",
                    "type": "tv",
                    "category": "Science & Space",
                },
                {
                    "name": "DW News (English)",
                    "url": "https://dwamdstream102.akamaized.net/hls/live/2015525/dwstream102/index.m3u8",
                    "type": "tv",
                    "category": "News",
                },
            ]

    def _save_favorites(self):
        if self._config:
            self._config.set("favorite_streams", copy.deepcopy(self._favorites))
        self.favoritesChanged.emit()

    @pyqtProperty("QVariantList", notify=radioStationsChanged)
    def radioStations(self):
        return self._radio_stations

    @pyqtProperty("QVariantList", notify=iptvChannelsChanged)
    def iptvChannels(self):
        return self._iptv_channels

    @pyqtProperty("QVariantList", notify=favoritesChanged)
    def favorites(self):
        return list(self._favorites)

    @pyqtProperty("QVariantList", notify=favoritesChanged)
    def favoriteUrls(self):
        return [fav.get("url") for fav in self._favorites if fav.get("url")]

    @pyqtProperty(bool, notify=loadingChanged)
    def isLoading(self):
        return self._is_loading

    @pyqtProperty(str, notify=statusChanged)
    def status(self):
        return self._status

    def _set_loading(self, val: bool, status: str = ""):
        self._is_loading = val
        self._status = status
        self.loadingChanged.emit(val)
        self.statusChanged.emit(status)

    def _resolve_api_server(self) -> str:
        """Find an active Radio-Browser mirror host dynamically."""
        try:
            ip_list = socket.getaddrinfo("all.api.radio-browser.info", 80, socket.AF_INET)
            ips = list(set([x[4][0] for x in ip_list]))
            if ips:
                name, _, _ = socket.gethostbyaddr(ips[0])
                if name:
                    self._cached_api_host = name
                    return name
        except Exception:
            pass
        return self._cached_api_host

    def _fetch_radio_browser(self, endpoint: str):
        """Fetch station data from Radio-Browser API in background."""
        host = self._resolve_api_server()
        url = f"https://{host}/json/{endpoint}"
        req = urllib.request.Request(
            url,
            headers={"User-Agent": "DodaMediaPlayer/2.0.2"}
        )
        with urllib.request.urlopen(req, timeout=6) as resp:
            data = json.loads(resp.read().decode("utf-8", errors="replace"))
            formatted = []
            for item in data:
                resolved = item.get("url_resolved") or item.get("url")
                if not resolved:
                    continue
                name_val = (item.get("name") or "Unknown Station").strip()
                country_val = (item.get("country") or "").strip() or "International"
                tags_val = item.get("tags") or ""
                genre_raw = tags_val or item.get("genre") or "Radio"
                genre_val = genre_raw.split(",")[0].capitalize()
                bitrate_val = f"{item.get('bitrate', 128)} kbps" if item.get("bitrate") else "128 kbps"
                formatted.append({
                    "id": item.get("stationuuid") or "",
                    "name": name_val,
                    "genre": genre_val,
                    "country": country_val,
                    "bitrate": bitrate_val,
                    "url": resolved,
                    "favicon": item.get("favicon") or "",
                    "tags": tags_val,
                })
            return formatted

    @pyqtSlot()
    def loadTopRadio(self):
        """Fetch top stations from Radio-Browser."""
        self._radio_gen += 1
        req_gen = self._radio_gen
        self._radio_stations = copy.deepcopy(CURATED_RADIO)
        self.radioStationsChanged.emit()
        self._set_loading(True, "Fetching popular stations...")

        def worker():
            try:
                stations = self._fetch_radio_browser("stations/topclick/100")
                if req_gen != self._radio_gen:
                    return
                if stations:
                    seen = set()
                    combined = []
                    for s in (copy.deepcopy(CURATED_RADIO) + stations):
                        u = s.get("url")
                        if u and u not in seen:
                            seen.add(u)
                            combined.append(s)
                    self._radio_stations = combined
                    self.radioStationsChanged.emit()
                    self._set_loading(False, f"Loaded {len(combined)} stations")
                else:
                    self._radio_stations = copy.deepcopy(CURATED_RADIO)
                    self.radioStationsChanged.emit()
                    self._set_loading(False, "Loaded curated stations")
            except Exception as e:
                if req_gen != self._radio_gen:
                    return
                logger.warning(f"Failed to fetch radio: {e}")
                self._radio_stations = copy.deepcopy(CURATED_RADIO)
                self.radioStationsChanged.emit()
                self._set_loading(False, "Offline — showing curated stations")

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str)
    def loadRadioByTag(self, genre: str):
        self.filterRadioByGenre(genre)

    @pyqtSlot(str)
    def filterRadioByGenre(self, genre: str):
        """Fetch stations matching a specific genre / tag."""
        if not genre or genre.lower() in ("all", "top"):
            self.loadTopRadio()
            return

        self._radio_gen += 1
        req_gen = self._radio_gen
        g = genre.lower().strip()
        # Filter matching curated stations immediately for instant UI response
        matched = [
            s for s in copy.deepcopy(CURATED_RADIO)
            if g in s.get("tags", "").lower() or g in s.get("genre", "").lower() or g in s.get("name", "").lower()
        ]
        if matched:
            self._radio_stations = list(matched)
            self.radioStationsChanged.emit()

        self._set_loading(True, f"Loading {genre} stations...")

        def worker():
            try:
                tag = urllib.parse.quote(g)
                stations = self._fetch_radio_browser(f"stations/bytag/{tag}?limit=100")
                if req_gen != self._radio_gen:
                    return
                if stations:
                    seen = set()
                    combined = []
                    for s in (matched + stations):
                        u = s.get("url")
                        if u and u not in seen:
                            seen.add(u)
                            combined.append(s)
                    self._radio_stations = combined
                elif matched:
                    self._radio_stations = list(matched)
                else:
                    self._radio_stations = copy.deepcopy(CURATED_RADIO)
                self.radioStationsChanged.emit()
                self._set_loading(False, f"Loaded {len(self._radio_stations)} {genre} stations")
            except Exception as e:
                if req_gen != self._radio_gen:
                    return
                logger.warning(f"Failed to fetch genre {genre}: {e}")
                if matched:
                    self._radio_stations = list(matched)
                    self.radioStationsChanged.emit()
                self._set_loading(False, "Loaded curated matching stations")

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str)
    def searchRadio(self, query: str):
        """Search stations by keyword."""
        q = query.strip()
        if not q:
            self.loadTopRadio()
            return

        self._radio_gen += 1
        req_gen = self._radio_gen
        self._set_loading(True, f"Searching '{q}'...")

        def worker():
            try:
                encoded = urllib.parse.quote(q)
                stations = self._fetch_radio_browser(f"stations/search?name={encoded}&limit=100")
                if req_gen != self._radio_gen:
                    return
                if stations:
                    self._radio_stations = stations
                else:
                    self._radio_stations = [
                        s for s in copy.deepcopy(CURATED_RADIO) if q.lower() in s.get("name", "").lower() or q.lower() in s.get("tags", "").lower()
                    ]
                self.radioStationsChanged.emit()
                self._set_loading(False, f"Found {len(self._radio_stations)} stations")
            except Exception as e:
                if req_gen != self._radio_gen:
                    return
                logger.warning(f"Search failed for {q}: {e}")
                self._radio_stations = [
                    s for s in copy.deepcopy(CURATED_RADIO) if q.lower() in s.get("name", "").lower()
                ]
                self.radioStationsChanged.emit()
                self._set_loading(False, f"Showing {len(self._radio_stations)} local matches")

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str)
    def filterIptvCategory(self, category: str):
        """Filter IPTV channels by category."""
        if not category or category.lower() in ("all", ""):
            self._iptv_channels = copy.deepcopy(CURATED_IPTV)
        else:
            self._iptv_channels = [
                ch for ch in copy.deepcopy(CURATED_IPTV) if category.lower() in ch.get("category", "").lower()
            ]
        self.iptvChannelsChanged.emit()

    @pyqtSlot(str, str)
    @pyqtSlot(str, str, str)
    @pyqtSlot(str, str, str, str)
    def toggleFavorite(self, name: str, url: str, stream_type: str = "radio", category: str = ""):
        """Add or remove an item from favorites."""
        target = (url or "").strip()
        if not target:
            return

        for i, fav in enumerate(self._favorites):
            if (fav.get("url") or "").strip() == target:
                self._favorites.pop(i)
                self._save_favorites()
                return

        self._favorites.append({
            "name": (name or target).strip(),
            "url": target,
            "type": stream_type or "radio",
            "category": category or ("Live TV" if stream_type == "tv" else "Radio"),
        })
        self._save_favorites()

    @pyqtSlot(str, result=bool)
    def isFavorite(self, url: str) -> bool:
        """Check if a URL is currently in favorites."""
        target = (url or "").strip()
        if not target:
            return False
        return any((fav.get("url") or "").strip() == target for fav in self._favorites)

    @pyqtSlot(str, str, str, str)
    def addCustomStream(self, name: str, url: str, category: str = "Custom", stream_type: str = "radio"):
        """Allow user to add their own custom stream URL."""
        target = (url or "").strip()
        if not target:
            return
        item = {
            "name": (name or target).strip(),
            "url": target,
            "type": stream_type,
            "category": category or "Custom",
        }
        if not any((f.get("url") or "").strip() == target for f in self._favorites):
            self._favorites.append(item)
            self._save_favorites()
