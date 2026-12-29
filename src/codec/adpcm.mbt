///|
fn clamp_pcm16(v : Double) -> Int32 {
  let s = (v * 32767.0).round().to_int()
  if s < -32768 {
    -32768
  } else if s > 32767 {
    32767
  } else {
    s
  }
}

///|
fn clamp_pcm24(v : Double) -> Int32 {
  let s = (v * 8388607.0).round().to_int()
  if s < -8388608 {
    -8388608
  } else if s > 8388607 {
    8388607
  } else {
    s
  }
}

///|
let ima_steps : Array[Int32] = [
  7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50,
  55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279,
  307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282,
  1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871,
  5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818,
  18500, 20350, 22385, 24623, 27086, 29794, 32767,
]

///|
let ima_idx_adj : Array[Int32] = [
  -1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8,
]

///|
fn ima_nibble(nib : Int32, pred : Int32, idx : Int32) -> (Int32, Int32) {
  let step = ima_steps[idx]
  let mut diff = step >> 3
  if (nib & 1) != 0 {
    diff += step >> 2
  }
  if (nib & 2) != 0 {
    diff += step >> 1
  }
  if (nib & 4) != 0 {
    diff += step
  }
  let np = if (nib & 8) != 0 { pred - diff } else { pred + diff }
  let cp = if np > 32767 { 32767 } else if np < -32768 { -32768 } else { np }
  let ni = idx + ima_idx_adj[nib & 15]
  (cp, if ni < 0 { 0 } else if ni > 88 { 88 } else { ni })
}

///|
fn decode_ima_adpcm(data : BytesView, hdr : WavHeader) -> Array[Double] {
  let out : Array[Double] = []
  let ch = hdr.channels
  let ba = if hdr.block_align > 0 { hdr.block_align } else { 256 * ch }
  let end = hdr.data_start + hdr.data_len.to_int()
  let mut off = hdr.data_start
  while off + ch * 4 <= end {
    let bend = if off + ba <= end { off + ba } else { end }
    let pred : Array[Int32] = []
    let idx : Array[Int32] = []
    for c = 0; c < ch; c = c + 1 {
      let raw = read_u16_le(data, off + c * 4)
      pred.push(if (raw & 0x8000) != 0 { raw - 0x10000 } else { raw })
      let i0 = data[off + c * 4 + 2].to_int()
      idx.push(if i0 > 88 { 88 } else { i0 })
    }
    for c = 0; c < ch; c = c + 1 {
      out.push(pred[c].to_double() / 32767.0)
    }
    let mut p = off + ch * 4
    while p + ch * 4 <= bend {
      let chs : Array[Array[Double]] = []
      for c = 0; c < ch; c = c + 1 {
        let arr : Array[Double] = []
        for k = 0; k < 4; k = k + 1 {
          let b = data[p + c * 4 + k].to_int()
          let (p1, i1) = ima_nibble(b & 0x0F, pred[c], idx[c])
          pred[c] = p1
          idx[c] = i1
          arr.push(p1.to_double() / 32767.0)
          let (p2, i2) = ima_nibble((b >> 4) & 0x0F, pred[c], idx[c])
          pred[c] = p2
          idx[c] = i2
          arr.push(p2.to_double() / 32767.0)
        }
        chs.push(arr)
      }
      for s = 0; s < 8; s = s + 1 {
        for c = 0; c < ch; c = c + 1 {
          out.push(chs[c][s])
        }
      }
      p += ch * 4
    }
    off += ba
  }
  out
}
