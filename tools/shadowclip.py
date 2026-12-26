#!/usr/bin/env python3
"""Make .shadowclip files for the Shadow iPhone app.

  1. draft : cut the audio, transcribe it with word times, write <out>/draft.json and <out>/audio.m4a
  2. edit  : in draft.json correct the "text" of each line, write "sounds" (connected speech, Google style,
             for example "leh·mee **tel**·yoo", bold = stress) and fill "glossary" {word: {pos, sounds, meaning, synonyms}}.
             For role-play also fill "roles" [{id, name, about, feels, wants, speaks}], "scene" {show, season, episode, title, place,
             before, situation, tone}, and "who" (a role id), "tone" and "means" of each line. "hz" in "heard" is the pitch of the voice.
  3. pack  : put the corrected words on the measured times, check, write the .shadowclip
  4. send  : copy .shadowclip files to the paired iPhone (Wi-Fi or cable), open Shadow, check that they are in the library

Needs ffmpeg and whisper. "send" also needs Xcode and Shadow on the iPhone. Uses only the Python standard library.
"""
import argparse, array, difflib, json, operator, plistlib, re, statistics, subprocess, sys, tempfile, time, uuid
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
        lines[-1].update({k: source[k] for k in ("who", "tone", "means") if source.get(k)})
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
    roles = draft.get("roles") or []
    if any(not r.get("id") or not r.get("name") for r in roles):
        raise SystemExit("Each role needs an 'id' and a 'name'")
    said, known = {line.get("who") for line in lines} - {None}, [r["id"] for r in roles]
    if len(set(known)) != len(known):
        raise SystemExit("Two roles have the same id")
    if said - set(known):
        raise SystemExit(f"Lines use a role that is not in 'roles': {', '.join(sorted(said - set(known)))}")
    if len(said) > 1 and any(not line.get("who") for line in lines):
        raise SystemExit(f"No 'who' for the line {next(' '.join(w['t'] for w in line['words']) for line in lines if not line.get('who'))!r}")
    if roles:
        clip["roles"] = roles
    if draft.get("scene"):
        clip["scene"] = {k: v for k, v in draft["scene"].items() if v not in (None, "")}
    if draft.get("focus"):
        focus = draft["focus"]
        if len(focus) != 2 or not all(isinstance(v, (int, float)) and 0 <= v <= 1 for v in focus):
            raise SystemExit("'focus' needs two numbers from 0 to 1: the centre of the subject, from the left and from the top")
        clip["focus"] = [float(v) for v in focus]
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


