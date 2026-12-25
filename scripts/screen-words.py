#!/usr/bin/env python3
"""Build SwiftPM's Screens.strings from the 4.x web contract and native copy.

Use "python3 scripts/screen-words.py ../throwingwood-web [--check]".
Without a web path --check verifies source coverage against the shipped files.
The separate 3.x vendor-words.sh fixtures are not touched.
"""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "ThrowingWoodKit/Sources"
TABLE = SOURCES / "KubbPitch/Screens"
LANGUAGES = ("sv", "de", "es", "da", "fr", "nl")


def literal(source, start):
    """The single-line Swift string at start. Skip balanced expressions and
    their nested literals so we get exactly the key ScreenPhrase will see."""
    key = ""
    arguments = 0
    pos = start + 1
    while pos < len(source):
        if source[pos] == '"':
            return key, pos + 1
        if source.startswith("\\(", pos):
            key += "{%d}" % arguments
            arguments += 1
            pos += 2
            depth = 1
            while pos < len(source) and depth:
                if source[pos] == '"':
                    _, pos = literal(source, pos)
                    continue
                depth += int(source[pos] == "(") - int(source[pos] == ")")
                pos += 1
        elif source[pos] == "\\":
            key += json.loads('"' + source[pos:pos+2] + '"')
            pos += 2
        else:
            key += source[pos]
            pos += 1
    raise ValueError("gameText requires a single-line literal: " + source)


def screen_keys():
    keys = set()
    for base in (ROOT / "ThrowingWood", ROOT / "ThrowingWoodTV", ROOT / "PitchDisplay",
                 SOURCES / "KubbPitch", SOURCES / "KubbRenderer"):
        for filename in base.glob("*.swift"):
            for line in filename.read_text().splitlines():
                for m in re.finditer(r'\bgameText\("', line):
                    key, end = literal(line, m.end() - 1)
                    # one English word said two ways: gameText("Throw", sense: "heading")
                    sense = re.match(r'\s*,\s*sense:\s*"(\w+)"', line[end:])
                    keys.add(f"{sense[1]}.{key}" if sense else key)
    return keys


def english(key):
    """What the English table says: the key itself, without its sense."""
    return key.split(".", 1)[1] if re.match(r"(heading|baseball)\.[A-Z]", key) else key


def dump(rows):
    def string(value):
        return json.dumps(value, ensure_ascii=False)

    return "".join(f"{string(key)} = {string(rows[key])};\n" for key in sorted(rows))


def shouts(text):
    letters = [c for c in re.sub(r"\{\w+\}", "", text) if c.isalpha()]
    return bool(letters) and all(c.isupper() for c in letters)


def check(rows):
    missing = screen_keys() - rows.keys()
    if missing:
        raise ValueError(f"Missing translations: {sorted(missing)}")
    tokens = r"\{\w+\}"
    # A space at either end joins fragments on the score strip and handoff.
    edges = r"^\s*|\s*$"
    for source, locales in rows.items():
        for tag in LANGUAGES:
            text = locales[tag]
            if not text or sorted(re.findall(tokens, source)) != sorted(re.findall(tokens, text)):
                raise ValueError(f"Bad translation for {source!r} ({tag}): {text!r}")
            if re.findall(edges, text) != re.findall(edges, source):
                raise ValueError(f"Changed outer whitespace for {source!r} ({tag}): {text!r}")
            # A view sets its own capitals, so a line in capitals stands for one in capitals
            # (Danish, French and Dutch shouted 28 lines the others did not).
            if shouts(text) and len(re.findall(r"[^\W\d_]", re.sub(tokens, "", text))) > 4 and not shouts(source):
                raise ValueError(f"Capitals the English does not have for {source!r} ({tag}): {text!r}")


def native():
    return json.loads((ROOT / "scripts/apple-phrases.json").read_text())


def generate(web):
    # Keep the reference client's engine, badge and emote vocabulary for
    # labels that originate in data rather than a Swift literal.
    rows = json.loads((web / "contract/words.json").read_text())["phrases"]
    # Context matters. OPEN is an action here but Open is visibility.
    # Got it marks an earned badge while GOT IT acknowledges a gift.
    rows.update(native())
    upper = {key.upper(): {tag: val.upper() for tag, val in translation.items()}
             for key, translation in rows.items()}
    for key in screen_keys() - rows.keys():
        if key in upper:
            rows[key] = upper[key]
    check(rows)
    return rows


def table(tag):
    return TABLE / f"{tag}.lproj/Screens.strings"


def read(tag):
    entries = {}
    for line in table(tag).read_text().splitlines():
        key, value = line.removesuffix(";").split(" = ", 1)
        entries[json.loads(key)] = json.loads(value)
    return entries


def shipped():
    rows = {key: {} for key in read("en")}
    for tag in LANGUAGES:
        for key, value in read(tag).items():
            rows[key][tag] = value
    check(rows)
    for key, translations in native().items():
        if rows[key] != translations:
            raise ValueError(f"Stale native translations for {key!r}")
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("web", type=Path, nargs="?")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if not args.web and not args.check:
        parser.error("pass the 4.x web checkout to regenerate")
    rows = generate(args.web) if args.web else shipped()
    for tag in ("en", *LANGUAGES):
        output = dump({key: english(key) if tag == "en" else text[tag] for key, text in rows.items()})
        path = table(tag)
        if args.check:
            if output != path.read_text():
                raise SystemExit(f"Regenerate {path}")
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(output)
    print(f"{len(screen_keys())} Swift templates, {len(rows)} phrases in en/{'/'.join(LANGUAGES)}")
