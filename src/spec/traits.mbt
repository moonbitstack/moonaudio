///|
/// A processing stage that transforms a sample buffer.
pub(open) trait EffectNode {
  ///| Return `input` transformed by this effect.
  fn process(Self, Array[Double]) -> Array[Double]

  ///| Process `block` in place without allocating a new output buffer.
  fn process_block(Self, Array[Double]) -> Unit = _
}

///|
impl EffectNode with fn process_block(self, block) {
  let out = self.process(block)
  let n = if out.length() < block.length() {
    out.length()
  } else {
    block.length()
  }
  for i = 0; i < n; i = i + 1 {
    block[i] = out[i]
  }
}

///|
/// A destination that accepts audio frames.
pub(open) trait AudioOutput {
  ///| Accept up to `frames.length()` frames and return how many were written.
  fn write_frames(Self, ArrayView[Double]) -> Int32
}

///|
/// Streaming decoder producing normalised interleaved frames on demand.
pub(open) trait AudioDecoder {
  ///| Audio format of the decoded stream.
  fn format(Self) -> AudioFormat

  ///| Decode up to `max_frames` interleaved sample frames into the returned buffer.
  fn read_frames(Self, Int32) -> Array[Double] raise AudioError

  ///| Seek to `frame_index` when supported by the container.
  fn seek_frame(Self, Int64) -> Unit raise AudioError
}

///|
/// Pull-based audio generator or synth voice.
pub(open) trait AudioSource {
  ///| Format of the samples produced by this source.
  fn source_format(Self) -> AudioFormat

  ///| Fill `out` with up to `out.length()` interleaved samples; return count written.
  fn pull_frames(Self, Array[Double]) -> Int32
}

///|
/// Time-varying parameter modulator (LFO, envelope, automation track).
pub(open) trait Modulator {
  ///| Current modulation value in the modulator's natural range.
  fn value(Self) -> Double

  ///| Advance the modulator by `frames` samples at `sample_rate`.
  fn advance(Self, Int32, Double) -> Unit
}
