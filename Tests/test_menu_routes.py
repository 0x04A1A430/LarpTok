import re
import unittest
from pathlib import Path

SOURCES = Path(__file__).resolve().parents[1] / "Sources"


class MenuRoutesTests(unittest.TestCase):
    def test_native_panels_share_local_navigation_style(self):
        factory = SOURCES / "Menu/Style.m"
        style = factory.read_text(encoding="utf-8")
        self.assertIn('@"larptok.theme"', style)
        self.assertIn('@"LTMenuColors"', style)
        self.assertNotIn(" appearance]", style)
        self.assertNotIn("window.tintColor", style)
        for path in SOURCES.glob("*/*.m"):
            if path != factory:
                with self.subTest(path=path.name):
                    self.assertNotIn("[[UINavigationController alloc] initWithRootViewController:",
                                     path.read_text(encoding="utf-8"))

    def test_shortcut_defaults_are_available_and_unique(self):
        routes = (SOURCES / "Menu/Routes.swift").read_text(encoding="utf-8")
        menu = (SOURCES / "Menu/Menu.swift").read_text(encoding="utf-8")
        defaults = re.search(r'var shortcuts = "([^"]+)"', menu).group(1).split(",")
        keys = re.findall(r'keys:\s*\[\s*"([^"]+)"', routes)
        self.assertEqual(keys[:2], defaults)
        self.assertEqual(len(keys), len(set(keys)))
        self.assertIn("elements.media", keys[2:])

    def test_quick_access_and_category_identifiers(self):
        routes = (SOURCES / "Menu/Routes.swift").read_text(encoding="utf-8")
        groups = routes.split("Self(title:")[1:]
        first_keys = [re.findall(r'keys:\s*\[\s*"([^"]+)"', group) for group in groups]
        self.assertEqual(["feed.filters", "player.speed"], first_keys[0])
        self.assertTrue(all(first_keys))
        ids = [key for group in first_keys for key in group]
        self.assertEqual(len(ids), len(set(ids)))

    def test_menu_uses_text_instead_of_icon_assets(self):
        for path in [*SOURCES.glob("*/*.swift"), SOURCES.parent / "Tools/DeviceMenu.m"]:
            with self.subTest(path=path.name):
                source = path.read_text(encoding="utf-8")
                self.assertNotRegex(source, r"\bImage\(systemName:|systemImage:|systemImageNamed:|LTMark\(")

    def test_device_menu_has_one_link_per_category(self):
        menu = (SOURCES.parent / "Tools/DeviceMenu.m").read_text(encoding="utf-8")
        titles = menu.split("self.headings = @[", 1)[1].split("];", 1)[0].count('@"')
        order = menu.split("NSMutableArray *app = ", 1)[1].split("self.headings =", 1)[0]
        self.assertIn('if (LTEnabled(@"show_all_settings")) [app addObject:@13]', order)
        self.assertIn('if (i == 13 && !LTEnabled(@"show_all_settings")) continue', menu)
        self.assertEqual(list(range(titles)), sorted(map(int, re.findall(r"@(\d+)", order))))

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
