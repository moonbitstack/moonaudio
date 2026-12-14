///|
fn approx_eq(a : Double, b : Double, tol : Double) -> Bool {
  let d = if a < b { b - a } else { a - b }
  d <= tol
}

///|
test "wav pcm16 encode decode roundtrip and container sniffing" {
  let samples = [0.0, 0.5, -0.5, 0.25, -0.25]
  let buf : @spec.AudioBuffer = {
    format: { sample_rate: 48000, channels: 1, },
    samples,
  }
  let raw = @moonaudio.encode_wav(buf)
  assert_eq(@moonaudio.sniff(raw), @spec.ContainerKind::Wav)
  match @moonaudio.decode_wav(raw) {
    Ok(dec) => {
      assert_eq(dec.format.sample_rate, 48000)
      assert_eq(dec.format.channels, 1)
      assert_eq(dec.samples.length(), 5)
      for i = 0; i < 5; i = i + 1 {
        assert_true(approx_eq(dec.samples[i], samples[i], 1.0e-4))
      }
    }
    Err(_) => assert_true(false)
  }
  assert_eq(@moonaudio.sniff(b"OggS"), @spec.ContainerKind::Ogg)
  assert_eq(@moonaudio.sniff(b"fLaC"), @spec.ContainerKind::Flac)
  assert_eq(@moonaudio.sniff(b"ID3"), @spec.ContainerKind::Mp3)
}

///|
test "3d spatialize matches python reference and mixer applies moondsp lowpass" {
  let (lg, rg) = @moonaudio.spatialize((0.0, 0.0, 0.0), (2.0, 0.0, 0.0))
  assert_true(approx_eq(lg, 0.0, 1.0e-6))
  assert_true(approx_eq(rg, 0.5, 1.0e-6))

  let mixer = @spatial.Mixer::new()
  mixer.add_effect(@spatial.GainEffect::new(0.5))
  mixer.add_effect(@spatial.LowpassEffect::new(0.25))
  let out = mixer.mix([[1.0, 1.0, 1.0, 1.0], [1.0, -1.0, 1.0, -1.0]])
  assert_eq(out.length(), 4)
  assert_true(out[0].abs() < 1.0)
}

///|
test "audio output ring buffer and null sink" {
  let ring = @moonaudio.new_ring_output(3)
  let written = @moonaudio.write_to_output(ring, [0.1, 0.2, 0.3, 0.4])
  assert_eq(written, 3)
  assert_eq(ring.buffer.length(), 3)

  let null_out = @out.NullOutput::new()
  assert_eq(@moonaudio.write_to_output(null_out, [0.1, 0.2]), 2)
  assert_eq(null_out.frames_written, 2)
}
