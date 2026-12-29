///|
/// Container families recognised from a stream's leading bytes.
#derive(Eq, Debug)
pub(all) enum ContainerKind {
  /// RIFF/WAVE or RF64 PCM stream.
  Wav
  /// Ogg container (`OggS` capture pattern, typically Vorbis).
  Ogg
  /// Ogg Opus stream (`OpusHead` magic in first page).
  Opus
  /// MPEG audio (`ID3` tag or frame sync word).
  Mp3
  /// Native FLAC stream (`fLaC` marker).
  Flac
  /// IMA-ADPCM encoded stream or chunk.
  Adpcm
  /// No known magic matched.
  Unknown
}

///|
/// Sample memory layout.
#derive(Eq, Debug)
pub(all) enum SampleLayout {
  /// Samples interleaved by frame: `[L0, R0, L1, R1, ...]`.
  Interleaved
  /// Separate channel planes: `[L0..Ln, R0..Rn]`.
  Planar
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
/// Lightweight container metadata extracted without full decoding.
#derive(Eq, Debug)
pub(all) struct AudioMetadata {
  /// Detected container family.
  container : ContainerKind
  /// Sample rate in Hz (0 if unknown).
  sample_rate : Int32
  /// Channel count (0 if unknown).
  channels : Int32
  /// Bits per sample (0 if unknown or compressed).
  bits_per_sample : Int32
  /// Total sample frames (0 if unknown or streaming).
  total_frames : Int64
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
/// Structured error type for codecs, mixing graphs, and audio outputs.
#derive(Eq, Debug)
pub(all) suberror AudioError {
  /// Header or payload is malformed, unsupported, or violates DAG acyclicity.
  InvalidFormat(String)
  /// Stream exceeded configured `DecodeLimits`.
  LimitExceeded(String)
  /// Hardware device or sink disconnected or failed.
  DeviceFailure(String)
}

///|
/// Classify `AudioError` into `moonward.ErrorClass`.
pub fn AudioError::error_class(self : AudioError) -> @moonward.ErrorClass {
  match self {
    InvalidFormat(_) => @moonward.ErrorClass::Refused
    LimitExceeded(_) => @moonward.ErrorClass::Exceeded
    DeviceFailure(_) => @moonward.ErrorClass::Broken
  }
}

///|
pub impl @moonward.ErrorClassified for AudioError with fn error_class(self) {
  self.error_class()
}
