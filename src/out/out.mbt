///|
#derive(Eq, Debug)
pub(all) enum BackendKind {
  WebAudio
  Wasapi
  CoreAudio
  Alsa
  Null
}

///|
#derive(Eq, Debug)
pub(all) struct NullOutput {
  backend : BackendKind
  mut frames_written : Int32
}

///|
pub fn NullOutput::new(backend~ : BackendKind = Null) -> NullOutput {
  { backend, frames_written: 0, }
}

///|
pub impl @spec.AudioOutput for NullOutput with fn write_frames(self, frames) {
  self.frames_written += frames.length()
  frames.length()
}

///|
#derive(Eq, Debug)
pub(all) struct RingBufferOutput {
  capacity : Int32
  buffer : Array[Double]
}

///|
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
