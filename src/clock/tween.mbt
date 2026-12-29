///|
/// Interpolation curve used by `Tween` and `ParamTrack`.
#derive(Eq, Debug)
pub(all) enum Easing {
  /// Constant-velocity linear ramp.
  Linear
  /// Smooth S-curve (cosine/cubic ease in-out).
  SmoothStep
  /// Exponential curve (values must stay positive for strict exponential).
  Exponential
}

///|
fn eval_easing(t : Double, easing : Easing) -> Double {
  let x = if t < 0.0 { 0.0 } else if t > 1.0 { 1.0 } else { t }
  match easing {
    Linear => x
    SmoothStep => x * x * (3.0 - 2.0 * x)
    Exponential => if x <= 0.0 { 0.0 } else { x * x }
  }
}

///|
/// Sample-accurate parameter ramp between two values.
#derive(Eq, Debug)
pub(all) struct Tween {
  /// Starting value.
  from : Double
  /// Target value.
  to : Double
  /// Duration in sample frames.
  duration_frames : Int64
  /// Interpolation curve.
  easing : Easing
}

///|
/// Evaluate the tween at `elapsed_frames` from its start.
pub fn Tween::value_at(self : Tween, elapsed_frames : Int64) -> Double {
  if self.duration_frames <= 0L || elapsed_frames >= self.duration_frames {
    return self.to
  }
  if elapsed_frames <= 0L {
    return self.from
  }
  let t = elapsed_frames.to_double() / self.duration_frames.to_double()
  match self.easing {
    Exponential =>
      if self.from > 0.0 && self.to > 0.0 {
        self.from * @math.pow(self.to / self.from, t)
      } else {
        let u = eval_easing(t, Exponential)
        self.from + (self.to - self.from) * u
      }
    _ => {
      let u = eval_easing(t, self.easing)
      self.from + (self.to - self.from) * u
    }
  }
}

///|
/// Low-frequency oscillator implementing `spec.Modulator`.
pub struct Lfo {
  /// Oscillation rate in Hz.
  freq_hz : Double
  /// Peak amplitude.
  depth : Double
  /// Current phase in radians.
  mut phase : Double
}

///|
/// Create a sinusoidal LFO at `freq_hz` with peak `depth`.
pub fn Lfo::new(freq_hz : Double, depth~ : Double = 1.0) -> Lfo {
  { freq_hz, depth, phase: 0.0, }
}

///|
pub impl @spec.Modulator for Lfo with fn value(self) {
  self.depth * @math.sin(self.phase)
}

///|
pub impl @spec.Modulator for Lfo with fn advance(self, frames, sample_rate) {
  if sample_rate <= 0.0 || frames <= 0 {
    return
  }
  let two_pi = 6.283185307179586
  self.phase += two_pi * self.freq_hz * frames.to_double() / sample_rate
  while self.phase >= two_pi {
    self.phase -= two_pi
  }
}

///|
/// ADSR envelope generator implementing `spec.Modulator`.
pub struct Adsr {
  /// Attack time in seconds.
  attack_s : Double
  /// Decay time in seconds.
  decay_s : Double
  /// Sustain level in `0..1`.
  sustain : Double
  /// Release time in seconds.
  release_s : Double
  /// Internal stage: 0=idle, 1=attack, 2=decay, 3=sustain, 4=release.
  mut stage : Int32
  /// Current envelope amplitude in `0..1`.
  mut level : Double
}

///|
/// Create an ADSR envelope generator.
pub fn Adsr::new(
  attack_s~ : Double = 0.01,
  decay_s~ : Double = 0.1,
  sustain~ : Double = 0.7,
  release_s~ : Double = 0.2,
) -> Adsr {
  { attack_s, decay_s, sustain, release_s, stage: 0, level: 0.0, }
}

///|
/// Trigger note-on (start attack phase).
pub fn Adsr::note_on(self : Adsr) -> Unit {
  self.stage = 1
}

///|
/// Trigger note-off (enter release phase).
pub fn Adsr::note_off(self : Adsr) -> Unit {
  if self.stage != 0 {
    self.stage = 4
  }
}

///|
pub impl @spec.Modulator for Adsr with fn value(self) {
  self.level
}

///|
pub impl @spec.Modulator for Adsr with fn advance(self, frames, sample_rate) {
  if sample_rate <= 0.0 || frames <= 0 {
    return
  }
  let dt = frames.to_double() / sample_rate
  if self.stage == 1 {
    let rate = if self.attack_s > 1.0e-6 { 1.0 / self.attack_s } else { 1.0e6 }
    self.level += rate * dt
    if self.level >= 1.0 {
      self.level = 1.0
      self.stage = 2
    }
  } else if self.stage == 2 {
    let rate = if self.decay_s > 1.0e-6 {
      (1.0 - self.sustain) / self.decay_s
    } else {
      1.0e6
    }
    self.level -= rate * dt
    if self.level <= self.sustain {
      self.level = self.sustain
      self.stage = 3
    }
  } else if self.stage == 3 {
    self.level = self.sustain
  } else if self.stage == 4 {
    let rate = if self.release_s > 1.0e-6 {
      self.sustain / self.release_s
    } else {
      1.0e6
    }
    self.level -= rate * dt
    if self.level <= 0.0 {
      self.level = 0.0
      self.stage = 0
    }
  }
}

