///|
fn main {
  let raw = @moonaudio.encode_wav({
    format: { sample_rate: 48000, channels: 1, },
    samples: [0.0, 0.5, -0.5, 0.25],
  })
  let (lg, rg) = @moonaudio.spatialize((0.0, 0.0, 0.0), (2.0, 0.0, 0.0))
  let mixer = @spatial.Mixer::new()
  mixer.add_effect(@spatial.LowpassEffect::new(0.25))
  let mixed = mixer.mix([[0.5, -0.5, 0.5, -0.5]])
  println(
    "wav_bytes=" +
    raw.length().to_string() +
    " spatial=(" +
    lg.to_string() +
    "," +
    rg.to_string() +
    ") mixed0=" +
    mixed[0].to_string(),
  )
}
