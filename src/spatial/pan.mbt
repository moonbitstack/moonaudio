///|
pub using @fx {type GainEffect, type LowpassEffect}

///|
/// Distance attenuation model for 3D sound sources.
#derive(Eq, Debug)
pub(all) enum DistanceModel {
  /// Inverse distance rolloff: `ref_dist / (ref_dist + rolloff * (d - ref_dist))`.
  Inverse(Double)
  /// Linear rolloff from 1 at `ref_dist` to 0 at `max_dist`.
  Linear
  /// Exponential rolloff: `(d / ref_dist) ^ (-rolloff)`.
  Exponential(Double)
}

///|
/// Compute distance attenuation gain in `0..1` for distance `dist`.
pub fn attenuate(
  dist : Double,
  ref_dist~ : Double = 1.0,
  max_dist~ : Double = 50.0,
  model~ : DistanceModel = DistanceModel::Inverse(1.0),
) -> Double {
  let d = if dist < ref_dist {
    ref_dist
  } else if dist > max_dist {
    max_dist
  } else {
    dist
  }
  match model {
    Inverse(rolloff) => ref_dist / (ref_dist + rolloff * (d - ref_dist))
    Linear =>
      if max_dist <= ref_dist {
        1.0
      } else {
        1.0 - (d - ref_dist) / (max_dist - ref_dist)
      }
    Exponential(rolloff) => @math.pow(d / ref_dist, -rolloff)
  }
}

///|
/// Directional sound cone controlling off-axis attenuation.
#derive(Eq, Debug)
pub(all) struct SoundCone {
  /// Full-volume inner angle in degrees.
  inner_angle_deg : Double
  /// Outer angle in degrees beyond which `outer_gain` applies.
  outer_angle_deg : Double
  /// Attenuation multiplier outside the outer cone (`0..1`).
  outer_gain : Double
}

///|
/// Compute directional cone gain for a source facing `forward` toward `to_listener`.
pub fn SoundCone::gain(
  self : SoundCone,
  forward : (Double, Double, Double),
  to_listener : (Double, Double, Double),
) -> Double {
  let fl = (forward.0 * forward.0 +
  forward.1 * forward.1 +
  forward.2 * forward.2).sqrt()
  let tl = (to_listener.0 * to_listener.0 +
  to_listener.1 * to_listener.1 +
  to_listener.2 * to_listener.2).sqrt()
  if fl < 1.0e-9 || tl < 1.0e-9 {
    return 1.0
  }
  let mut dot = (
      forward.0 * to_listener.0 +
      forward.1 * to_listener.1 +
      forward.2 * to_listener.2
    ) /
    (fl * tl)
  if dot < -1.0 {
    dot = -1.0
  } else if dot > 1.0 {
    dot = 1.0
  }
  let deg = @math.acos(dot) * 57.29577951308232
  let hi = self.outer_angle_deg * 0.5
  let lo = self.inner_angle_deg * 0.5
  if deg <= lo {
    1.0
  } else if deg >= hi {
    self.outer_gain
  } else {
    let t = (deg - lo) / (hi - lo)
    1.0 + (self.outer_gain - 1.0) * t
  }
}

///|
/// 3D inverse-distance attenuation + equal-power stereo pan `(left_gain, right_gain)`.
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
/// Compact binaural HRTF panner using ITD fractional delay and ILD head shadow.
pub struct HrtfPanner {
  /// Sample rate in Hz.
  sample_rate : Double
  /// Head radius in metres (typical human ~0.0875 m).
  head_radius : Double
  /// Maximum ITD delay line length.
  delay_l : Array[Double]
  delay_r : Array[Double]
  mut pos : Int32
  shadow_l : @filter.SosStream
  shadow_r : @filter.SosStream
}

///|
/// Create a binaural `HrtfPanner` at `sample_rate` Hz.
pub fn HrtfPanner::new(
  sample_rate~ : Double = 48000.0,
  head_radius~ : Double = 0.0875,
) -> HrtfPanner {
  let cap = 64
  let sos_l = @filter.biquad_lowpass(0.28, q=0.7071)
  let sos_r = @filter.biquad_lowpass(0.28, q=0.7071)
  {
    sample_rate,
    head_radius,
    delay_l: Array::make(cap, 0.0),
    delay_r: Array::make(cap, 0.0),
    pos: 0,
    shadow_l: @filter.SosStream::new([sos_l]),
    shadow_r: @filter.SosStream::new([sos_r]),
  }
}

///|
/// Theoretical interaural time difference (Woodworth formula) in samples.
///
/// Positive azimuth means the source is to the listener's right (left ear delayed).
pub fn HrtfPanner::itd_samples(
  self : HrtfPanner,
  azimuth_rad : Double,
) -> Double {
  let a = if azimuth_rad < -1.5707963267948966 {
    -1.5707963267948966
  } else if azimuth_rad > 1.5707963267948966 {
    1.5707963267948966
  } else {
    azimuth_rad
  }
  let itd_s = self.head_radius / 343.0 * (a + @math.sin(a))
  itd_s * self.sample_rate
}

///|
/// Render a mono buffer into stereo `(left, right)` binaural channels.
pub fn HrtfPanner::process(
  self : HrtfPanner,
  mono : Array[Double],
  azimuth_rad : Double,
) -> (Array[Double], Array[Double]) {
  let itd = self.itd_samples(azimuth_rad)
  let delay_left = if itd > 0.0 { itd } else { 0.0 }
  let delay_right = if itd < 0.0 { -itd } else { 0.0 }
  let pan = @math.sin(azimuth_rad)
  let g_l = if pan > 0.0 { 1.0 - 0.35 * pan } else { 1.0 }
  let g_r = if pan < 0.0 { 1.0 + 0.35 * pan } else { 1.0 }
  let cap = self.delay_l.length()
  let out_l : Array[Double] = []
  let out_r : Array[Double] = []
  for x in mono {
    self.delay_l[self.pos] = x
    self.delay_r[self.pos] = x
    let read_frac = fn(buf : Array[Double], d : Double) -> Double {
      let di = d.floor().to_int()
      let frac = d - di.to_double()
      let r0 = (self.pos - di + cap * 2) % cap
      let r1 = (r0 - 1 + cap) % cap
      buf[r0] * (1.0 - frac) + buf[r1] * frac
    }
    let dl = read_frac(self.delay_l, delay_left)
    let dr = read_frac(self.delay_r, delay_right)
    let sl = if pan > 0.15 { self.shadow_l.step(dl) } else { dl }
    let sr = if pan < -0.15 { self.shadow_r.step(dr) } else { dr }
    out_l.push(sl * g_l)
    out_r.push(sr * g_r)
    self.pos = (self.pos + 1) % cap
  }
  (out_l, out_r)
}
