///|
/// Wait-free single-producer/single-consumer audio ring buffer backed by `moonsync/chan::Spsc`.
pub struct SpscAudioOutput {
  ring : @chan.Spsc[Double]
}

///|
/// Create a `SpscAudioOutput` with `capacity` samples.
pub fn SpscAudioOutput::new(capacity~ : Int32 = 4096) -> SpscAudioOutput {
  { ring: @chan.Spsc::new(capacity~), }
}

///|
/// Read up to `max` buffered samples in FIFO order.
pub fn SpscAudioOutput::read_frames(
  self : SpscAudioOutput,
  max : Int32,
) -> Array[Double] {
  self.ring.recv_batch(max)
}

///|
/// Number of samples currently buffered.
pub fn SpscAudioOutput::buffered(self : SpscAudioOutput) -> Int32 {
  self.ring.len()
}

///|
/// Ring buffer capacity in samples.
pub fn SpscAudioOutput::capacity(self : SpscAudioOutput) -> Int32 {
  self.ring.capacity()
}

///|
/// Expose the consumer side as a `moonsync.Source[Double]`.
pub fn SpscAudioOutput::as_source(
  self : SpscAudioOutput,
) -> @moonsync.Source[Double] {
  self.ring.as_source()
}

///|
pub impl @spec.AudioOutput for SpscAudioOutput with fn write_frames(
  self,
  frames,
) {
  self.ring.send_batch(frames)
}

///|
pub impl @moonsync.Closable for SpscAudioOutput with fn close_sync(self) {
  self.ring.close()
}
