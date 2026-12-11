# Co-driver recordings

Blake, Darren, James, Nick and Stephane were supplied (Nick was re-recorded and updated on 27 Nov 2026; Blake, Darren, James and Stephane were updated on 7 Dec 2026) to Paper Rally with permission to distribute the recordings. The shipped clips are mono Ogg files prepared from the supplied 48 kHz 24-bit WAVs with speech loudness matching.

## Original fallback voice

Paper Rally's English pace notes were rendered offline with the George (`bm_george`) British English voice in Kokoro-82M. Each turn and combined hazard was rendered as a complete phrase. Paper Rally supplied the text and edited the resulting audio for level, clarity and timing. The project ships the resulting Ogg clips and requires no speech service or model on the device.

[Kokoro-82M model card](https://huggingface.co/hexgrad/Kokoro-82M) · [Kokoro ONNX](https://github.com/thewh1teagle/kokoro-onnx) · [Apache 2.0 licence](https://www.apache.org/licenses/LICENSE-2.0)

## Designed voice packs (Ellis, Imogen, Dale, Matilda, Hayden)

Five synthetic co-driver voices, each with two levels of detail (`simple/` and `detailed/` folders). Simple calls use plain words ("easy left", "hard right"); Detailed calls say the number and extra detail. The clips were generated offline with the OmniVoice text-to-speech model (voice-design prompts, one fixed reference clip per voice for consistency) and level-matched to the other voices. **Only a pilot set of calls is in the project so far; any call a pack lacks falls back to the original voice.**

Licence note: the OmniVoice model weights are published under CC-BY-NC, which restricts commercial use. Check this before releasing a commercial build.
