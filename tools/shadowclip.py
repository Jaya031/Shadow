#!/usr/bin/env python3
"""Make .shadowclip files for the Shadow iPhone app.

  1. draft : cut the audio, transcribe it with word times, write <out>/draft.json and <out>/audio.m4a
  2. edit  : in draft.json correct the "text" of each line, write "sounds" (connected speech, Google style,
             for example "leh·mee **tel**·yoo", bold = stress) and fill "glossary" {word: {pos, sounds, meaning, synonyms}}
  3. pack  : put the corrected words on the measured times, check, write the .shadowclip

Needs ffmpeg and whisper (both installed). Uses only the Python standard library.
"""
import argparse, difflib, json, plistlib, re, subprocess, sys, tempfile, uuid
from pathlib import Path


SENTENCE_END = re.compile(r"[.!?…][\"'”’]?$")


def norm(word):
    """Glossary key. Keep in step with WordLookup.normalise in the app."""
    word = word.lower().replace("’", "'").replace("‘", "'")
    return re.sub(r"^[\W_]+|[\W_]+$", "", word)


def split_lines(words, max_words=9):
    """Short lines are easier to shadow: break after a sentence, at a comma, at a pause, or when a line is full."""
    lines, cur = [], []
    ends = [i for i, w in enumerate(words) if SENTENCE_END.search(w["t"])] + [len(words) - 1]
    for i, w in enumerate(words):
        cur.append(w["t"])
        left = next(e for e in ends if e >= i) - i  # words left in this sentence: do not strand one or two
        gap = words[i + 1]["s"] - w["e"] if i + 1 < len(words) else 0
        if SENTENCE_END.search(w["t"]) or (len(cur) >= 4 and (w["t"][-1] in ",;:" or gap > 0.45)) or (len(cur) >= max_words and left > 2):
            lines.append(" ".join(cur))
            cur = []
    if cur:
        lines.append(" ".join(cur))
    return lines


def align(texts, heard, duration):
    """Give each corrected word a time. Matching words keep the measured time.
    Changed words share the time between their neighbours, in proportion to their length."""
    a, b = [norm(t) or t for t in texts], [norm(w["t"]) or w["t"] for w in heard]
    times = [None] * len(texts)
    for op, i1, i2, j1, j2 in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes():
        if op == "equal":
            for k in range(i2 - i1):
                times[i1 + k] = [heard[j1 + k]["s"], heard[j1 + k]["e"]]
        elif i2 > i1:
            if j2 > j1:
                lo, hi = heard[j1]["s"], heard[j2 - 1]["e"]
            else:  # a word that Whisper did not hear
                lo = heard[j1 - 1]["e"] if j1 else 0.0
                hi = heard[j1]["s"] if j1 < len(heard) else duration
                hi = min(hi, lo + 0.45 * (i2 - i1))
            total, t = sum(len(x) + 1 for x in texts[i1:i2]), lo
            for k in range(i1, i2):
                e = t + (hi - lo) * (len(texts[k]) + 1) / total
                times[k] = [t, e]
                t = e
    # Remove small overlaps and zero-length words.
    for k, (s, e) in enumerate(times):
        s = max(s, times[k - 1][1] if k else 0.0)
        limit = times[k + 1][0] if k + 1 < len(times) else duration
        times[k] = [s, max(e, min(s + 0.04, max(limit, s + 0.01)))]
    return times


def build(draft, audio, artwork=None):
    duration = float(draft["duration"])
    kept = [line for line in draft["lines"] if line["text"].strip()]
    rows = [line["text"].split() for line in kept]
    flat = [w for row in rows for w in row]
    times = align(flat, draft["heard"], duration) if flat else []
    lines, k = [], 0
    for source, row in zip(kept, rows):
        words = [{"t": t, "s": float(times[k + i][0]), "e": float(times[k + i][1])} for i, t in enumerate(row)]
        k += len(row)
        lines.append({"start": words[0]["s"], "end": words[-1]["e"], "words": words})
        if source.get("sounds"):
            if source["sounds"].count("**") % 2:
                raise SystemExit(f"Unpaired ** in the sounds of {source['text']!r}")
            lines[-1]["sounds"] = source["sounds"]
    prev = 0.0
    for line in lines:
        for w in line["words"]:
            if w["s"] < prev - 1e-6 or w["e"] <= w["s"] or w["e"] > duration + 0.5:
                raise SystemExit(f"Time error at word {w['t']!r}: {w['s']:.2f} to {w['e']:.2f}, previous end {prev:.2f}")
            prev = w["e"]
    glossary = {}
    for key, g in draft["glossary"].items():
        if not g.get("meaning"):
            raise SystemExit(f"Glossary entry {key!r} has no meaning")
        glossary[norm(key)] = {"pos": g.get("pos", ""), "meaning": g["meaning"], "synonyms": list(g.get("synonyms", []))}
        if g.get("sounds"):
            glossary[norm(key)]["sounds"] = g["sounds"]
    clip = {"version": 1, "id": draft["id"], "title": draft["title"], "speaker": draft["speaker"], "accent": draft["accent"],
            "source": draft["source"], "audioExt": "m4a", "duration": duration, "lines": lines, "glossary": glossary}
    file = {"clip": clip, "audio": audio}
    if artwork:
        file["artwork"] = artwork
    missing = sorted({norm(w) for w in flat if norm(w)} - set(glossary))
    return file, missing


