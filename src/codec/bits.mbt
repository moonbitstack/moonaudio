///|
priv struct BitReader {
  data : BytesView
  mut byte_pos : Int32
  mut bit_pos : Int32
}

///|
fn BitReader::read_bit(self : BitReader) -> Int32? {
  if self.byte_pos >= self.data.length() {
    return None
  }
  let bit = (self.data[self.byte_pos].to_int() >> (7 - self.bit_pos)) & 1
  self.bit_pos += 1
  if self.bit_pos == 8 {
    self.bit_pos = 0
    self.byte_pos += 1
  }
  Some(bit)
}

///|
fn BitReader::read_u32(self : BitReader, n : Int32) -> Int32? {
  let mut val = 0
  for _i = 0; _i < n; _i = _i + 1 {
    match self.read_bit() {
      Some(b) => val = (val << 1) | b
      None => return None
    }
  }
  Some(val)
}

///|
fn BitReader::read_i32(self : BitReader, n : Int32) -> Int32? {
  if n <= 0 {
    return Some(0)
  }
  match self.read_u32(n) {
    Some(raw) =>
      if n >= 32 {
        Some(raw)
      } else if (raw & (1 << (n - 1))) != 0 {
        Some(raw - (1 << n))
      } else {
        Some(raw)
      }
    None => None
  }
}

///|
fn BitReader::align_byte(self : BitReader) -> Unit {
  if self.bit_pos != 0 {
    self.bit_pos = 0
    self.byte_pos += 1
  }
}

///|
fn need_u32(br : BitReader, n : Int32) -> Int32 raise @spec.AudioError {
  match br.read_u32(n) {
    Some(v) => v
    None => raise @spec.AudioError::InvalidFormat("Unexpected EOF in FLAC")
  }
}

///|
fn need_i32(br : BitReader, n : Int32) -> Int32 raise @spec.AudioError {
  match br.read_i32(n) {
    Some(v) => v
    None => raise @spec.AudioError::InvalidFormat("Unexpected EOF in FLAC")
  }
}

///|
fn read_utf8_num(br : BitReader) -> Int64? {
  let first = match br.read_u32(8) {
    Some(v) => v
    None => return None
  }
  if (first & 0x80) == 0 {
    return Some(first.to_int64())
  }
  let mut mask = 0x40
  let mut extra = 0
  while (first & mask) != 0 && mask > 0 {
    extra += 1
    mask = mask >> 1
  }
  let mut val = (first & (mask - 1)).to_int64()
  for _i = 0; _i < extra; _i = _i + 1 {
    match br.read_u32(8) {
      Some(b) => val = (val << 6) | (b & 0x3F).to_int64()
      None => return None
    }
  }
  Some(val)
}

///|
fn flac_crc8(data : BytesView, start : Int32, end : Int32) -> Int32 {
  let mut crc = 0
  for i = start; i < end; i = i + 1 {
    crc = crc ^ data[i].to_int()
    for _b = 0; _b < 8; _b = _b + 1 {
      crc = if (crc & 0x80) != 0 {
        ((crc << 1) ^ 0x07) & 0xFF
      } else {
        (crc << 1) & 0xFF
      }
    }
  }
  crc
}

///|
fn flac_crc16(data : BytesView, start : Int32, end : Int32) -> Int32 {
  let mut crc = 0
  for i = start; i < end; i = i + 1 {
    crc = crc ^ (data[i].to_int() << 8)
    for _b = 0; _b < 8; _b = _b + 1 {
      crc = if (crc & 0x8000) != 0 {
        ((crc << 1) ^ 0x8005) & 0xFFFF
      } else {
        (crc << 1) & 0xFFFF
      }
    }
  }
  crc
}
