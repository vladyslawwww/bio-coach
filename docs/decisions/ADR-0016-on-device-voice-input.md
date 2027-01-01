# ADR-0016: On-Device Voice Input

- **Status:** Accepted
- **Date:** 2026-12-31
- **Decided by:** Owner

## Context
The owner dictates in several languages. Apple's `SpeechTranscriber` has no Ukrainian, Polish, or Russian. `DictationTranscriber` covers them with roughly twice TinyASR's published error rate. For English, Apple is as good or better.

## Decision
1. Apple Speech is the default engine. TinyASR is a setting, and its packs download on demand.
2. Transcription runs on a finished clip. The text goes into the draft for review and is never sent automatically. With Apple Speech the clip so far is also read while recording, so words show up as they are said.
3. With TinyASR, the spoken language is detected among the languages the user turned on, because related languages are easy to confuse.
4. `Vendor/CTinyASR.xcframework` is built from pinned source by `scripts/build-tinyasr.sh`. Packs come from a pinned Hugging Face revision and must match a SHA-256 in the app.
5. Training takes a spoken set, such as "bench 80 for 8, two in reserve". Plain rules in `SpindleDomain` read it in English, Polish and Ukrainian, with no key or network. They fill the set form, and the user saves it. Anything unclear stays unfilled.

## Alternatives rejected
- **Community Swift wrapper:** two days old and shipped a prebuilt binary.
- **Whisper or Parakeet:** more accurate in English, but much larger downloads.
- **Cloud transcription:** sends audio off the device and needs a provider key that supports it.
- **A language model for spoken sets:** slower, and it can invent a number. A set has few forms, so rules cover it.

## Consequences
- The repository carries 12 MB of static libraries. Rebuilding them needs `rustup`; app builds and CI do not.
- Each recording uses one language. Mixing languages within a sentence is not supported.
- TinyASR relicensed from GPL-3.0 to Apache-2.0 on 2026-12-29, and an upstream issue (#143) asks whether contributors consented. Check it before a public release.
- Clips are padded with silence and retried with greedy decoding to work around an upstream bug that drops speech (#107).
