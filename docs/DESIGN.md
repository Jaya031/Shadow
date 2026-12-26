# Shadow: design notes

Shadow is a native iPhone app for shadowing: you listen to a native speaker and repeat at the same time. These notes explain what I wanted from it and why it works the way it does.

## What I wanted

1. A media player with jumps of 5 and 10 seconds, forward and back.
2. AirPods control: double press for forward, triple press for back. A setting switches that jump between 5 and 10 seconds.
3. Lyrics that behave like the ones in Apple Music.
4. Speed control.
5. Hold a word for a short meaning, synonyms, and a link that searches Google in the default browser.
6. A home screen like Apple Music, with recently played clips, playlists, and the accent of each clip with its flag.
7. "Sounds like" text under each line that shows the connected speech, with a button to turn it on and off. It is written when the clip is made.
8. A voice slider like Apple Music Sing.
9. Chunk practice: select words in the lyrics, repeat them, and rewind with one button.
10. Plenty to customise in Settings. The app runs on iOS 26 and later, and my main phone is an iPhone 14 Pro.
11. Audio clips with lyrics that are made on a Mac and imported into the app. The app can export any clip again.

## Approaches

| Approach | Trade-off |
| --- | --- |
| **SwiftUI + AVPlayer, no third-party code (chosen)** | Smallest app, full AirPods and lock screen access. |
| Web app in a wrapper | Faster to write, but weak background audio and AirPods support. |
| Convert clips to Apple Music tracks | Real Apple Music view, but no word look-up, no custom skips, no custom lyrics timing. |

Apple Music is the model for how the player behaves. No Apple code or assets are copied.

## Player header (version 1.1)

- The speed control (minus, value, plus) moved from below the position bar to the top right.
- The down arrow is gone, because a swipe down from the header closes the player. The small bar at the top is also a button, for VoiceOver and for people who cannot swipe.
- The speed list is a popover. An iOS menu keeps the touch, so a swipe that starts on it could not close the player.
- There is no settings button in the header. Settings open from the accent sheet and, since version 1.2, from **Options**.

## Player controls (version 1.2)

The bottom of the player had become too full: 11 buttons, six of them small icons without words.

- The bottom now has only the position and the five play buttons. Play is the largest. The 5-second jump is the usual one, so it is larger than the 10-second jump.
- Two dropdowns sit below the title. **Practice** has repeat this line, practise a chunk, role-play and the saved chunks. **Options** has pronunciation, voice volume and all settings. Each item has a name and a short note.
- While a line or a chunk repeats, a bar above the position shows it and has a button to stop it. The Practice button is white during that time.
- The header has the title, an **audio output** button and a **speed** button with a list. I do not change the speed often enough for separate minus and plus buttons. There is no picture in the header, because it took space from the title.
- The downside is that repeat and pronunciation now take two taps.
- The dropdowns are popovers, because an iOS menu cannot hold a slider and blocks the swipe that closes the player.

## Role-play (version 1.2)

The learner plays one person in a scene and the recording plays the other. It works for any clip with two or more speakers.

- It is a full-screen mode of its own. The player follows one voice, while a scene needs turns, a side for each person and other controls. It opens from the **Role-Play** row on the Home tab, from the menu you get when you hold a clip, and from **Practice** in the player.
- A turn is every line that one person says in a row. The learner's turns are on the right in blue, and the other person's are on the left in grey. Without "Sounds like", a turn reads as one message.
- There are three ways to say your lines: **Listen first** (hear the line, then say it), **Together** (the actor is turned down to 35%) and **On my own** (the actor is silent, which is the default).
- By default you get 1.25 times as long as the actor took. With **Wait for me**, the scene stops after each of your lines until you tap or press the AirPods once.
- If you speak first and on your own, you have 2.5 seconds to get ready. Gaps of more than 0.6 seconds between turns are skipped.
- One AirPods press pauses or continues. The double and triple press have their own settings here, with 12 actions each (by default, next turn and back one turn), and the player keeps its own. AirPods have no other presses, so seven Siri phrases fill the gap.
- **Hide** leaves only the first letter of each of your words. Tapping or holding a word works as it does in the player.
- The notes under the current turn give the tone and the hidden meaning. The information sheet has the show, season, episode, story, people and the meaning of every line.
- The cross, the small bar and a swipe down all go straight to the tabs, even if you came from the player.
- Settings are two steps away, behind the information button, and the role-play settings come first there. You can also change your part in the information sheet.
- The row of options at the bottom (style, Wait, Hide, Tone, Sounds) stays on the screen. I tried a version without it and wanted it back.
- The "get ready" countdown stops while the information sheet is open, so the scene does not start behind it.
- There is no recording of your own voice. It would need the microphone, and AirPods sound worse while their microphone is on.

