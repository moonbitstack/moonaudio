///|
fn push_u16_le(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn push_u32_le(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn read_u16_le(b : BytesView, off : Int32) -> Int32 {
  b[off].to_int() | (b[off + 1].to_int() << 8)
}

///|
fn read_u32_le(b : BytesView, off : Int32) -> Int32 {
  b[off].to_int() |
  (b[off + 1].to_int() << 8) |
  (b[off + 2].to_int() << 16) |
  (b[off + 3].to_int() << 24)
}

///|
fn clamp_pcm(v : Double) -> Int32 {
  let scaled = (v * 32767.0).round().to_int()
  if scaled < -32768 {
    -32768
  } else if scaled > 32767 {
    32767
  } else {
    scaled
  }
}

///|
/// Identify the container kind from the first bytes of `data`.
pub fn sniff_container(data : BytesView) -> @spec.ContainerKind {
  if data.length() >= 12 &&
    data[0] == b'R' &&
    data[1] == b'I' &&
    data[2] == b'F' &&
    data[3] == b'F' &&
    data[8] == b'W' &&
    data[9] == b'A' &&
    data[10] == b'V' &&
    data[11] == b'E' {
    return @spec.ContainerKind::Wav
  }
  if data.length() >= 4 &&
    data[0] == b'O' &&
    data[1] == b'g' &&
    data[2] == b'g' &&
    data[3] == b'S' {
    return @spec.ContainerKind::Ogg
  }
  if data.length() >= 4 &&
    data[0] == b'f' &&
    data[1] == b'L' &&
    data[2] == b'a' &&
    data[3] == b'C' {
    return @spec.ContainerKind::Flac
  }
  if data.length() >= 3 && data[0] == b'I' && data[1] == b'D' && data[2] == b'3' {
    return @spec.ContainerKind::Mp3
  }
  if data.length() >= 2 &&
    data[0] == b'\xFF' &&
    (data[1].to_int() & 0xE0) == 0xE0 {
    return @spec.ContainerKind::Mp3
  }
  @spec.ContainerKind::Unknown
}

///|
/// Encode `buf` as a 16-bit PCM RIFF/WAVE byte stream.
pub fn encode_wav_pcm16(buf : @spec.AudioBuffer) -> Bytes {
  let sr = buf.format.sample_rate
  let ch = buf.format.channels
  let data_size = buf.samples.length() * 2
  let out : Array[Byte] = []
  // RIFF header
  out.push(b'R')
  out.push(b'I')
  out.push(b'F')
  out.push(b'F')
  push_u32_le(out, 36 + data_size)
  out.push(b'W')
  out.push(b'A')
  out.push(b'V')
  out.push(b'E')
  // fmt chunk
  out.push(b'f')
  out.push(b'm')
  out.push(b't')
  out.push(b' ')
  push_u32_le(out, 16)
  push_u16_le(out, 1) // PCM
  push_u16_le(out, ch)
  push_u32_le(out, sr)
  push_u32_le(out, sr * ch * 2)
  push_u16_le(out, ch * 2)
  push_u16_le(out, 16)
  // data chunk
  out.push(b'd')
  out.push(b'a')
  out.push(b't')
  out.push(b'a')
  push_u32_le(out, data_size)
  for s in buf.samples {
    let q = clamp_pcm(s)
    push_u16_le(out, q & 0xFFFF)
  }
  Bytes::from_array(out)
}

///|
/// Decode a 16-bit PCM RIFF/WAVE stream into an `AudioBuffer`.
///
/// Returns `Err` when `data` is not RIFF/WAVE, is truncated, or uses a format
/// other than 16-bit linear PCM.
pub fn decode_wav_pcm16(data : BytesView) -> Result[@spec.AudioBuffer, String] {
  match sniff_container(data) {
    @spec.ContainerKind::Wav => ()
    _ => return Err("Not a RIFF/WAVE stream")
  }
  if data.length() < 44 {
    return Err("WAV header too short")
  }
  let mut pos = 12
  let mut channels = 0
  let mut sample_rate = 0
  let mut bits_per_sample = 0
  let mut data_start = -1
  let mut data_len = 0

  while pos + 8 <= data.length() {
    let cid0 = data[pos]
    let cid1 = data[pos + 1]
    let cid2 = data[pos + 2]
    let cid3 = data[pos + 3]
    let csize = read_u32_le(data, pos + 4)
    let payload = pos + 8
    if cid0 == b'f' && cid1 == b'm' && cid2 == b't' && cid3 == b' ' {
      if csize < 16 || payload + 16 > data.length() {
        return Err("Invalid fmt chunk")
      }
      let audio_fmt = read_u16_le(data, payload)
      if audio_fmt != 1 {
        return Err("Only PCM16 WAV supported")
      }
      channels = read_u16_le(data, payload + 2)
      sample_rate = read_u32_le(data, payload + 4)
      bits_per_sample = read_u16_le(data, payload + 14)
      if bits_per_sample != 16 {
        return Err("Expected 16-bit PCM")
      }
    } else if cid0 == b'd' && cid1 == b'a' && cid2 == b't' && cid3 == b'a' {
      data_start = payload
      data_len = csize
      break
    }
    pos = payload + csize + (csize & 1)
  }

  if data_start < 0 || channels <= 0 || sample_rate <= 0 {
    return Err("Missing fmt or data chunk")
  }
  let end = if data_start + data_len <= data.length() {
    data_start + data_len
  } else {
    data.length()
  }
  let samples : Array[Double] = []
  let mut i = data_start
  while i + 1 < end {
    let raw = read_u16_le(data, i)
    let signed = if (raw & 0x8000) != 0 { raw - 0x10000 } else { raw }
    samples.push(signed.to_double() / 32767.0)
    i += 2
  }
  Ok({ format: { sample_rate, channels, }, samples, })
}
