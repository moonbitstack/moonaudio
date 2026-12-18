///|
/// Container families recognised from a stream's leading bytes.
#derive(Eq, Debug)
pub(all) enum ContainerKind {
  /// RIFF/WAVE PCM stream.
  Wav
  /// Ogg container (`OggS` capture pattern).
  Ogg
  /// MPEG audio (`ID3` tag or frame sync word).
  Mp3
  /// Native FLAC stream (`fLaC` marker).
  Flac
  /// No known magic matched.
  Unknown
}

///|
/// Sample layout of decoded audio.
#derive(Eq, Debug)
pub(all) struct AudioFormat {
  /// Sample frames per second.
  sample_rate : Int32
  /// Interleaved channel count.
  channels : Int32
}

///|
/// Decoded audio: its format and normalised samples (typically `-1..1`).
#derive(Eq, Debug)
pub(all) struct AudioBuffer {
  /// Sample rate and channel count.
  format : AudioFormat
  /// Normalised sample frames.
  samples : Array[Double]
}

///|
/// A processing stage that transforms a sample buffer.
pub(open) trait EffectNode {
  ///| Return `input` transformed by this effect.
  fn process(Self, Array[Double]) -> Array[Double]
}

///|
/// A destination that accepts audio frames.
pub(open) trait AudioOutput {
  ///| Accept up to `frames.length()` frames and return how many were written.
  fn write_frames(Self, ArrayView[Double]) -> Int32
}
