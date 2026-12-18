///|
/// Host audio backends an output sink stands in for.
#derive(Eq, Debug)
pub(all) enum BackendKind {
  /// Browser Web Audio output.
  WebAudio
  /// Windows WASAPI output.
  Wasapi
  /// macOS Core Audio output.
  CoreAudio
  /// Linux ALSA output.
  Alsa
  /// No sound card: count frames only.
  Null
}

///|
/// A sink that counts every frame offered and discards the samples.
#derive(Eq, Debug)
pub(all) struct NullOutput {
  /// Nominal backend kind.
  backend : BackendKind
  /// Total frames accepted so far.
  mut frames_written : Int32
}

///|
/// Create a null sink, optionally labelled with a backend kind.
pub fn NullOutput::new(backend~ : BackendKind = Null) -> NullOutput {
  { backend, frames_written: 0, }
}

///|
pub impl @spec.AudioOutput for NullOutput with fn write_frames(self, frames) {
  self.frames_written += frames.length()
  frames.length()
}

///|
/// A fixed-capacity FIFO sink that applies back-pressure once full.
#derive(Eq, Debug)
pub(all) struct RingBufferOutput {
  /// Maximum number of frames held.
  capacity : Int32
  /// Frames currently buffered.
  buffer : Array[Double]
}

///|
/// Create a ring-buffer sink with `capacity` sample slots.
pub fn RingBufferOutput::new(capacity : Int32) -> RingBufferOutput {
  { capacity, buffer: [], }
}

///|
pub impl @spec.AudioOutput for RingBufferOutput with fn write_frames(
  self,
  frames,
) {
  let mut written = 0
  for s in frames {
    if self.buffer.length() < self.capacity {
      self.buffer.push(s)
      written += 1
    } else {
      break
    }
  }
  written
}
