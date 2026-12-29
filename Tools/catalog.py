"""Build a searchable development index. No source documents are modified."""
import argparse
import json
import plistlib
import re
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = "FEATURES SETTINGS INTEGRATION ARCHITECTURE STORAGE BACKEND UI TESTS UNKNOWN"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def index(rows, prefix):
    result = {}
    for row in rows:
        key = row["id"]
        require(key.startswith(prefix) and key not in result, f"Bad or duplicate ID {key}")
        result[key] = row
    return result


def load(docs):
    for name in FILES.split():
        file = docs / (name + (".json" if name == "SETTINGS" else ".md"))
        require(file.stat().st_size, f"Empty file {file}")
    data = json.loads((docs / "SETTINGS.json").read_text(encoding="utf-8-sig"))
    features = index(data["features"], "FEAT-")
    settings = index(data["settings"], "SET-")
    limits = index(data["limits"], "LIM-")
    for name in ("features", "settings", "limits"):
        require(len(data[name]) == data["summary"][name], f"Wrong count for {name}")
    forward = {(f, s) for f, row in features.items() for s in row["setting_ids"]}
    reverse = {(f, s) for s, row in settings.items() for f in row["function_ids"]}
    require(forward == reverse, f"Inconsistent links {forward ^ reverse}")

    refs = {}
    group = None
    for n, line in enumerate((docs / "FEATURES.md").read_text(encoding="utf-8").splitlines(), 1):
        if line.startswith("## "):
            match = re.search(r"\(`(\w+)`\)", line)
            group = match[1] if match else None
        if not line.startswith("| `FEAT-"):
            continue
        fields = [v.strip() for v in line.split("|")]
        key = fields[1].strip("`")
        require(group and key in features and key not in refs, f"Invalid FEATURES.md:{n}")
        require(fields[4] in ("переключатель/действие", "строка/сводка (не переключатель)"),
                f"Unknown kind at FEATURES.md:{n}")
        refs[key] = dict(group=group, action=fields[4].startswith("переключатель"),
                         feature_line=n, settings=list(features[key]["setting_ids"]))
    require(refs.keys() == features.keys(), "Incomplete feature table")
    for n, line in enumerate((docs / "TESTS.md").read_text(encoding="utf-8").splitlines(), 1):
        match = re.match(r"\| `TC-F-(\w+)` \| `FEAT-(\w+)`", line)
        if match:
            key = "FEAT-" + match[1]
            require(match[1] == match[2] and key in refs and "test_line" not in refs[key],
                    f"Invalid TESTS.md:{n}")
            refs[key]["test_line"] = n
    require(all("test_line" in r for r in refs.values()), "Missing test cases")
    # UI.md supplies a link missing from SETTINGS.json. Keep its provenance.
    tabs = refs["FEAT-SHOW_ALL_TABS"]
    setting = "SET-show_all_settings"
    ui = (docs / "UI.md").read_text(encoding="utf-8").splitlines()
    line = next((i for i, t in enumerate(ui, 1)
                 if "`FEAT-SHOW_ALL_TABS`" in t and f"`{setting}`" in t), None)
    require(line and settings[setting]["type"] == "bool", "Recheck Show All Tabs mapping")
    require(tabs["settings"] in ([], [setting]), "Conflicting Show All Tabs mapping")
    tabs.update(settings=[setting], ui_line=line)
    return refs, features, settings, limits


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--docs", type=Path, required=True)
    parser.add_argument("--ipa", type=Path, required=True)
    parser.add_argument("--find", default="")
    args = parser.parse_args()
    rows, features, settings, limits = load(args.docs)
    with zipfile.ZipFile(args.ipa) as ipa:
        locales = {lang: plistlib.loads(ipa.read(
            f"Payload/TikTok.app/RXTikTok.bundle/{lang}.lproj/Localizable.strings"))
            for lang in ("ru", "en")}
    for key, row in rows.items():
        feature = features[key]
        row["locales"] = [lang for lang, table in locales.items() if feature["key"] in table]
        row["title"] = feature["name_ru"] or feature["name_en"] or key
        if args.find and args.find.casefold() in " ".join(
                [key, row["group"], row["title"], *row["settings"]]).casefold():
            print(key, row["group"], *row["settings"], "FEATURES.md", row["feature_line"],
                  "TESTS.md", row["test_line"])
    out = ROOT / "build" / "catalog.json"
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps(rows, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"{len(rows)} test links, {sum(r['action'] for r in rows.values())} actions, "
          f"{len(settings)} settings, {len(limits)} limits, "
          f"{sum(bool(r['settings']) for r in rows.values())} mapped rows, "
          f"{sum(not r['locales'] for r in rows.values())} missing from both IPA locales")


if __name__ == "__main__":
    main()
