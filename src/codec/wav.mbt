///|
struct WavHeader {
  audio_fmt : Int32
  channels : Int32
  sample_rate : Int32
  block_align : Int32
  bits_per_sample : Int32
  data_start : Int32
  data_len : Int64
}

///|
fn parse_wav_header(data : BytesView) -> WavHeader raise @spec.AudioError {
  match sniff_container(data) {
    @spec.ContainerKind::Wav => ()
    _ => raise @spec.AudioError::InvalidFormat("Not a RIFF/WAVE stream")
  }
  if data.length() < 44 {
    raise @spec.AudioError::InvalidFormat("WAV header too short")
  }
  let mut pos = 12
  let mut audio_fmt = 0
  let mut channels = 0
  let mut sample_rate = 0
  let mut block_align = 0
  let mut bits_per_sample = 0
  let mut data_start = -1
  let mut data_len = 0L
  let mut ds64_len = -1L
  while pos + 8 <= data.length() {
    let csize = read_u32_le(data, pos + 4)
    let p = pos + 8
    if bytes_match_ascii(data, pos, b"ds64") &&
      csize >= 24 &&
      p + 24 <= data.length() {
      ds64_len = read_u64_le(data, p + 8)
    } else if bytes_match_ascii(data, pos, b"fmt ") {
      if csize < 16 || p + 16 > data.length() {
        raise @spec.AudioError::InvalidFormat("Invalid fmt chunk")
      }
      audio_fmt = read_u16_le(data, p)
      channels = read_u16_le(data, p + 2)
      sample_rate = read_u32_le(data, p + 4)
      block_align = read_u16_le(data, p + 12)
      bits_per_sample = read_u16_le(data, p + 14)
      if audio_fmt == 0xFFFE && csize >= 40 && p + 40 <= data.length() {
        audio_fmt = read_u16_le(data, p + 24)
      }
    } else if bytes_match_ascii(data, pos, b"data") {
      data_start = p
      data_len = if csize == -1 && ds64_len >= 0L {
        ds64_len
      } else {
        csize.to_int64() & 0xFFFFFFFFL
      }
      break
    }
    if csize < 0 {
      break
    }
    pos = p + csize + (csize & 1)
  }
  if data_start < 0 || channels <= 0 || sample_rate <= 0 || bits_per_sample <= 0 {
    raise @spec.AudioError::InvalidFormat("Missing fmt or data chunk")
  }
  let avail = (data.length() - data_start).to_int64()
  {
    audio_fmt,
    channels,
    sample_rate,
    block_align,
    bits_per_sample,
    data_start,
    data_len: if data_len <= avail {
      data_len
    } else {
      avail
    },
  }
}

///|
fn check_wav_limits(
  hdr : WavHeader,
  data_bytes : Int64,
  limits : @spec.DecodeLimits,
) -> Unit raise @spec.AudioError {
  if data_bytes > limits.max_bytes {
    raise @spec.AudioError::LimitExceeded("WAV input exceeds max_bytes")
  }
  if hdr.channels > limits.max_channels {
    raise @spec.AudioError::LimitExceeded("WAV exceeds max_channels")
  }
  if hdr.sample_rate > limits.max_sample_rate {
    raise @spec.AudioError::LimitExceeded("WAV exceeds max_sample_rate")
  }
  let fb = (hdr.channels * (hdr.bits_per_sample / 8)).to_int64()
  if fb > 0L && hdr.audio_fmt != 0x11 && hdr.data_len / fb > limits.max_frames {
    raise @spec.AudioError::LimitExceeded("WAV exceeds max_frames")
  }
}

