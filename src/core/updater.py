import json
import re
import ssl
import urllib.request
from typing import Dict, Any, Optional

def parse_version(v_str: str) -> tuple:
    """Parse version string like '1.2.3', 'v2.0.0' into numeric tuple, ignoring prerelease/build metadata."""
    if not v_str:
        return (0,)
    clean = str(v_str).strip().lstrip("vV")
    main_ver = clean.split("-")[0].split("+")[0]
    segments = re.findall(r"\d+", main_ver)
    if not segments:
        return (0,)
    return tuple(int(x) for x in segments)


def is_newer_version(latest_version: str, current_version: str) -> bool:
    """Return True if latest_version is strictly newer than current_version."""
    try:
        latest_tuple = parse_version(latest_version)
        curr_tuple = parse_version(current_version)
        max_len = max(len(latest_tuple), len(curr_tuple))
        lat_padded = latest_tuple + (0,) * (max_len - len(latest_tuple))
        cur_padded = curr_tuple + (0,) * (max_len - len(curr_tuple))
        if lat_padded != cur_padded:
            return lat_padded > cur_padded
        # If numeric versions are identical, a release version is newer than a prerelease version
        if "-" in str(current_version) and "-" not in str(latest_version):
            return True
        return False
    except Exception:
        return False


def fetch_latest_release(update_url: str, current_version: str, timeout: float = 8.0) -> Dict[str, Any]:
    """
    Fetch latest.json from Cloudflare R2 / CDN and compare with current version.
    Returns result dictionary with update status and metadata.
    """
    try:
        headers = {
            "User-Agent": f"DodaMediaPlayer/{current_version} (Windows; x64)",
            "Accept": "application/json",
        }
        req = urllib.request.Request(update_url, headers=headers)
        ctx = ssl.create_default_context()
        with urllib.request.urlopen(req, timeout=timeout, context=ctx) as response:
            if response.status != 200:
                return {
                    "success": False,
                    "error": f"Server returned HTTP {response.status}",
                    "update_available": False,
                    "latest_version": "",
                    "current_version": current_version,
                    "download_url": "",
                    "release_date": "",
                    "notes": "",
                }
            raw = response.read().decode("utf-8", errors="replace")
            data = json.loads(raw)
            if not isinstance(data, dict):
                raise ValueError("Remote update response is not a JSON object")

            latest_ver = str(data.get("version") or "").strip()
            download_url = str(data.get("downloadUrl") or "").strip()

            # Platform specific fallback if available
            platforms = data.get("platforms", {})
            if isinstance(platforms, dict) and "windows" in platforms:
                win_data = platforms["windows"]
                if isinstance(win_data, dict) and "installer" in win_data:
                    download_url = str(win_data["installer"] or "").strip()

            release_date = str(data.get("releaseDate") or "").strip()
            notes = str(data.get("notes") or "").strip()

            has_update = is_newer_version(latest_ver, current_version)

            return {
                "success": True,
                "update_available": has_update,
                "latest_version": latest_ver,
                "current_version": current_version,
                "download_url": download_url,
                "release_date": release_date,
                "notes": notes,
                "error": None,
            }
    except Exception as e:
        return {
            "success": False,
            "error": str(e),
            "update_available": False,
            "latest_version": "",
            "current_version": current_version,
            "download_url": "",
            "release_date": "",
            "notes": "",
        }
