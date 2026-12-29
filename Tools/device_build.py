"""Build the UIKit device test library with Zig and a local iOS SDK."""
import argparse
import re
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def options(source):
    definitions = []
    for group in ("hide", "confirm", "tabs", "chat", "comments", "story", "display", "media", "glass"):
        pairs = re.findall(r'LTOption\("(' + group + r'\.[\w.]+)", (?:t|text)\("([^"]+)"', source)
        if not pairs:
            raise ValueError(f"No {group} options")
        items = ", ".join(f'@[@"{key}", @"{title}"]' for key, title in pairs)
        definitions.append(f"#define LT{group.title()}Options @[{items}]")
    return "\n".join(definitions) + "\n"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--zig", required=True, type=Path)
    parser.add_argument("--sdk", required=True, type=Path)
    args = parser.parse_args()
    sdk = args.sdk.resolve()
    out = ROOT / "build" / "device"
    out.mkdir(exist_ok=True, parents=True)
    lib = sdk / "usr/lib"
    # Windows Git checkouts can represent SDK symlinks as plain text files.
    for stub in ("libobjc.A", "libSystem.B"):
        shutil.copyfile(lib / (stub + ".tbd"), out / (stub.split(".")[0] + ".tbd"))
    source = "\n".join(p.read_text(encoding="utf-8") for p in sorted(ROOT.glob("Sources/*/*.swift")))
    config = out / "Options.h"
    config.write_text(options(source), encoding="utf-8")
    cc = [args.zig, "cc", "-target", "aarch64-ios.15.0", "-isysroot", sdk,
          "-isystem", sdk / "usr/include", "-F", sdk / "System/Library/Frameworks"]
    files = [ROOT / "Tools/DeviceMenu.m", ROOT / "Sources/Entry.m",
             *sorted(ROOT.glob("Sources/*/*.m")), *sorted(ROOT.glob("Sources/*/*.c"))]
    objects = []
    for file in files:
        obj = out / ("_".join(file.relative_to(ROOT).parts) + ".o")
        flags = ["-fobjc-arc", "-fblocks"] if file.suffix == ".m" else []
        if file.name == "DeviceMenu.m":
            flags += ["-include", config]
        subprocess.run([*cc, *flags, "-Os", "-Wno-unguarded-availability-new", "-Wno-availability",
                        "-c", file, "-o", obj], check=True)
        objects.append(obj)
    subprocess.run([*cc, "-dynamiclib", "-L", out, "-L", lib, "-lobjc", "-framework", "Foundation",
                    "-framework", "UIKit", "-framework", "QuartzCore", "-framework", "CoreGraphics",
                    "-framework", "AVKit", "-framework", "AVFoundation", "-framework", "CoreMedia", "-framework", "QuickLook",
                    "-framework", "CoreText", "-framework", "Photos", "-framework", "PhotosUI",
                    "-framework", "LocalAuthentication", "-framework", "UniformTypeIdentifiers", "-Wl,-install_name,@rpath/LarpTok.dylib",
                    *objects, "-o", out / "LarpTok.dylib"], check=True)


if __name__ == "__main__":
    main()
