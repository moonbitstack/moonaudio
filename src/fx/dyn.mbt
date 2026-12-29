///|
/// Dynamic range compressor with optional external sidechain ducking.
pub struct CompressorEffect {
  /// Threshold in dBFS (e.g. `-18.0`).
  threshold_db : Double
  /// Compression ratio (`>= 1.0`).
  ratio : Double
  /// Soft knee width in dB (`0.0` = hard knee).
  knee_db : Double
  /// Attack time in seconds.
  attack_s : Double
  /// Release time in seconds.
  release_s : Double
  /// Sample rate in Hz.
  sample_rate : Double
  /// Envelope detector state (linear magnitude).
  mut env : Double
}

///|
/// Create a `CompressorEffect`.
pub fn CompressorEffect::new(
  threshold_db~ : Double = -18.0,
  ratio~ : Double = 4.0,
  knee_db~ : Double = 3.0,
  attack_s~ : Double = 0.01,
  release_s~ : Double = 0.1,
  sample_rate~ : Double = 48000.0,
) -> CompressorEffect {
  let safe_ratio = if ratio >= 1.0 { ratio } else { 1.0 }
  {
    threshold_db,
    ratio: safe_ratio,
    knee_db: if knee_db >= 0.0 {
      knee_db
    } else {
      0.0
    },
    attack_s,
    release_s,
    sample_rate,
    env: 0.0,
  }
}

///|
/// Compute the gain reduction in dB (`<= 0.0`) for an envelope level in dBFS.
pub fn CompressorEffect::gain_reduction_db(
  self : CompressorEffect,
  level_db : Double,
) -> Double {
  let slope = 1.0 - 1.0 / self.ratio
  let half = self.knee_db * 0.5
  let diff = level_db - self.threshold_db
  let gr = if self.knee_db > 0.0 && diff > -half && diff < half {
    let x = diff + half
    -slope * x * x / (2.0 * self.knee_db)
  } else if diff >= half {
    -slope * diff
  } else {
    0.0
  }
  if gr > 0.0 {
    0.0
  } else {
    gr
  }
}

///|
/// Process `input` using `sidechain` as the detector signal (for ducking).
pub fn CompressorEffect::process_sidechain(
  self : CompressorEffect,
  input : Array[Double],
  sidechain : Array[Double],
) -> Array[Double] {
  let atk = if self.attack_s > 1.0e-5 {
    @math.exp(-1.0 / (self.attack_s * self.sample_rate))
  } else {
    0.0
  }
  let rel = if self.release_s > 1.0e-5 {
    @math.exp(-1.0 / (self.release_s * self.sample_rate))
  } else {
    0.0
  }
  let out : Array[Double] = []
  for i = 0; i < input.length(); i = i + 1 {
    let sc = if i < sidechain.length() { sidechain[i].abs() } else { 0.0 }
    let coeff = if sc > self.env { atk } else { rel }
    self.env = coeff * self.env + (1.0 - coeff) * sc
    let db = if self.env > 1.0e-9 {
      20.0 * @math.ln(self.env) / 2.302585092994046
    } else {
      -180.0
    }
    let gr_db = self.gain_reduction_db(db)
    let gain = @math.pow(10.0, gr_db / 20.0)
    out.push(input[i] * gain)
  }
  out
}

///|
pub impl @spec.EffectNode for CompressorEffect with fn process(self, input) {
  self.process_sidechain(input, input)
}

///|
/// Brickwall lookahead peak limiter guaranteeing `|sample| <= ceiling`.
pub struct LimiterEffect {
  /// Maximum allowed linear output magnitude (`> 0`).
  ceiling : Double
  /// Release coefficient per sample.
  release_coeff : Double
  mut env : Double
}

///|
/// Create a brickwall `LimiterEffect` at linear `ceiling`.
pub fn LimiterEffect::new(
  ceiling~ : Double = 0.99,
  release_s~ : Double = 0.05,
  sample_rate~ : Double = 48000.0,
) -> LimiterEffect {
  let c = if ceiling > 1.0e-6 { ceiling } else { 0.99 }
  let rc = if release_s > 1.0e-5 {
    @math.exp(-1.0 / (release_s * sample_rate))
  } else {
    0.0
  }
  { ceiling: c, release_coeff: rc, env: c, }
}

///|
pub impl @spec.EffectNode for LimiterEffect with fn process_block(self, block) {
  for i = 0; i < block.length(); i = i + 1 {
    let mag = block[i].abs()
    if mag > self.env {
      self.env = mag
    } else {
      self.env = self.release_coeff * self.env +
        (1.0 - self.release_coeff) * self.ceiling
      if self.env < self.ceiling {
        self.env = self.ceiling
      }
    }
    let g = if self.env > self.ceiling { self.ceiling / self.env } else { 1.0 }
    let mut y = block[i] * g
    if y > self.ceiling {
      y = self.ceiling
    } else if y < -self.ceiling {
      y = -self.ceiling
    }
    block[i] = y
  }
}

///|
pub impl @spec.EffectNode for LimiterEffect with fn process(self, input) {
  let out = input.copy()
  @spec.EffectNode::process_block(self, out)
  out
}
