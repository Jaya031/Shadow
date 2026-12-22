# Shadow: test report

Date: 22 December 2026. Simulator: iPhone 17. The last full run took 6 minutes.

## What was tested

- **Structural tests** examine the code from the inside. They run each branch and each limit value. Code coverage shows how much of the code the tests ran.
- **Functional tests** examine the app from the outside. They compare each feature with what it must do, and ignore the code.
- **Screen tests** tap the real screens automatically, on hidden copies of the simulator.
- **User scenarios** are complete tasks, done by hand on the visible simulator.

## Results

| Part | Result |
|---|---|
| App tests | 94 of 94 pass (81 logic tests, 13 screen tests) |
| Code coverage of the app | 96.6% of the lines (33.9% before this work) |
| Clip tool on the Mac | 11 of 11 pass, every line inside its functions ran |
| User scenarios by hand | 5 of 5 pass |
| Build for a real iPhone | Succeeds. Version 1.0 was installed on an iPhone 14 Pro with iOS 27.0.1, and it opens. Its features were not tested there yet. |

## User scenarios

| Scenario | Actions | Result |
|---|---|---|
| First open | Open the app, play the clip, follow the lyrics | Pass |
| Difficult word | Hold "knackered", read the meaning and synonyms, open Google, return | Pass. Google opened in the default browser and the clip continued. |
| Hard phrase | Select "was spot on.", slow down to 0.95×, show "Sounds like", rewind | Pass. The chunk repeated 5 times. It ends at the last word of the clip. **Rewind** was checked with the saved chunk "cup of tea.": from a pause, it played the chunk again. |
| Daily practice | Make a playlist, add a clip, play it, use the mini player, delete the playlist | Pass. The playlist had one clip. The automatic tests cover the move to the next clip. |
| Personal settings | Set the AirPods skip to 10 s and "Your turn" on, restart the app | Pass. Both choices stayed. |

The test playlist was deleted and the settings were put back.

## Faults found and corrected

- The app accepted damaged clips: impossible times, no audio, or audio that iOS cannot play.
- "Repeat the clip" stopped a playlist from continuing. **Play** did not restart a clip that was already loaded.
- A skip to a point before the first line turned the line repeat off. After a chunk, the repeat could choose the wrong line.
- "running", "stopped" and "tried" did not find "run", "stop" and "try".
- Some lyrics files lost apostrophes, joined two lines, or showed codes such as `&amp;`.
- Very long titles stopped an export. Unknown file types gave no message.
- The touch area of short words, such as "I", was too small.

## Known limits

- iOS logs "AttributeGraph: cycle detected" for the mini player. A change that removed most of these warnings left the mini player on "Not playing", so the change was reversed. The warning was seen when the app ran directly. The logs of the hidden copies do not show it. It had no visible effect in these tests.
- `testLookupPausesAndResumes`, `testSettings` and `testTouchControls` failed in one earlier run, when the Mac was overloaded. They pass in the last run. The cause was not proved.
- Not tested: the features on a real iPhone, AirPods presses, the Lock Screen, Siri and AirDrop. The tests send the same commands that AirPods send, but not from real AirPods.

## Run the tests again

- App: `tools/run-tests.sh all`. Use `SHADOW_WORKERS=2` before it if the Mac is busy.
- Clip tool: `cd tools && python3 test_shadowclip.py`
- Do not use the visible simulator during the app tests.

## After version 1.0: new player header

- The results above are for version 1.0. The complete test set was not finished for the new header, because the owner stopped it.
- First run of the 14 screen tests: 13 passed. The new swipe test found two faults: a swipe on the accent button could open its panel, and a swipe on the speed value did nothing. Both are corrected.
- After the correction, the swipe test passes from the accent button and from the three parts of the speed control.
- A complete run started after the correction, and the owner stopped it. Before the stop, 27 tests passed and 2 screen tests failed: `testChunkFromStartToEnd` and `testLargeText`.
- `testLargeText` failed because of the test: it tapped the old position of a clip row that moved. The test now scrolls the row clear of the mini player first. The app was not changed.
- `testChunkFromStartToEnd` passed in the next two runs. The cause of its one failure was not proved, but it uses the same step.
- Last run: `testChunkFromStartToEnd`, `testLargeText` and `testTouchControls` pass, 3 of 3. The complete set was not run again after the last correction.
