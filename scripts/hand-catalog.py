#!/usr/bin/env python3
"""Generate the 4.x Apple String Catalog from the reference client's messages.

Pass the web checkout at the same revision as the Baseball hand fixture. The
3.x words and API contracts continue to use vendor-words.sh independently.
"""
import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path

KIT = Path(__file__).resolve().parents[1] / "ThrowingWoodKit"
CATALOG = KIT / "Game.xcstrings"
LOCALIZATION = KIT / "Sources/KubbRenderer/Localization"


def entry(message):
    names = list(message["placeholders"])
    if any(t not in ("integer", "string") for t in message["placeholders"].values()):
        raise ValueError("unsupported format type")

    def unit(text):
        if sorted(re.findall(r"{(\w+)}", text)) != sorted(names):
            raise ValueError(f"placeholders do not match in {text}")
        if names:
            text = text.replace("%", "%%")
        for i, name in enumerate(names, 1):
            kind = "lld" if message["placeholders"][name] == "integer" else "@"
            text = text.replace("{" + name + "}", "%" + kind if len(names) == 1 else f"%{i}$" + kind)
        return {"stringUnit": {"state": "translated", "value": text}}

    def translation(forms):
        if set(forms) == {"other"}:
            return unit(forms["other"])
        if names != ["count"] or "other" not in forms:
            raise ValueError("unsupported plural")
        return {"variations": {"plural": {key: unit(text) for key, text in forms.items()}}}

    missing = {"en", "sv", "de", "es", "da", "fr", "nl"} - message["locales"].keys()
    if missing:
        raise ValueError(f"missing translations for {message['context']}: {sorted(missing)}")
    return {
        "comment": message["context"],
        "extractionState": "manual",
        "localizations": {tag: translation(value) for tag, value in message["locales"].items()},
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("web", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    messages = json.loads((args.web / "contract/words.json").read_text())["messages"]
    strings = {key: entry(value) for key, value in messages.items()}
    output = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
    catalog = json.dumps(output, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    if args.check:
        if CATALOG.read_text() != catalog:
            raise SystemExit("Game.xcstrings differs from the reference catalog")
    else:
        CATALOG.write_text(catalog)

    # Older SwiftPM versions only copy an xcstrings file. Ship the native
    # tables from Apple's compiler so every consumer uses the same resources.
    with tempfile.TemporaryDirectory() as generated:
        subprocess.run(["xcrun", "xcstringstool", "compile", str(CATALOG),
                        "--output-directory", generated, "--serialization-format", "text"], check=True)
        for source in Path(generated).glob("*.lproj/Game.strings*"):
            target = LOCALIZATION / source.relative_to(generated)
            if args.check:
                if not target.is_file() or target.read_bytes() != source.read_bytes():
                    raise SystemExit(f"{target} differs from Game.xcstrings")
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(source.read_bytes())
        for target in LOCALIZATION.glob("*.lproj/Game.strings*"):
            if not (Path(generated) / target.relative_to(LOCALIZATION)).exists():
                raise SystemExit(f"Remove obsolete generated table {target}")