## Pictures (version 1.3)

- A clip can have up to 6 pictures. The first one is the cover for lists, cards and the Lock Screen. You can swipe through all of them on the page where you choose a part and in the information sheet.
- Banners are 16:9 and lists use a square. `focus` marks the centre of the subject, and each cut keeps it in view. If you choose a photo yourself in **Edit details**, the app looks for faces on the iPhone and sets this point.
- Each person can have a face in the circle. Hold it to see it large, and tap to close it. Without a face, the circle shows the first letter of the name.
- The two example clips have original drawings (`docs/drawings/`). Pictures from a show belong in your own private clips and are never part of this repository.

## AirPods

AirPods do not send a "double press". iOS turns it into `nextTrackCommand`, and a triple press into `previousTrackCommand`.
The app treats those two commands as a skip forward and a skip back. `skipForwardCommand` and `skipBackwardCommand` do the same.
By default only next and previous are on. Settings can also turn on the lock screen skip buttons, and it shows the last command the app received. This still needs a check on a real phone.
AirPods have no gesture left for speed, so App Intents add Siri phrases ("Slower in Shadow"), and Settings can give a press a different action.

## Lyrics view

- The lines are large, bold and left-aligned. The active line is bright, and the others are dim, slightly smaller and more blurred the further away they are.
- Words fill from left to right in time with the voice.
- The active line moves to about a quarter from the top with a spring.
- Scrolling by hand removes the blur and stops the automatic scroll for 3 seconds. A tap on a line jumps to it.
- The background is a slow, blurred mix of the colours in the artwork.

## Clip file: `.shadowclip`

A clip is one binary property list, Apple's own data format. iOS has no public ZIP reader, and this format needs no extra code on either side.
It holds `clip` (the text data), `audio` (the sound file bytes), an optional `artwork` (image bytes) and optional `pictures` (more images).
The app writes the same format when you tap Export, so an exported clip can be imported again.

clip: version, id, title, speaker, accent, source, audioExt, duration, lines[{start, end, sounds?, who?, tone?, means?, words[{t, s, e}]}], focus?[x, y], roles?[{id, name, photo?, about?, feels?, wants?, speaks?}], scene?{show, season, episode, title, place, before, situation, tone},
glossary{ word: {pos, sounds?, meaning, synonyms[]} }. The fields with `?` are optional, so older clips still open. Times are seconds.

The glossary gives the meaning in this clip, so it fits the context and works offline.
The panel looks in the clip's glossary first, then for the base form of the word, and then offers the built-in iOS dictionary. The Google link is always there. An offline WordNet dictionary could come later, but it would be an extra download.

The app also imports plain audio with a `.lrc`, `.srt` or `.vtt` file of the same name.

## Mac tool: `tools/shadowclip.py`

It needs only Python's standard library, `ffmpeg` and `whisper`.
`draft` cuts the audio and transcribes it with word times. The draft is a JSON file where you correct the lines and fill in the glossary. `pack` puts the corrected words on the measured times, checks them, lists the words that have no meaning yet and writes the `.shadowclip`.

## Accents

`tools/make_accents.py` holds the list (34 accents) and writes `Shadow/accents.json`. A clip stores the accent ID. The app also accepts a name, and an unknown accent gets a globe.
Flags are emoji. England, Scotland and Wales have their own. Northern Ireland has no flag emoji, so it shows the UK flag.
The descriptions are short on purpose. I have not checked them against a source.

## "Sounds like"

The text copies the style of Google's pronunciation box: `leh·mee **tel**·yoo`. Bold marks the stress and a dot joins sounds. It should describe how this speaker says the line in this clip.

## Chunk practice

The first tap picks the first word and the second tap picks the last. The chunk repeats with 0.06 s of room before it and 0.1 s after. Every jump stays inside the chunk until you close it, including jumps from AirPods. "Your turn" works here too. Saved chunks, playlists and play history are in `Application Support/Clips/lists.json` and are not exported with the clip.

## Limits of the voice slider

The slider lowers the whole recording. Apple Music Sing can remove only the singer, because Apple separates the voice from the music. With speech there is usually no music to keep.

## Small extras

One button repeats the current line. Looking up a word pauses the audio, and closing the panel starts it again.

## Not included

Recording, pronunciation scores, accounts, cloud sync, App Store release.
