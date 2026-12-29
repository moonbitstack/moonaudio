// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "audio law invariants" {
  assert_true(@laws.law_pcm16_clamped(0))
  assert_true(@laws.law_pcm16_clamped(32767))
  assert_true(@laws.law_wav_header_offset(44))
  assert_true(@laws.law_sample_rate_positive(48000))
  assert_true(@laws.law_channels_valid(2))
  assert_true(@laws.law_ring_capacity_bound(4, 16))
  assert_true(@laws.law_quantize_monotonic(100, 24000))
  assert_true(@laws.law_dag_edge_acyclic(0, 1))
  assert_true(@laws.law_doppler_bounded(1200, 500, 2000))
  assert_true(@laws.law_compressor_gain_nonpositive(-6000))
  assert_true(@laws.law_decode_limit_safe(1000, 256))
  assert_true(@laws.law_limiter_ceiling_bound(1500, 990))
  assert_true(@laws.law_equal_power_angle_range(0))
}
