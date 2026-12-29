///|
priv struct FlacInfo {
  sample_rate : Int32
  channels : Int32
  bits_per_sample : Int32
  total_samples : Int64
  audio_offset : Int32
}

///|
fn parse_streaminfo(data : BytesView) -> FlacInfo raise @spec.AudioError {
  if data.length() < 42 || !bytes_match_ascii(data, 0, b"fLaC") {
    raise @spec.AudioError::InvalidFormat("Not a FLAC stream")
  }
  let mut pos = 4
  let mut info : FlacInfo? = None
  while pos + 4 <= data.length() {
    let hdr = data[pos].to_int()
    let is_last = (hdr & 0x80) != 0
    let btype = hdr & 0x7F
    let len = (data[pos + 1].to_int() << 16) |
      (data[pos + 2].to_int() << 8) |
      data[pos + 3].to_int()
    let p = pos + 4
    if p + len > data.length() {
      raise @spec.AudioError::InvalidFormat("Truncated FLAC metadata")
    }
    if btype == 0 && len >= 34 {
      let sr = (data[p + 10].to_int() << 12) |
        (data[p + 11].to_int() << 4) |
        (data[p + 12].to_int() >> 4)
      let ch = ((data[p + 12].to_int() >> 1) & 0x07) + 1
      let bps = (
          ((data[p + 12].to_int() & 1) << 4) | (data[p + 13].to_int() >> 4)
        ) +
        1
      let hi = (data[p + 13].to_int() & 0x0F).to_int64()
      let lo = read_u32_be(data, p + 14).to_int64() & 0xFFFFFFFFL
      info = Some({
        sample_rate: sr,
        channels: ch,
        bits_per_sample: bps,
        total_samples: (hi << 32) | lo,
        audio_offset: 0,
      })
    }
    pos = p + len
    if is_last {
      break
    }
  }
  match info {
    Some(fi) => { ..fi, audio_offset: pos, }
    None => raise @spec.AudioError::InvalidFormat("Missing FLAC STREAMINFO")
  }
}

///|
fn read_rice(
  br : BitReader,
  block_size : Int32,
  pred_order : Int32,
  out : Array[Int32],
) -> Unit raise @spec.AudioError {
  let rmode = need_u32(br, 2)
  if rmode > 1 {
    raise @spec.AudioError::InvalidFormat("Reserved residual mode")
  }
  let pbits = if rmode == 0 { 4 } else { 5 }
  let esc = if rmode == 0 { 15 } else { 31 }
  let nparts = 1 << need_u32(br, 4)
  let psize = block_size / nparts
  for p = 0; p < nparts; p = p + 1 {
    let k = need_u32(br, pbits)
    let cnt = if p == 0 { psize - pred_order } else { psize }
    if k == esc {
      let rbits = need_u32(br, 5)
      for _i = 0; _i < cnt; _i = _i + 1 {
        out.push(need_i32(br, rbits))
      }
    } else {
      for _i = 0; _i < cnt; _i = _i + 1 {
        let mut q = 0
        while need_u32(br, 1) == 0 {
          q += 1
        }
        let r = if k > 0 { need_u32(br, k) } else { 0 }
        let f = (q << k) | r
        out.push(if (f & 1) != 0 { -((f >> 1) + 1) } else { f >> 1 })
      }
    }
  }
}

///|
fn decode_subframe(
  br : BitReader,
  block_size : Int32,
  bps : Int32,
) -> Array[Int32] raise @spec.AudioError {
  if need_u32(br, 1) != 0 {
    raise @spec.AudioError::InvalidFormat("Bad subframe pad bit")
  }
  let stype = need_u32(br, 6)
  let mut wasted = 0
  if need_u32(br, 1) == 1 {
    wasted = 1
    while need_u32(br, 1) == 0 {
      wasted += 1
    }
  }
  let ebps = bps - wasted
  let s : Array[Int32] = []
  if stype == 0 {
    let v = need_i32(br, ebps)
    for _i = 0; _i < block_size; _i = _i + 1 {
      s.push(v)
    }
  } else if stype == 1 {
    for _i = 0; _i < block_size; _i = _i + 1 {
      s.push(need_i32(br, ebps))
    }
  } else if stype >= 8 && stype <= 12 {
    let ord = stype - 8
    for _i = 0; _i < ord; _i = _i + 1 {
      s.push(need_i32(br, ebps))
    }
    let res : Array[Int32] = []
    read_rice(br, block_size, ord, res)
    for i = 0; i < res.length(); i = i + 1 {
      let n = s.length()
      let p = match ord {
        0 => 0
        1 => s[n - 1]
        2 => 2 * s[n - 1] - s[n - 2]
        3 => 3 * s[n - 1] - 3 * s[n - 2] + s[n - 3]
        _ => 4 * s[n - 1] - 6 * s[n - 2] + 4 * s[n - 3] - s[n - 4]
      }
      s.push(p + res[i])
    }
  } else if stype >= 32 {
    let ord = stype - 31
    for _i = 0; _i < ord; _i = _i + 1 {
      s.push(need_i32(br, ebps))
    }
    let prec = need_u32(br, 4) + 1
    let shift = need_i32(br, 5)
    let c : Array[Int32] = []
    for _i = 0; _i < ord; _i = _i + 1 {
      c.push(need_i32(br, prec))
    }
    let res : Array[Int32] = []
    read_rice(br, block_size, ord, res)
    for i = 0; i < res.length(); i = i + 1 {
      let n = s.length()
      let mut acc = 0L
      for j = 0; j < ord; j = j + 1 {
        acc += c[j].to_int64() * s[n - 1 - j].to_int64()
      }
      s.push((acc >> shift).to_int() + res[i])
    }
  } else {
    raise @spec.AudioError::InvalidFormat("Reserved FLAC subframe type")
  }
  if wasted > 0 {
    for i = 0; i < s.length(); i = i + 1 {
      s[i] = s[i] << wasted
    }
  }
  s
}

