"""
File associations manager for Doda Media Player.
Handles registering and unregistering media format associations in the Windows Registry (HKCU)
and managing user format preferences.
"""

import os
import sys

SUPPORTED_FORMATS = [
    # Video Formats (79 formats)
    {"ext": "mp4", "name": "MP4 Video", "category": "Video"},
    {"ext": "mkv", "name": "Matroska Video", "category": "Video"},
    {"ext": "avi", "name": "AVI Video", "category": "Video"},
    {"ext": "mov", "name": "QuickTime Video", "category": "Video"},
    {"ext": "qt", "name": "QuickTime Movie", "category": "Video"},
    {"ext": "wmv", "name": "Windows Media Video", "category": "Video"},
    {"ext": "webm", "name": "WebM Video", "category": "Video"},
    {"ext": "flv", "name": "Flash Video", "category": "Video"},
    {"ext": "f4v", "name": "Flash MP4 Video", "category": "Video"},
    {"ext": "f4p", "name": "Flash Protected Video", "category": "Video"},
    {"ext": "vob", "name": "DVD Video Object", "category": "Video"},
    {"ext": "m2ts", "name": "Blu-ray BDAV Video", "category": "Video"},
    {"ext": "mts", "name": "AVCHD Video", "category": "Video"},
    {"ext": "m2t", "name": "MPEG-2 Transport Stream", "category": "Video"},
    {"ext": "ts", "name": "MPEG Transport Stream", "category": "Video"},
    {"ext": "tts", "name": "MPEG Transport Stream", "category": "Video"},
    {"ext": "tp", "name": "HDTV Transport Stream", "category": "Video"},
    {"ext": "trp", "name": "HDTV Transport Stream", "category": "Video"},
    {"ext": "tod", "name": "JVC Everio HD Video", "category": "Video"},
    {"ext": "vro", "name": "DVD-VR Recorded Video", "category": "Video"},
    {"ext": "evo", "name": "HD DVD Video Object", "category": "Video"},
    {"ext": "pva", "name": "TechnoTrend Digital TV", "category": "Video"},
    {"ext": "mpg", "name": "MPEG Video", "category": "Video"},
    {"ext": "mpeg", "name": "MPEG Video", "category": "Video"},
    {"ext": "mpe", "name": "MPEG Video", "category": "Video"},
    {"ext": "mpv", "name": "MPEG Elementary Video", "category": "Video"},
    {"ext": "m1v", "name": "MPEG-1 Video", "category": "Video"},
    {"ext": "m2v", "name": "MPEG-2 Video", "category": "Video"},
    {"ext": "mp2v", "name": "MPEG-2 Video", "category": "Video"},
    {"ext": "mp4v", "name": "MPEG-4 Video", "category": "Video"},
    {"ext": "3gp", "name": "3GPP Video", "category": "Video"},
    {"ext": "3g2", "name": "3GPP2 Video", "category": "Video"},
    {"ext": "3gpp", "name": "3GPP Video", "category": "Video"},
    {"ext": "3gpp2", "name": "3GPP2 Video", "category": "Video"},
    {"ext": "m4v", "name": "Apple M4V Video", "category": "Video"},
    {"ext": "m4u", "name": "MPEG-4 Mobile Stream", "category": "Video"},
    {"ext": "divx", "name": "DivX Video", "category": "Video"},
    {"ext": "xvid", "name": "Xvid Video", "category": "Video"},
    {"ext": "ogv", "name": "Ogg Video", "category": "Video"},
    {"ext": "ogm", "name": "Ogg Media Video", "category": "Video"},
    {"ext": "ogx", "name": "Ogg Multiplexed Video", "category": "Video"},
    {"ext": "rm", "name": "RealMedia Video", "category": "Video"},
    {"ext": "rmvb", "name": "RealMedia Variable Bitrate", "category": "Video"},
    {"ext": "asf", "name": "Advanced Systems Format", "category": "Video"},
    {"ext": "mxf", "name": "Material Exchange Format", "category": "Video"},
    {"ext": "dv", "name": "Digital Video", "category": "Video"},
    {"ext": "wtv", "name": "Windows Recorded TV", "category": "Video"},
    {"ext": "dvr-ms", "name": "Microsoft Recorded TV", "category": "Video"},
    {"ext": "amv", "name": "Anime Music Video", "category": "Video"},
    {"ext": "h264", "name": "H.264 Raw Stream", "category": "Video"},
    {"ext": "264", "name": "H.264 Elementary Stream", "category": "Video"},
    {"ext": "avc", "name": "AVC Raw Video Stream", "category": "Video"},
    {"ext": "h265", "name": "H.265 Raw Stream", "category": "Video"},
    {"ext": "265", "name": "H.265 Elementary Stream", "category": "Video"},
    {"ext": "hevc", "name": "HEVC Raw Video Stream", "category": "Video"},
    {"ext": "vc1", "name": "VC-1 Raw Video Stream", "category": "Video"},
    {"ext": "av1", "name": "AV1 Raw Video Stream", "category": "Video"},
    {"ext": "vp9", "name": "VP9 Raw Video Stream", "category": "Video"},
    {"ext": "vp8", "name": "VP8 Raw Video Stream", "category": "Video"},
    {"ext": "nut", "name": "NUT Open Container Video", "category": "Video"},
    {"ext": "ivf", "name": "On2 / AV1 IVF Video", "category": "Video"},
    {"ext": "yuv", "name": "Raw YUV Video", "category": "Video"},
    {"ext": "drc", "name": "Dirac Video", "category": "Video"},
    {"ext": "mng", "name": "Multiple-image Network Graphics", "category": "Video"},
    {"ext": "nsv", "name": "Nullsoft Streaming Video", "category": "Video"},
    {"ext": "vivo", "name": "VivoActive Video", "category": "Video"},
    {"ext": "fli", "name": "Autodesk FLIC Animation", "category": "Video"},
    {"ext": "flc", "name": "Autodesk FLIC Video", "category": "Video"},
    {"ext": "bik", "name": "Bink Video Cutscene", "category": "Video"},
    {"ext": "bk2", "name": "Bink Video 2 Cutscene", "category": "Video"},
    {"ext": "smk", "name": "Smacker Video Cutscene", "category": "Video"},
    {"ext": "roq", "name": "Id Software RoQ Video", "category": "Video"},
    {"ext": "thp", "name": "Nintendo GameCube/Wii Video", "category": "Video"},
    {"ext": "cdg", "name": "CD+Graphics Karaoke Video", "category": "Video"},
    {"ext": "cin", "name": "Delphine CIN Video", "category": "Video"},
    {"ext": "dxa", "name": "Feeble Files DXA Video", "category": "Video"},
    {"ext": "mjpg", "name": "Motion JPEG Video", "category": "Video"},
    {"ext": "mjpeg", "name": "Motion JPEG Video", "category": "Video"},
    {"ext": "dav", "name": "Dahua Surveillance Video", "category": "Video"},

    # Audio Formats (88 formats)
    {"ext": "mp3", "name": "MP3 Audio", "category": "Audio"},
    {"ext": "wav", "name": "WAV Audio", "category": "Audio"},
    {"ext": "flac", "name": "FLAC Lossless Audio", "category": "Audio"},
    {"ext": "aac", "name": "AAC Audio", "category": "Audio"},
    {"ext": "m4a", "name": "Apple M4A Audio", "category": "Audio"},
    {"ext": "m4b", "name": "Apple Audiobook", "category": "Audio"},
    {"ext": "m4r", "name": "iPhone Ringtone Audio", "category": "Audio"},
    {"ext": "m4p", "name": "Apple Protected AAC", "category": "Audio"},
    {"ext": "alac", "name": "Apple Lossless Audio", "category": "Audio"},
    {"ext": "ogg", "name": "OGG Vorbis Audio", "category": "Audio"},
    {"ext": "oga", "name": "Ogg Audio", "category": "Audio"},
    {"ext": "weba", "name": "WebM Audio", "category": "Audio"},
    {"ext": "wma", "name": "Windows Media Audio", "category": "Audio"},
    {"ext": "opus", "name": "Opus Audio", "category": "Audio"},
    {"ext": "ape", "name": "Monkey's Audio Lossless", "category": "Audio"},
    {"ext": "wv", "name": "WavPack Audio", "category": "Audio"},
    {"ext": "aiff", "name": "AIFF Audio", "category": "Audio"},
    {"ext": "aif", "name": "AIFF Audio", "category": "Audio"},
    {"ext": "aifc", "name": "AIFF Compressed", "category": "Audio"},
    {"ext": "ac3", "name": "Dolby Digital Audio", "category": "Audio"},
    {"ext": "eac3", "name": "Dolby Digital Plus", "category": "Audio"},
    {"ext": "a52", "name": "Dolby AC-3 Audio", "category": "Audio"},
    {"ext": "dts", "name": "DTS Surround Audio", "category": "Audio"},
    {"ext": "dtshd", "name": "DTS-HD Master Audio", "category": "Audio"},
    {"ext": "dtsma", "name": "DTS-HD Master Audio", "category": "Audio"},
    {"ext": "mlp", "name": "Meridian Lossless Packing", "category": "Audio"},
    {"ext": "thd", "name": "Dolby TrueHD Audio", "category": "Audio"},
    {"ext": "mka", "name": "Matroska Audio", "category": "Audio"},
    {"ext": "caf", "name": "Apple CoreAudio", "category": "Audio"},
    {"ext": "tta", "name": "True Audio Lossless", "category": "Audio"},
    {"ext": "w64", "name": "Sony Wave64 Audio", "category": "Audio"},
    {"ext": "dsf", "name": "Direct Stream Digital DSD", "category": "Audio"},
    {"ext": "dff", "name": "DSD Interchange File", "category": "Audio"},
    {"ext": "tak", "name": "Tom's Lossless Audio Kompressor", "category": "Audio"},
    {"ext": "shn", "name": "Shorten Lossless Audio", "category": "Audio"},
    {"ext": "amr", "name": "AMR Voice Audio", "category": "Audio"},
    {"ext": "awb", "name": "AMR-WB Wideband Voice", "category": "Audio"},
    {"ext": "spx", "name": "Speex Speech Audio", "category": "Audio"},
    {"ext": "gsm", "name": "GSM 06.10 Speech Audio", "category": "Audio"},
    {"ext": "qcp", "name": "Qualcomm PureVoice Audio", "category": "Audio"},
    {"ext": "act", "name": "Digital Voice Audio", "category": "Audio"},
    {"ext": "dss", "name": "Digital Speech Standard", "category": "Audio"},
    {"ext": "au", "name": "Sun / NeXT Audio", "category": "Audio"},
    {"ext": "snd", "name": "Sun Sound Audio", "category": "Audio"},
    {"ext": "voc", "name": "Creative Voice Audio", "category": "Audio"},
    {"ext": "mp1", "name": "MPEG Audio Layer 1", "category": "Audio"},
    {"ext": "mp2", "name": "MPEG Audio Layer 2", "category": "Audio"},
    {"ext": "mpc", "name": "Musepack Audio", "category": "Audio"},
    {"ext": "mid", "name": "MIDI Audio", "category": "Audio"},
    {"ext": "midi", "name": "MIDI Sequence", "category": "Audio"},
    {"ext": "kar", "name": "Karaoke MIDI", "category": "Audio"},
    {"ext": "rmi", "name": "RIFF MIDI Audio", "category": "Audio"},
    {"ext": "cdda", "name": "Audio CD Digital Track", "category": "Audio"},
    {"ext": "mod", "name": "Amiga ProTracker Module", "category": "Audio"},
    {"ext": "s3m", "name": "ScreamTracker 3 Module", "category": "Audio"},
    {"ext": "xm", "name": "FastTracker 2 Module", "category": "Audio"},
    {"ext": "it", "name": "Impulse Tracker Module", "category": "Audio"},
    {"ext": "mtm", "name": "MultiTracker Module", "category": "Audio"},
    {"ext": "umx", "name": "Unreal Music Tracker", "category": "Audio"},
    {"ext": "669", "name": "Composer 669 Module", "category": "Audio"},
    {"ext": "far", "name": "Farandole Composer Module", "category": "Audio"},
    {"ext": "amf", "name": "Advanced Module Format", "category": "Audio"},
    {"ext": "okt", "name": "Oktalyzer Amiga Module", "category": "Audio"},
    {"ext": "dsm", "name": "DSIK Module", "category": "Audio"},
    {"ext": "med", "name": "OctaMED Music Module", "category": "Audio"},
    {"ext": "sid", "name": "Commodore 64 SID Chiptune", "category": "Audio"},
    {"ext": "nsf", "name": "NES Sound Format Chiptune", "category": "Audio"},
    {"ext": "nsfe", "name": "NES Sound Extended Chiptune", "category": "Audio"},
    {"ext": "spc", "name": "Super Nintendo SPC700 Chiptune", "category": "Audio"},
    {"ext": "vgm", "name": "Video Game Music Chiptune", "category": "Audio"},
    {"ext": "vgz", "name": "Compressed VGM Chiptune", "category": "Audio"},
    {"ext": "gym", "name": "Sega Genesis YM2612 Chiptune", "category": "Audio"},
    {"ext": "hes", "name": "PC Engine Chiptune", "category": "Audio"},
    {"ext": "gbs", "name": "Game Boy Sound Chiptune", "category": "Audio"},
    {"ext": "kss", "name": "MSX Sound System Chiptune", "category": "Audio"},
    {"ext": "ay", "name": "ZX Spectrum AY-3-8910 Chiptune", "category": "Audio"},
    {"ext": "sap", "name": "Atari SAP Chiptune", "category": "Audio"},
    {"ext": "aa", "name": "Audible Audiobook", "category": "Audio"},
    {"ext": "aax", "name": "Audible Enhanced Audiobook", "category": "Audio"},
    {"ext": "oma", "name": "Sony ATRAC3 Audio", "category": "Audio"},
    {"ext": "omg", "name": "Sony OpenMG ATRAC Audio", "category": "Audio"},
    {"ext": "aa3", "name": "Sony ATRAC3plus Audio", "category": "Audio"},
    {"ext": "at3", "name": "Sony ATRAC3 Audio", "category": "Audio"},
    {"ext": "ra", "name": "RealAudio Sound", "category": "Audio"},
    {"ext": "adx", "name": "CRI ADX Game Audio", "category": "Audio"},
    {"ext": "hca", "name": "CRI HCA Game Audio", "category": "Audio"},
    {"ext": "f4a", "name": "Flash Audio Stream", "category": "Audio"},
    {"ext": "f4b", "name": "Flash Audio Book", "category": "Audio"},

    # Playlist & Disc Formats (20 formats)
    {"ext": "m3u", "name": "M3U Playlist", "category": "Playlist"},
    {"ext": "m3u8", "name": "M3U8 UTF-8 Playlist", "category": "Playlist"},
    {"ext": "pls", "name": "PLS Playlist", "category": "Playlist"},
    {"ext": "xspf", "name": "XML Shareable Playlist", "category": "Playlist"},
    {"ext": "cue", "name": "CD Cue Sheet", "category": "Playlist"},
    {"ext": "wpl", "name": "Windows Media Playlist", "category": "Playlist"},
    {"ext": "asx", "name": "Advanced Stream Redirector", "category": "Playlist"},
    {"ext": "wax", "name": "Windows Media Audio Playlist", "category": "Playlist"},
    {"ext": "wvx", "name": "Windows Media Video Playlist", "category": "Playlist"},
    {"ext": "b4s", "name": "Winamp XML Playlist", "category": "Playlist"},
    {"ext": "zpl", "name": "Zune Music Playlist", "category": "Playlist"},
    {"ext": "kpl", "name": "Karaoke Playlist", "category": "Playlist"},
    {"ext": "smil", "name": "Synchronized Multimedia Integration", "category": "Playlist"},
    {"ext": "ram", "name": "RealMedia RAM Playlist", "category": "Playlist"},
    {"ext": "rpm", "name": "RealMedia RPM Stream", "category": "Playlist"},
    {"ext": "iso", "name": "Optical Disc Image", "category": "Playlist"},
    {"ext": "img", "name": "Disc Image File", "category": "Playlist"},
    {"ext": "nrg", "name": "Nero Disc Image", "category": "Playlist"},
    {"ext": "bin", "name": "Binary Disc Image", "category": "Playlist"},
    {"ext": "vcd", "name": "Virtual CD-ROM Disc", "category": "Playlist"},

    # Subtitle & Lyric Formats (20 formats)
    {"ext": "srt", "name": "SubRip Subtitle", "category": "Subtitle"},
    {"ext": "ass", "name": "Advanced SubStation Alpha", "category": "Subtitle"},
    {"ext": "ssa", "name": "SubStation Alpha", "category": "Subtitle"},
    {"ext": "vtt", "name": "WebVTT Web Subtitle", "category": "Subtitle"},
    {"ext": "sub", "name": "MicroDVD Subtitle", "category": "Subtitle"},
    {"ext": "idx", "name": "VobSub Subtitle Index", "category": "Subtitle"},
    {"ext": "smi", "name": "SAMI Synchronized Caption", "category": "Subtitle"},
    {"ext": "sami", "name": "SAMI Synchronized Caption", "category": "Subtitle"},
    {"ext": "lrc", "name": "Timed Synchronized Lyrics", "category": "Subtitle"},
    {"ext": "sup", "name": "Blu-ray PGS Subtitle Stream", "category": "Subtitle"},
    {"ext": "sbv", "name": "YouTube Subtitle Caption", "category": "Subtitle"},
    {"ext": "ttml", "name": "Timed Text Markup Language", "category": "Subtitle"},
    {"ext": "dfxp", "name": "Distribution Format Exchange Profile", "category": "Subtitle"},
    {"ext": "rt", "name": "RealText Streaming Caption", "category": "Subtitle"},
    {"ext": "usf", "name": "Universal Subtitle Format", "category": "Subtitle"},
    {"ext": "pjs", "name": "Phoenix Japanimation Subtitle", "category": "Subtitle"},
    {"ext": "psb", "name": "PowerDivX Subtitle", "category": "Subtitle"},
    {"ext": "mpl", "name": "MPL2 Subtitle", "category": "Subtitle"},
    {"ext": "stl", "name": "Spruce / EBU STL Subtitle", "category": "Subtitle"},
    {"ext": "dks", "name": "DKS Subtitle Format", "category": "Subtitle"},
]


