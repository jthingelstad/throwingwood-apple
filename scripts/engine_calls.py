#!/usr/bin/env python3
"""The calls this app's Swift makes into the engine, against engine.json's `calls`.

Since kubb-engine 3.3.1, `engine.json` lists every method `kubbCall` answers, with the
release it arrived in (kubb-engine docs/CLIENTS.md, "diff your wrappers"). Every call the
app makes must be in each carried engine's list. An engine whose engine.json has no
`calls` (before 3.3.1, so 3.2.2 today) is skipped with a note; at least one carried
engine must list them, so the check never passes with nothing read.

The calls are read from every Swift source outside the tests (FORMS): an engine's
`.call("x", ...)`, `kubbCall` through `callGlobal`, and the wrappers that take a method's
name and pass it on (each with the namespace it adds: `pitchCall` and `newestCall` call
`pitch.x`, Names' own `call` `names.x`, and so on). A name chosen in place
(`a ? "x" : "y"`) counts each name. A name that is not a literal must be one of the
known forwarders (FORWARDERS: the wrappers' own bodies), so a new computed name fails
until this script reads its callers.

Usage: python3 scripts/engine_calls.py [engine.json ...]   (default: every carried engine)
"""
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
# the app's own Swift: the kit's sources and each app's folder, never the tests
SOURCE_DIRS = ("ThrowingWoodKit/Sources", "ThrowingWood", "ThrowingWoodTV", "PitchDisplay")
ENGINES = ROOT / "ThrowingWoodKit/Sources/KubbEngine"

ENGINE = "ThrowingWoodKit/Sources/KubbEngine/Engine.swift"
NAMES = "ThrowingWoodKit/Sources/KubbPitch/Names.swift"
CONTROLLER = "ThrowingWoodKit/Sources/KubbPitch/PitchController.swift"
NAMING = "ThrowingWoodKit/Sources/KubbPitch/PitchNaming.swift"
BADGES = "ThrowingWoodKit/Sources/KubbPitch/Badges.swift"
SESSION = "ThrowingWoodKit/Sources/KubbRenderer/PitchSession.swift"
HOME = "ThrowingWoodKit/Sources/KubbRenderer/HomeMatch.swift"
LOOK = "ThrowingWoodKit/Sources/KubbRenderer/ServedLook.swift"
WOOD = "ThrowingWoodKit/Sources/KubbRenderer/WoodShape.swift"
SOLO = "ThrowingWoodKit/Sources/KubbRenderer/SoloPitch.swift"
FIELD = "ThrowingWoodKit/Sources/KubbRenderer/PitchField.swift"
RENDERER = "ThrowingWoodKit/Sources/KubbRenderer/"  # a folder: every file in it

