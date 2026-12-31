# BioCoachVoice package rules

- On-device speech to text only. Never write audio to disk or send it anywhere.
- Apple Speech is the default engine; TinyASR needs a downloaded pack ([ADR-0016](../../docs/decisions/ADR-0016-on-device-voice-input.md)).
- Never edit `Vendor/CTinyASR.xcframework` by hand. Change the pinned revision in `scripts/build-tinyasr.sh` and run it.
- To update packs, change `VoiceModelFile.revision` and every checksum in `VoiceLanguagePack.catalog` together. Packs live in a folder named after the revision, so delete the previous folder in the same change.
- Native calls block. Keep them inside `TinyASRWorker`, which runs on its own queue.
- Tests use a fixture downloader. Set `BIOCOACH_VOICE_MODELS` to a folder with unpacked models and `<language>.wav` clips to run the real recognizers.
