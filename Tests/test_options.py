import re
import unittest
from pathlib import Path

from Tools.device_build import options

ROOT = Path(__file__).resolve().parents[1]


class OptionsTests(unittest.TestCase):
    def test_manual_check_references_existing_native_tests(self):
        workflow = (ROOT / ".github/workflows/check.yml").read_text(encoding="utf-8")
        referenced = re.findall(r"\bTests/([\w-]+\.[mc])\b", workflow)
        native = [p.name for p in (ROOT / "Tests").glob("*") if p.suffix in {".m", ".c"}]
        self.assertCountEqual(referenced, native)

    def test_removal_reasons_match_the_statistics_screen(self):
        feed = ROOT / "Sources/Feed"
        checks = (feed / "Rules.c").read_text(encoding="utf-8").split("checks[] = {", 1)[1]
        screen = (feed / "Removed.swift").read_text(encoding="utf-8")
        reasons = re.findall(r'\{"(\w+)",', checks)
        labels = re.findall(r'\("(\w+)", text\(', screen)
        self.assertIn("words", reasons)
        self.assertEqual(len(reasons), len(set(reasons)))
        self.assertCountEqual(reasons, labels)

    def test_native_installers_have_one_definition_and_call(self):
        native = "\n".join(p.read_text(encoding="utf-8") for p in (ROOT / "Sources").rglob("*.m"))
        definitions = re.findall(r"\bvoid (LTInstall\w+)\(void\)\s*\{", native)
        calls = re.findall(r"\b(LTInstall\w+)\(\);", native)
        self.assertIn("LTInstallFeed", definitions)
        self.assertEqual(len(definitions), len(set(definitions)))
        self.assertCountEqual(definitions, calls)

    def test_device_controls_cover_swift_options(self):
        swift = "\n".join(p.read_text(encoding="utf-8") for p in (ROOT / "Sources").glob("*/*.swift"))
        ios = (ROOT / "Tools/DeviceMenu.m").read_text(encoding="utf-8")
        generated = options(swift)
        keys = re.findall(r'LTOption\("([\w.]+)"', swift)
        self.assertEqual(len(keys), len(set(keys)))
        for key in keys:
            with self.subTest(key=key):
                self.assertIn(f'@"{key}"', generated + ios)
        for macro in re.findall(r"#define (\w+)", generated):
            self.assertIn(macro, ios)

    def test_each_control_has_a_native_consumer(self):
        sources = ROOT / "Sources"
        swift = "\n".join(p.read_text(encoding="utf-8") for p in sources.glob("*/*.swift"))
        native = "\n".join(p.read_text(encoding="utf-8") for p in sources.glob("*/*.m"))
        native += (sources / "Feed/Locations.h").read_text(encoding="utf-8")
        for key in re.findall(r'LTOption\("([\w.]+)"', swift):
            with self.subTest(key=key):
                self.assertTrue(f'@"{key}"' in native or f'@"larptok.{key}"' in native)
