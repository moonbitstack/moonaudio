///|
/// Musical quantisation grid used to align triggers to sample frames.
#derive(Eq, Debug)
pub(all) enum Quantize {
  /// Trigger at the current frame without waiting.
  Immediate
  /// Align to the next beat boundary.
  Beat
  /// Align to the next bar (measure) boundary.
  Bar
  /// Align to the next subdivision (`n` equal parts per beat).
  Subdiv(Int32)
}

///|
/// Sample-accurate musical clock binding frame counts to BPM and time signature.
#derive(Eq, Debug)
pub struct AudioClock {
  /// Sample rate in Hz.
  sample_rate : Int32
  /// Current tempo in beats per minute.
  mut bpm : Double
  /// Beats per bar (numerator of time signature, e.g. 4 for 4/4).
  beats_per_bar : Int32
  /// Current absolute sample frame cursor.
  mut frame : Int64
  /// Whether the clock is advancing.
  mut playing : Bool
}

///|
/// Create a musical clock at `sample_rate` Hz, `bpm`, and `beats_per_bar`.
pub fn AudioClock::new(
  sample_rate~ : Int32 = 48000,
  bpm~ : Double = 120.0,
  beats_per_bar~ : Int32 = 4,
) -> AudioClock {
  let safe_sr = if sample_rate > 0 { sample_rate } else { 48000 }
  let safe_bpm = if bpm > 1.0 { bpm } else { 120.0 }
  let safe_bpb = if beats_per_bar > 0 { beats_per_bar } else { 4 }
  {
    sample_rate: safe_sr,
    bpm: safe_bpm,
    beats_per_bar: safe_bpb,
    frame: 0L,
    playing: true,
  }
}

///|
/// Number of sample frames in one beat at the current tempo.
pub fn AudioClock::frames_per_beat(self : AudioClock) -> Double {
  self.sample_rate.to_double() * 60.0 / self.bpm
}

///|
/// Number of sample frames in one bar at the current tempo and time signature.
pub fn AudioClock::frames_per_bar(self : AudioClock) -> Double {
  self.frames_per_beat() * self.beats_per_bar.to_double()
}

///|
/// Update the tempo (BPM), clamping to a positive value.
pub fn AudioClock::set_bpm(self : AudioClock, bpm : Double) -> Unit {
  if bpm > 1.0 {
    self.bpm = bpm
  }
}

///|
/// Advance the clock by `frames` samples when playing.
pub fn AudioClock::advance(self : AudioClock, frames : Int32) -> Unit {
  if self.playing && frames > 0 {
    self.frame += frames.to_int64()
  }
}

///|
/// Current musical beat position (floating-point beats from frame 0).
pub fn AudioClock::beat(self : AudioClock) -> Double {
  self.frame.to_double() / self.frames_per_beat()
}

///|
/// Current musical bar index (0-based integer).
pub fn AudioClock::bar(self : AudioClock) -> Int64 {
  (self.beat() / self.beats_per_bar.to_double()).floor().to_int64()
}

///|
/// Return the exact sample frame at which `q` next occurs (`>= self.frame`).
pub fn AudioClock::next_quantized_frame(
  self : AudioClock,
  q : Quantize,
) -> Int64 {
  let step = match q {
    Immediate => return self.frame
    Beat => self.frames_per_beat()
    Bar => self.frames_per_bar()
    Subdiv(n) => {
      let d = if n > 0 { n.to_double() } else { 1.0 }
      self.frames_per_beat() / d
    }
  }
  if step <= 0.0 {
    return self.frame
  }
  let idx = (self.frame.to_double() / step).ceil()
  let target = (idx * step).round().to_int64()
  if target < self.frame {
    self.frame
  } else {
    target
  }
}

///|
/// Return the exact sample frame of beat `beat_index` (0-based, zero drift).
pub fn AudioClock::frame_of_beat(
  self : AudioClock,
  beat_index : Int64,
) -> Int64 {
  (beat_index.to_double() * self.frames_per_beat()).round().to_int64()
}

///|
/// Count how many beat boundaries fall in `[self.frame, self.frame + frames)`.
pub fn AudioClock::beats_in_block(
  self : AudioClock,
  frames : Int32,
) -> Array[Int64] {
  let hits : Array[Int64] = []
  if !self.playing || frames <= 0 {
    return hits
  }
  let fpb = self.frames_per_beat()
  let start_f = self.frame
  let end_f = start_f + frames.to_int64()
  let mut k = (start_f.to_double() / fpb).ceil().to_int64()
  while true {
    let bf = (k.to_double() * fpb).round().to_int64()
    if bf >= end_f {
      break
    }
    if bf >= start_f {
      hits.push(bf)
    }
    k += 1L
  }
  hits
}

///|
/// Pause or resume the clock.
pub fn AudioClock::set_playing(self : AudioClock, playing : Bool) -> Unit {
  self.playing = playing
}

///|
/// Reset the clock cursor to frame 0.
pub fn AudioClock::reset(self : AudioClock) -> Unit {
  self.frame = 0L
}
