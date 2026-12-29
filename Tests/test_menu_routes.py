import re
import unittest
from pathlib import Path

SOURCES = Path(__file__).resolve().parents[1] / "Sources"


class MenuRoutesTests(unittest.TestCase):
    def test_every_module_row_has_one_route(self):
        expected = []
        for path in SOURCES.glob("*/*.swift"):
            if path.parent.name == "Menu":
                continue
            section = None
            source = path.read_text(encoding="utf-8")
            for kind, key in re.findall(r'(LTSection|LTRow|\.options)\s*\(\s*"(\w+)"', source):
                if kind == "LTSection":
                    section = key
                else:
                    self.assertIsNotNone(section, f"{path.name}: orphan row {key}")
                    expected.append(f"{section}.{key}")

        self.assertTrue(expected)
        self.assertEqual(len(expected), len(set(expected)), "Duplicate module row IDs")
        routes = (SOURCES / "Menu" / "Routes.swift").read_text(encoding="utf-8")
        arrays = re.findall(r"\bkeys\s*:\s*\[([^\]]*)\]", routes)
        actual = re.findall(r'"([^"]+)"', " ".join(arrays))
        self.assertCountEqual(actual, expected)
