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
/// A second-order biquad low-pass effect backed by `moondsp/filter`.
#derive(Eq, Debug)
pub(all) struct LowpassEffect {
  /// Normalised cutoff frequency (fraction of the sample rate).
  norm_cutoff : Double
  /// Biquad quality factor.
  q : Double
}

///|
/// Create a low-pass effect at `norm_cutoff` with quality factor `q`.
pub fn LowpassEffect::new(
  norm_cutoff : Double,
  q~ : Double = 0.7071,
) -> LowpassEffect {
  { norm_cutoff, q, }
}

///|
pub impl @spec.EffectNode for LowpassEffect with fn process(self, input) {
  let sos = @filter.biquad_lowpass(self.norm_cutoff, q=self.q)
  @filter.sosfilt([sos], input)
}

///|
/// 3D inverse-distance attenuation + equal-power stereo pan (left_gain, right_gain).
pub fn spatialize_3d(
  listener : (Double, Double, Double),
  source : (Double, Double, Double),
  ref_dist~ : Double = 1.0,
  max_dist~ : Double = 50.0,
) -> (Double, Double) {
  let dx = source.0 - listener.0
  let dy = source.1 - listener.1
  let dz = source.2 - listener.2
  let dist = (dx * dx + dy * dy + dz * dz).sqrt()
  let clamped_d = if dist < ref_dist {
    ref_dist
  } else if dist > max_dist {
    max_dist
  } else {
    dist
  }
  let atten = ref_dist / clamped_d
  let pan = if dist > 1.0e-9 {
    let p = dx / dist
    if p < -1.0 {
      -1.0
    } else if p > 1.0 {
      1.0
    } else {
      p
    }
  } else {
    0.0
  }
  let angle = (pan + 1.0) * 3.141592653589793 / 4.0
  (atten * @math.cos(angle), atten * @math.sin(angle))
}

///|
/// A voice bus: sums any number of voice buffers, then runs the effect chain.
pub(all) struct Mixer {
  /// Effects applied in insertion order after the voices are summed.
  effects : Array[&@spec.EffectNode]
}

///|
/// Create an empty mixer with no effects.
pub fn Mixer::new() -> Mixer {
  { effects: [], }
}

///|
/// Append an effect to the end of the chain.
pub fn Mixer::add_effect(self : Mixer, node : &@spec.EffectNode) -> Unit {
  self.effects.push(node)
}

///|
/// Sum all voices up to the longest voice length, then process through each effect.
pub fn Mixer::mix(self : Mixer, voices : Array[Array[Double]]) -> Array[Double] {
  let mut max_len = 0
  for v in voices {
    if v.length() > max_len {
      max_len = v.length()
    }
  }
  let mut buf = Array::make(max_len, 0.0)
  for v in voices {
    for i = 0; i < v.length(); i = i + 1 {
      buf[i] += v[i]
    }
  }
  for fx in self.effects {
    buf = fx.process(buf)
  }
  buf
}
