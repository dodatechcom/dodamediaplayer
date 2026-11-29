import copy
import json
import os

CONFIG_DIR = os.path.join(os.path.expanduser("~"), ".config", "doda-player")
CONFIG_FILE = os.path.join(CONFIG_DIR, "settings.json")
APP_VERSION = "2.0.2"
UPDATE_URL = "https://download.dodatech.com/dodamediaplayer/latest.json"

DEFAULTS = {
    "volume": 50,
    "window_width": 960,
    "window_height": 540,
    "recent_files": [],
    "theme": "dark",
    "stats_enabled": False,
    "stats_data": {},
    "language": "en",
    "auto_check_updates": True,
}


class Config:
    def __init__(self):
        self._data = copy.deepcopy(DEFAULTS)
        self._load()

    def _load(self):
        if os.path.exists(CONFIG_FILE):
            try:
                with open(CONFIG_FILE, "r", encoding="utf-8") as f:
                    loaded = json.load(f)
                    if isinstance(loaded, dict):
                        self._data.update(loaded)
            except (json.JSONDecodeError, OSError, ValueError, TypeError):
                pass

    def save(self):
        os.makedirs(CONFIG_DIR, exist_ok=True)
        temp_file = CONFIG_FILE + ".tmp"
        try:
            with open(temp_file, "w", encoding="utf-8") as f:
                json.dump(self._data, f, indent=2)
            os.replace(temp_file, CONFIG_FILE)
        except OSError:
            with open(CONFIG_FILE, "w", encoding="utf-8") as f:
                json.dump(self._data, f, indent=2)

    def get(self, key, default=None):
        value = self._data.get(key, default)
        if default is not None:
            # Allow int/float compatibility (e.g. window_x/y or volume)
            if isinstance(default, (int, float)) and isinstance(value, (int, float)):
                return value
            if type(value) is not type(default):
                return default
        return value

    def set(self, key, value):
        self._data[key] = value
        self.save()

    def add_recent_file(self, path):
        recents = self._data.get("recent_files")
        if not isinstance(recents, list):
            recents = []
        else:
            recents = list(recents)
        if path in recents:
            recents.remove(path)
        recents.insert(0, path)
        self._data["recent_files"] = recents[:10]
        self.save()
