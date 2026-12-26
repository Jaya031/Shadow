# Shadow: test report

Tested on 22 December 2026 on an iPhone 17 simulator. The last full run took 6 minutes.

## What was tested

- **Structural tests** look at the code from the inside and run each branch and each limit value. Code coverage shows how much of the code they reached.
- **Functional tests** look at the app from the outside and compare each feature with what it should do.
- **Screen tests** tap through the real screens automatically, on a simulator without a window.
- **User scenarios** are whole tasks, done by hand in the simulator.

## Results

| Part | Result |
|---|---|
| App tests | 94 of 94 pass (81 logic tests, 13 screen tests) |
| Code coverage of the app | 96.6% of the lines (33.9% before this work) |
| Clip tool on the Mac | 11 of 11 pass, every line inside its functions ran |
| User scenarios by hand | 5 of 5 pass |
| Build for a real iPhone | Works. Version 1.0 was installed on an iPhone 14 Pro with iOS 27.0.1, and it opened. Its features were not tested on the phone yet. |

## User scenarios

| Scenario | Actions | Result |
|---|---|---|
| First open | Open the app, play the clip, follow the lyrics | Pass |
| Difficult word | Hold "knackered", read the meaning and synonyms, open Google, return | Pass. Google opened in the default browser and the clip continued. |
| Hard phrase | Select "was spot on.", slow down to 0.95×, show "Sounds like", rewind | Pass. The chunk repeated 5 times. It ends at the last word of the clip. **Rewind** was checked with the saved chunk "cup of tea.": from a pause, it played the chunk again. |
| Daily practice | Make a playlist, add a clip, play it, use the mini player, delete the playlist | Pass. The playlist had one clip. The automatic tests cover the move to the next clip. |
| Personal settings | Set the AirPods skip to 10 s and "Your turn" on, restart the app | Pass. Both choices stayed. |


## Faults found and fixed

- The app accepted damaged clips: impossible times, no audio, or audio that iOS cannot play.
- "Repeat the clip" stopped a playlist from continuing. **Play** did not restart a clip that was already loaded.
- A skip to a point before the first line turned the line repeat off. After a chunk, the repeat could choose the wrong line.
- "running", "stopped" and "tried" did not find "run", "stop" and "try".
- Some lyrics files lost apostrophes, joined two lines, or showed codes such as `&amp;`.
- Very long titles stopped an export. Unknown file types gave no message.
- The touch area of short words, such as "I", was too small.

## Known limits

- iOS logs "AttributeGraph: cycle detected" for the mini player. I tried a change that removed most of these warnings, but it left the mini player stuck on "Not playing", so I took it back. The warning appears when the app runs directly and not on the hidden test copies. It had no visible effect in these tests.
- `testLookupPausesAndResumes`, `testSettings` and `testTouchControls` failed in one earlier run while the Mac was overloaded, and passed in the last one. I have not proved the cause.
- Not tested: the features on a real iPhone, the Lock Screen, Siri, AirDrop and real AirPods. The tests send the same commands that AirPods send.

## Run the tests again

- App: `tools/run-tests.sh all`. Put `SHADOW_WORKERS=3` before it for a faster run on a Mac that has nothing else to do.
- Clip tool: `cd tools && python3 test_shadowclip.py`
- The app tests make their own simulator, so the one you use keeps its clips and settings.

## Version 1.1: new player header

- The results above are for version 1.0. I stopped the full run for the new header before it finished.
- In the first run, 13 of the 14 screen tests passed. The new swipe test found two faults: a swipe on the accent button could open its panel, and a swipe on the speed value did nothing. Both are fixed.
- The swipe test now passes from the accent button and from the three parts of the speed control.
- I started another full run after that and stopped it early. By then 27 tests had passed and 2 screen tests had failed: `testChunkFromStartToEnd` and `testLargeText`.
- `testLargeText` failed because the test tapped the old position of a clip row that had moved. It now scrolls the row clear of the mini player first. The app did not need a change.
- `testChunkFromStartToEnd` passed in the next two runs. It uses the same step, which is probably why it failed once, but I have not proved it.
- In the last run `testChunkFromStartToEnd`, `testLargeText` and `testTouchControls` all pass. I did not repeat the full set after the last fix.

## Version 1.2: role-play

This was a full run on 23 December 2026, so it also covers the header from version 1.1.

| Part | Result |
|---|---|
| App tests | 113 of 113 pass in 13 minutes, on one hidden simulator |
| Code coverage of the app | 96.7% of the lines (role-play screen 96.3%, player 96.8%) |
| Clip tool on the Mac | 15 of 15 pass |
| Build for a real iPhone | Works, and version 1.2 was installed on an iPhone 14 Pro. Role-play was not tested on the phone yet. |

The new tests cover turns and roles, each way of speaking, the wait, the jump over long pauses, AirPods commands, the end of a scene, the two sides of the chat, hidden words, the information sheet and large text. One test also throws 400 random actions in a row at a scene.

After that came a session by hand with a real two-person scene, the way a learner would use it. It led to these fixes:

- The chat scrolled to the wrong line.
- Some text was cut off or went outside its bubble.
- There was no time to get ready if the learner speaks first. Now there are 2.5 seconds.
- Short parts of one turn looked like separate messages. Now a turn reads as one message.
- The Start button covered the text below it.

I stopped an earlier run because I needed the Mac. Until then 107 tests had passed and 2 new screen tests had failed. Both failures came from the test steps (a sheet that stayed open, and a menu that was still closing), so the app did not change.

Two small faults were fixed after the full run. The screen could lock while a scene waited (only if it was opened from the player), and the note at the end of a scene belonged to the wrong line. The role-play tests and the touch control test passed again afterwards, but I did not repeat the full set. The screen lock itself only shows on a real iPhone.

Automatic tests no longer make a sound, and they use one simulator by default.

### Simpler player controls

The full set passed again after the player layout changed: 113 of 113, in two runs (12 screen tests of the player and role-play, then the other 101). There are new checks for each item in the two dropdowns, a repeat that starts from a pause, the bar that stops it, and a swipe down that starts on a dropdown button. Every item was also opened by hand in the iPhone 14 Pro simulator. The simulator has no list of audio devices, so that part still needs a real iPhone.

## Version 1.3: pictures, faces and role-play shortcuts

Tested on 23 December 2026 on a hidden iPhone 17 simulator, with the sound off.

| Part | Result |
|---|---|
| App tests | 124 tests. In the full run 122 passed and 2 failed. After the fixes below, all logic tests and the settings screen test passed again (104 of 104). I did not repeat the other 20 screen tests. |
| Clip tool on the Mac | 16 of 16 pass |
| Build for a real iPhone | Works |

The new tests cover every cut of a picture, the focus point, shrinking large photos, swiping between pictures, holding a face, every role-play shortcut, the separate AirPods presses for the player and the role-play, the hold menu, and the way out of each screen.

What the tests found:

- "Next line" stayed on the first line when it came right after a clip opened (`testSiriIntents`). Fixed.
- VoiceOver read the name of an AirPods shortcut twice and left out the chosen action (`testSettingsAndPartThroughTheInformation`). Fixed.
- `testAWholeSceneAloneSkipsTheLongPause` failed once, when playback stopped in the middle of the scene. It then passed five times in a row, and again in the last run. I do not know the cause yet.

The AirPods presses in a role-play were not tested on a real iPhone at this point.