def add_pitch(audio, heard, rate=4000, size=240):
    """Adds "hz", the median pitch of each word. It helps to see who speaks: men are often near 85 to 155 Hz, women near 165 to 255 Hz.
    Whispered or noisy words get no value, and a value can be double or half of the real pitch, so read it over a whole line."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(audio), "-ac", "1", "-af", "lowpass=f=900", "-ar", str(rate), "-f", "s16le", "-"], capture_output=True).stdout
    pcm = array.array("h", raw[:len(raw) // 2 * 2])
    for word in heard:
        found = []
        for i in range(int(word["s"] * rate), min(int(word["e"] * rate), len(pcm)) - size, size // 3):
            x = pcm[i:i + size]
            mean = sum(x) / size
            x = [v - mean for v in x]
            energy = sum(v * v for v in x) / size
            if energy < 250 ** 2:
                continue
            fit, lag = max((sum(map(operator.mul, x, x[n:])) / (size - n) / energy, n) for n in range(11, 57))
            if fit > 0.6:
                found.append(rate / lag)
        if found:
            word["hz"] = round(statistics.median(found))


def check_accent(name):
    ids = [a["id"] for a in json.loads((Path(__file__).parent.parent / "Shadow/accents.json").read_text())]
    if name and name not in ids:
        sys.exit(f"Unknown accent {name!r}. Use one of: {', '.join(ids)}")


def level(source, cut):
    """One constant gain for the whole recording, so that a quiet recording is easy to hear and the voices do not change.
    A limiter catches short peaks. The length does not change."""
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", *cut, "-i", source, "-vn", "-af", "loudnorm=print_format=json", "-f", "null", "-"],
                       capture_output=True, text=True)
    found = re.search(r'"input_i"\s*:\s*"([-\d.]+)"', p.stderr)
    gain = min(max(-16 - float(found[1]), 0), 30) if found else 0
    return f"volume={gain:.1f}dB,alimiter=limit=0.84:level=false"


def draft(a):
    check_accent(a.accent)
    out = Path(a.out)
    if (out / "draft.json").exists() and not a.force:
        sys.exit(f"{out / 'draft.json'} exists. Use --force to replace it (this loses your corrections).")
    # A new draft of the same clip keeps its ID, so the app updates the clip and does not add a second one.
    old = json.loads((out / "draft.json").read_text()) if (out / "draft.json").exists() else {}
    out.mkdir(parents=True, exist_ok=True)
    audio = out / "audio.m4a"
    cut = (["-ss", a.start] if a.start else []) + (["-to", a.end] if a.end else [])
    run("ffmpeg", "-y", "-v", "error", *cut, "-i", a.input, "-vn", "-map_metadata", "-1", "-af", level(a.input, cut), "-ac", "2", "-ar", "44100", "-c:a", "aac", "-b:a", "160k", audio)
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
    add_pitch(audio, heard)
    data = {"id": old.get("id") or str(uuid.uuid4()).upper(), "title": a.title or Path(a.input).stem, "speaker": a.speaker, "accent": a.accent,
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
    pictures = [Path(a.artwork)] if a.artwork else sorted((p for p in folder.glob("picture*") if p.suffix.lower() in (".jpg", ".jpeg", ".png")), key=lambda p: p.stem)
    if len(pictures) > 6:
        sys.exit("A clip can have 6 pictures at most")
    art = pictures[0].read_bytes() if pictures else None
    faces = {p.stem: p.read_bytes() for p in sorted((folder / "faces").glob("*")) if p.suffix.lower() in (".jpg", ".jpeg", ".png")}
    unknown = set(faces) - {r.get("id") for r in data.get("roles") or []}
    if unknown:
        sys.exit(f"Pictures in 'faces' without a role: {', '.join(sorted(unknown))}. Name each picture like the 'id' of the role.")
    file, missing = build(data, (folder / "audio.m4a").read_bytes(), art)
    if len(pictures) > 1:
        file["pictures"] = [p.read_bytes() for p in pictures[1:]]
    for role in file["clip"].get("roles", []):
        if role["id"] in faces:
            role["photo"] = faces[role["id"]]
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


BUNDLE = "com.deepu.shadow"


def devicectl(*args):
    """Runs devicectl. Returns (worked, result, error text)."""
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "out.json"
        p = subprocess.run(["xcrun", "devicectl", *map(str, args), "--timeout", "40", "--json-output", str(out)], capture_output=True, text=True)
        data = json.loads(out.read_text()) if out.exists() else {}
    return p.returncode == 0, data.get("result", {}), p.stderr.strip()


def find_iphone(wanted=""):
    _, result, _ = devicectl("list", "devices")
    phones = [d for d in result.get("devices", []) if d.get("hardwareProperties", {}).get("reality") == "physical"
              and d["hardwareProperties"].get("platform") == "iOS" and d.get("connectionProperties", {}).get("pairingState") == "paired"]
    ids = [d["hardwareProperties"]["udid"] for d in phones]
    if wanted in ids or (not wanted and len(ids) == 1):
        return wanted or ids[0]
    sys.exit("No paired iPhone found. Unlock it, and put it on the same Wi-Fi as this Mac or connect the cable." if not ids
             else f"Choose an iPhone with --device: {', '.join(ids)}")


def phone_files(device):
    ok, result, error = devicectl("device", "info", "files", "--device", device, "--domain-type", "appDataContainer", "--domain-identifier", BUNDLE)
    if not ok:
        sys.exit(f"Cannot read the files of Shadow on the iPhone:\n{error[-600:]}")
    return {f["relativePath"].strip("/") for f in result.get("files", [])}


def send(a):
    clips = []
    for name in a.files:  # read every file first, so that a bad file stops the work before anything is sent
        try:
            clips.append((Path(name), plistlib.loads(Path(name).read_bytes())["clip"]))
        except (OSError, KeyError, plistlib.InvalidFileException) as e:
            sys.exit(f"{name} is not a .shadowclip file ({type(e).__name__}).")
    device = find_iphone(a.device)
    waiting = {}
    for path, clip in clips:
        waiting[f"Documents/{clip['id']}.shadowclip"] = clip
        ok, _, error = devicectl("device", "copy", "to", "--device", device, "--domain-type", "appDataContainer", "--domain-identifier", BUNDLE,
                                 "--source", path.resolve(), "--destination", f"Documents/{clip['id']}.shadowclip")
        if not ok:
            sys.exit(f"Copy of {path.name} failed:\n{error[-600:]}")
    opened, _, _ = devicectl("device", "process", "launch", "--terminate-existing", "--device", device, BUNDLE)
    if not opened:
        sys.exit("The clips are on the iPhone, but Shadow did not open (is the iPhone locked?). Open Shadow, and it adds them to the library.")
    for _ in range(8):  # the app moves each file from Documents to its library
        time.sleep(1.5)
        files = phone_files(device)
        left = [c["title"] for f, c in waiting.items() if f in files or not any(x.endswith(f"Clips/{c['id']}/clip.plist") for x in files)]
        if not left:
            print("In the library on the iPhone: " + ", ".join(c["title"] for c in waiting.values()))
            return
    sys.exit(f"Copied, but not in the library yet: {', '.join(left)}. Open Shadow and look for a message.")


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
    k.add_argument("--artwork", help="a 16:9 picture. Default: picture.jpg, picture-2.jpg and so on in the clip folder")
    k.set_defaults(run=pack)
    n = sub.add_parser("send")
    n.add_argument("files", nargs="+")
    n.add_argument("--device", default="", help="UDID, only if more than one iPhone is paired")
    n.set_defaults(run=send)
    a = p.parse_args()
    a.run(a)


if __name__ == "__main__":
    main()
