import plistlib
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path

from Tools.package_device import APP, SLOT, package


class PackageTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name)
        self.source = base / "source.ipa"
        self.copy = base / "test.ipa"
        self.library = base / "test.dylib"
        self.library.write_bytes(struct.pack("<IIII", 0xfeedfacf, 0x100000c, 0, 6)
                                 + b"@rpath/LarpTok.dylib\0")

    def archive(self, version="48.3.0", existing=True):
        with zipfile.ZipFile(self.source, "w", compression=zipfile.ZIP_DEFLATED) as z:
            z.writestr(APP + "Info.plist", plistlib.dumps({"CFBundleShortVersionString": version}))
            z.writestr(APP + "TikTok", b"sample")
            if existing:
                z.writestr(SLOT, b"old")

    def build(self):
        package(self.source, self.library, self.copy)

    def test_only_replace_old_mod(self):
        self.archive()
        self.build()
        with zipfile.ZipFile(self.copy) as result, zipfile.ZipFile(self.source) as original:
            self.assertEqual(original.read(SLOT), b"old")
            self.assertEqual(result.read(SLOT), self.library.read_bytes())
            self.assertEqual(original.read(APP + "TikTok"), result.read(APP + "TikTok"))
        with self.assertRaises(FileExistsError):
            self.build()

    def test_different_version(self):
        self.archive("48.0.0")
        with self.assertRaisesRegex(ValueError, "48.3.0"):
            self.build()
        self.assertFalse(self.copy.exists())

    def test_missing_slot(self):
        self.archive(existing=False)
        with self.assertRaisesRegex(ValueError, "existing mod"):
            self.build()

    def test_wrong_library(self):
        self.archive()
        self.library.write_bytes(b"bad")
        with self.assertRaisesRegex(ValueError, "Mach-O"):
            self.build()