# Every way a name reaches the engine: (pattern ending at the argument list's "(", the
# files it applies in (None: all), the namespace). The method is the first argument that
# names one (a literal, or a choice of two); for `callGlobal`, the one after "kubbCall".
FORMS = [
    # an engine's (or the wood engine's) own call; `api.call` and the like are the
    # network's, and `EngineError.call` is a pattern, not a call
    (re.compile(r"(?<![\w])(?P<receiver>[A-Za-z_][\w.!?]*)\.call\("), None, ""),
    (re.compile(r"(?<![\w])(?:Self\.)?callGlobal\("), {ENGINE}, ""),
    # wrappers that take a method's name, each in its own file
    (re.compile(r"(?<![.\w])call\("), {ENGINE, CONTROLLER, BADGES, WOOD}, ""),
    (re.compile(r"(?<![.\w])call\("), {NAMES}, "names."),
    (re.compile(r"(?<![.\w])call\("), {NAMING}, "pitch."),
    (re.compile(r"(?<![.\w])sliced\("), {CONTROLLER}, ""),
    (re.compile(r"(?<![\w])(?:Self\.|\.)?(?:pitchCall|newestCall)\("), None, "pitch."),
    (re.compile(r"(?<![\w])PitchNaming\.call\("), None, "pitch."),
    # the session's own wrappers, used across the renderer's files (its extensions)
    (re.compile(r"(?<![.\w])(?:read|replan|practiceDo|openMatch)\("), RENDERER, ""),
    (re.compile(r"(?<![.\w])ask\("), {LOOK}, ""),
]
# Receivers of `.call(` that are not an engine.
NOT_ENGINE = {"api", "self.api", "EngineError", "PitchNaming", "Self", "attempt"}
# The calls whose name is a parameter: each passes on its callers' names, read above.
FORWARDERS = {
    (ENGINE, "method"), (NAMES, '"names." + name'), (NAMING, '"pitch." + name'),
    (CONTROLLER, "method"), (CONTROLLER, "name"), (CONTROLLER, '"pitch." + name'),
    (BADGES, "method"), (SESSION, "method"), (HOME, "method"), (LOOK, "method"), (WOOD, "method"),
    (SOLO, "method"),
}
# Calls by a wrapper's name that are not the engine's: PitchField's own `read(arg, from:)`
# reads the wood engine's `wood.field`, which its body calls by name.
NOT_CALLS = {(FIELD, "arg")}
# Calls made only for a game mode, which an engine before this release has none of: (major,
# minor) it arrived in. An older engine is not held to them; every later one is.
ARRIVED = {"modes": (4, 0)}
# The controller's document reducers (`reduce("joinTeam")`, the lists that allow them):
# each is `pitch.<name>` through `pitchCall(on, name, ...)`. Only string literals count;
# a collection's own `reduce` takes none.
REDUCER = re.compile(r"(?<![\w])reduce\(\s*\"([A-Za-z]\w*)\"")
REDUCER_LISTS = re.compile(r"(?:seatReducers\s*=|seatReducers\s*\+|hostOnly\s*\+)\s*\[([^\]]*)\]")
LITERAL = re.compile(r'"([A-Za-z][A-Za-z0-9_.]*)"')
CHOICE = re.compile(r'^[^"?]*\?\s*"([A-Za-z][\w.]*)"\s*:\s*"([A-Za-z][\w.]*)"$')


def sources(root=ROOT):
    for folder in SOURCE_DIRS:
        for path in sorted((root / folder).rglob("*.swift")):
            yield path.relative_to(root).as_posix(), path.read_text()


