---
name: moonaudio
description: Use when encoding/decoding WAV PCM16, sniffing audio containers, mixing with moondsp effects, or spatialising 3D audio in MoonBit with moonaudio.
---

# moonaudio

## Core Workflow

1. Encode/decode PCM16 WAV streams with `@moonaudio.encode_wav` / `@moonaudio.decode_wav` and detect formats via `@moonaudio.sniff`.
2. Mix voices and apply `@spatial.GainEffect` / `@spatial.LowpassEffect` (backed by `moondsp/filter`) through `@spatial.Mixer`.
3. Compute 3D stereo panning with `@moonaudio.spatialize` and write frames to `@spec.AudioOutput` (`@out.RingBufferOutput` / `@out.NullOutput`).
