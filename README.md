<p align="center"><img src="docs/images/icon.png" width="110" alt="Shadow app icon"></p>

<h1 align="center">Shadow</h1>

<p align="center">An iPhone player for practising native English accents.</p>

<p align="center">
  <a href="https://github.com/Jaya031/Shadow/releases/latest"><b>Download</b></a> ·
  <a href="#install-it"><b>Install it</b></a> ·
  <a href="#add-your-own-audio"><b>Add your own audio</b></a> ·
  <a href="https://github.com/Jaya031/Shadow/issues"><b>Report a problem</b></a>
</p>

**Shadowing** means listening to a native speaker and repeating what they say at almost the same time. It helps you pick up the rhythm and sounds of an accent, not only the words.

I built Shadow because I wanted one player that made this easy: lyrics that follow the voice, quick jumps back when I miss something, and a way to repeat one difficult phrase until I can say it.

<p align="center">
  <img src="docs/images/player.jpg" width="31%" alt="The player: the line 'I was absolutely knackered' fills word by word, with its pronunciation written below it">
  <img src="docs/images/word.jpg" width="31%" alt="The word panel for 'knackered': how it sounds, its meaning, three synonyms and a Google search link">
  <img src="docs/images/chunk.jpg" width="31%" alt="Chunk practice: one selected word repeats, with Rewind, a repeat count and a bookmark button">
</p>

## What it does

- **Lyrics that follow the voice.** Each word fills as it is spoken. Tap a line to jump to it.
- **Quick jumps.** Skip back or forward by 5 or 10 seconds, on the screen or with AirPods: double press for forward, triple press for back.
- **Role-play.** Choose one person in a scene and speak their lines, and the other person answers you. Your lines are on the right and theirs are on the left, like a chat. The app can wait for you, hide your words, and show the tone and the hidden meaning of each line.
- **Chunk practice.** Select a few words, and they repeat until you stop. One button rewinds, and you can save the chunk for later.
- **Speed control.** Slow the speaker down without changing the pitch of the voice.
- **Word help.** Hold a word to see its meaning, its synonyms and a Google search link.
- **"Sounds like" text.** See how a line really sounds in fast speech: "with a cup of tea" becomes "wi·thuh **kuh**·puh **tee**".
- **Accents with flags.** 34 accents, from Glaswegian to South Indian, with notes on what to listen for.
- **Playlists.** Group your clips and play them in order.

Meanings, "sounds like" text and role-play appear only if they were added to the clip. For other clips, the word panel can still open the iPhone dictionary or Google.

## Install it

You need an **iPhone with iOS 26 or later**, a **computer** and a free **Apple account**. Shadow is not on the App Store, so there are two ways to install it.

### Option 1: download the app file (Mac or Windows)

1. Download the `.ipa` file from the [latest release](https://github.com/Jaya031/Shadow/releases/latest). An `.ipa` is an iPhone app in one file.
2. Install a sideloading tool, such as [Sideloadly](https://sideloadly.io) or [AltStore](https://altstore.io). These are made by other people, not by me. They sign the app with your own Apple account, because iPhones refuse unsigned apps.
3. Connect your iPhone, and open the `.ipa` file in that tool.
4. On the iPhone, turn on **Settings > Privacy & Security > Developer Mode**. The iPhone restarts.
5. If the iPhone says "Untrusted Developer", open **Settings > General > VPN & Device Management**, and trust your own account.

I install Shadow with Xcode myself, so I have not tested this route yet. If it fails for you, please [tell me](https://github.com/Jaya031/Shadow/issues).

### Option 2: build it with Xcode (Mac only)

1. Install [Xcode](https://apps.apple.com/app/xcode/id497799835) 26 or later from the App Store.
2. Download this project: **Code > Download ZIP** at the top of this page.
3. Open `Shadow.xcodeproj`.
4. Select the **Shadow** target, and then **Signing & Capabilities**. Choose your own **Team**, and change the **Bundle Identifier** to something unique, for example `com.yourname.shadow`.
5. Connect your iPhone, select it at the top of the window, and click **Run**.
6. Do steps 4 and 5 of Option 1 on the iPhone.

> **With a free Apple account, the app stops after 7 days.** This is Apple's limit. Install it again over the old copy, and your clips stay. Do not delete the app first, because that deletes your clips.

## Add your own audio

Shadow comes with two example clips. One is a short scene for role-play. To add your own:

1. Put an audio file and a lyrics file with the **same name** in the Files app, for example `interview.mp3` and `interview.srt`. Lyrics can be `.srt`, `.vtt` or `.lrc`.
2. In Shadow, tap **+** on the Home tab.
3. Select **both** files.

Audio without lyrics also plays, but you cannot select words. For clips with meanings, "sounds like" text and exact word timing, see [how to make a full clip](docs/MAKING-CLIPS.md).

Please use only audio that you have the right to use.

## Privacy

There is no account, no tracking and no advertising. Your clips stay on your iPhone. The app opens the internet only when you tap a Google search link.

## Good to know

- AirPods 1 and 2 have no triple press. The Lock Screen, Siri phrases and AirDrop import are not fully tested on a real iPhone yet.
- The voice slider lowers the whole recording. It cannot separate a voice from music.
- The accent notes are short, general descriptions. I have not checked them against a source, and every speaker is different.
- The example clips use computer voices from macOS. Apple allows those voices for personal, non-commercial use only.

## For developers

Shadow is written in SwiftUI with no third-party code. Start with the [design notes](docs/DESIGN.md) and the [test report](docs/TEST-REPORT.md). `tools/run-tests.sh all` runs every app test on a temporary simulator and deletes it afterwards.

Problems and ideas are welcome in [Issues](https://github.com/Jaya031/Shadow/issues).
