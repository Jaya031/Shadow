"""Tests for shadowclip.py. Run: python3 test_shadowclip.py    With coverage: python3 test_shadowclip.py --lines"""
import contextlib, io, json, plistlib, random, subprocess, sys, tempfile, unittest
from pathlib import Path
from unittest import mock

import shadowclip
from shadowclip import align, build, norm, split_lines

HERE = Path(__file__).parent
HEARD = [{"t": t, "s": i * 0.5, "e": i * 0.5 + 0.4} for i, t in enumerate("I can not see you there.".split())]


def make(lines, heard=HEARD, duration=3.0, glossary=None):
    return {"id": "x", "title": "T", "speaker": "", "accent": "", "source": "", "duration": duration,
            "lines": [{"text": t, "sounds": s} for t, s in lines], "glossary": glossary or {}, "heard": heard}


class Logic(unittest.TestCase):
    def test_norm_matches_the_app(self):
        # The same table is in ShadowTests/StructuralTests.swift.
        for raw, key in {"“Don’t,”": "don't", "—": "", "CAFÉ": "café", "'tis": "tis", "rock’n’roll": "rock'n'roll", "_x_": "x", "3rd.": "3rd", "well-known": "well-known"}.items():
            self.assertEqual(norm(raw), key, raw)

    def test_same_words_keep_measured_times(self):
        self.assertEqual(align([h["t"] for h in HEARD], HEARD, 3.0), [[h["s"], h["e"]] for h in HEARD])

    def test_merged_and_inserted_words(self):
        t = align("I cannot really see you there.".split(), HEARD, 3.0)
        self.assertEqual(t[3], [1.5, 1.9])  # "see" keeps its time
        self.assertTrue(all(e > s for s, e in t))
        self.assertTrue(all(t[i][1] <= t[i + 1][0] + 1e-9 for i in range(len(t) - 1)))

    def test_words_added_at_both_ends(self):
        t = align("Well I can not see you there. Bye now".split(), HEARD, 4.0)
        self.assertTrue(all(0 <= s < e <= 4.5 for s, e in t))

    def test_words_whisper_missed_in_tight_gap(self):
        tight = [{"t": "a", "s": 0.0, "e": 1.0}, {"t": "b", "s": 1.0, "e": 2.0}]
        file, missing = build(make([("a new b", "uh **nyoo** bee")], tight, 2.0), b"")
        words = file["clip"]["lines"][0]["words"]
        self.assertTrue(all(words[i]["e"] <= words[i + 1]["s"] + 1e-9 for i in range(2)))
        self.assertEqual(missing, ["a", "b", "new"])
        self.assertEqual(file["clip"]["lines"][0]["sounds"], "uh **nyoo** bee")

    def test_build_rules(self):
        file, missing = build(make([("I can not", ""), ("  ", "x"), ("see you there.", "")], glossary={"See": {"meaning": "m", "sounds": "s"}}), b"a", b"art")
        self.assertEqual(len(file["clip"]["lines"]), 2)
        self.assertNotIn("sounds", file["clip"]["lines"][0])
        self.assertEqual(file["clip"]["glossary"]["see"], {"pos": "", "meaning": "m", "synonyms": [], "sounds": "s"})
        self.assertEqual(file["artwork"], b"art")
        self.assertNotIn("see", missing)
        self.assertEqual(build(make([]), b"")[0]["clip"]["lines"], [])
        with self.assertRaises(SystemExit): build(make([("I", "**x")]), b"")
        with self.assertRaises(SystemExit): build(make([("I", "")], glossary={"i": {"meaning": ""}}), b"")
        with self.assertRaises(SystemExit): build(make([("a b", "")], [{"t": "a", "s": 0, "e": 9}, {"t": "b", "s": 9, "e": 10}], 3.0), b"")

    def test_roles_and_scene(self):
        def scene(whos, roles=("a", "b"), info=None):
            d = make([("I can not", ""), ("see you there.", "")])
            for line, who in zip(d["lines"], whos):
                line.update(who=who, tone="dry", means="")
            d["roles"] = [{"id": r, "name": r.upper()} for r in roles]
            d["scene"] = info
            return d
        clip = build(scene("ab", info={"show": "S", "season": 1, "episode": None, "place": ""}), b"")[0]["clip"]
        self.assertEqual([line["who"] for line in clip["lines"]], ["a", "b"])
        self.assertEqual(clip["lines"][0]["tone"], "dry")
        self.assertNotIn("means", clip["lines"][0])
        self.assertEqual(clip["scene"], {"show": "S", "season": 1})
        plain = build(make([("I can not", "")]), b"")[0]["clip"]
        self.assertFalse({"roles", "scene"} & set(plain) or "who" in plain["lines"][0])
        for bad in (scene("ac"), scene("ab", ("a", "a", "b")), scene("ab", ("a", "b", "")), dict(scene("ab"), roles=[{"id": "a"}])):
            with self.assertRaises(SystemExit): build(bad, b"")
        d = scene("ab"); d["lines"].append({"text": "there.", "sounds": ""}); d["lines"][1]["text"] = "see you"
        with self.assertRaises(SystemExit) as e: build(d, b"")
        self.assertIn("there.", str(e.exception))

    def test_pitch(self):
        with tempfile.TemporaryDirectory() as t:
            wav = Path(t) / "a.wav"
            subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "sine=110:d=1", "-f", "lavfi", "-i", "sine=220:d=1", "-f", "lavfi", "-i", "anullsrc=d=1",
                            "-filter_complex", "concat=n=3:v=0:a=1", str(wav)], check=True)
            heard = [{"t": "x", "s": s, "e": e} for s, e in ((0.1, 0.9), (1.1, 1.9), (2.2, 2.9), (0.5, 0.51), (5, 6))]
            shadowclip.add_pitch(wav, heard)
        self.assertAlmostEqual(heard[0]["hz"], 110, delta=5)
        self.assertAlmostEqual(heard[1]["hz"], 220, delta=10)
        self.assertTrue(all("hz" not in w for w in heard[2:]))

    def test_split(self):
        self.assertEqual(split_lines([]), [])
        self.assertEqual(split_lines(HEARD), ["I can not see you there."])
        def w(text, gap=0.0): return [{"t": t, "s": i * (0.3 + gap), "e": i * (0.3 + gap) + 0.3} for i, t in enumerate(text.split())]
        self.assertEqual(len(split_lines(w("one two three four five six seven eight nine ten."))), 1)  # does not strand a word
        self.assertEqual(split_lines(w("one two three four, five six seven eight.")), ["one two three four,", "five six seven eight."])
        self.assertEqual(split_lines(w("one, two three")), ["one, two three"])
        self.assertEqual(len(split_lines(w("a b c d e f g h", 0.5))), 2)  # pauses
        self.assertEqual(len(split_lines(w(" ".join("abcdefghijklmnopqr")))), 2)

    def test_random_corrections_always_give_a_valid_clip(self):
        """Property test: whatever gets corrected, times stay in order and every word is kept."""
        rnd = random.Random(7)
        for case in range(3000):
            t, heard = 0.0, []
            for _ in range(rnd.randint(0, 25)):
                s = t + rnd.choice([0, 0, 0.05, 1.2]); t = s + rnd.choice([0, 0.02, 0.2, 0.6])
                heard.append({"t": rnd.choice("a b c the you. know, —".split()), "s": round(s, 3), "e": round(t, 3)})
            words = [h["t"] for h in heard]
            for _ in range(rnd.randint(0, 8)):
                i = rnd.randint(0, len(words)); op = rnd.random()
                if op < 0.4: words.insert(i, rnd.choice(["new", "really", "a"]))
                elif op < 0.7 and words: words.pop(min(i, len(words) - 1))
                elif words: words[min(i, len(words) - 1)] = "changed"
            try:
                file, _ = build(make([(" ".join(words), "")] if words else [], heard, t + 0.3), b"")
            except SystemExit as e:
                self.fail(f"case {case}: {e} heard={heard} words={words}")
            self.assertEqual([w["t"] for line in file["clip"]["lines"] for w in line["words"]], words)


