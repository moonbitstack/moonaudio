///|
/// Multiplies each sample by a fixed linear gain.
#derive(Eq, Debug)
pub(all) struct GainEffect {
  /// Linear amplitude multiplier.
  gain : Double
}

///|
/// Create a gain effect with the given linear multiplier.
pub fn GainEffect::new(gain : Double) -> GainEffect {
  { gain, }
}

///|
pub impl @spec.EffectNode for GainEffect with fn process(self, input) {
  let out : Array[Double] = []
  for x in input {
    out.push(x * self.gain)
  }
  out
}

///|
pub impl @spec.EffectNode for GainEffect with fn process_block(self, block) {
  for i = 0; i < block.length(); i = i + 1 {
    block[i] = block[i] * self.gain
  }
}

///|
/// A second-order biquad low-pass effect backed by `moondsp/filter.SosStream`.
pub struct LowpassEffect {
  /// Normalised cutoff frequency (fraction of the sample rate).
  norm_cutoff : Double
  /// Biquad quality factor.
  q : Double
  stream : @filter.SosStream
}

///|
/// Create a low-pass effect at `norm_cutoff` with quality factor `q`.
pub fn LowpassEffect::new(
  norm_cutoff : Double,
  q~ : Double = 0.7071,
) -> LowpassEffect {
  let sos = @filter.biquad_lowpass(norm_cutoff, q~)
  { norm_cutoff, q, stream: @filter.SosStream::new([sos]), }
}

///|
pub impl @spec.EffectNode for LowpassEffect with fn process(self, input) {
  let sos = @filter.biquad_lowpass(self.norm_cutoff, q=self.q)
  @filter.sosfilt([sos], input)
}

///|
pub impl @spec.EffectNode for LowpassEffect with fn process_block(self, block) {
  for i = 0; i < block.length(); i = i + 1 {
    block[i] = self.stream.step(block[i])
  }
}

///|
/// A second-order biquad high-pass effect backed by `moondsp/filter.SosStream`.
pub struct HighpassEffect {
  /// Normalised cutoff frequency (fraction of the sample rate).
  norm_cutoff : Double
  /// Biquad quality factor.
  q : Double
  stream : @filter.SosStream
}

///|
/// Create a high-pass effect at `norm_cutoff` with quality factor `q`.
pub fn HighpassEffect::new(
  norm_cutoff : Double,
  q~ : Double = 0.7071,
) -> HighpassEffect {
  let sos = @filter.biquad_highpass(norm_cutoff, q~)
  { norm_cutoff, q, stream: @filter.SosStream::new([sos]), }
}

///|
pub impl @spec.EffectNode for HighpassEffect with fn process(self, input) {
  let sos = @filter.biquad_highpass(self.norm_cutoff, q=self.q)
  @filter.sosfilt([sos], input)
}

///|
pub impl @spec.EffectNode for HighpassEffect with fn process_block(self, block) {
  for i = 0; i < block.length(); i = i + 1 {
    block[i] = self.stream.step(block[i])
  }
}

///|
/// Filter shape for a single parametric EQ band.
#derive(Eq, Debug)
pub(all) enum EqShape {
  /// Low-frequency shelving filter.
  LowShelf
  /// Peaking bell filter.
  Peaking
  /// High-frequency shelving filter.
  HighShelf
}

///|
/// One band specification in a `ParametricEq`.
#derive(Eq, Debug)
pub(all) struct EqBand {
  /// Filter shape.
  shape : EqShape
  /// Normalised centre/corner frequency in `(0, 0.5)`.
  norm_freq : Double
  /// Quality factor (`> 0`).
  q : Double
  /// Gain in decibels.
  gain_db : Double
}

