#!/usr/bin/env python3
"""Tests for scripts/engine_calls.py: python3 scripts/test_engine_calls.py"""
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import engine_calls as ec  # noqa: E402

KIT = "ThrowingWoodKit/Sources/KubbRenderer/Some.swift"


def found(*files):
    calls, computed = ec.called(list(files))
    return calls, computed


class EngineCallsTests(unittest.TestCase):
    def test_the_apps_calls_are_all_in_the_newest_carried_engine(self):
        problems, notes = ec.check([ec.ENGINES / "Engine/engine.json"])
        self.assertEqual(problems, [])
        used, computed = ec.called(ec.sources())
        self.assertEqual(computed, [])
        # every form reached: the session, the pitch, names, wood, kubbCall itself
        for name in ["advance", "pitch.optionRows", "names.check", "wood.geometry", "engineVersion",
                     "setTarget", "stepArc", "stepSide", "setSpin", "setTilt", "restore", "look.check",
                     "pitch.houseNames", "pitch.checkName", "pitch.name", "pitch.setAccess",
                     "pitch.moveComputer", "pitch.pruneTeams", "pitch.backToLobby"]:
            self.assertIn(name, used)
        self.assertGreaterEqual(len(used), 100)

    def test_an_engine_without_calls_is_skipped_with_a_note(self):
        with tempfile.TemporaryDirectory() as d:
            older, newer = Path(d) / "older.json", Path(d) / "newer.json"
            older.write_text(json.dumps({"version": "3.2.1"}))
            newer.write_text(json.dumps({"version": "3.3.2", "calls": [{"name": "advance"}]}))
            problems, notes = ec.check([older, newer], files=[(KIT, 'engine.call("advance")')])
        self.assertEqual(problems, [])
        self.assertIn("lists no calls", notes[0])

    def test_no_engine_listing_calls_fails(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "engine.json"
            path.write_text(json.dumps({"version": "3.2.1"}))
            problems, _ = ec.check([path], files=[(KIT, 'engine.call("advance")')])
        self.assertEqual(len(problems), 1)
        self.assertIn("nothing was held", problems[0])

    def test_a_call_the_engine_lacks_fails(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "engine.json"
            path.write_text(json.dumps({"version": "9.9.9", "calls": [{"name": "advance"}]}))
            problems, _ = ec.check([path], files=[(KIT, 'try engine.call("advance")\ntry engine.call("gone")')])
        self.assertEqual(len(problems), 1)
        self.assertIn("has no call gone", problems[0])

    def test_a_modes_call_is_held_to_engines_that_have_modes(self):
        with tempfile.TemporaryDirectory() as d:
            before, after = Path(d) / "before.json", Path(d) / "after.json"
            before.write_text(json.dumps({"version": "3.3.4", "calls": [{"name": "advance"}]}))
            after.write_text(json.dumps({"version": "4.0.0", "calls": [{"name": "advance"}]}))
            files = [(KIT, 'engine.call("modes")')]
            self.assertEqual(ec.check([before], files=files)[0], [])
            self.assertEqual(len(ec.check([after], files=files)[0]), 1)

    def test_forms_and_namespaces(self):
        calls, computed = found(
            (KIT, '''
            // engine.call("commented")
            let a = try engine.call(arc ? "stepArc" : "stepSide", json: "{}")
            let b = try controller.pitchCall("lineup", [])
            let c = try Self.pitchCall(engines.newest, "carried", args)
            let d = try api.call(api.request("account/start", method: "POST"))
            let e: View = try read("view")
            try replan("setTarget", "{}")
            '''),
            (ec.NAMES, 'try call("check", [("x", .null)])'),
            (ec.NAMING, 'static func call(_ e: Engine, _ name: String) {}\ntry call(engine, "houseNames", [])'),
            (ec.ENGINE, 'Self.callGlobal(state, "kubbCall", "wood.geometry", "{}")'),
        )
        self.assertEqual(computed, [])
        self.assertEqual(
            set(calls),
            {"stepArc", "stepSide", "pitch.lineup", "pitch.carried", "view", "setTarget", "names.check",
             "wood.geometry", "pitch.houseNames"})

    def test_reducers_are_pitch_calls(self):
        calls, computed = found(
            (KIT, 'try await controller.reduce("setAccess", fields: [])\nlet n = xs.reduce(0) { $0 + $1 }'),
            (ec.CONTROLLER, 'static let seatReducers = ["addComputer", "moveComputer"]\n'
                            'let hostOnly = Self.seatReducers + ["setOptions"]\nguard (hostOnly + ["joinTeam"]).contains(n)'),
        )
        self.assertEqual(computed, [])
        self.assertEqual(set(calls), {"pitch.setAccess", "pitch.addComputer", "pitch.moveComputer",
                                      "pitch.setOptions", "pitch.joinTeam"})

    def test_a_computed_name_must_be_a_known_forwarder(self):
        _, computed = found((KIT, 'let name = pick()\ntry engine.call(name, json: "{}")'))
        self.assertEqual(len(computed), 1)
        self.assertIn("computed name (name)", computed[0])
        _, computed = found((ec.SESSION, "try engine.call(method, json: args)"))
        self.assertEqual(computed, [])


if __name__ == "__main__":
    unittest.main()