def is_windows() -> bool:
    return sys.platform == "win32"


def get_launch_command() -> str:
    if getattr(sys, "frozen", False):
        exe = os.path.abspath(sys.executable)
        return f'"{exe}" "%1"'
    py_exe = os.path.abspath(sys.executable)
    main_py = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "main.py"))
    return f'"{py_exe}" "{main_py}" "%1"'


def get_icon_path() -> str:
    if getattr(sys, "frozen", False):
        exe = os.path.abspath(sys.executable)
        return f'"{exe}",0'
    icon = os.path.abspath(
        os.path.join(os.path.dirname(__file__), "..", "..", "build", "installer", "windows", "icon.ico")
    )
    if os.path.isfile(icon):
        return f'"{icon}",0'
    return f'"{sys.executable}",0'


def _delete_key_tree(root, subkey_path):
    import winreg
    try:
        key = winreg.OpenKey(root, subkey_path, 0, winreg.KEY_READ | winreg.KEY_WRITE)
    except OSError:
        return
    while True:
        try:
            sub = winreg.EnumKey(key, 0)
            _delete_key_tree(root, f"{subkey_path}\\{sub}")
        except OSError:
            break
    winreg.CloseKey(key)
    try:
        winreg.DeleteKey(root, subkey_path)
    except OSError:
        pass


