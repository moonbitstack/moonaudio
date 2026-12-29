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
fn read_u32_be(b : BytesView, off : Int32) -> Int32 {
  (b[off].to_int() << 24) |
  (b[off + 1].to_int() << 16) |
  (b[off + 2].to_int() << 8) |
  b[off + 3].to_int()
}

///|
fn read_u64_le(b : BytesView, off : Int32) -> Int64 {
  let lo = read_u32_le(b, off).to_int64() & 0xFFFFFFFFL
  let hi = read_u32_le(b, off + 4).to_int64() & 0xFFFFFFFFL
  lo | (hi << 32)
}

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
fn bytes_match_ascii(b : BytesView, off : Int32, pat : Bytes) -> Bool {
  if off < 0 || off + pat.length() > b.length() {
    return false
  }
  for i = 0; i < pat.length(); i = i + 1 {
    if b[off + i] != pat[i] {
      return false
    }
  }
  true
}

///|
/// Identify the container kind from the first bytes of `data`.
pub fn sniff_container(data : BytesView) -> @spec.ContainerKind {
  if data.length() >= 12 &&
    bytes_match_ascii(data, 0, b"RIFF") &&
    bytes_match_ascii(data, 8, b"WAVE") {
    return @spec.ContainerKind::Wav
  }
  if data.length() >= 12 &&
    bytes_match_ascii(data, 0, b"RF64") &&
    bytes_match_ascii(data, 8, b"WAVE") {
    return @spec.ContainerKind::Wav
  }
  if data.length() >= 4 && bytes_match_ascii(data, 0, b"OggS") {
    if data.length() >= 36 {
      let nseg = data[26].to_int()
      let payload = 27 + nseg
      if bytes_match_ascii(data, payload, b"OpusHead") {
        return @spec.ContainerKind::Opus
      }
    }
    return @spec.ContainerKind::Ogg
  }
  if data.length() >= 4 && bytes_match_ascii(data, 0, b"fLaC") {
    return @spec.ContainerKind::Flac
  }
  if data.length() >= 3 && bytes_match_ascii(data, 0, b"ID3") {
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
fn empty_meta(kind : @spec.ContainerKind) -> @spec.AudioMetadata {
  {
    container: kind,
    sample_rate: 0,
    channels: 0,
    bits_per_sample: 0,
    total_frames: 0L,
  }
}

///|
/// Probe basic stream metadata without decoding audio payloads.
pub fn probe_metadata(data : BytesView) -> @spec.AudioMetadata {
  let kind = sniff_container(data)
  try {
    match kind {
      @spec.ContainerKind::Wav => {
        let hdr = parse_wav_header(data)
        let fb = (hdr.channels * (hdr.bits_per_sample / 8)).to_int64()
        let tf = if fb > 0L && hdr.audio_fmt != 0x11 {
          hdr.data_len / fb
        } else {
          0L
        }
        {
          container: if hdr.audio_fmt == 0x11 {
            @spec.ContainerKind::Adpcm
          } else {
            @spec.ContainerKind::Wav
          },
          sample_rate: hdr.sample_rate,
          channels: hdr.channels,
          bits_per_sample: hdr.bits_per_sample,
          total_frames: tf,
        }
      }
      @spec.ContainerKind::Flac => {
        let info = parse_streaminfo(data)
        {
          container: kind,
          sample_rate: info.sample_rate,
          channels: info.channels,
          bits_per_sample: info.bits_per_sample,
          total_frames: info.total_samples,
        }
      }
      @spec.ContainerKind::Opus => {
        let head = parse_opus_head(data)
        {
          container: kind,
          sample_rate: 48000,
          channels: head.channels,
          bits_per_sample: 0,
          total_frames: 0L,
        }
      }
      @spec.ContainerKind::Ogg => {
        let id = parse_vorbis_id(data)
        {
          container: kind,
          sample_rate: id.sample_rate,
          channels: id.channels,
          bits_per_sample: 0,
          total_frames: 0L,
        }
      }
      @spec.ContainerKind::Mp3 => {
        let info = parse_mp3_info(data)
        {
          container: kind,
          sample_rate: info.sample_rate,
          channels: info.channels,
          bits_per_sample: 0,
          total_frames: info.total_samples,
        }
      }
      _ => empty_meta(kind)
    }
  } catch {
    _ => empty_meta(kind)
  }
}
