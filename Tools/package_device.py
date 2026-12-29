"""Make a local, unsigned test copy of a project IPA with its existing mod replaced."""
import argparse
import copy
import plistlib
import shutil
import struct
import zipfile
from pathlib import Path

APP = "Payload/TikTok.app/"
SLOT = APP + "Frameworks/___RXTikTok.dylib"


def package(source, library, destination):
    payload = library.read_bytes()
    if len(payload) < 32 or struct.unpack_from("<II4xI", payload) != (0xfeedfacf, 0x100000c, 6):
        raise ValueError("Expected a thin arm64 Mach-O dynamic library")
    if b"@rpath/LarpTok.dylib\0" not in payload:
        raise ValueError("Unexpected install name")
    with zipfile.ZipFile(source) as ipa:
        names = ipa.namelist()
        if len(set(names)) != len(names) or SLOT not in names:
            raise ValueError("Expected one existing mod library and no duplicate entries")
        info = plistlib.loads(ipa.read(APP + "Info.plist"))
        if info.get("CFBundleShortVersionString") != "48.3.0":
            raise ValueError("Expected version 48.3.0")
        original = {entry.filename: entry.CRC for entry in ipa.infolist()}
        with zipfile.ZipFile(destination, "x") as output:
            for entry in ipa.infolist():
                meta = copy.copy(entry)
                if meta.compress_type == zipfile.ZIP_DEFLATED:
                    meta._compresslevel = 1
                if entry.filename == SLOT:
                    output.writestr(meta, payload)
                else:
                    with ipa.open(entry) as src, output.open(meta, "w") as dst:
                        shutil.copyfileobj(src, dst, 1024 * 1024)
    with zipfile.ZipFile(destination) as result:
        if result.namelist() != names or result.read(SLOT) != payload:
            raise ValueError("Archive verification failed")
        changed = [entry.filename for entry in result.infolist() if original[entry.filename] != entry.CRC]
        if changed != [SLOT] or result.testzip():
            raise ValueError("Archive CRC mismatch or unexpected changes")
    print(f"Verified {len(names)} entries, only the mod changed. Requires signing.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    parser.add_argument("library", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    package(args.source, args.library, args.destination)