///|
fn decode_wav_samples(
  data : BytesView,
  hdr : WavHeader,
  start_byte : Int32,
  end_byte : Int32,
) -> Array[Double] raise @spec.AudioError {
  if hdr.audio_fmt == 0x11 {
    return decode_ima_adpcm(data, hdr)
  }
  let samples : Array[Double] = []
  let mut i = start_byte
  if hdr.audio_fmt == 1 {
    match hdr.bits_per_sample {
      8 =>
        while i < end_byte {
          samples.push((data[i].to_int() - 128).to_double() / 128.0)
          i += 1
        }
      16 =>
        while i + 1 < end_byte {
          let r = read_u16_le(data, i)
          let s = if (r & 0x8000) != 0 { r - 0x10000 } else { r }
          samples.push(s.to_double() / 32767.0)
          i += 2
        }
      24 =>
        while i + 2 < end_byte {
          let r = data[i].to_int() |
            (data[i + 1].to_int() << 8) |
            (data[i + 2].to_int() << 16)
          let s = if (r & 0x800000) != 0 { r - 0x1000000 } else { r }
          samples.push(s.to_double() / 8388607.0)
          i += 3
        }
      32 =>
        while i + 3 < end_byte {
          samples.push(read_u32_le(data, i).to_double() / 2147483647.0)
          i += 4
        }
      _ => raise @spec.AudioError::InvalidFormat("Unsupported PCM bit depth")
    }
  } else if hdr.audio_fmt == 3 {
    match hdr.bits_per_sample {
      32 =>
        while i + 3 < end_byte {
          samples.push(
            Float::reinterpret_from_int(read_u32_le(data, i)).to_double(),
          )
          i += 4
        }
      64 =>
        while i + 7 < end_byte {
          samples.push(read_u64_le(data, i).reinterpret_as_double())
          i += 8
        }
      _ => raise @spec.AudioError::InvalidFormat("Unsupported float bit depth")
    }
  } else {
    raise @spec.AudioError::InvalidFormat("Unsupported WAV audio format")
  }
  samples
}

///|
/// Decode any supported WAV stream (PCM8/16/24/32, IEEE Float32/64, IMA-ADPCM).
pub fn decode_wav(
  data : BytesView,
  limits~ : @spec.DecodeLimits = @spec.decode_limits,
) -> @spec.AudioBuffer raise @spec.AudioError {
  let hdr = parse_wav_header(data)
  check_wav_limits(hdr, data.length().to_int64(), limits)
  let end = hdr.data_start + hdr.data_len.to_int()
  let samples = decode_wav_samples(data, hdr, hdr.data_start, end)
  {
    format: { sample_rate: hdr.sample_rate, channels: hdr.channels, },
    samples,
  }
}

///|
fn write_wav(
  buf : @spec.AudioBuffer,
  fmt : Int32,
  bps : Int32,
  data_size : Int32,
  write_s : (Array[Byte], Double) -> Unit,
) -> Bytes {
  let sr = buf.format.sample_rate
  let ch = buf.format.channels
  let ba = ch * (bps / 8)
  let out : Array[Byte] = [b'R', b'I', b'F', b'F']
  push_u32_le(out, 36 + data_size)
  out.push(b'W')
  out.push(b'A')
  out.push(b'V')
  out.push(b'E')
  out.push(b'f')
  out.push(b'm')
  out.push(b't')
  out.push(b' ')
  push_u32_le(out, 16)
  push_u16_le(out, fmt)
  push_u16_le(out, ch)
  push_u32_le(out, sr)
  push_u32_le(out, sr * ba)
  push_u16_le(out, ba)
  push_u16_le(out, bps)
  out.push(b'd')
  out.push(b'a')
  out.push(b't')
  out.push(b'a')
  push_u32_le(out, data_size)
  for s in buf.samples {
    write_s(out, s)
  }
  Bytes::from_array(out)
}

///|
/// Encode `buf` as a 16-bit PCM RIFF/WAVE byte stream.
pub fn encode_wav_pcm16(buf : @spec.AudioBuffer) -> Bytes {
  write_wav(buf, 1, 16, buf.samples.length() * 2, fn(out, s) {
    push_u16_le(out, clamp_pcm16(s) & 0xFFFF)
  })
}

///|
/// Encode `buf` as a 24-bit PCM RIFF/WAVE byte stream.
pub fn encode_wav_pcm24(buf : @spec.AudioBuffer) -> Bytes {
  write_wav(buf, 1, 24, buf.samples.length() * 3, fn(out, s) {
    let q = clamp_pcm24(s)
    out.push((q & 0xFF).to_byte())
    out.push(((q >> 8) & 0xFF).to_byte())
    out.push(((q >> 16) & 0xFF).to_byte())
  })
}

