# moonaudio

Pure MoonBit audio codec (RIFF/WAVE PCM16 + container sniffing), `moondsp`-backed `EffectNode` mixer, 3D equal-power spatialiser, and `AudioOutput` sinks.

## Packages

- `spec` — `AudioFormat`, `AudioBuffer`, `ContainerKind`, `EffectNode`, and `AudioOutput` contracts.
- `codec` — `encode_wav_pcm16`, `decode_wav_pcm16`, and `sniff_container`.
- `spatial` — `GainEffect`, `LowpassEffect` (via `moondsp/filter`), `spatialize_3d`, and `Mixer`.
- `out` — `BackendKind`, `NullOutput`, and `RingBufferOutput`.

## Quick Start

```moonbit
test "readme quick start" {
  let raw = @moonaudio.encode_wav({
    format: { sample_rate: 48000, channels: 1 },
    samples: [0.0, 0.5, -0.5],
  })
  assert_eq(@moonaudio.sniff(raw), @spec.ContainerKind::Wav)
}
```

## Conformance

- PCM/WAV, Ogg/Vorbis decode, resampler, and spatializer invariants proved in `src/laws` (`moon prove src/laws`) and checked via `scripts/verify_audio_ref.py`.
