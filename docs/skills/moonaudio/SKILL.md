---
name: moonaudio
description: Use when encoding or decoding PCM16 WAV, sniffing WAV/OGG/MP3/FLAC containers, running GainEffect and LowpassEffect chains over mixed voices, computing equal-power 3D stereo gains, or writing frames to NullOutput, RingBufferOutput and SpscAudioOutput in MoonBit with moonaudio.
---

# moonaudio

Pure MoonBit audio engine: PCM16 WAV encode/decode, header-based container sniffing, `moondsp`-backed `EffectNode` mixing, equal-power 3D spatialisation and `AudioOutput` sinks.

## Install and import

```sh
moon add moonbitstack/moonaudio
```

```moon.pkg
import {
  "moonbitstack/moonaudio",
  "moonbitstack/moonaudio/out",
  "moonbitstack/moonaudio/spatial",
  "moonbitstack/moonaudio/spec",
}
```

## Common tasks

### Encode, sniff and decode a WAV

```mbt
let buf : @spec.AudioBuffer = {
  format: { sample_rate: 48000, channels: 1 },
  samples: [0.0, 0.5, -0.5],
}
let raw = @moonaudio.encode_wav(buf)
assert_eq(raw.length(), 50)
assert_eq(@moonaudio.sniff(raw), @spec.ContainerKind::Wav)
match @moonaudio.decode_wav(raw) {
  Ok(dec) => assert_eq(dec.samples.length(), 3)
  Err(_) => assert_true(false)
}
```

`sniff` recognises `RIFF…WAVE`, `OggS`, `fLaC`, `ID3` and `0xFF` MPEG frame sync; anything else is `ContainerKind::Unknown`. Only PCM16 WAV is decoded, not Ogg/MP3/FLAC payloads.

### Mix voices through an effect chain

```mbt
let mixer = @spatial.Mixer::new()
mixer.add_effect(@spatial.GainEffect::new(0.5))
mixer.add_effect(@spatial.LowpassEffect::new(0.25))
let out = mixer.mix([[1.0, 1.0, 1.0, 1.0], [1.0, -1.0, 1.0, -1.0]])
assert_eq(out.length(), 4)
assert_true(out[0].abs() < 1.0)
```

### Spatialise and write to a sink

```mbt
let (lg, rg) = @moonaudio.spatialize((0.0, 0.0, 0.0), (2.0, 0.0, 0.0))
assert_true(lg.abs() < 1.0e-6)
assert_true((rg - 0.5).abs() < 1.0e-9)

let ring = @moonaudio.new_ring_output(3)
assert_eq(@moonaudio.write_to_output(ring, [0.1, 0.2, 0.3, 0.4]), 3)
assert_eq(ring.buffer.length(), 3)
```

`SpscAudioOutput::new(capacity=4)` is the lock-free sink: write with `@spec.AudioOutput::write_frames`, drain with `read_frames`, inspect `buffered` / `capacity`, or take `as_source`; call `@moonsync.Closable::close_sync` to close it.

## Cautions

- `spatialize` clamps distance to `ref_dist..max_dist` and attenuates as `ref_dist / d`; pan comes from the horizontal offset.
- `RingBufferOutput` and the default `SpscAudioOutput` stop accepting frames at capacity — always check the returned frame count.
- Ogg, MP3 and FLAC are identified from magic bytes only; decoding is PCM16 WAV.