def is_ext_associated(ext: str, config=None) -> bool:
    ext = ext.lstrip(".").lower()
    prog_id = f"DodaMediaPlayer.AssocFile.{ext}"

    if is_windows():
        try:
            import winreg
            # Check default handler in HKCU\Software\Classes\.ext
            key_path = rf"Software\Classes\.{ext}"
            try:
                with winreg.OpenKey(winreg.HKEY_CURRENT_USER, key_path) as k:
                    val, _ = winreg.QueryValueEx(k, "")
                    if val == prog_id:
                        return True
            except OSError:
                pass

            # Check OpenWithProgids in HKCU\Software\Classes\.ext\OpenWithProgids
            progids_path = rf"Software\Classes\.{ext}\OpenWithProgids"
            try:
                with winreg.OpenKey(winreg.HKEY_CURRENT_USER, progids_path) as k:
                    winreg.QueryValueEx(k, prog_id)
                    return True
            except OSError:
                pass
        except Exception:
            pass

    # Fallback to config preference
    if config:
        associated = config.get("associated_extensions", None)
        if isinstance(associated, list):
            return ext in associated

    # Default to True for all supported formats on initial run
    return False


def associate_extension(ext: str) -> bool:
    if not is_windows():
        return True

    ext = ext.lstrip(".").lower()
    prog_id = f"DodaMediaPlayer.AssocFile.{ext}"
    launch_cmd = get_launch_command()
    icon_path = get_icon_path()

    try:
        import winreg

        # 1. Register ProgID: HKCU\Software\Classes\DodaMediaPlayer.AssocFile.<ext>
        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\{prog_id}") as k:
            winreg.SetValueEx(k, "", 0, winreg.REG_SZ, f"Doda Media Player {ext.upper()} File")

        # Set ProgID Icon
        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\{prog_id}\DefaultIcon") as k:
            winreg.SetValueEx(k, "", 0, winreg.REG_SZ, icon_path)

        # Set ProgID Launch Command
        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\{prog_id}\shell\open\command") as k:
            winreg.SetValueEx(k, "", 0, winreg.REG_SZ, launch_cmd)

        # 2. Register Extension: HKCU\Software\Classes\.<ext>
        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\.{ext}") as k:
            winreg.SetValueEx(k, "", 0, winreg.REG_SZ, prog_id)

        # Add to OpenWithProgids
        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\.{ext}\OpenWithProgids") as k:
            winreg.SetValueEx(k, prog_id, 0, winreg.REG_NONE, b"")

        # 3. Register under Applications\doda-player.exe
        app_name = "doda-player.exe"
        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\Applications\{app_name}") as k:
            winreg.SetValueEx(k, "FriendlyAppName", 0, winreg.REG_SZ, "Doda Media Player")

        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\Applications\{app_name}\DefaultIcon") as k:
            winreg.SetValueEx(k, "", 0, winreg.REG_SZ, icon_path)

        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\Applications\{app_name}\shell\open\command") as k:
            winreg.SetValueEx(k, "", 0, winreg.REG_SZ, launch_cmd)

        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\Applications\{app_name}\SupportedTypes") as k:
            winreg.SetValueEx(k, f".{ext}", 0, winreg.REG_SZ, "")

        # 4. Register under Windows Default Apps Capabilities
        cap_key = r"Software\DodaTech\DodaMediaPlayer\Capabilities"
        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, cap_key) as k:
            winreg.SetValueEx(k, "ApplicationName", 0, winreg.REG_SZ, "Doda Media Player")
            winreg.SetValueEx(k, "ApplicationDescription", 0, winreg.REG_SZ, "Modern 4K media player with 207+ formats, Live Radio, IPTV, and YouTube streaming.")
            winreg.SetValueEx(k, "ApplicationIcon", 0, winreg.REG_SZ, icon_path)

        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"{cap_key}\FileAssociations") as k:
            winreg.SetValueEx(k, f".{ext}", 0, winreg.REG_SZ, prog_id)

        mime_map = {
            "mp3": "audio/mpeg", "flac": "audio/flac", "wav": "audio/wav",
            "aac": "audio/aac", "m4a": "audio/mp4", "ogg": "audio/ogg",
            "opus": "audio/opus", "wma": "audio/x-ms-wma",
            "mp4": "video/mp4", "mkv": "video/x-matroska", "avi": "video/x-msvideo",
            "mov": "video/quicktime", "wmv": "video/x-ms-wmv", "webm": "video/webm",
        }
        if ext in mime_map:
            with winreg.CreateKey(winreg.HKEY_CURRENT_USER, rf"{cap_key}\MIMEAssociations") as k:
                winreg.SetValueEx(k, mime_map[ext], 0, winreg.REG_SZ, prog_id)

        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, r"Software\RegisteredApplications") as k:
            winreg.SetValueEx(k, "Doda Media Player", 0, winreg.REG_SZ, cap_key)

        return True
    except Exception as e:
        print(f"[Associations] Failed to associate .{ext}: {e}", file=sys.stderr)
        return False


