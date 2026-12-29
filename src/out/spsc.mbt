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

///|
/// Lock-free command sent from the game thread to the real-time audio thread.
#derive(Eq, Debug)
pub(all) enum AudioCmd {
  /// Start playing a voice with `(voice_id, gain)`.
  PlayVoice(Int32, Double)
  /// Stop a playing voice.
  StopVoice(Int32)
  /// Update a track gain `(track_id, gain)`.
  SetGain(Int32, Double)
  /// Update listener world position `(x, y, z)`.
  SetListener(Double, Double, Double)
}

///|
/// Wait-free SPSC command ring isolating main and audio threads.
pub struct CommandRing {
  ring : @chan.Spsc[AudioCmd]
}

///|
/// Create a `CommandRing` holding up to `capacity` queued commands.
pub fn CommandRing::new(capacity~ : Int32 = 256) -> CommandRing {
  { ring: @chan.Spsc::new(capacity~), }
}

///|
/// Enqueue a command without blocking; returns `true` when accepted.
pub fn CommandRing::push(self : CommandRing, cmd : AudioCmd) -> Bool {
  self.ring.try_send(cmd)
}

///|
/// Dequeue up to `max` pending commands on the audio thread.
pub fn CommandRing::drain(self : CommandRing, max : Int32) -> Array[AudioCmd] {
  self.ring.recv_batch(max)
}

///|
/// Number of queued commands.
pub fn CommandRing::len(self : CommandRing) -> Int32 {
  self.ring.len()
}

///|
pub impl @moonsync.Closable for CommandRing with fn close_sync(self) {
  self.ring.close()
}
