# Shadow

**Version 1.0** (22 December 2026). Needs iOS 26 or later.

An iPhone app for shadowing native accents. Built by Claude Code on 22 December 2026. Design and reasons: `docs/DESIGN.md`.

## Make a clip (Claude does this)

1. `python3 tools/shadowclip.py draft --help` shows the options. `draft` cuts the audio and writes `draft.json`. `--accent` takes an ID from `Shadow/accents.json`.
2. Edit `draft.json`: correct each line's `text`, listen to the audio and write `sounds`, then fill `glossary`.
3. `python3 tools/shadowclip.py pack <draft folder> --out <name>.shadowclip`
4. Send the file to the iPhone with AirDrop, and open it with Shadow.

Example with every field: `clips/example/draft.json`.

## Test

- `cd tools && python3 test_shadowclip.py`
- `tools/run-tests.sh all` runs every app test on hidden copies of the simulator.
- Do not use the visible simulator during the tests.
- Results, faults and limits: `docs/TEST-REPORT.md`

## Not tested yet

AirPods presses, Lock Screen, Siri phrases and AirDrop import. Version 1.0 was installed on an iPhone 14 Pro with iOS 27.0.1, but its features were not tested there yet.

`build/` and `build-device/` hold temporary build files.
