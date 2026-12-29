///|
/// Parsed Ogg page header and payload slice (RFC 3533).
#derive(Eq, Debug)
pub(all) struct OggPage {
  /// Header type flags (0x01 continued, 0x02 BOS, 0x04 EOS).
  flags : Int32
  /// Absolute granule position.
  granule : Int64
  /// Logical bitstream serial number.
  serial : Int32
  /// Page sequence number.
  sequence : Int32
  /// Payload bytes concatenated across all segments.
  payload : Bytes
}

///|
/// Parsed Vorbis I identification header.
#derive(Eq, Debug)
pub(all) struct VorbisInfo {
  /// Stream version (must be 0).
  version : Int32
  /// Channel count.
  channels : Int32
  /// Sample rate in Hz.
  sample_rate : Int32
  /// Nominal bitrate in bits/sec.
  bitrate_nominal : Int32
  /// Short block size.
  blocksize_0 : Int32
  /// Long block size.
  blocksize_1 : Int32
}

///|
/// Compute the RFC 3533 Ogg CRC-32 (polynomial 0x04C11DB7, non-reflected).
pub fn ogg_crc32(data : BytesView) -> Int32 {
  let mut crc = 0
  for i = 0; i < data.length(); i = i + 1 {
    crc = crc ^ (data[i].to_int() << 24)
    for _b = 0; _b < 8; _b = _b + 1 {
      crc = if (crc & 0x80000000) != 0 {
        (crc << 1) ^ 0x04C11DB7
      } else {
        crc << 1
      }
    }
  }
  crc
}

///|
/// Read one Ogg page starting at `offset`; returns `(page, next_offset)`.
pub fn read_ogg_page(
  data : BytesView,
  offset : Int32,
) -> (OggPage, Int32) raise @spec.AudioError {
  if offset + 27 > data.length() || !bytes_match_ascii(data, offset, b"OggS") {
    raise @spec.AudioError::InvalidFormat("Missing OggS capture pattern")
  }
  let flags = data[offset + 5].to_int()
  let granule = read_u64_le(data, offset + 6)
  let serial = read_u32_le(data, offset + 14)
  let sequence = read_u32_le(data, offset + 18)
  let nseg = data[offset + 26].to_int()
  let body_start = offset + 27 + nseg
  if body_start > data.length() {
    raise @spec.AudioError::InvalidFormat("Truncated Ogg segment table")
  }
  let mut body_len = 0
  for i = 0; i < nseg; i = i + 1 {
    body_len += data[offset + 27 + i].to_int()
  }
  let next = body_start + body_len
  if next > data.length() {
    raise @spec.AudioError::InvalidFormat("Truncated Ogg page body")
  }
  let payload : Array[Byte] = []
  for i = body_start; i < next; i = i + 1 {
    payload.push(data[i])
  }
  (
    { flags, granule, serial, sequence, payload: Bytes::from_array(payload), },
    next,
  )
}

///|
/// Parse the Vorbis I identification header from the first Ogg page.
pub fn parse_vorbis_id(data : BytesView) -> VorbisInfo raise @spec.AudioError {
  let (page, _) = read_ogg_page(data, 0)
  let p = page.payload[:]
  if p.length() < 30 || p[0] != 1 || !bytes_match_ascii(p, 1, b"vorbis") {
    raise @spec.AudioError::InvalidFormat("Not a Vorbis I id header")
  }
  let version = read_u32_le(p, 7)
  let channels = p[11].to_int()
  let sample_rate = read_u32_le(p, 12)
  let bitrate_nominal = read_u32_le(p, 20)
  let bs = p[28].to_int()
  let blocksize_0 = 1 << (bs & 0x0F)
  let blocksize_1 = 1 << ((bs >> 4) & 0x0F)
  if version != 0 || channels <= 0 || sample_rate <= 0 {
    raise @spec.AudioError::InvalidFormat("Invalid Vorbis I parameters")
  }
  { version, channels, sample_rate, bitrate_nominal, blocksize_0, blocksize_1, }
}

///|
/// Streaming Ogg Vorbis demuxer/decoder handle.
///
/// Header parsing and Ogg page demuxing are implemented; full Floor1/Residue
/// IMDCT audio synthesis is not yet implemented and raises `InvalidFormat`.
pub struct VorbisDecoder {
  info : VorbisInfo
  data : Bytes
  offset : Int32
}

///|
/// Open a `VorbisDecoder` over `data` and validate its identification header.
pub fn VorbisDecoder::new(
  data : Bytes,
  limits~ : @spec.DecodeLimits = @spec.decode_limits,
) -> VorbisDecoder raise @spec.AudioError {
  if data.length().to_int64() > limits.max_bytes {
    raise @spec.AudioError::LimitExceeded("Vorbis exceeds max_bytes")
  }
  let (_, next) = read_ogg_page(data[:], 0)
  let info = parse_vorbis_id(data[:])
  if info.channels > limits.max_channels ||
    info.sample_rate > limits.max_sample_rate {
    raise @spec.AudioError::LimitExceeded("Vorbis exceeds format limits")
  }
  { info, data, offset: next, }
}

///|
pub impl @spec.AudioDecoder for VorbisDecoder with fn format(self) {
  { sample_rate: self.info.sample_rate, channels: self.info.channels, }
}

///|
pub impl @spec.AudioDecoder for VorbisDecoder with fn read_frames(
  self,
  _max_frames,
) {
  if self.offset >= self.data.length() {
    return []
  }
  raise @spec.AudioError::InvalidFormat(
    "Vorbis Floor1/Residue IMDCT decoding not yet implemented",
  )
}

///|
pub impl @spec.AudioDecoder for VorbisDecoder with fn seek_frame(
  self,
  frame_index,
) {
  if frame_index < 0L {
    raise @spec.AudioError::InvalidFormat("Negative seek frame")
  }
  let _ = self.offset
  raise @spec.AudioError::InvalidFormat(
    "Vorbis frame seeking not yet implemented",
  )
}
