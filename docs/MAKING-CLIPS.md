# Make a full clip

A `.shadowclip` file holds the audio, the timed words, the "sounds like" text and the word meanings in one file. You make it on a computer with `tools/shadowclip.py`.

**You need:** Python 3, [ffmpeg](https://ffmpeg.org) (cuts the audio) and [Whisper](https://github.com/openai/whisper) (turns speech into text with word times). The tool transcribes English only.

1. Cut and transcribe the audio. The tool also makes a quiet recording louder:

   ```bash
   python3 tools/shadowclip.py draft interview.mp3 --out clips/interview --start 12 --end 45 --title "Interview" --accent scottish
   ```

   The accent names are the `id` values in `Shadow/accents.json`.

2. Open `clips/interview/draft.json`, and correct the `text` of each line. If you want, also fill in:
   - `sounds`: how the line sounds. A dot joins sounds, and `**bold**` marks stress.
   - `glossary`: the meaning and synonyms of each word.

   For role-play, also fill in:
   - `roles`: the people. Each one has an `id` and a `name`. You can add `about`, `feels`, `wants` and `speaks`.
   - `scene`: the story. It can have `show`, `season`, `episode`, `title`, `place`, `before`, `situation` and `tone`.
   - `who` in each line: the `id` of the person who speaks. One line has one speaker.
   - `tone` and `means` in each line: how the person says it, and what they really mean.

   The `hz` values in `heard` show the pitch of each word. They help you see where the speaker changes.

   [`clips/example-scene/draft.json`](../clips/example-scene/draft.json) shows a scene, and [`clips/example/draft.json`](../clips/example/draft.json) shows a clip with one speaker.

3. If you want pictures, put them in the clip folder:
   - `picture.jpg`, `picture-2.jpg` and so on, 6 at most. The first one is the cover. Wide pictures (16:9) are best.
   - `faces/<id>.jpg`: a square picture of a person. The name is the `id` of the role.
   - `focus` in `draft.json`: the centre of the subject in the first picture, for example `[0.5, 0.4]`. The numbers go from 0 to 1, from the left and from the top.

4. Make the clip file:

   ```bash
   python3 tools/shadowclip.py pack clips/interview --out interview.shadowclip
   ```

5. Send `interview.shadowclip` to your iPhone, for example through iCloud Drive. Import it with **+** in Shadow.

   If you built Shadow with Xcode on a Mac, one command sends the clip over Wi-Fi or a cable and adds it to the library. The iPhone must be unlocked:

   ```bash
   python3 tools/shadowclip.py send interview.shadowclip
   ```

Git ignores everything in `clips/` except the two examples, so you do not publish other people's audio by accident.