///|
fn design_eq_sos(band : EqBand) -> @filter.SosSection {
  let a = @math.pow(10.0, band.gain_db / 40.0)
  let w0 = 6.283185307179586 * band.norm_freq
  let cosw = @math.cos(w0)
  let sinw = @math.sin(w0)
  let alpha = sinw / (2.0 * (if band.q > 1.0e-4 { band.q } else { 0.7071 }))
  match band.shape {
    Peaking =>
      {
        b0: 1.0 + alpha * a,
        b1: -2.0 * cosw,
        b2: 1.0 - alpha * a,
        a0: 1.0 + alpha / a,
        a1: -2.0 * cosw,
        a2: 1.0 - alpha / a,
      }
    LowShelf => {
      let sq = 2.0 * a.sqrt() * alpha
      {
        b0: a * (a + 1.0 - (a - 1.0) * cosw + sq),
        b1: 2.0 * a * (a - 1.0 - (a + 1.0) * cosw),
        b2: a * (a + 1.0 - (a - 1.0) * cosw - sq),
        a0: a + 1.0 + (a - 1.0) * cosw + sq,
        a1: -2.0 * (a - 1.0 + (a + 1.0) * cosw),
        a2: a + 1.0 + (a - 1.0) * cosw - sq,
      }
    }
    HighShelf => {
      let sq = 2.0 * a.sqrt() * alpha
      {
        b0: a * (a + 1.0 + (a - 1.0) * cosw + sq),
        b1: -2.0 * a * (a - 1.0 + (a + 1.0) * cosw),
        b2: a * (a + 1.0 + (a - 1.0) * cosw - sq),
        a0: a + 1.0 - (a - 1.0) * cosw + sq,
        a1: 2.0 * (a - 1.0 - (a + 1.0) * cosw),
        a2: a + 1.0 - (a - 1.0) * cosw - sq,
      }
    }
  }
}

///|
/// Multi-band parametric equalizer backed by `moondsp/filter.SosStream`.
pub struct ParametricEq {
  /// Band definitions in cascade order.
  bands : Array[EqBand]
  stream : @filter.SosStream
}

///|
/// Create a `ParametricEq` from `bands`.
pub fn ParametricEq::new(bands : Array[EqBand]) -> ParametricEq {
  let sos : Array[@filter.SosSection] = []
  for b in bands {
    sos.push(design_eq_sos(b))
  }
  { bands, stream: @filter.SosStream::new(sos[:]), }
}

///|
/// Reset internal biquad delay state.
pub fn ParametricEq::reset(self : ParametricEq) -> Unit {
  self.stream.reset()
}

///|
pub impl @spec.EffectNode for ParametricEq with fn process(self, input) {
  let out : Array[Double] = []
  for x in input {
    out.push(self.stream.step(x))
  }
  out
}

///|
pub impl @spec.EffectNode for ParametricEq with fn process_block(self, block) {
  for i = 0; i < block.length(); i = i + 1 {
    block[i] = self.stream.step(block[i])
  }
}

///|
/// Soft-clip waveshaper distortion with optional 2x polyphase oversampling.
#derive(Eq, Debug)
pub(all) struct DistortionEffect {
  /// Pre-gain drive multiplier (`>= 0`).
  drive : Double
  /// Wet/dry mix in `0..1`.
  mix : Double
  /// Enable 2x polyphase oversampling via `moondsp/spectral.resample_poly`.
  oversample : Bool
}

///|
/// Create a soft-clip distortion effect.
pub fn DistortionEffect::new(
  drive~ : Double = 2.0,
  mix~ : Double = 1.0,
  oversample~ : Bool = false,
) -> DistortionEffect {
  { drive, mix, oversample, }
}

///|
fn soft_clip(x : Double) -> Double {
  let e2 = @math.exp(2.0 * x)
  if e2 > 1.0e12 {
    1.0
  } else {
    (e2 - 1.0) / (e2 + 1.0)
  }
}

///|
pub impl @spec.EffectNode for DistortionEffect with fn process(self, input) {
  let shaped = if self.oversample && input.length() >= 8 {
    let up = @spectral.resample_poly(input[:], 2, 1)
    let wet_up : Array[Double] = []
    for s in up {
      wet_up.push(soft_clip(s * self.drive))
    }
    @spectral.resample_poly(wet_up[:], 1, 2)
  } else {
    let w : Array[Double] = []
    for s in input {
      w.push(soft_clip(s * self.drive))
    }
    w
  }
  let out : Array[Double] = []
  let n = input.length()
  for i = 0; i < n; i = i + 1 {
    let w = if i < shaped.length() { shaped[i] } else { input[i] }
    out.push(input[i] * (1.0 - self.mix) + w * self.mix)
  }
  out
}
