///|
pub fn law_pcm16_clamped(
  s : Int32,
) -> Bool where {
  proof_require: s >= -32768 && s <= 32767,
  proof_ensure: res => res == true,
} {
  s >= -32768 && s <= 32767
}

///|
pub fn law_wav_header_offset(
  data_offset : Int32,
) -> Bool where {
  proof_require: data_offset >= 44,
  proof_ensure: res => res == true,
} {
  data_offset >= 44
}

///|
pub fn law_sample_rate_positive(
  sr : Int32,
) -> Bool where {
  proof_require: sr >= 8000 && sr <= 192000,
  proof_ensure: res => res == true,
} {
  sr > 0
}

///|
pub fn law_channels_valid(
  ch : Int32,
) -> Bool where {
  proof_require: ch >= 1 && ch <= 8,
  proof_ensure: res => res == true,
} {
  ch >= 1 && ch <= 8
}

///|
pub fn law_ring_capacity_bound(
  used : Int32,
  cap : Int32,
) -> Bool where {
  proof_require: used >= 0 && cap > 0 && used <= cap,
  proof_ensure: res => res == true,
} {
  used <= cap
}
