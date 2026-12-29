///|
/// A sub-bus track inside a DAG `Mixer`.
pub struct Track {
  /// Unique track identifier (index in `Mixer.tracks`).
  id : Int32
  /// Human-readable bus label (e.g. `"master"`, `"bgm"`, `"sfx"`).
  name : String
  /// Linear track gain.
  mut gain : Double
  /// Effects applied in insertion order on this bus.
  effects : Array[&@spec.EffectNode]
  /// Outgoing send edges `(dst_track_id, send_gain)`.
  sends : Array[(Int32, Double)]
}

///|
/// Active voice metadata inside `VoicePool`.
#derive(Eq, Debug)
pub(all) struct Voice {
  /// Voice identifier.
  id : Int32
  /// Priority (higher wins when stealing).
  priority : Int32
  /// Whether this voice slot is currently active.
  active : Bool
}

///|
/// Bounded voice pool with priority-based stealing.
pub struct VoicePool {
  /// Maximum concurrent voices allowed.
  max_voices : Int32
  /// Currently allocated voice slots.
  voices : Array[Voice]
}

///|
/// Create a `VoicePool` allowing at most `max_voices` concurrent voices.
pub fn VoicePool::new(max_voices~ : Int32 = 32) -> VoicePool {
  { max_voices: if max_voices > 0 { max_voices } else { 1 }, voices: [], }
}

///|
/// Acquire a slot for `(id, priority)`; steals the lowest-priority voice if full.
pub fn VoicePool::acquire(
  self : VoicePool,
  id : Int32,
  priority : Int32,
) -> Int32? {
  if self.voices.length() < self.max_voices {
    self.voices.push({ id, priority, active: true, })
    return Some(id)
  }
  let mut min_idx = -1
  let mut min_pri = priority
  for i = 0; i < self.voices.length(); i = i + 1 {
    if self.voices[i].priority < min_pri {
      min_pri = self.voices[i].priority
      min_idx = i
    }
  }
  if min_idx >= 0 {
    let evicted = self.voices[min_idx].id
    self.voices[min_idx] = { id, priority, active: true, }
    return Some(evicted)
  }
  None
}

///|
/// A voice bus and DAG sub-bus mixer.
pub(all) struct Mixer {
  /// Effects applied in insertion order on the master bus.
  effects : Array[&@spec.EffectNode]
  /// Sub-bus tracks managed by this mixer (index 0 is master when created via `new_dag`).
  tracks : Array[Track]
}

///|
/// Create an empty mixer with no effects.
pub fn Mixer::new() -> Mixer {
  { effects: [], tracks: [], }
}

///|
/// Append an effect to the end of the master effect chain.
pub fn Mixer::add_effect(self : Mixer, node : &@spec.EffectNode) -> Unit {
  self.effects.push(node)
}

///|
/// Add a named sub-bus track and return its `Track` id.
pub fn Mixer::add_bus(
  self : Mixer,
  name : String,
  gain~ : Double = 1.0,
) -> Int32 {
  let id = self.tracks.length()
  self.tracks.push({ id, name, gain, effects: [], sends: [], })
  id
}

///|
fn can_reach(tracks : Array[Track], src : Int32, target : Int32) -> Bool {
  if src == target {
    return true
  }
  for edge in tracks[src].sends {
    if can_reach(tracks, edge.0, target) {
      return true
    }
  }
  false
}

///|
/// Set the linear gain of sub-bus `id`.
pub fn Mixer::set_bus_gain(self : Mixer, id : Int32, gain : Double) -> Unit {
  if id >= 0 && id < self.tracks.length() {
    self.tracks[id].gain = gain
  }
}

///|
/// Connect a directed send edge `src -> dst` with `gain`; rejects cycles with `InvalidFormat`.
pub fn Mixer::connect_send(
  self : Mixer,
  src : Int32,
  dst : Int32,
  gain~ : Double = 1.0,
) -> Unit raise @spec.AudioError {
  if src < 0 ||
    src >= self.tracks.length() ||
    dst < 0 ||
    dst >= self.tracks.length() {
    raise @spec.AudioError::InvalidFormat("Track index out of bounds")
  }
  if can_reach(self.tracks, dst, src) {
    raise @spec.AudioError::InvalidFormat("Cycle detected in mixer DAG")
  }
  self.tracks[src].sends.push((dst, gain))
}

///|
/// Resample `samples` from `src_rate` to `dst_rate` using `moondsp/spectral.resample_poly`.
pub fn align_sample_rate(
  samples : Array[Double],
  src_rate : Int32,
  dst_rate : Int32,
) -> Array[Double] {
  if src_rate <= 0 ||
    dst_rate <= 0 ||
    src_rate == dst_rate ||
    samples.is_empty() {
    return samples.copy()
  }
  let mut a = dst_rate
  let mut b = src_rate
  while b != 0 {
    let t = a % b
    a = b
    b = t
  }
  let g = if a > 0 { a } else { 1 }
  @spectral.resample_poly(samples[:], dst_rate / g, src_rate / g)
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
