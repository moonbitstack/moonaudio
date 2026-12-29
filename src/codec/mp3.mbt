///|
/// Metadata parsed from MPEG Layer III frame headers and Xing/LAME tags.
#derive(Eq, Debug)
pub(all) struct Mp3Info {
  /// Sample rate in Hz.
  sample_rate : Int32
  /// Channel count (1 or 2).
  channels : Int32
  /// Bitrate in kbps.
  bitrate_kbps : Int32
  /// Byte offset where the first audio frame begins (after ID3v2).
  audio_offset : Int32
  /// Total samples reported by Xing/Info header (0 if absent).
  total_samples : Int64
  /// Encoder delay samples from LAME gapless header.
  encoder_delay : Int32
  /// Encoder padding samples from LAME gapless header.
  encoder_padding : Int32
}

///|
/// Return the byte offset immediately after an ID3v2 tag, or `0` if none.
pub fn skip_id3v2(data : BytesView) -> Int32 {
  if data.length() >= 10 && bytes_match_ascii(data, 0, b"ID3") {
    let tag_len = ((data[6].to_int() & 0x7F) << 21) |
      ((data[7].to_int() & 0x7F) << 14) |
      ((data[8].to_int() & 0x7F) << 7) |
      (data[9].to_int() & 0x7F)
    let end = 10 + tag_len
    if end <= data.length() {
      return end
    }
  }
  0
}

///|
let mp3_br_v1_l3 : Array[Int32] = [
  0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0,
]

///|
let mp3_br_v2_l3 : Array[Int32] = [
  0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0,
]

///|
let mp3_sr_v1 : Array[Int32] = [44100, 48000, 32000, 0]

///|
let mp3_sr_v2 : Array[Int32] = [22050, 24000, 16000, 0]

///|
let mp3_sr_v25 : Array[Int32] = [11025, 12000, 8000, 0]

///|
/// Parse the first MPEG Layer III frame header and optional Xing/LAME tag.
pub fn parse_mp3_info(data : BytesView) -> Mp3Info raise @spec.AudioError {
  let mut off = skip_id3v2(data)
  while off + 4 <= data.length() {
    if data[off] == b'\xFF' && (data[off + 1].to_int() & 0xE0) == 0xE0 {
      let b1 = data[off + 1].to_int()
      let b2 = data[off + 2].to_int()
      let b3 = data[off + 3].to_int()
      let ver = (b1 >> 3) & 3
      let layer = (b1 >> 1) & 3
      let br_idx = (b2 >> 4) & 15
      let sr_idx = (b2 >> 2) & 3
      let mode = (b3 >> 6) & 3
      if ver != 1 && layer == 1 && br_idx > 0 && br_idx < 15 && sr_idx < 3 {
        let sr = match ver {
          3 => mp3_sr_v1[sr_idx]
          2 => mp3_sr_v2[sr_idx]
          _ => mp3_sr_v25[sr_idx]
        }
        let br = if ver == 3 {
          mp3_br_v1_l3[br_idx]
        } else {
          mp3_br_v2_l3[br_idx]
        }
        let ch = if mode == 3 { 1 } else { 2 }
        let spf = if ver == 3 { 1152L } else { 576L }
        let mut total_samples = 0L
        let mut encoder_delay = 0
        let mut encoder_padding = 0
        let side = if ver == 3 {
          if ch == 1 {
            17
          } else {
            32
          }
        } else if ch == 1 {
          9
        } else {
          17
        }
        let xoff = off + 4 + side
        if xoff + 12 <= data.length() &&
          (
            bytes_match_ascii(data, xoff, b"Xing") ||
            bytes_match_ascii(data, xoff, b"Info")
          ) {
          let flags = read_u32_be(data, xoff + 4)
          let mut p = xoff + 8
          if (flags & 1) != 0 && p + 4 <= data.length() {
            total_samples = read_u32_be(data, p).to_int64() * spf
            p += 4
          }
          if (flags & 2) != 0 {
            p += 4
          }
          if (flags & 4) != 0 {
            p += 100
          }
          if (flags & 8) != 0 {
            p += 4
          }
          if p + 24 <= data.length() && bytes_match_ascii(data, p, b"LAME") {
            let d0 = data[p + 21].to_int()
            let d1 = data[p + 22].to_int()
            let d2 = data[p + 23].to_int()
            encoder_delay = (d0 << 4) | (d1 >> 4)
            encoder_padding = ((d1 & 0x0F) << 8) | d2
          }
        }
        return {
          sample_rate: sr,
          channels: ch,
          bitrate_kbps: br,
          audio_offset: off,
          total_samples,
          encoder_delay,
          encoder_padding,
        }
      }
    }
    off += 1
  }
  raise @spec.AudioError::InvalidFormat("No valid MPEG Layer III frame found")
}

///|
/// Streaming MP3 header/frame decoder handle.
///
/// ID3v2 skipping, frame header sync, and Xing/LAME gapless metadata parsing
/// are implemented; full Layer III Huffman/IMDCT synthesis is not yet complete.
pub struct Mp3Decoder {
  info : Mp3Info
  data : Bytes
  offset : Int32
}

///|
/// Open an `Mp3Decoder` over `data`.
pub fn Mp3Decoder::new(
  data : Bytes,
  limits~ : @spec.DecodeLimits = @spec.decode_limits,
) -> Mp3Decoder raise @spec.AudioError {
  if data.length().to_int64() > limits.max_bytes {
    raise @spec.AudioError::LimitExceeded("MP3 exceeds max_bytes")
  }
  let info = parse_mp3_info(data[:])
  if info.channels > limits.max_channels ||
    info.sample_rate > limits.max_sample_rate {
    raise @spec.AudioError::LimitExceeded("MP3 exceeds format limits")
  }
  { info, data, offset: info.audio_offset, }
}

///|
pub impl @spec.AudioDecoder for Mp3Decoder with fn format(self) {
  { sample_rate: self.info.sample_rate, channels: self.info.channels, }
}

///|
pub impl @spec.AudioDecoder for Mp3Decoder with fn read_frames(
  self,
  _max_frames,
) {
  if self.offset >= self.data.length() {
    return []
  }
  raise @spec.AudioError::InvalidFormat(
    "MP3 Layer III Huffman/IMDCT synthesis not yet implemented",
  )
}

///|
pub impl @spec.AudioDecoder for Mp3Decoder with fn seek_frame(self, frame_index) {
  if frame_index < 0L {
    raise @spec.AudioError::InvalidFormat("Negative seek frame")
  }
  let _ = self.offset
  raise @spec.AudioError::InvalidFormat("MP3 frame seeking not yet implemented")
}
