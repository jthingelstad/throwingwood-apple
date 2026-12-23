#!/usr/bin/env python3
"""Generate the 4.x Apple String Catalog from the reference client's messages.

Pass the web checkout at the same revision as the Baseball hand fixture. The
3.x words and API contracts continue to use vendor-words.sh independently.
"""
import argparse
import json
import re
from pathlib import Path

CATALOG = Path(__file__).resolve().parents[1] / "ThrowingWoodKit/Sources/KubbRenderer/Game.xcstrings"


def entry(message):
    names = list(message["placeholders"])
    if any(t != "integer" for t in message["placeholders"].values()):
        raise ValueError("unsupported format type")

    def unit(text):
        if sorted(re.findall(r"{(\w+)}", text)) != sorted(names):
            raise ValueError(f"placeholders do not match in {text}")
        if names:
            text = text.replace("%", "%%")
        for i, name in enumerate(names, 1):
            text = text.replace("{" + name + "}", "%lld" if len(names) == 1 else f"%{i}$lld")
        return {"stringUnit": {"state": "translated", "value": text}}

    def translation(forms):
        if set(forms) == {"other"}:
            return unit(forms["other"])
        if names != ["count"] or "other" not in forms:
            raise ValueError("unsupported plural")
        return {"variations": {"plural": {key: unit(text) for key, text in forms.items()}}}

    if "en" not in message["locales"]:
        raise ValueError("missing English fallback")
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