def run(*cmd):
    p = subprocess.run([str(c) for c in cmd], capture_output=True, text=True)
    if p.returncode:
        sys.exit(f"{cmd[0]} failed:\n{p.stderr[-1500:]}")
    return p.stdout


def check_accent(name):
    ids = [a["id"] for a in json.loads((Path(__file__).parent.parent / "Shadow/accents.json").read_text())]
    if name and name not in ids:
        sys.exit(f"Unknown accent {name!r}. Use one of: {', '.join(ids)}")


def draft(a):
    check_accent(a.accent)
    out = Path(a.out)
    if (out / "draft.json").exists() and not a.force:
        sys.exit(f"{out / 'draft.json'} exists. Use --force to replace it (this loses your corrections).")
    out.mkdir(parents=True, exist_ok=True)
    audio = out / "audio.m4a"
    cut = (["-ss", a.start] if a.start else []) + (["-to", a.end] if a.end else [])
    run("ffmpeg", "-y", "-v", "error", *cut, "-i", a.input, "-vn", "-map_metadata", "-1", "-ac", "2", "-ar", "44100", "-c:a", "aac", "-b:a", "160k", audio)
    duration = float(run("ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", audio))
    with tempfile.TemporaryDirectory() as tmp:
        run("whisper", audio, "--model", a.model, "--language", "en", "--word_timestamps", "True", "--condition_on_previous_text", "False",
            "--output_format", "json", "--output_dir", tmp, "--fp16", "False")
        result = json.loads((Path(tmp) / "audio.json").read_text())
    heard = []
    for seg in result["segments"]:
        for w in seg.get("words", []):
            if w["word"].strip():
                heard.append({"t": w["word"].strip(), "s": round(float(w["start"]), 3), "e": round(float(w["end"]), 3)})
    data = {"id": str(uuid.uuid4()).upper(), "title": a.title or Path(a.input).stem, "speaker": a.speaker, "accent": a.accent,
            "source": a.source, "duration": duration, "lines": [{"text": t, "sounds": ""} for t in split_lines(heard)], "glossary": {}, "heard": heard}
    (out / "draft.json").write_text(json.dumps(data, ensure_ascii=False, indent=1))
    print(f"{out / 'draft.json'}: {len(heard)} words, {len(data['lines'])} lines, {duration:.1f} s\n")
    print("\n".join(line["text"] for line in data["lines"]))


def pack(a):
    folder = Path(a.folder)
    if not (folder / "draft.json").exists():
        sys.exit(f"{folder / 'draft.json'} does not exist. Run 'draft' first.")
    data = json.loads((folder / "draft.json").read_text())
    check_accent(data["accent"])
    art = Path(a.artwork).read_bytes() if a.artwork else None
    file, missing = build(data, (folder / "audio.m4a").read_bytes(), art)
    name = re.sub(r'[/\\:?%*|"<>\n]', "-", data["title"])[:80]
    while len(name.encode()) > 200:  # a file name can hold 255 bytes, and one emoji can use 28
        name = name[:-1]
    name = name or "Clip"
    out = Path(a.out) if a.out else folder / f"{name}.shadowclip"
    out.write_bytes(plistlib.dumps(file, fmt=plistlib.FMT_BINARY))
    print(f"Wrote {out} ({out.stat().st_size / 1e6:.2f} MB, {len(file['clip']['lines'])} lines, {len(file['clip']['glossary'])} meanings)")
    silent = [line["text"] for line in data["lines"] if not line.get("sounds")]
    if silent:
        print(f"{len(silent)} lines have no 'sounds' yet, first: {silent[0]}")
    if missing:
        print(f"{len(missing)} words have no meaning yet: {', '.join(missing)}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(required=True)
    d = sub.add_parser("draft")
    d.add_argument("input")
    d.add_argument("--out", required=True)
    for flag in ("start", "end", "title", "speaker", "accent", "source"):
        d.add_argument(f"--{flag}", default="")
    d.add_argument("--model", default="small")
    d.add_argument("--force", action="store_true")
    d.set_defaults(run=draft)
    k = sub.add_parser("pack")
    k.add_argument("folder")
    k.add_argument("--out")
    k.add_argument("--artwork")
    k.set_defaults(run=pack)
    a = p.parse_args()
    a.run(a)


if __name__ == "__main__":
    main()
