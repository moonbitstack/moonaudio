// Browser glue: call into the library with primitive arguments and return
// JSON or CSV text so the page never has to know MoonBit's data types.

///|
fn round4(v : Double) -> Double {
  (v * 10000.0).round() / 10000.0
}

///|
fn csv_of(values : Array[Double]) -> String {
  let sb = StringBuilder()
  let mut first = true
  for v in values {
    if !first {
      sb.write_string(",")
    }
    first = false
    sb.write_string(round4(v).to_string())
  }
  sb.to_string()
}

///|
/// Encode a short mono PCM16 WAV, sniff it, decode it back and report both.
///
/// Sample values are passed in thousandths (`milli_* / 1000.0`).
#export_name("demo_wav")
pub fn demo_wav(
  sample_rate : Int32,
  milli_a : Int32,
  milli_b : Int32,
  milli_c : Int32,
  milli_d : Int32,
  milli_e : Int32,
) -> String {
  let samples : Array[Double] = [
    milli_a.to_double() / 1000.0,
    milli_b.to_double() / 1000.0,
    milli_c.to_double() / 1000.0,
    milli_d.to_double() / 1000.0,
    milli_e.to_double() / 1000.0,
  ]
  let buf : @spec.AudioBuffer = {
    format: { sample_rate, channels: 1, },
    samples,
  }
  let raw = @moonaudio.encode_wav(buf)
  let kind : @spec.ContainerKind = @moonaudio.sniff(raw)
  let kind_name = match kind {
    @spec.ContainerKind::Wav => "Wav"
    @spec.ContainerKind::Ogg => "Ogg"
    @spec.ContainerKind::Opus => "Opus"
    @spec.ContainerKind::Mp3 => "Mp3"
    @spec.ContainerKind::Flac => "Flac"
    @spec.ContainerKind::Adpcm => "Adpcm"
    @spec.ContainerKind::Unknown => "Unknown"
  }
  let mut decoded_text = ""
  let mut decoded_rate = -1
  let mut decoded_channels = -1
  match @moonaudio.decode_wav(raw) {
    Ok(dec) => {
      decoded_text = csv_of(dec.samples)
      decoded_rate = dec.format.sample_rate
      decoded_channels = dec.format.channels
    }
    Err(e) => decoded_text = "error: " + e
  }
  let json : Json = {
    "bytes": Json::number(raw.length().to_double()),
    "kind": kind_name,
    "sample_rate": Json::number(decoded_rate.to_double()),
    "channels": Json::number(decoded_channels.to_double()),
    "decoded": decoded_text,
  }
  json.stringify()
}

///|
/// Feed a small magic prefix to `sniff_container` and name the result.
#export_name("demo_sniff")
pub fn demo_sniff(kind : String) -> String {
  let bytes : Array[Byte] = []
  if kind == "wav" {
    bytes.push(b'R')
    bytes.push(b'I')
    bytes.push(b'F')
    bytes.push(b'F')
    bytes.push(0)
    bytes.push(0)
    bytes.push(0)
    bytes.push(0)
    bytes.push(b'W')
    bytes.push(b'A')
    bytes.push(b'V')
    bytes.push(b'E')
  } else if kind == "ogg" {
    bytes.push(b'O')
    bytes.push(b'g')
    bytes.push(b'g')
    bytes.push(b'S')
  } else if kind == "mp3" {
    bytes.push(b'I')
    bytes.push(b'D')
    bytes.push(b'3')
    bytes.push(4)
  } else if kind == "flac" {
    bytes.push(b'f')
    bytes.push(b'L')
    bytes.push(b'a')
    bytes.push(b'C')
  } else {
    bytes.push(b'?')
    bytes.push(b'?')
  }
  let data = Bytes::from_array(bytes)
  match @moonaudio.sniff(data) {
    @spec.ContainerKind::Wav => "Wav"
    @spec.ContainerKind::Ogg => "Ogg"
    @spec.ContainerKind::Opus => "Opus"
    @spec.ContainerKind::Mp3 => "Mp3"
    @spec.ContainerKind::Flac => "Flac"
    @spec.ContainerKind::Adpcm => "Adpcm"
    @spec.ContainerKind::Unknown => "Unknown"
  }
}