///|
/// Decode a pure MoonBit RFC 9639 FLAC stream into an `AudioBuffer`.
pub fn decode_flac(
  data : BytesView,
  limits~ : @spec.DecodeLimits = @spec.decode_limits,
) -> @spec.AudioBuffer raise @spec.AudioError {
  let info = parse_streaminfo(data)
  if data.length().to_int64() > limits.max_bytes {
    raise @spec.AudioError::LimitExceeded("FLAC exceeds max_bytes")
  }
  if info.channels > limits.max_channels ||
    info.sample_rate > limits.max_sample_rate {
    raise @spec.AudioError::LimitExceeded("FLAC exceeds format limits")
  }
  if info.total_samples > limits.max_frames {
    raise @spec.AudioError::LimitExceeded("FLAC exceeds max_frames")
  }
  let br : BitReader = { data, byte_pos: info.audio_offset, bit_pos: 0, }
  let out : Array[Double] = []
  let scale = ((1 << (info.bits_per_sample - 1)) - 1).to_double()
  let mut decoded = 0L
  while br.byte_pos + 6 <= data.length() {
    let fstart = br.byte_pos
    let sync = match br.read_u32(14) {
      Some(v) => v
      None => break
    }
    if sync != 0x3FFE {
      raise @spec.AudioError::InvalidFormat("Bad FLAC sync")
    }
    let _ = need_u32(br, 2)
    let bs_code = need_u32(br, 4)
    let _ = need_u32(br, 4)
    let ch_assign = need_u32(br, 4)
    let _ = need_u32(br, 4)
    let _ = read_utf8_num(br)
    let bs = match bs_code {
      1 => 192
      2 => 576
      3 => 1152
      4 => 2304
      5 => 4608
      6 => need_u32(br, 8) + 1
      7 => need_u32(br, 16) + 1
      n => if n >= 8 { 256 << (n - 8) } else { 0 }
    }
    let hcrc = need_u32(br, 8)
    if flac_crc8(data, fstart, br.byte_pos - 1) != hcrc {
      raise @spec.AudioError::InvalidFormat("FLAC CRC-8 mismatch")
    }
    let ch_cnt = if ch_assign < 8 { ch_assign + 1 } else { 2 }
    let sfs : Array[Array[Int32]] = []
    for c = 0; c < ch_cnt; c = c + 1 {
      let sbps = if (ch_assign == 8 && c == 1) ||
        (ch_assign == 9 && c == 0) ||
        (ch_assign == 10 && c == 1) {
        info.bits_per_sample + 1
      } else {
        info.bits_per_sample
      }
      sfs.push(decode_subframe(br, bs, sbps))
    }
    br.align_byte()
    let got16 = need_u32(br, 16)
    if got16 != flac_crc16(data, fstart, br.byte_pos - 2) {
      raise @spec.AudioError::InvalidFormat("FLAC CRC-16 mismatch")
    }
    if ch_assign == 8 {
      for i = 0; i < bs; i = i + 1 {
        sfs[1][i] = sfs[0][i] - sfs[1][i]
      }
    } else if ch_assign == 9 {
      for i = 0; i < bs; i = i + 1 {
        sfs[0][i] = sfs[0][i] + sfs[1][i]
      }
    } else if ch_assign == 10 {
      for i = 0; i < bs; i = i + 1 {
        let mid = (sfs[0][i] << 1) | (sfs[1][i] & 1)
        let side = sfs[1][i]
        sfs[0][i] = (mid + side) >> 1
        sfs[1][i] = (mid - side) >> 1
      }
    }
    decoded += bs.to_int64()
    if decoded > limits.max_frames {
      raise @spec.AudioError::LimitExceeded("FLAC exceeds max_frames")
    }
    for i = 0; i < bs; i = i + 1 {
      for c = 0; c < ch_cnt; c = c + 1 {
        out.push(sfs[c][i].to_double() / scale)
      }
    }
  }
  {
    format: { sample_rate: info.sample_rate, channels: info.channels, },
    samples: out,
  }
}

