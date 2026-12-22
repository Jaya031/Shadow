# Shadow: design (22 December 2026)

Native iPhone app for shadowing: the learner listens to a native speaker and repeats at the same time.
The owner asked for the app to be built directly, so the choices marked "Claude's call" were not discussed first.

## What the owner asked for

1. A media player with 5 and 10 seconds forward and back (10 s added by the owner on 22 December 2026).
2. AirPods: double press = forward, triple press = back. Settings switches the AirPods skip between 5 s and 10 s.
3. Lyrics that behave like Apple Music.
4. Speed control.
5. Hold a word: brief meaning, synonyms, and a link that searches Google in the default browser.
6. Home screen like Apple Music: recently played, playlists, and accent details with a flag on each clip.
7. "Sounds like": connected speech under each line, with an on/off button. Claude writes it during export.
8. A voice slider like Apple Music Sing.
9. Chunk practice: select words in the lyrics, repeat them, and rewind with one button.
10. Customisation in Settings. Runs on iOS 26 and later, with the iPhone 14 Pro as the main phone.
11. Export of audio clips with lyrics. Claude makes them on the Mac, the app imports them, and the app can also export any clip again.

## Approaches

| Approach | Trade-off |
| --- | --- |
| **SwiftUI + AVPlayer, no third-party code (chosen)** | Smallest app, full AirPods and lock screen access. |
| Web app in a wrapper | Faster to write, but weak background audio and AirPods support. |
| Convert clips to Apple Music tracks | Real Apple Music view, but no word look-up, no custom skips, no custom lyrics timing. |

"Reverse engineer Apple Music" is read as: reproduce the visible behaviour with original code. No Apple code or assets are copied.

## Player header (changed by the owner on 22 December 2026, after version 1.0)

- The speed control (minus, value, plus) is at the top right. It was below the position bar.
- The down arrow is removed. A swipe down from the header closes the player. The small bar at the top is also a button, for VoiceOver and for people who cannot swipe.
- The speed list is a popover, not an iOS menu. A menu keeps the touch, and then a swipe that starts on it cannot close the player.
- The settings button is removed. Settings open from the accent sheet. A clip with no accent shows a small settings button in the same place.

## AirPods

AirPods do not send "double press". iOS converts it to `nextTrackCommand`, and a triple press to `previousTrackCommand`.
The app handles those two commands as a skip forward and a skip back. `skipForwardCommand` / `skipBackwardCommand` have the same action.
By default only next/previous are enabled. Settings can also enable the lock screen skip buttons, and shows the last command received. Must be checked on the real phone.
Speed: AirPods have no spare gesture. App Intents give Siri phrases ("Slower in Shadow"), and Settings can map a press to a different action.

## Lyrics view (behaviours to reproduce)

- Large, bold, left-aligned lines. Active line is bright. Other lines are dim, slightly smaller and blurred by distance.
- Words fill from left to right in time with the voice.
- The active line moves to about one third from the top with a spring.
- Manual scroll removes the blur and stops auto-scroll for 3 s. A tap on a line seeks to it.
- Moving, blurred colour background made from the artwork colours.

## Clip file: `.shadowclip`

One binary property list (Apple's own data format). iOS has no public ZIP reader, and this format needs no extra code on either side.
It holds `clip` (the text data), `audio` (the sound file bytes) and an optional `artwork` (image bytes).
The app writes the same format when the owner taps Export, so an exported clip can be imported again.

clip: version, id, title, speaker, accent, source, audioExt, duration, lines[{start, end, sounds?, words[{t, s, e}]}],
glossary{ word: {pos, sounds?, meaning, synonyms[]} }. `sounds` is optional, so older clips still open. Times are seconds.

The glossary is written by Claude for the meaning in this clip, so it works offline and fits the context.
Look-up order: clip glossary, then the base form of the word, then a button for the built-in iOS dictionary. The Google link is always shown. An offline WordNet dictionary is a possible later addition (needs a download: ask the owner).

The app also imports plain audio with a `.lrc`, `.srt` or `.vtt` file of the same name.

## Mac tool: `tools/shadowclip.py`

Python standard library + the installed `ffmpeg` and `whisper`.
`draft` cuts the audio and transcribes with word times. The draft is JSON: Claude corrects the text lines and adds the glossary. `pack` aligns the corrected words to the measured times, checks the times, lists words with no glossary entry and writes the `.shadowclip`.

## Accents

`tools/make_accents.py` holds the list (34 accents) and writes `Shadow/accents.json`. A clip stores the accent ID. The app also accepts a name, and an unknown accent gets a globe.
Flags are emoji. England, Scotland and Wales have their own. Northern Ireland has no flag emoji, so it shows the UK flag.
The descriptions are from Claude's general knowledge and are short on purpose. They were not checked against a source.

## "Sounds like"

A respelling in the style of Google's pronunciation box: `leh·mee **tel**·yoo`. Bold marks stress, a dot joins sounds. It must describe how this speaker says the line in this clip.

## Chunk practice

First tap = first word, second tap = last word. The part repeats with 0.06 s before and 0.1 s after. Every jump, AirPods included, stays inside the chunk until it is closed. "Your turn" also works with a chunk. Saved chunks, playlists and play history are in `Application Support/Clips/lists.json`, not in the clip file, so they are not exported.

## Voice slider: limit

It lowers the whole recording. Apple Music Sing removes only the singer, because Apple separates voice and music. With speech there is usually no music to keep.

## Extra (Claude's call)

Repeat-line button: the current line loops. Look-up pauses the audio and resumes it on close.

## Not included

Recording, pronunciation scores, accounts, cloud sync, App Store release.
