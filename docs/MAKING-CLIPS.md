# Make a full clip

A `.shadowclip` file holds the audio, the timed words, the "sounds like" text and the word meanings in one file. You make it on a computer with `tools/shadowclip.py`.

**You need:** Python 3, [ffmpeg](https://ffmpeg.org) (cuts the audio) and [Whisper](https://github.com/openai/whisper) (turns speech into text with word times). The tool transcribes English only.

1. Cut and transcribe the audio:

   ```bash
   python3 tools/shadowclip.py draft interview.mp3 --out clips/interview --start 12 --end 45 --title "Interview" --accent scottish
   ```

   The accent names are the `id` values in `Shadow/accents.json`.

2. Open `clips/interview/draft.json`, and correct the `text` of each line. If you want, also fill in:
   - `sounds`: how the line sounds. A dot joins sounds, and `**bold**` marks stress.
   - `glossary`: the meaning and synonyms of each word.

   [`clips/example/draft.json`](../clips/example/draft.json) shows every field.

3. Make the clip file:

   ```bash
   python3 tools/shadowclip.py pack clips/interview --out interview.shadowclip
   ```

4. Send `interview.shadowclip` to your iPhone, for example through iCloud Drive. Import it with **+** in Shadow.

Git ignores everything in `clips/` except the example, so you do not publish other people's audio by accident.
