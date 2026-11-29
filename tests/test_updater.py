import unittest
from unittest.mock import patch, MagicMock
import json
from src.core.updater import parse_version, is_newer_version, fetch_latest_release

class TestUpdater(unittest.TestCase):
    def test_parse_version(self):
        self.assertEqual(parse_version("1.0.0"), (1, 0, 0))
        self.assertEqual(parse_version("v2.1.3"), (2, 1, 3))
        self.assertEqual(parse_version("V3.0"), (3, 0))
        self.assertEqual(parse_version(""), (0,))
        self.assertEqual(parse_version("beta"), (0,))

    def test_is_newer_version(self):
        self.assertTrue(is_newer_version("2.0.1", "2.0.0"))
        self.assertTrue(is_newer_version("v2.1.0", "2.0.9"))
        self.assertTrue(is_newer_version("3.0.0", "2.9.9"))
        self.assertFalse(is_newer_version("2.0.0", "2.0.0"))
        self.assertFalse(is_newer_version("1.9.9", "2.0.0"))
        self.assertFalse(is_newer_version("2.0.0", "2.0.1"))
        self.assertFalse(is_newer_version("2.0.0-beta.1", "2.0.0"))
        self.assertTrue(is_newer_version("2.0.0", "2.0.0-beta.1"))

    @patch("urllib.request.urlopen")
    def test_fetch_latest_release_available(self, mock_urlopen):
        mock_response = MagicMock()
        mock_response.status = 200
        payload = {
            "version": "2.0.5",
            "releaseDate": "2026-11-20",
            "downloadUrl": "https://download.dodatech.com/dodamediaplayer/releases/windows/DodaMediaPlayer-Setup-v2.0.5.exe",
            "platforms": {
                "windows": {
                    "installer": "https://download.dodatech.com/dodamediaplayer/releases/windows/DodaMediaPlayer-Setup-v2.0.5.exe"
                }
            },
            "notes": "Bug fixes and improvements"
        }
        mock_response.read.return_value = json.dumps(payload).encode("utf-8")
        mock_response.__enter__.return_value = mock_response
        mock_urlopen.return_value = mock_response

        res = fetch_latest_release("https://download.dodatech.com/dodamediaplayer/latest.json", "2.0.0")
        self.assertTrue(res["success"])
        self.assertTrue(res["update_available"])
        self.assertEqual(res["latest_version"], "2.0.5")
        self.assertEqual(res["download_url"], "https://download.dodatech.com/dodamediaplayer/releases/windows/DodaMediaPlayer-Setup-v2.0.5.exe")
        self.assertEqual(res["notes"], "Bug fixes and improvements")

    @patch("urllib.request.urlopen")
    def test_fetch_latest_release_up_to_date(self, mock_urlopen):
        mock_response = MagicMock()
        mock_response.status = 200
        payload = {
            "version": "2.0.0",
            "downloadUrl": "https://download.dodatech.com/dodamediaplayer/releases/windows/DodaMediaPlayer-Setup-v2.0.0.exe",
            "notes": "Latest version"
        }
        mock_response.read.return_value = json.dumps(payload).encode("utf-8")
        mock_response.__enter__.return_value = mock_response
        mock_urlopen.return_value = mock_response

        res = fetch_latest_release("https://download.dodatech.com/dodamediaplayer/latest.json", "2.0.0")
        self.assertTrue(res["success"])
        self.assertFalse(res["update_available"])
        self.assertEqual(res["latest_version"], "2.0.0")

    @patch("urllib.request.urlopen")
    def test_fetch_latest_release_network_error(self, mock_urlopen):
        mock_urlopen.side_effect = Exception("Connection timed out")
        res = fetch_latest_release("https://download.dodatech.com/dodamediaplayer/latest.json", "2.0.0")
        self.assertFalse(res["success"])
        self.assertFalse(res["update_available"])
        self.assertIn("Connection timed out", res["error"])
