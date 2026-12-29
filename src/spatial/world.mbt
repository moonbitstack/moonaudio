///|
/// Listener position and velocity in 3D space.
#derive(Eq, Debug)
pub(all) struct Listener {
  /// World position `(x, y, z)`.
  position : (Double, Double, Double)
  /// World velocity `(vx, vy, vz)` in m/s.
  velocity : (Double, Double, Double)
}

///|
/// Sound emitter position, velocity, cone, and occlusion state.
#derive(Eq, Debug)
pub(all) struct Emitter {
  /// World position `(x, y, z)`.
  position : (Double, Double, Double)
  /// World velocity `(vx, vy, vz)` in m/s.
  velocity : (Double, Double, Double)
  /// Reference distance for attenuation.
  ref_dist : Double
  /// Maximum distance for attenuation.
  max_dist : Double
  /// Occlusion factor (`0.0` = unobstructed, `1.0` = fully occluded).
  occlusion : Double
}

///|
/// Acoustic occlusion state mapping geometry blockage to low-pass cutoff and reverb send.
#derive(Eq, Debug)
pub(all) struct OcclusionState {
  /// Normalised occlusion factor in `0..1`.
  amount : Double
  /// Suggested normalised low-pass cutoff (`0..0.49`).
  cutoff_norm : Double
  /// Suggested wet reverb send ratio (`0..1`).
  reverb_send : Double
}

///|
/// Compute an `OcclusionState` from a scalar occlusion factor in `0..1`.
pub fn OcclusionState::from_amount(amount : Double) -> OcclusionState {
  let a = if amount < 0.0 { 0.0 } else if amount > 1.0 { 1.0 } else { amount }
  let cutoff_norm = 0.45 * (1.0 - a) + 0.04 * a
  let reverb_send = 0.1 + 0.7 * a
  { amount: a, cutoff_norm, reverb_send, }
}

///|
/// Compute a bounded positive Doppler pitch ratio for `emitter` relative to `listener`.
pub fn doppler_factor(
  listener : Listener,
  emitter : Emitter,
  speed_of_sound~ : Double = 343.0,
  min_pitch~ : Double = 0.5,
  max_pitch~ : Double = 2.0,
) -> Double {
  let dx = emitter.position.0 - listener.position.0
  let dy = emitter.position.1 - listener.position.1
  let dz = emitter.position.2 - listener.position.2
  let dist = (dx * dx + dy * dy + dz * dz).sqrt()
  if dist < 1.0e-9 || speed_of_sound <= 1.0 {
    return 1.0
  }
  let nx = dx / dist
  let ny = dy / dist
  let nz = dz / dist
  // Positive radial speed means approaching each other.
  let v_s = -(emitter.velocity.0 * nx +
    emitter.velocity.1 * ny +
    emitter.velocity.2 * nz)
  let v_l = listener.velocity.0 * nx +
    listener.velocity.1 * ny +
    listener.velocity.2 * nz
  let denom = speed_of_sound - v_s
  let raw = if denom <= 1.0 {
    max_pitch
  } else {
    (speed_of_sound + v_l) / denom
  }
  if raw < min_pitch {
    min_pitch
  } else if raw > max_pitch {
    max_pitch
  } else {
    raw
  }
}

///|
/// Combined stereo gain, Doppler pitch ratio, and occlusion state for an emitter.
#derive(Eq, Debug)
pub(all) struct SpatialParams {
  /// Left ear gain.
  left_gain : Double
  /// Right ear gain.
  right_gain : Double
  /// Bounded Doppler pitch ratio.
  pitch : Double
  /// Occlusion filter and reverb send hint.
  occlusion : OcclusionState
}

///|
/// Compute all spatialisation parameters for `emitter` heard by `listener`.
pub fn spatialize_emitter(
  listener : Listener,
  emitter : Emitter,
) -> SpatialParams {
  let (lg, rg) = spatialize_3d(
    listener.position,
    emitter.position,
    ref_dist=emitter.ref_dist,
    max_dist=emitter.max_dist,
  )
  let pitch = doppler_factor(listener, emitter)
  let occlusion = OcclusionState::from_amount(emitter.occlusion)
  { left_gain: lg, right_gain: rg, pitch, occlusion, }
}
