///|
/// Mono feedback delay line effect.
pub struct DelayEffect {
  /// Delay length in sample frames.
  delay_samples : Int32
  /// Feedback gain in `0..0.99`.
  feedback : Double
  /// Wet/dry mix in `0..1`.
  mix : Double
  buf : Array[Double]
  mut pos : Int32
}

///|
/// Create a `DelayEffect` with `delay_samples`, `feedback`, and `mix`.
pub fn DelayEffect::new(
  delay_samples : Int32,
  feedback~ : Double = 0.35,
  mix~ : Double = 0.5,
) -> DelayEffect {
  let len = if delay_samples > 0 { delay_samples } else { 1 }
  let fb = if feedback < 0.0 {
    0.0
  } else if feedback > 0.99 {
    0.99
  } else {
    feedback
  }
  { delay_samples: len, feedback: fb, mix, buf: Array::make(len, 0.0), pos: 0, }
}

///|
pub impl @spec.EffectNode for DelayEffect with fn process_block(self, block) {
  for i = 0; i < block.length(); i = i + 1 {
    let dry = block[i]
    let wet = self.buf[self.pos]
    self.buf[self.pos] = dry + wet * self.feedback
    self.pos = (self.pos + 1) % self.delay_samples
    block[i] = dry * (1.0 - self.mix) + wet * self.mix
  }
}

///|
pub impl @spec.EffectNode for DelayEffect with fn process(self, input) {
  let out = input.copy()
  @spec.EffectNode::process_block(self, out)
  out
}

///|
/// LFO-modulated fractional-delay chorus / flanger effect.
pub struct ChorusEffect {
  /// Sample rate in Hz.
  sample_rate : Double
  /// Base delay in milliseconds.
  base_ms : Double
  /// Modulation depth in milliseconds.
  depth_ms : Double
  /// LFO rate in Hz.
  rate_hz : Double
  /// Wet/dry mix in `0..1`.
  mix : Double
  buf : Array[Double]
  mut write_pos : Int32
  mut phase : Double
}

///|
/// Create a `ChorusEffect` at `sample_rate` Hz.
pub fn ChorusEffect::new(
  sample_rate~ : Double = 48000.0,
  base_ms~ : Double = 15.0,
  depth_ms~ : Double = 5.0,
  rate_hz~ : Double = 1.2,
  mix~ : Double = 0.5,
) -> ChorusEffect {
  let max_ms = base_ms + depth_ms + 5.0
  let len = (max_ms * 0.001 * sample_rate).ceil().to_int() + 4
  {
    sample_rate,
    base_ms,
    depth_ms,
    rate_hz,
    mix,
    buf: Array::make(len, 0.0),
    write_pos: 0,
    phase: 0.0,
  }
}

///|
pub impl @spec.EffectNode for ChorusEffect with fn process_block(self, block) {
  let len = self.buf.length()
  let two_pi = 6.283185307179586
  for i = 0; i < block.length(); i = i + 1 {
    let dry = block[i]
    self.buf[self.write_pos] = dry
    let d_ms = self.base_ms + self.depth_ms * @math.sin(self.phase)
    let d_samp = d_ms * 0.001 * self.sample_rate
    let d_int = d_samp.floor().to_int()
    let frac = d_samp - d_int.to_double()
    let r0 = (self.write_pos - d_int + len * 2) % len
    let r1 = (r0 - 1 + len) % len
    let wet = self.buf[r0] * (1.0 - frac) + self.buf[r1] * frac
    self.write_pos = (self.write_pos + 1) % len
    self.phase += two_pi * self.rate_hz / self.sample_rate
    if self.phase >= two_pi {
      self.phase -= two_pi
    }
    block[i] = dry * (1.0 - self.mix) + wet * self.mix
  }
}

///|
pub impl @spec.EffectNode for ChorusEffect with fn process(self, input) {
  let out = input.copy()
  @spec.EffectNode::process_block(self, out)
  out
}

///|
/// 8-line Householder Feedback Delay Network (FDN) reverb.
pub struct FdnReverb {
  /// Feedback decay gain in `0..0.95`.
  decay : Double
  /// High-frequency damping coefficient in `0..0.9`.
  damp : Double
  /// Wet/dry mix in `0..1`.
  mix : Double
  lines : Array[Array[Double]]
  pos : Array[Int32]
  lp : Array[Double]
}

///|
/// Create an 8-line Householder `FdnReverb`.
pub fn FdnReverb::new(
  decay~ : Double = 0.72,
  damp~ : Double = 0.25,
  mix~ : Double = 0.3,
) -> FdnReverb {
  let lengths = [149, 211, 263, 331, 401, 467, 541, 619]
  let lines : Array[Array[Double]] = []
  let pos : Array[Int32] = []
  let lp : Array[Double] = []
  for len in lengths {
    lines.push(Array::make(len, 0.0))
    pos.push(0)
    lp.push(0.0)
  }
  let safe_d = if decay < 0.0 {
    0.0
  } else if decay > 0.95 {
    0.95
  } else {
    decay
  }
  { decay: safe_d, damp, mix, lines, pos, lp, }
}

///|
pub impl @spec.EffectNode for FdnReverb with fn process_block(self, block) {
  let taps = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
  for i = 0; i < block.length(); i = i + 1 {
    let x = block[i]
    let mut sum = 0.0
    for k = 0; k < 8; k = k + 1 {
      let raw = self.lines[k][self.pos[k]]
      let filt = raw * (1.0 - self.damp) + self.lp[k] * self.damp
      self.lp[k] = filt
      taps[k] = filt
      sum += filt
    }
    let hh = sum * 0.25
    let wet = sum * 0.125
    for k = 0; k < 8; k = k + 1 {
      let fb = (taps[k] - hh) * self.decay
      self.lines[k][self.pos[k]] = x + fb
      self.pos[k] = (self.pos[k] + 1) % self.lines[k].length()
    }
    block[i] = x * (1.0 - self.mix) + wet * self.mix
  }
}

///|
pub impl @spec.EffectNode for FdnReverb with fn process(self, input) {
  let out = input.copy()
  @spec.EffectNode::process_block(self, out)
  out
}

///|
/// Impulse-response convolution reverb delegating to `moondsp/filter.fftconvolve`.
pub struct ConvolverEffect {
  /// Impulse response taps.
  impulse : Array[Double]
  /// Wet/dry mix in `0..1`.
  mix : Double
}

///|
/// Create a `ConvolverEffect` from an impulse response `impulse`.
pub fn ConvolverEffect::new(
  impulse : Array[Double],
  mix~ : Double = 1.0,
) -> ConvolverEffect {
  { impulse, mix, }
}

///|
pub impl @spec.EffectNode for ConvolverEffect with fn process(self, input) {
  if input.length() == 0 || self.impulse.length() == 0 {
    return input.copy()
  }
  let conv = @filter.fftconvolve(input[:], self.impulse[:])
  let out : Array[Double] = []
  for i = 0; i < input.length(); i = i + 1 {
    let wet = if i < conv.length() { conv[i] } else { 0.0 }
    out.push(input[i] * (1.0 - self.mix) + wet * self.mix)
  }
  out
}