///|
/// Equal-power 3D gains for a source at `(x, y, z)` heard from the origin.
#export_name("demo_spatial")
pub fn demo_spatial(
  x : Double,
  y : Double,
  z : Double,
  ref_dist : Double,
  max_dist : Double,
) -> String {
  let (lg, rg) = @moonaudio.spatialize(
    (0.0, 0.0, 0.0),
    (x, y, z),
    ref_dist~,
    max_dist~,
  )
  let json : Json = { "lg": Json::number(lg), "rg": Json::number(rg) }
  json.stringify()
}

///|
/// Run a five-partial harmonic voice through Mixer (GainEffect + LowpassEffect)
/// and fold the resulting mono stream into stereo with the gains from
/// `spatialize_3d`.
#export_name("demo_render")
pub fn demo_render(
  freq : Double,
  gain : Double,
  cutoff : Double,
  src_x : Double,
  src_z : Double,
  frames : Int32,
) -> String {
  let harmonics : Array[Double] = [0.55, 0.24, 0.14, 0.09, 0.06]
  let voices : Array[Array[Double]] = []
  let sr = 48000.0
  let two_pi = 2.0 * 3.141592653589793
  let mut h = 0
  while h < harmonics.length() {
    let partial : Array[Double] = []
    let k = (h + 1).to_double()
    let mut i = 0
    while i < frames {
      let t = i.to_double() / sr
      partial.push(harmonics[h] * @math.sin(k * two_pi * freq * t + k * 0.35))
      i += 1
    }
    voices.push(partial)
    h += 1
  }
  let mixer = @spatial.Mixer::new()
  mixer.add_effect(@spatial.GainEffect::new(gain))
  mixer.add_effect(@spatial.LowpassEffect::new(cutoff))
  let mono = mixer.mix(voices)
  let (lg, rg) = @moonaudio.spatialize((0.0, 0.0, 0.0), (src_x, 0.0, src_z))
  let left : Array[Double] = []
  let right : Array[Double] = []
  for s in mono {
    left.push(s * lg)
    right.push(s * rg)
  }
  let json : Json = {
    "lg": Json::number(lg),
    "rg": Json::number(rg),
    "frames": Json::number(mono.length().to_double()),
    "left": csv_of(left),
    "right": csv_of(right),
  }
  json.stringify()
}

///|
/// Exercise the output sinks: bounded ring, lock-free SPSC and null counter.
#export_name("demo_sink")
pub fn demo_sink(capacity : Int32, frames : Int32) -> String {
  let vals : Array[Double] = []
  let mut i = 0
  while i < frames {
    vals.push(0.1 + i.to_double() * 0.05)
    i += 1
  }
  let ring = @moonaudio.new_ring_output(capacity)
  let ring_written = @moonaudio.write_to_output(ring, vals[:])
  let spsc = @out.SpscAudioOutput::new(capacity~)
  let spsc_written = @moonaudio.write_to_output(spsc, vals[:])
  let spsc_buffered = spsc.buffered()
  let spsc_capacity = spsc.capacity()
  let first_two = spsc.read_frames(2)
  let read_text = csv_of(first_two)
  @moonsync.Closable::close_sync(spsc)
  let after_close = @moonaudio.write_to_output(spsc, vals[:])
  let null_out = @out.NullOutput::new()
  let null_written = @moonaudio.write_to_output(null_out, vals[:])
  let json : Json = {
    "ring_written": Json::number(ring_written.to_double()),
    "ring_buffered": Json::number(ring.buffer.length().to_double()),
    "spsc_written": Json::number(spsc_written.to_double()),
    "spsc_buffered": Json::number(spsc_buffered.to_double()),
    "spsc_capacity": Json::number(spsc_capacity.to_double()),
    "spsc_read": read_text,
    "after_close": Json::number(after_close.to_double()),
    "null_written": Json::number(null_written.to_double()),
  }
  json.stringify()
}
