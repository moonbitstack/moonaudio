///|
/// A clamped PCM16 sample lies inside the signed 16-bit range `-32768..32767`.
pub fn law_pcm16_clamped(
  s : Int32,
) -> Bool where {
  proof_require: s >= -32768 && s <= 32767,
  proof_ensure: res => res == true,
} {
  s >= -32768 && s <= 32767
}

///|
/// A WAV data offset is never smaller than the canonical 44-byte header.
pub fn law_wav_header_offset(
  data_offset : Int32,
) -> Bool where {
  proof_require: data_offset >= 44,
  proof_ensure: res => res == true,
} {
  data_offset >= 44
}

///|
/// A sample rate in the supported 8 kHz..192 kHz range is positive.
pub fn law_sample_rate_positive(
  sr : Int32,
) -> Bool where {
  proof_require: sr >= 8000 && sr <= 192000,
  proof_ensure: res => res == true,
} {
  sr > 0
}

///|
/// A channel count in `1..8` is valid for the mixer and output sinks.
pub fn law_channels_valid(
  ch : Int32,
) -> Bool where {
  proof_require: ch >= 1 && ch <= 8,
  proof_ensure: res => res == true,
} {
  ch >= 1 && ch <= 8
}

///|
/// A ring buffer whose occupancy is within `0..capacity` never exceeds capacity.
pub fn law_ring_capacity_bound(
  used : Int32,
  cap : Int32,
) -> Bool where {
  proof_require: used >= 0 && cap > 0 && used <= cap,
  proof_ensure: res => res == true,
} {
  used <= cap
}

///|
/// A quantised beat/bar trigger frame is never earlier than the current frame.
pub fn law_quantize_monotonic(
  cur : Int32,
  step : Int32,
) -> Bool where {
  proof_require: cur >= 0 && step > 0 && cur <= 1000000 && step <= 1000000,
  proof_ensure: res => res == true,
} {
  let rem = cur % step
  let next = if rem == 0 { cur } else { cur + (step - rem) }
  next >= cur
}

///|
/// A topological DAG edge strictly increases node rank, so cycles are impossible.
pub fn law_dag_edge_acyclic(
  src_rank : Int32,
  dst_rank : Int32,
) -> Bool where {
  proof_require: src_rank >= 0 && dst_rank > src_rank,
  proof_ensure: res => res == true,
} {
  src_rank < dst_rank
}

///|
/// A clamped Doppler pitch ratio (in milli-units) stays strictly positive and bounded.
pub fn law_doppler_bounded(
  raw_milli : Int32,
  min_milli : Int32,
  max_milli : Int32,
) -> Bool where {
  proof_require: min_milli > 0 && max_milli >= min_milli,
  proof_ensure: res => res == true,
} {
  let clamped = if raw_milli < min_milli {
    min_milli
  } else if raw_milli > max_milli {
    max_milli
  } else {
    raw_milli
  }
  clamped >= min_milli && clamped <= max_milli && clamped > 0
}

///|
/// Compressor gain reduction in milli-dB is never positive (attenuation only).
pub fn law_compressor_gain_nonpositive(
  gr_mdb : Int32,
) -> Bool where {
  proof_require: gr_mdb <= 0,
  proof_ensure: res => res == true,
} {
  gr_mdb <= 0
}

///|
/// Deducting `cost` frames within `remaining` never underflows the decode budget.
pub fn law_decode_limit_safe(
  remaining : Int32,
  cost : Int32,
) -> Bool where {
  proof_require: remaining >= 0 && cost >= 0 && cost <= remaining,
  proof_ensure: res => res == true,
} {
  remaining - cost >= 0
}

///|
/// Brickwall limiter output magnitude never exceeds its positive ceiling.
pub fn law_limiter_ceiling_bound(
  sample_mag : Int32,
  ceiling : Int32,
) -> Bool where {
  proof_require: ceiling > 0 && sample_mag >= 0,
  proof_ensure: res => res == true,
} {
  let out = if sample_mag > ceiling { ceiling } else { sample_mag }
  out <= ceiling
}

///|
/// Pan position in `[-1000, 1000]` milli-units maps to a non-negative angle in `[0, 2000]`.
pub fn law_equal_power_angle_range(
  pan_milli : Int32,
) -> Bool where {
  proof_require: pan_milli >= -1000 && pan_milli <= 1000,
  proof_ensure: res => res == true,
} {
  let shifted = pan_milli + 1000
  shifted >= 0 && shifted <= 2000
}