///|
/// Encode `buf` as a lossless RFC 9639 16-bit FLAC stream using verbatim subframes.
pub fn encode_flac(buf : @spec.AudioBuffer) -> Bytes {
  let ch = buf.format.channels
  let sr = buf.format.sample_rate
  let tf = buf.samples.length() / ch
  let bs = if tf > 0 && tf <= 4096 { tf } else { 1024 }
  let out : Array[Byte] = [b'f', b'L', b'a', b'C', 0x80, 0, 0, 34]
  out.push(((bs >> 8) & 0xFF).to_byte())
  out.push((bs & 0xFF).to_byte())
  out.push(((bs >> 8) & 0xFF).to_byte())
  out.push((bs & 0xFF).to_byte())
  for _i = 0; _i < 6; _i = _i + 1 {
    out.push(0)
  }
  out.push(((sr >> 12) & 0xFF).to_byte())
  out.push(((sr >> 4) & 0xFF).to_byte())
  out.push((((sr & 0x0F) << 4) | (((ch - 1) & 0x07) << 1)).to_byte())
  out.push(0xF0) // 16-bit PCM
  out.push(((tf >> 24) & 0xFF).to_byte())
  out.push(((tf >> 16) & 0xFF).to_byte())
  out.push(((tf >> 8) & 0xFF).to_byte())
  out.push((tf & 0xFF).to_byte())
  for _i = 0; _i < 16; _i = _i + 1 {
    out.push(0)
  }
  let mut pos = 0
  let mut fno = 0
  while pos < tf {
    let n = (tf - pos).min(bs)
    let fstart = out.length()
    out.push(0xFF)
    out.push(0xF8)
    out.push(0x70)
    out.push((((ch - 1) & 0x07) << 4).to_byte())
    out.push((fno & 0x7F).to_byte())
    out.push((((n - 1) >> 8) & 0xFF).to_byte())
    out.push(((n - 1) & 0xFF).to_byte())
    out.push(
      flac_crc8(Bytes::from_array(out)[:], fstart, out.length()).to_byte(),
    )
    for c = 0; c < ch; c = c + 1 {
      out.push(0x02) // VERBATIM subframe
      for i = 0; i < n; i = i + 1 {
        let q = clamp_pcm16(buf.samples[(pos + i) * ch + c]) & 0xFFFF
        out.push(((q >> 8) & 0xFF).to_byte())
        out.push((q & 0xFF).to_byte())
      }
    }
    let c16 = flac_crc16(Bytes::from_array(out)[:], fstart, out.length())
    out.push(((c16 >> 8) & 0xFF).to_byte())
    out.push((c16 & 0xFF).to_byte())
    pos += n
    fno += 1
  }
  Bytes::from_array(out)
}

///|
/// Streaming FLAC decoder implementing `spec.AudioDecoder`.
pub struct FlacDecoder {
  buf : @spec.AudioBuffer
  mut pos : Int32
}

///|
/// Open a streaming FLAC decoder over `data`.
pub fn FlacDecoder::new(
  data : BytesView,
  limits~ : @spec.DecodeLimits = @spec.decode_limits,
) -> FlacDecoder raise @spec.AudioError {
  { buf: decode_flac(data, limits~), pos: 0, }
}

///|
pub impl @spec.AudioDecoder for FlacDecoder with fn format(self) {
  self.buf.format
}

///|
pub impl @spec.AudioDecoder for FlacDecoder with fn read_frames(
  self,
  max_frames,
) {
  if max_frames <= 0 {
    return []
  }
  let end = (self.pos + max_frames * self.buf.format.channels).min(
    self.buf.samples.length(),
  )
  let out : Array[Double] = []
  while self.pos < end {
    out.push(self.buf.samples[self.pos])
    self.pos += 1
  }
  out
}

///|
pub impl @spec.AudioDecoder for FlacDecoder with fn seek_frame(
  self,
  frame_index,
) {
  if frame_index < 0L {
    raise @spec.AudioError::InvalidFormat("Negative seek frame")
  }
  self.pos = (frame_index.to_int() * self.buf.format.channels).min(
    self.buf.samples.length(),
  )
}