///|
/// Encode `buf` as a 32-bit IEEE Float RIFF/WAVE byte stream.
pub fn encode_wav_f32(buf : @spec.AudioBuffer) -> Bytes {
  write_wav(buf, 3, 32, buf.samples.length() * 4, fn(out, s) {
    push_u32_le(out, Float::from_double(s).reinterpret_as_int())
  })
}

///|
/// Decode a 16-bit PCM RIFF/WAVE stream into an `AudioBuffer`.
pub fn decode_wav_pcm16(data : BytesView) -> Result[@spec.AudioBuffer, String] {
  try {
    let hdr = parse_wav_header(data)
    if hdr.audio_fmt != 1 || hdr.bits_per_sample != 16 {
      return Err("Only PCM16 WAV supported")
    }
    let end = hdr.data_start + hdr.data_len.to_int()
    let samples = decode_wav_samples(data, hdr, hdr.data_start, end)
    Ok({
      format: { sample_rate: hdr.sample_rate, channels: hdr.channels, },
      samples,
    })
  } catch {
    @spec.AudioError::InvalidFormat(msg) => Err(msg)
    @spec.AudioError::LimitExceeded(msg) => Err(msg)
    @spec.AudioError::DeviceFailure(msg) => Err(msg)
  }
}

///|
/// Streaming WAV decoder implementing `spec.AudioDecoder`.
pub struct WavDecoder {
  data : Bytes
  hdr : WavHeader
  mut cursor : Int32
  adpcm_cache : Array[Double]?
  mut adpcm_pos : Int32
}

///|
/// Open a streaming WAV decoder over `data`.
pub fn WavDecoder::new(
  data : Bytes,
  limits~ : @spec.DecodeLimits = @spec.decode_limits,
) -> WavDecoder raise @spec.AudioError {
  let hdr = parse_wav_header(data[:])
  check_wav_limits(hdr, data.length().to_int64(), limits)
  let adpcm_cache = if hdr.audio_fmt == 0x11 {
    Some(decode_ima_adpcm(data[:], hdr))
  } else {
    None
  }
  { data, hdr, cursor: hdr.data_start, adpcm_cache, adpcm_pos: 0, }
}

///|
pub impl @spec.AudioDecoder for WavDecoder with fn format(self) {
  { sample_rate: self.hdr.sample_rate, channels: self.hdr.channels, }
}

///|
pub impl @spec.AudioDecoder for WavDecoder with fn read_frames(self, max_frames) {
  if max_frames <= 0 {
    return []
  }
  match self.adpcm_cache {
    Some(cache) => {
      let end = (self.adpcm_pos + max_frames * self.hdr.channels).min(
        cache.length(),
      )
      let out : Array[Double] = []
      while self.adpcm_pos < end {
        out.push(cache[self.adpcm_pos])
        self.adpcm_pos += 1
      }
      out
    }
    None => {
      let fb = self.hdr.channels * (self.hdr.bits_per_sample / 8)
      let limit_end = self.hdr.data_start + self.hdr.data_len.to_int()
      let end = (self.cursor + max_frames * fb).min(limit_end)
      if self.cursor >= end {
        return []
      }
      let s = decode_wav_samples(self.data[:], self.hdr, self.cursor, end)
      self.cursor = end
      s
    }
  }
}

///|
pub impl @spec.AudioDecoder for WavDecoder with fn seek_frame(self, frame_index) {
  if frame_index < 0L {
    raise @spec.AudioError::InvalidFormat("Negative seek frame")
  }
  match self.adpcm_cache {
    Some(cache) =>
      self.adpcm_pos = (frame_index.to_int() * self.hdr.channels).min(
        cache.length(),
      )
    None => {
      let fb = (self.hdr.channels * (self.hdr.bits_per_sample / 8)).to_int64()
      let off = (frame_index * fb).min(self.hdr.data_len)
      self.cursor = self.hdr.data_start + off.to_int()
    }
  }
}