///|
struct ParamEvent {
  frame : Int64
  value : Double
  easing : Easing?
}

///|
/// Web Audio `AudioParam`-style sample-accurate automation track.
pub struct ParamTrack {
  default_value : Double
  events : Array[ParamEvent]
}

///|
/// Create a `ParamTrack` initialised to `default_value`.
pub fn ParamTrack::new(default_value : Double) -> ParamTrack {
  { default_value, events: [], }
}

///|
/// Schedule an instant step to `value` at `frame`.
pub fn ParamTrack::set_at(
  self : ParamTrack,
  frame : Int64,
  value : Double,
) -> Unit {
  self.events.push({ frame, value, easing: None, })
}

///|
/// Schedule a linear ramp to `value` ending at `frame`.
pub fn ParamTrack::linear_ramp_to(
  self : ParamTrack,
  frame : Int64,
  value : Double,
) -> Unit {
  self.events.push({ frame, value, easing: Some(Easing::Linear), })
}

///|
/// Schedule an exponential ramp to `value` ending at `frame`.
pub fn ParamTrack::exp_ramp_to(
  self : ParamTrack,
  frame : Int64,
  value : Double,
) -> Unit {
  self.events.push({ frame, value, easing: Some(Easing::Exponential), })
}

///|
/// Sample the automated parameter value at `frame`.
pub fn ParamTrack::value_at(self : ParamTrack, frame : Int64) -> Double {
  let mut prev_f = 0L
  let mut prev_v = self.default_value
  for ev in self.events {
    if frame < ev.frame {
      match ev.easing {
        Some(easing) => {
          let tw : Tween = {
            from: prev_v,
            to: ev.value,
            duration_frames: ev.frame - prev_f,
            easing,
          }
          return tw.value_at(frame - prev_f)
        }
        None => return prev_v
      }
    }
    prev_f = ev.frame
    prev_v = ev.value
  }
  prev_v
}

///|
/// Interactive music stem group supporting vertical layering and horizontal
/// bar-aligned equal-power crossfades.
pub struct StemGroup {
  /// Number of synchronised stems.
  stems : Array[String]
  /// Current target linear gain per stem.
  gains : Array[Double]
  /// Currently active horizontal state stem index.
  mut active_index : Int32
  /// Pending stem switch frame and target index.
  mut pending_frame : Int64
  mut pending_index : Int32
  /// Crossfade duration in sample frames.
  fade_frames : Int64
}

///|
/// Create a `StemGroup` with named synchronised stems.
pub fn StemGroup::new(
  stems : Array[String],
  fade_frames~ : Int64 = 24000L,
) -> StemGroup {
  let gains : Array[Double] = []
  for i = 0; i < stems.length(); i = i + 1 {
    gains.push(if i == 0 { 1.0 } else { 0.0 })
  }
  {
    stems,
    gains,
    active_index: 0,
    pending_frame: -1L,
    pending_index: -1,
    fade_frames,
  }
}

///|
/// Set a vertical stem's gain directly (`0..1`).
pub fn StemGroup::set_layer_gain(
  self : StemGroup,
  index : Int32,
  gain : Double,
) -> Unit {
  if index >= 0 && index < self.gains.length() {
    self.gains[index] = if gain < 0.0 {
      0.0
    } else if gain > 1.0 {
      1.0
    } else {
      gain
    }
  }
}

///|
/// Schedule a horizontal stem crossfade aligned to `quantize` on `clock`.
pub fn StemGroup::switch_to(
  self : StemGroup,
  index : Int32,
  clock : AudioClock,
  quantize~ : Quantize = Quantize::Bar,
) -> Int64 {
  let at = clock.next_quantized_frame(quantize)
  self.pending_frame = at
  self.pending_index = index
  at
}

///|
/// Advance any pending stem switch that has completed its fade by `frame`.
pub fn StemGroup::commit(self : StemGroup, frame : Int64) -> Unit {
  if self.pending_index >= 0 &&
    self.pending_frame >= 0L &&
    frame >= self.pending_frame + self.fade_frames {
    self.active_index = self.pending_index
    self.pending_index = -1
    self.pending_frame = -1L
  }
}

///|
/// Compute the effective equal-power gain for stem `index` at `frame`.
pub fn StemGroup::gain_at(
  self : StemGroup,
  index : Int32,
  frame : Int64,
) -> Double {
  if index < 0 || index >= self.gains.length() {
    return 0.0
  }
  if self.pending_index >= 0 &&
    self.pending_frame >= 0L &&
    frame >= self.pending_frame {
    let elapsed = frame - self.pending_frame
    let t = if self.fade_frames <= 0L || elapsed >= self.fade_frames {
      1.0
    } else {
      elapsed.to_double() / self.fade_frames.to_double()
    }
    let angle = t * 1.5707963267948966
    if index == self.pending_index {
      return @math.sin(angle)
    } else if index == self.active_index {
      return @math.cos(angle)
    } else {
      return 0.0
    }
  }
  self.gains[index]
}