def disassociate_extension(ext: str) -> bool:
    if not is_windows():
        return True

    ext = ext.lstrip(".").lower()
    prog_id = f"DodaMediaPlayer.AssocFile.{ext}"

    try:
        import winreg

        # 1. Reset HKCU\Software\Classes\.<ext> if it points to our ProgID
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\.{ext}", 0, winreg.KEY_READ | winreg.KEY_WRITE) as k:
                val, _ = winreg.QueryValueEx(k, "")
                if val == prog_id:
                    winreg.SetValueEx(k, "", 0, winreg.REG_SZ, "")
        except OSError:
            pass

        # 2. Remove from OpenWithProgids
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, rf"Software\Classes\.{ext}\OpenWithProgids", 0, winreg.KEY_WRITE) as k:
                winreg.DeleteValue(k, prog_id)
        except OSError:
            pass

        # 3. Remove from Capabilities\FileAssociations
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\DodaTech\DodaMediaPlayer\Capabilities\FileAssociations", 0, winreg.KEY_WRITE) as k:
                winreg.DeleteValue(k, f".{ext}")
        except OSError:
            pass

        # 4. Delete ProgID key tree
        _delete_key_tree(winreg.HKEY_CURRENT_USER, rf"Software\Classes\{prog_id}")

        return True
    except Exception as e:
        print(f"[Associations] Failed to disassociate .{ext}: {e}", file=sys.stderr)
        return False