class CommandLine(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.dir = Path(self.tmp.name); self.addCleanup(self.tmp.cleanup)

    def call(self, *args):
        out = io.StringIO()
        with mock.patch.object(sys, "argv", ["shadowclip.py", *map(str, args)]), contextlib.redirect_stdout(out):
            shadowclip.main()
        return out.getvalue()

    def fake_run(self, *cmd):
        """Real ffmpeg, but a fixed transcript, so the test is fast and always the same."""
        if cmd[0] != "whisper": return self.real(*cmd)
        words = [{"word": " " + h["t"], "start": h["s"], "end": h["e"]} for h in HEARD] + [{"word": " ", "start": 3, "end": 3}]
        (Path(cmd[cmd.index("--output_dir") + 1]) / "audio.json").write_text(json.dumps({"segments": [{"words": words}, {}]}))
        return ""

    def test_draft_edit_pack(self):
        self.real = shadowclip.run
        sound, out = self.dir / "in.wav", self.dir / "d"
        self.real("ffmpeg", "-v", "error", "-f", "lavfi", "-i", "sine=duration=6", sound)
        with mock.patch.object(shadowclip, "run", self.fake_run):
            text = self.call("draft", sound, "--out", out, "--start", "1", "--end", "5", "--title", "a/b: c", "--accent", "rp")
            self.assertIn("6 words, 1 lines", text)
            with self.assertRaises(SystemExit): self.call("draft", sound, "--out", out)  # protects corrections
            first = json.loads((out / "draft.json").read_text())["id"]
            self.call("draft", sound, "--out", out, "--force", "--title", "a/b: c", "--accent", "rp", "--start", "1", "--end", "5")
        data = json.loads((out / "draft.json").read_text())
        self.assertAlmostEqual(data["duration"], 4, delta=0.15)
        self.assertEqual(data["id"], first)  # a new draft updates the clip in the app and does not add a second one
        text = self.call("pack", out)
        self.assertIn("no 'sounds' yet", text); self.assertIn("no meaning yet", text)
        file = plistlib.loads((out / "a-b- c.shadowclip").read_bytes())
        self.assertEqual(file["clip"]["accent"], "rp"); self.assertGreater(len(file["audio"]), 1000)
        data["lines"][0]["sounds"] = "x"; data["glossary"] = {h["t"]: {"meaning": "m"} for h in HEARD}
        (out / "draft.json").write_text(json.dumps(data)); (self.dir / "art.png").write_bytes(b"png")
        text = self.call("pack", out, "--out", self.dir / "x.shadowclip", "--artwork", self.dir / "art.png")
        self.assertNotIn("yet", text)
        self.assertEqual(plistlib.loads((self.dir / "x.shadowclip").read_bytes())["artwork"], b"png")
        data["title"] = "🙂" * 200; (out / "draft.json").write_text(json.dumps(data)); self.call("pack", out)  # long name
        data["title"] = ""; (out / "draft.json").write_text(json.dumps(data)); self.call("pack", out)
        self.assertTrue((out / "Clip.shadowclip").exists())

    def test_pictures_faces_and_focus(self):
        out = self.dir / "pictures"; (out / "faces").mkdir(parents=True)
        example = Path(__file__).parent.parent / "clips/example-scene"
        (out / "audio.m4a").write_bytes((example / "audio.m4a").read_bytes())
        d = json.loads((example / "draft.json").read_text()); d["focus"] = [0.25, 1]
        (out / "draft.json").write_text(json.dumps(d)); (out / "picture.jpg").write_bytes(b"wide"); (out / "picture-2.jpg").write_bytes(b"two"); (out / "picture-3.png").write_bytes(b"three")
        (out / "faces/tom.jpg").write_bytes(b"face")
        self.call("pack", out, "--out", self.dir / "p.shadowclip")
        file = plistlib.loads((self.dir / "p.shadowclip").read_bytes())
        self.assertEqual(file["pictures"], [b"two", b"three"])
        self.assertEqual((file["artwork"], file["clip"]["focus"]), (b"wide", [0.25, 1.0]))
        self.assertEqual({r["id"]: r.get("photo") for r in file["clip"]["roles"]}, {"tom": b"face", "emma": None})
        (out / "faces/nobody.png").write_bytes(b"x")
        with self.assertRaises((SystemExit, AssertionError)): self.call("pack", out)
        (out / "faces/nobody.png").unlink()
        for wrong in ([2, 0], [0.5], ["a", 1]):
            d["focus"] = wrong; (out / "draft.json").write_text(json.dumps(d))
            with self.assertRaises((SystemExit, AssertionError)): self.call("pack", out)

    def test_quiet_recording_gets_louder_and_keeps_its_length(self):
        quiet = self.dir / "quiet.wav"
        shadowclip.run("ffmpeg", "-v", "error", "-f", "lavfi", "-i", "sine=duration=4", "-af", "volume=-25dB", quiet)
        gain = float(shadowclip.level(quiet, []).split("=")[1].split("dB")[0])
        self.assertTrue(15 < gain <= 30, gain)
        self.assertTrue(shadowclip.level(self.dir / "none.wav", []).startswith("volume=0.0dB"))

    def fake_phone(self, phones=1, opens=True, imports=True):
        """Stands in for devicectl and the app: opening the app moves the file from Documents to the library."""
        files = set()
        def ctl(*args):
            if args[:2] == ("list", "devices"):
                sim = {"hardwareProperties": {"reality": "simulated", "platform": "iOS", "udid": "SIM"}, "connectionProperties": {"pairingState": "paired"}}
                real = [{"hardwareProperties": {"reality": "physical", "platform": "iOS", "udid": f"P{i}"}, "connectionProperties": {"pairingState": "paired"}} for i in range(phones)]
                return True, {"devices": [sim, *real]}, ""
            if "copy" in args: files.add(args[-1]); return True, {}, ""
            if "launch" in args:
                if opens and imports:
                    for f in list(files): files.remove(f); files.add(f"Library/Application Support/Clips/{Path(f).stem}/clip.plist")
                return opens, {}, ""
            return True, {"files": [{"relativePath": f} for f in files]}, ""
        return mock.patch.object(shadowclip, "devicectl", ctl), mock.patch.object(shadowclip.time, "sleep", lambda _: None)

    def test_send(self):
        good, bad = self.dir / "a.shadowclip", self.dir / "b.shadowclip"
        good.write_bytes(plistlib.dumps({"clip": {"id": "ID1", "title": "One"}, "audio": b""})); bad.write_text("x")
        def go(*files, **phone):
            one, two = self.fake_phone(**phone)
            with one, two: return self.call("send", *files)
        self.assertIn("In the library on the iPhone: One", go(good))
        for files, phone, words in (([good, bad], {}, "not a .shadowclip"), ([good], {"phones": 0}, "No paired iPhone"), ([good], {"phones": 2}, "--device"),
                                    ([good], {"opens": False}, "locked"), ([good], {"imports": False}, "not in the library yet")):
            with self.assertRaises(SystemExit) as e: go(*files, **phone)
            self.assertIn(words, e.exception.code)

    def test_clear_errors(self):
        for args in (["draft", "x.wav", "--out", self.dir / "d", "--accent", "martian"], ["draft", self.dir / "none.wav", "--out", self.dir / "d"],
                     ["pack", self.dir / "none"]):
            with self.assertRaises(SystemExit) as e: self.call(*args)
            self.assertIsInstance(e.exception.code, str, args)

    def test_accents_file_is_current(self):
        before = (HERE.parent / "Shadow/accents.json").read_text()
        subprocess.run([sys.executable, HERE / "make_accents.py"], check=True, capture_output=True)
        self.assertEqual((HERE.parent / "Shadow/accents.json").read_text(), before)


def lines_run():
    """Line coverage with the standard library only."""
    import ast, threading
    seen, path = set(), str(Path(shadowclip.__file__))
    def tracer(frame, event, arg):
        if frame.f_code.co_filename != path: return None
        seen.add(frame.f_lineno); return tracer
    sys.settrace(tracer); result = unittest.main(argv=["x"], exit=False).result; sys.settrace(None)
    body = [n.lineno for f in ast.walk(ast.parse(Path(path).read_text())) if isinstance(f, ast.FunctionDef)
            for n in ast.walk(f) if isinstance(n, ast.stmt) and n is not f and not (isinstance(n, ast.Expr) and isinstance(n.value, ast.Constant))]
    missed = sorted(set(body) - seen)
    print(f"Lines in functions: {len(set(body)) - len(missed)}/{len(set(body))} run. Not run: {missed}")
    sys.exit(not result.wasSuccessful())


if __name__ == "__main__":
    lines_run() if "--lines" in sys.argv else unittest.main()
