# The speech model for offline mode

Offline mode downloads **Urdu Whisper turbo** by Umair Mukati once:
OpenAI's Whisper Large v3 Turbo trained on for Urdu
(https://huggingface.co/umairmukati/urdu-whisper-turbo, revision
`ece8c4584a97390e737898af264a4385978d1564`), packed as Q4_0. The address,
size and SHA-256 are in `lib/core/config.dart`; the app refuses any other
file.

**Licence:** CC BY-SA 4.0. The author has to be credited (they are, in
`packages/offline_speech/LICENSE`, which the app's licence page shows) and
our repacked file is under the same licence.

## Why this one

Share of words wrong, 100 Urdu clips from the test part of FLEURS (2,838 words). "Far" is the
same clips with room echo, muffling and noise added.

| % of words wrong | Original, 474 MB | Tuned, 474 MB (used) | Tuned Q8_0, 874 MB |
|---|---|---|---|
| Urdu, close | 22.6 | 13.1 | not measured |
| Urdu, far | 39.8 | 21.8 | 19.8 |
| English, close (20 clips) | 46.4 | 22.5 | not measured |
| English, far (20 clips) | 14.2 | 21.2 | not measured |

The English figures come from only 444 words, joined clips of different
speakers, and are mostly whole sentences left out, so they jump around a lot.

- It writes English words in Urdu speech in English letters.
- It lost the other languages: it writes Arabic as Urdu and is sure of it.
  So offline mode only takes Urdu and English (`_offlineHears` in
  `ai_processor.dart`).
- In a room without talking it makes sentences up. The engine cuts those
  stretches out first, with Silero's speech detector.
- In English it sometimes drops a sentence when the speaker changes.

whisper.cpp's other packings: Q5_0 takes about three times as long, and Q8_0
is almost twice the size.

## Making the file

With whisper.cpp 1.9.6 built (`whisper-quantize`), and numpy and safetensors
installed:

    curl -LO https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin
    curl -LO https://huggingface.co/umairmukati/urdu-whisper-turbo/resolve/ece8c4584a97390e737898af264a4385978d1564/model.safetensors
    python3 tool/speech_model_convert.py ggml-large-v3-turbo.bin model.safetensors f16.bin
    whisper-quantize f16.bin urdu-whisper-turbo-q4_0.bin q4_0

Packed as Q8_0 instead, all 587 parts are the same as in the author's own
Q8_0 file, which is how the converter was checked.

Publish it as a release that is **not** the latest one: the app looks for its
own updates there. A new model needs a new release (`speech-model-2`), so
apps already out keep finding theirs.
