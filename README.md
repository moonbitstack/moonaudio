<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/logo.svg">
    <img src="docs/assets/logo-day.svg" width="96" height="96" alt="moonaudio">
  </picture>
</p>

<h1 align="center">moonaudio</h1>

<p align="center">
  Pure MoonBit audio: PCM16 WAV, container sniffing, effect-chain mixing, 3D equal-power spatialisation and output sinks.
</p>

<p align="center">
  <a href="https://moonbitstack.github.io/moonaudio/"><b>Home</b></a> ·
  <a href="https://moonbitstack.github.io/moonaudio/guide.html"><b>Guide</b></a> ·
  <a href="https://moonbitstack.github.io/moonaudio/api.html"><b>API reference</b></a> ·
  <a href="https://mooncakes.io/docs/moonbitstack/moonaudio"><b>mooncakes</b></a>
</p>

---

`moonaudio` is a self-contained audio engine for MoonBit. It encodes and decodes 16-bit PCM RIFF/WAVE, recognises WAV, Ogg, MP3 and FLAC containers from their leading bytes, runs voices through a `moondsp`-backed effect chain, computes equal-power 3D stereo gains and delivers frames to bounded, lock-free or counting output sinks.

Everything is pure MoonBit and builds for `wasm`, `wasm-gc`, `js` and `native`.

## Install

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

## Quick start

```mbt
let quick_buf : @spec.AudioBuffer = {
  format: { sample_rate: 48000, channels: 1 },
  samples: [0.0, 0.5, -0.5],
}
let quick_raw = @moonaudio.encode_wav(quick_buf)
assert_eq(quick_raw.length(), 50)
assert_eq(@moonaudio.sniff(quick_raw), @spec.ContainerKind::Wav)
match @moonaudio.decode_wav(quick_raw) {
  Ok(dec) => {
    assert_eq(dec.format.sample_rate, 48000)
    assert_eq(dec.format.channels, 1)
    assert_eq(dec.samples.length(), 3)
    assert_true((dec.samples[1] - 0.5).abs() < 1.0e-4)
  }
  Err(_) => assert_true(false)
}
```

## Packages

| Package | What it does |
|:--|:--|
| `moonbitstack/moonaudio` | Entry points: `encode_wav`, `decode_wav`, `sniff`, `spatialize`, `write_to_output`, `new_ring_output`. |
| `moonbitstack/moonaudio/spec` | Contracts: `AudioFormat`, `AudioBuffer`, `ContainerKind`, `EffectNode`, `AudioOutput`. |
| `moonbitstack/moonaudio/codec` | `encode_wav_pcm16`, `decode_wav_pcm16`, `sniff_container`. |
| `moonbitstack/moonaudio/spatial` | `GainEffect`, `LowpassEffect` (biquad low-pass via `moondsp/filter`), `Mixer`, `spatialize_3d`. |
| `moonbitstack/moonaudio/out` | `NullOutput`, `RingBufferOutput`, `SpscAudioOutput` (over `moonsync/chan::Spsc`) and `BackendKind`. |
| `moonbitstack/moonaudio/laws` | Formal bounds for PCM16, WAV offsets, sample rates, channels and ring capacity, proved with `moon prove src/laws`. |

## Mix, spatialise, output

```mbt
let quick_mixer = @spatial.Mixer::new()
quick_mixer.add_effect(@spatial.GainEffect::new(0.5))
quick_mixer.add_effect(@spatial.LowpassEffect::new(0.25))
let quick_mixed = quick_mixer.mix([
  [1.0, 1.0, 1.0, 1.0],
  [1.0, -1.0, 1.0, -1.0],
])
assert_eq(quick_mixed.length(), 4)
assert_true(quick_mixed[0].abs() < 1.0)

let (quick_lg, quick_rg) = @moonaudio.spatialize(
  (0.0, 0.0, 0.0),
  (2.0, 0.0, 0.0),
)
assert_true(quick_lg.abs() < 1.0e-6)
assert_true((quick_rg - 0.5).abs() < 1.0e-9)

let quick_ring = @moonaudio.new_ring_output(3)
assert_eq(@moonaudio.write_to_output(quick_ring, [0.1, 0.2, 0.3, 0.4]), 3)
assert_eq(quick_ring.buffer.length(), 3)
```

`spatialize` clamps distance to `ref_dist..max_dist` (default `1.0` and `50.0`), attenuates as `ref_dist / d`, and folds the attenuation into an equal-power pan computed from the horizontal offset. `Mixer.mix` sums voices up to the longest length, then applies each effect in insertion order.

## Output sinks

Every sink implements `AudioOutput::write_frames` and returns how many frames it accepted.

- `NullOutput::new()` counts frames in `frames_written` and discards the samples.
- `RingBufferOutput::new(capacity)` stores samples until full, then accepts zero further frames until drained.
- `SpscAudioOutput::new(capacity~)` wraps a wait-free `moonsync/chan::Spsc` ring: `write_frames`, `read_frames`, `buffered`, `capacity`, `as_source` and `Closable::close_sync`.

## Containers

`sniff` reads only the header:

| Kind | Magic |
|:--|:--|
| `Wav` | `RIFF` at offset 0 and `WAVE` at offset 8 |
| `Ogg` | `OggS` at offset 0 |
| `Mp3` | `ID3` tag at offset 0, or an `0xFF` frame sync word |
| `Flac` | `fLaC` at offset 0 |
| `Unknown` | anything else |

Full PCM16 decode/encode is implemented for WAV; the other formats are identified by container signature.

## Examples

- `src/examples/01-wav-spatial-mix` — encodes a WAV, spatialises a source and runs a low-pass mixer.
- `src/examples/browser` — JS-only glue that exports the library as ESM functions for the live workbench on the documentation site.

```sh
moon run src/examples/01-wav-spatial-mix --target native
```

## Formal invariants

`src/laws` proves the bounds the codec, mixer and sinks rely on (PCM16 range, minimum WAV data offset, positive sample rate, valid channel count, ring capacity bound):

```sh
moon prove src/laws
```

## Conformance

CI verifies all targets on `ubuntu-26.04`, `macos-26`, and `windows-2025`, and runs a parallel `conformance` job covering `moon prove src/laws` formal invariants, `scripts/verify_audio_ref.py`, `moon test` conformance suite. An `e2e` job also exercises the rendered user-facing interface.

## License

Apache-2.0.
