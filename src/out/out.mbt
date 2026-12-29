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
  /// Linux PipeWire output.
  PipeWire
  /// Linux ALSA output.
  Alsa
  /// Deterministic headless offline renderer.
  Offline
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

///|
/// Deterministic headless offline renderer capturing frames into an `AudioBuffer`.
pub struct OfflineRenderer {
  /// Output audio format.
  format : @spec.AudioFormat
  /// Block size in sample frames.
  block_size : Int32
  /// Captured sample stream.
  samples : Array[Double]
}

///|
/// Create an `OfflineRenderer` for the given `format` and `block_size`.
pub fn OfflineRenderer::new(
  format~ : @spec.AudioFormat = { sample_rate: 48000, channels: 2, },
  block_size~ : Int32 = 256,
) -> OfflineRenderer {
  {
    format,
    block_size: if block_size > 0 {
      block_size
    } else {
      256
    },
    samples: [],
  }
}

///|
/// Render `total_frames` from `source` deterministically in fixed blocks.
pub fn OfflineRenderer::render_source(
  self : OfflineRenderer,
  source : &@spec.AudioSource,
  total_frames : Int32,
) -> @spec.AudioBuffer {
  let ch = self.format.channels
  let mut rem = total_frames
  while rem > 0 {
    let take = if rem < self.block_size { rem } else { self.block_size }
    let block = Array::make(take * ch, 0.0)
    let got = source.pull_frames(block)
    for i = 0; i < got; i = i + 1 {
      self.samples.push(block[i])
    }
    rem -= take
  }
  { format: self.format, samples: self.samples.copy(), }
}

///|
/// Return the accumulated `AudioBuffer`.
pub fn OfflineRenderer::to_buffer(self : OfflineRenderer) -> @spec.AudioBuffer {
  { format: self.format, samples: self.samples.copy(), }
}

///|
pub impl @spec.AudioOutput for OfflineRenderer with fn write_frames(
  self,
  frames,
) {
  for s in frames {
    self.samples.push(s)
  }
  frames.length()
}
