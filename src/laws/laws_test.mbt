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
}