def open_windows_default_apps() -> bool:
    """Open Windows Settings -> Default Apps directly to Doda Media Player."""
    if not is_windows():
        return False
    try:
        os.startfile("ms-settings:defaultapps?registeredAppUser=Doda%20Media%20Player")
        return True
    except Exception:
        try:
            os.startfile("ms-settings:defaultapps")
            return True
        except Exception as e:
            print(f"[Associations] Failed to open Windows Default Apps: {e}", file=sys.stderr)
            return False


def refresh_shell():
    if is_windows():
        try:
            import ctypes
            # SHCNE_ASSOCCHANGED = 0x08000000, SHCNF_IDLIST = 0x0000
            ctypes.windll.shell32.SHChangeNotify(0x08000000, 0x0000, None, None)
        except Exception:
            pass


def apply_associations(selected_exts: list, config=None) -> tuple:
    selected_set = {x.lstrip(".").lower() for x in selected_exts if isinstance(x, str)}
    success = True

    for item in SUPPORTED_FORMATS:
        ext = item["ext"]
        if ext in selected_set:
            if not associate_extension(ext):
                success = False
        else:
            if not disassociate_extension(ext):
                success = False

    refresh_shell()

    if config is not None:
        try:
            config.set("associated_extensions", sorted(list(selected_set)))
        except Exception:
            pass

    msg = f"Successfully updated associations for {len(selected_set)} formats."
    return success, msg


def get_format_status_list(config=None) -> list:
    result = []
    for item in SUPPORTED_FORMATS:
        ext = item["ext"]
        result.append({
            "ext": ext,
            "name": item["name"],
            "category": item["category"],
            "associated": is_ext_associated(ext, config=config)
        })
    return result
