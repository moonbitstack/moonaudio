///|
/// Encode a buffer as a 16-bit PCM RIFF/WAVE byte stream.
///
/// Samples are rounded and clamped to the signed 16-bit range (`-32768..32767`)
/// and written little-endian inside a canonical `fmt ` + `data` chunk layout.
pub fn encode_wav(buf : @spec.AudioBuffer) -> Bytes {
  @codec.encode_wav_pcm16(buf)
}

///|
/// Decode a 16-bit PCM RIFF/WAVE byte stream into normalised samples in `-1..1`.
///
/// Chunks are walked in file order until the `fmt ` and `data` chunks are found;
/// returns an error string when the header is not RIFF/WAVE or not 16-bit PCM.
pub fn decode_wav(data : BytesView) -> Result[@spec.AudioBuffer, String] {
  @codec.decode_wav_pcm16(data)
}

///|
/// Encode a buffer as a lossless RFC 9639 16-bit FLAC stream.
pub fn encode_flac(buf : @spec.AudioBuffer) -> Bytes {
  @codec.encode_flac(buf)
}

///|
/// Decode a pure MoonBit RFC 9639 FLAC stream with resource limits.
pub fn decode_flac(
  data : BytesView,
  limits~ : @spec.DecodeLimits = @spec.decode_limits,
) -> @spec.AudioBuffer raise @spec.AudioError {
  @codec.decode_flac(data, limits~)
}

///|
/// Identify the container kind from the first bytes of a stream.
///
/// Recognises RIFF/WAVE, RF64, Ogg Opus, Ogg Vorbis (`OggS`), FLAC (`fLaC`),
/// MP3 (`ID3` tag or an MPEG frame sync word), and falls back to `Unknown`.
pub fn sniff(data : BytesView) -> @spec.ContainerKind {
  @codec.sniff_container(data)
}

///|
/// Probe stream metadata without decoding the audio payload.
pub fn probe(data : BytesView) -> @spec.AudioMetadata {
  @codec.probe_metadata(data)
}

///|
/// Compute equal-power stereo gains for a 3D source relative to a listener.
///
/// Distance is clamped to `ref_dist..max_dist` and attenuated as `ref_dist / d`;
/// the horizontal offset chooses the pan angle, so `(left, right)` satisfies an
/// equal-power pan with the attenuation folded in.
pub fn spatialize(
  listener : (Double, Double, Double),
  source : (Double, Double, Double),
  ref_dist~ : Double = 1.0,
  max_dist~ : Double = 50.0,
) -> (Double, Double) {
  @spatial.spatialize_3d(listener, source, ref_dist~, max_dist~)
}

///|
/// Write frames into an `AudioOutput` sink.
///
/// Returns the number of frames the sink accepted; a bounded sink such as
/// `RingBufferOutput` accepts fewer than offered when it is full.
pub fn write_to_output(
  sink : &@spec.AudioOutput,
  frames : ArrayView[Double],
) -> Int32 {
  sink.write_frames(frames)
}

///|
/// Create a bounded `RingBufferOutput` that holds `capacity` samples.
pub fn new_ring_output(capacity : Int32) -> @out.RingBufferOutput {
  @out.RingBufferOutput::new(capacity)
}

///|
/// Create a sample-accurate musical clock at `sample_rate` Hz and `bpm`.
pub fn new_clock(
  sample_rate~ : Int32 = 48000,
  bpm~ : Double = 120.0,
  beats_per_bar~ : Int32 = 4,
) -> @clock.AudioClock {
  @clock.AudioClock::new(sample_rate~, bpm~, beats_per_bar~)
}

///|
/// Create a deterministic headless `OfflineRenderer`.
pub fn new_offline(
  format~ : @spec.AudioFormat = { sample_rate: 48000, channels: 2, },
  block_size~ : Int32 = 256,
) -> @out.OfflineRenderer {
  @out.OfflineRenderer::new(format~, block_size~)
}

///|
/// Create a new DAG sub-bus `Mixer`.
pub fn new_mixer() -> @spatial.Mixer {
  @spatial.Mixer::new()
}

///|
/// Create a brickwall `LimiterEffect` capped at `ceiling`.
pub fn new_limiter(ceiling~ : Double = 0.99) -> @fx.LimiterEffect {
  @fx.LimiterEffect::new(ceiling~)
}
