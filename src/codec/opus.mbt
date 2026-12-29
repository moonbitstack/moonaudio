///|
/// Opus coding mode extracted from the RFC 6716 TOC byte.
#derive(Eq, Debug)
pub(all) enum OpusMode {
  /// Linear-prediction speech mode (SILK).
  Silk
  /// Combined SILK + CELT mode.
  Hybrid
  /// Full-band MDCT music mode (CELT).
  Celt
}

///|
/// Parsed RFC 6716 Opus identification header (`OpusHead`).
#derive(Eq, Debug)
pub(all) struct OpusHead {
  /// Output channel count.
  channels : Int32
  /// Pre-skip samples at 48 kHz to discard at start.
  pre_skip : Int32
  /// Original input sample rate in Hz (informational).
  input_sample_rate : Int32
  /// Output gain in Q7.8 dB.
  output_gain : Int32
  /// Channel mapping family (0 = mono/stereo).
  mapping_family : Int32
}

///|
/// Parsed RFC 6716 Table-of-Contents (TOC) byte.
#derive(Eq, Debug)
pub(all) struct OpusToc {
  /// Coding mode.
  mode : OpusMode
  /// Nominal bandwidth in Hz (4000..20000).
  bandwidth_hz : Int32
  /// Frame duration in microseconds (2500..60000).
  frame_us : Int32
  /// True when the packet carries stereo frames.
  stereo : Bool
  /// Frame count code (0..3).
  code : Int32
}

///|
/// Parse an RFC 6716 `OpusHead` packet wrapped in an Ogg page.
pub fn parse_opus_head(data : BytesView) -> OpusHead raise @spec.AudioError {
  let (page, _) = read_ogg_page(data, 0)
  let p = page.payload[:]
  if p.length() < 19 || !bytes_match_ascii(p, 0, b"OpusHead") {
    raise @spec.AudioError::InvalidFormat("Not an OpusHead packet")
  }
  let channels = p[9].to_int()
  let pre_skip = read_u16_le(p, 10)
  let input_sample_rate = read_u32_le(p, 12)
  let raw_gain = read_u16_le(p, 16)
  let output_gain = if (raw_gain & 0x8000) != 0 {
    raw_gain - 0x10000
  } else {
    raw_gain
  }
  let mapping_family = p[18].to_int()
  if channels <= 0 {
    raise @spec.AudioError::InvalidFormat("Invalid Opus channel count")
  }
  { channels, pre_skip, input_sample_rate, output_gain, mapping_family, }
}

///|
/// Decode an RFC 6716 TOC byte into mode, bandwidth, frame size, and stereo flag.
pub fn parse_opus_toc(toc : Byte) -> OpusToc {
  let b = toc.to_int()
  let cfg = (b >> 3) & 31
  let stereo = ((b >> 2) & 1) != 0
  let code = b & 3
  let (mode, bw, us) = if cfg < 12 {
    let bw = match cfg / 4 {
      0 => 4000
      1 => 6000
      _ => 8000
    }
    let us = match cfg % 4 {
      0 => 10000
      1 => 20000
      2 => 40000
      _ => 60000
    }
    (OpusMode::Silk, bw, us)
  } else if cfg < 16 {
    let bw = if cfg < 14 { 12000 } else { 20000 }
    let us = if cfg % 2 == 0 { 10000 } else { 20000 }
    (OpusMode::Hybrid, bw, us)
  } else {
    let bw = match (cfg - 16) / 4 {
      0 => 4000
      1 => 8000
      2 => 12000
      _ => 20000
    }
    let us = match (cfg - 16) % 4 {
      0 => 2500
      1 => 5000
      2 => 10000
      _ => 20000
    }
    (OpusMode::Celt, bw, us)
  }
  { mode, bandwidth_hz: bw, frame_us: us, stereo, code, }
}

///|
/// Minimal RFC 6716 Section 4.1 entropy range decoder state.
pub struct RangeDecoder {
  data : BytesView
  mut pos : Int32
  mut rng : Int64
  mut val : Int64
}

///|
/// Initialise an Opus range decoder over `data`.
pub fn RangeDecoder::new(data : BytesView) -> RangeDecoder {
  let first = if data.length() > 0 { data[0].to_int64() } else { 0L }
  { data, pos: 1, rng: 128L, val: 127L - (first >> 1), }
}

///|
/// Read a single uniformly distributed integer in `0..ft`.
pub fn RangeDecoder::decode_uniform(self : RangeDecoder, ft : Int64) -> Int64 {
  let r = self.rng / ft
  let mut sym = self.val / r
  if sym >= ft {
    sym = ft - 1L
  }
  self.val = self.val - r * (ft - sym - 1L)
  self.rng = r
  while self.rng <= 8_388_608L {
    self.rng = self.rng << 8
    let b = if self.pos < self.data.length() {
      let x = self.data[self.pos].to_int64()
      self.pos += 1
      x
    } else {
      0L
    }
    self.val = ((self.val << 8) + (255L - b)) & 0x7FFFFFFFL
  }
  sym
}

///|
/// Streaming Ogg Opus decoder handle.
///
/// `OpusHead`, TOC byte, and the RFC 6716 range decoder are implemented; full
/// SILK/CELT/Hybrid frame synthesis is not yet implemented.
pub struct OpusDecoder {
  head : OpusHead
  data : Bytes
  offset : Int32
}

///|
/// Open an `OpusDecoder` over `data` and validate its `OpusHead` packet.
pub fn OpusDecoder::new(
  data : Bytes,
  limits~ : @spec.DecodeLimits = @spec.decode_limits,
) -> OpusDecoder raise @spec.AudioError {
  if data.length().to_int64() > limits.max_bytes {
    raise @spec.AudioError::LimitExceeded("Opus exceeds max_bytes")
  }
  let (_, next) = read_ogg_page(data[:], 0)
  let head = parse_opus_head(data[:])
  if head.channels > limits.max_channels {
    raise @spec.AudioError::LimitExceeded("Opus exceeds max_channels")
  }
  { head, data, offset: next, }
}

///|
pub impl @spec.AudioDecoder for OpusDecoder with fn format(self) {
  { sample_rate: 48000, channels: self.head.channels, }
}

///|
pub impl @spec.AudioDecoder for OpusDecoder with fn read_frames(
  self,
  _max_frames,
) {
  if self.offset >= self.data.length() {
    return []
  }
  raise @spec.AudioError::InvalidFormat(
    "Opus SILK/CELT/Hybrid frame synthesis not yet implemented",
  )
}

///|
pub impl @spec.AudioDecoder for OpusDecoder with fn seek_frame(
  self,
  frame_index,
) {
  if frame_index < 0L {
    raise @spec.AudioError::InvalidFormat("Negative seek frame")
  }
  let _ = self.offset
  raise @spec.AudioError::InvalidFormat(
    "Opus frame seeking not yet implemented",
  )
}