def strip(text):
    """The text with comments blanked out (same length, so offsets and lines hold)."""
    out, i, n = list(text), 0, len(text)
    quote = False
    while i < n:
        c = text[i]
        if quote:
            if c == "\\":
                i += 2
                continue
            if c == '"':
                quote = False
        elif c == '"':
            quote = True
        elif text.startswith("//", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            for k in range(i, j):
                out[k] = " "
            i = j
            continue
        elif text.startswith("/*", i):
            j = text.find("*/", i)
            j = n if j < 0 else j + 2
            for k in range(i, j):
                if out[k] != "\n":
                    out[k] = " "
            i = j
            continue
        i += 1
    return "".join(out)


def arguments(text, start):
    """The top-level arguments of the call whose list opens at text[start], labels off."""
    args, depth, quote, current = [], 0, False, ""
    for i in range(start, len(text)):
        c = text[i]
        if quote:
            current += c
            if c == '"' and text[i - 1] != "\\":
                quote = False
            continue
        if c == '"':
            quote = True
        elif c in "([{":
            depth += 1
            if depth == 1:
                continue
        elif c in ")]}":
            depth -= 1
            if depth == 0:
                args.append(current)
                return [re.sub(r"^[A-Za-z_]\w*:\s*", "", a.strip()) for a in args]
        elif c == "," and depth == 1:
            args.append(current)
            current = ""
            continue
        current += c
    return []


def names_in(arg):
    """The method names an argument gives: a literal, or each side of a choice. None for
    anything computed."""
    if LITERAL.fullmatch(arg):
        return [LITERAL.fullmatch(arg).group(1)]
    m = CHOICE.match(arg)
    return [m.group(1), m.group(2)] if m else None


def called(files):
    """Each engine call the sources make, with the files that make it, and each call
    whose name is computed and not a known forwarder's."""
    found, computed = {}, []
    for rel, raw in files:
        text = strip(raw)
        for pattern, where, namespace in FORMS:
            if where is not None and not (rel.startswith(where) if isinstance(where, str) else rel in where):
                continue
            for m in pattern.finditer(text):
                before = text[: m.start()].rstrip()
                if before.endswith("func") or before.endswith("case"):
                    continue
                receiver = m.groupdict().get("receiver")
                if receiver is not None and receiver in NOT_ENGINE:
                    continue
                args = arguments(text, m.end() - 1)
                if not args or not args[0]:
                    continue
                if "callGlobal" in m.group(0):  # callGlobal(state?, "kubbCall", name, ...)
                    i = next((k for k, a in enumerate(args) if a == '"kubbCall"'), None)
                    if i is None:
                        continue  # another global (the piece specs)
                    candidates = args[i + 1 : i + 2]
                else:
                    candidates = args
                # the network's calls are never the engine's
                if any(a.startswith(("request(", "api.request(", "self.request(")) for a in candidates):
                    continue
                arg = next((a for a in candidates if names_in(a) is not None), None)
                if arg is None:
                    arg = next((a for a in candidates if (rel, a) in FORWARDERS), candidates[0] if candidates else "")
                if (rel, arg) in NOT_CALLS:
                    continue
                names = names_in(arg)
                if names is None:
                    if (rel, arg) not in FORWARDERS:
                        line = raw[: m.start()].count("\n") + 1
                        computed.append(
                            f"{rel}:{line}: an engine call with a computed name ({arg}); "
                            "teach scripts/engine_calls.py its names")
                    continue
                for name in names:
                    full = name if namespace and name.startswith(namespace) else namespace + name
                    found.setdefault(full, set()).add(rel)
        reducers = [m.group(1) for m in REDUCER.finditer(text)]
        if rel == CONTROLLER:
            for m in REDUCER_LISTS.finditer(text):
                reducers += LITERAL.findall(m.group(1))
        for name in reducers:
            found.setdefault("pitch." + name, set()).add(rel)
    return found, computed


def listed(manifest):
    calls = manifest.get("calls")
    return None if calls is None else {c["name"] for c in calls}


def carried():
    yield ENGINES / "Engine/engine.json"
    yield from sorted((ENGINES / "Engines").glob("*/engine.json"))


def check(paths, files=None):
    used, computed = called(files if files is not None else sources())
    problems, notes, read = list(computed), [], 0
    for path in paths:
        manifest = json.loads(Path(path).read_text())
        calls = listed(manifest)
        where = Path(path).relative_to(ROOT) if Path(path).is_relative_to(ROOT) else path
        if calls is None:
            notes.append(f"note: engine {manifest['version']} ({where}) lists no calls (before 3.3.1): skipped")
            continue
        read += 1
        version = tuple(int(n) for n in manifest["version"].split(".")[:2])
        missing = sorted(n for n in set(used) - calls if version >= ARRIVED.get(n, (0, 0)))
        for name in missing:
            problems.append(
                f"engine {manifest['version']} ({where}) has no call {name}, made in {', '.join(sorted(used[name]))}")
        if not missing:
            notes.append(f"engine {manifest['version']} ({where}): all {len(set(used) & calls)} calls it is held to listed")
    if paths and not read:
        problems.append("no engine checked lists its calls: nothing was held to an engine")
    return problems, notes


if __name__ == "__main__":
    targets = sys.argv[1:] or list(carried())
    problems, notes = check(targets)
    print("\n".join(notes))
    if problems:
        sys.exit("\n".join(problems))
