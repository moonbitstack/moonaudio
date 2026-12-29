///|
/// Cross-target hardware audio output handle.
///
/// Wraps a `BackendKind` and an internal `SpscAudioOutput` bridge so WebAudio
/// `AudioWorklet` (`js`/`wasm`) and native WASAPI/CoreAudio/PipeWire/ALSA hosts
/// share one `AudioOutput` + `Closable` contract without blocking callers.
pub struct DeviceOutput {
  /// Target backend kind.
  backend : BackendKind
  /// Configured output format.
  format : @spec.AudioFormat
  bridge : SpscAudioOutput
  mut open : Bool
}

///|
/// Open a `DeviceOutput` for `backend` and `format` with a buffered SPSC bridge.
pub fn DeviceOutput::new(
  backend~ : BackendKind = BackendKind::Null,
  format~ : @spec.AudioFormat = { sample_rate: 48000, channels: 2, },
  capacity~ : Int32 = 4096,
) -> DeviceOutput {
  { backend, format, bridge: SpscAudioOutput::new(capacity~), open: true, }
}

///|
/// Return whether the device handle is currently open.
pub fn DeviceOutput::is_open(self : DeviceOutput) -> Bool {
  self.open
}

///|
/// Drain up to `max` pending interleaved samples for the host audio callback.
pub fn DeviceOutput::pull_callback(
  self : DeviceOutput,
  max : Int32,
) -> Array[Double] {
  self.bridge.read_frames(max)
}

///|
pub impl @spec.AudioOutput for DeviceOutput with fn write_frames(self, frames) {
  if !self.open {
    return 0
  }
  @spec.AudioOutput::write_frames(self.bridge, frames)
}

///|
pub impl @moonsync.Closable for DeviceOutput with fn close_sync(self) {
  self.open = false
  @moonsync.Closable::close_sync(self.bridge)
}
