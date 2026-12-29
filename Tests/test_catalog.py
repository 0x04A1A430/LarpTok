import json
import tempfile
import unittest
from pathlib import Path

from Tools.catalog import FILES, load


class CatalogTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.docs = Path(temp.name)
        for name in FILES.split():
            if name != "SETTINGS":
                self.write(name, "# Test")
        self.data = {
            "summary": {"features": 1, "settings": 1, "limits": 0},
            "features": [{"id": "FEAT-SHOW_ALL_TABS", "setting_ids": []}],
            "settings": [{"id": "SET-show_all_settings", "function_ids": [], "type": "bool"}],
            "limits": []
        }
        self.write("UI", "`FEAT-SHOW_ALL_TABS` → `SET-show_all_settings`")
        self.write("TESTS", "| `TC-F-SHOW_ALL_TABS` | `FEAT-SHOW_ALL_TABS` |")
        self.write("FEATURES", "## Меню (`appearance`)\n"
                   "| `FEAT-SHOW_ALL_TABS` | key | name | переключатель/действие |")

    def write(self, name, value):
        (self.docs / (name + ".md")).write_text(value, encoding="utf-8")

    def read(self):
        (self.docs / "SETTINGS.json").write_text(json.dumps(self.data), encoding="utf-8")
        return load(self.docs)[0]

    def test_ui_mapping(self):
        row = self.read()["FEAT-SHOW_ALL_TABS"]
        self.assertEqual(row["settings"], ["SET-show_all_settings"])
        self.assertEqual((row["ui_line"], row["test_line"], row["feature_line"]), (1, 1, 2))

    def test_no_guessing(self):
        self.write("UI", "No mapping")
        with self.assertRaisesRegex(ValueError, "Recheck"):
            self.read()

    def test_inconsistent_link(self):
        self.data["features"][0]["setting_ids"] = ["SET-missing"]
        with self.assertRaisesRegex(ValueError, "Inconsistent"):
            self.read()

    def test_missing_case(self):
        self.write("TESTS", "# Empty")
        with self.assertRaisesRegex(ValueError, "Missing test"):
            self.read()

    def test_duplicate_id(self):
        self.data["features"] *= 2
        with self.assertRaisesRegex(ValueError, "duplicate ID"):
            self.read()
