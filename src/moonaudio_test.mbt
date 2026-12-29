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
test "wav pcm24 f32 streaming decoder and decode limits" {
  let samples = [0.0, 0.5, -0.5, 0.25, -0.25, 0.1]
  let buf : @spec.AudioBuffer = {
    format: { sample_rate: 48000, channels: 2, },
    samples,
  }
  let raw24 = @codec.encode_wav_pcm24(buf)
  let dec24 = @codec.decode_wav(raw24[:])
  assert_eq(dec24.samples.length(), 6)
  for i = 0; i < 6; i = i + 1 {
    assert_true(approx_eq(dec24.samples[i], samples[i], 1.0e-6))
  }
  let rawf = @codec.encode_wav_f32(buf)
  let decf = @codec.decode_wav(rawf[:])
  for i = 0; i < 6; i = i + 1 {
    assert_true(approx_eq(decf.samples[i], samples[i], 1.0e-6))
  }
  let stream = @codec.WavDecoder::new(rawf)
  let p1 = @spec.AudioDecoder::read_frames(stream, 2)
  assert_eq(p1.length(), 4)
  @spec.AudioDecoder::seek_frame(stream, 1L)
  let p2 = @spec.AudioDecoder::read_frames(stream, 1)
  assert_eq(p2.length(), 2)
  assert_true(approx_eq(p2[0], samples[2], 1.0e-6))

  let tight = @spec.DecodeLimits::resolve(max_frames=1L)
  let mut hit_limit = false
  try {
    let _ = @codec.decode_wav(rawf[:], limits=tight)
  } catch {
    @spec.AudioError::LimitExceeded(_) => hit_limit = true
    _ => ()
  }
  assert_true(hit_limit)
}

///|
test "flac encode decode roundtrip and streaming seek" {
  let samples = [0.0, 0.5, -0.5, 0.25, -0.25, 0.75, -0.75, 0.1]
  let buf : @spec.AudioBuffer = {
    format: { sample_rate: 44100, channels: 2, },
    samples,
  }
  let encoded = @moonaudio.encode_flac(buf)
  assert_eq(@moonaudio.sniff(encoded[:]), @spec.ContainerKind::Flac)
  let meta = @moonaudio.probe(encoded[:])
  assert_eq(meta.sample_rate, 44100)
  assert_eq(meta.channels, 2)
  assert_eq(meta.total_frames, 4L)
  let decoded = @moonaudio.decode_flac(encoded[:])
  assert_eq(decoded.format.sample_rate, 44100)
  assert_eq(decoded.samples.length(), 8)
  for i = 0; i < 8; i = i + 1 {
    assert_true(approx_eq(decoded.samples[i], samples[i], 1.0e-4))
  }
  let fd = @codec.FlacDecoder::new(encoded[:])
  @spec.AudioDecoder::seek_frame(fd, 2L)
  let tail = @spec.AudioDecoder::read_frames(fd, 2)
  assert_eq(tail.length(), 4)
  assert_true(approx_eq(tail[0], samples[4], 1.0e-4))
}

///|
test "opus toc parsing and mp3 header parsing" {
  let toc = @codec.parse_opus_toc(0xFC) // CELT fullband 20ms mono
  assert_eq(toc.mode, @codec.OpusMode::Celt)
  assert_eq(toc.bandwidth_hz, 20000)
  assert_eq(toc.frame_us, 20000)
  // Minimal MPEG-1 Layer III 44.1 kHz 128 kbps stereo frame header
  let mp3 : Bytes = [0xFF, 0xFB, 0x90, 0x00, 0x00, 0x00]
  let info = @codec.parse_mp3_info(mp3[:])
  assert_eq(info.sample_rate, 44100)
  assert_eq(info.channels, 2)
  assert_eq(info.bitrate_kbps, 128)
}

///|
test "clock zero drift 1000 beats and stem crossfade" {
  let clk = @moonaudio.new_clock(sample_rate=48000, bpm=120.0, beats_per_bar=4)
  for k = 0L; k < 1000L; k = k + 1L {
    assert_eq(clk.frame_of_beat(k), k * 24000L)
  }
  clk.advance(100)
  assert_eq(clk.next_quantized_frame(@clock.Quantize::Beat), 24000L)
  assert_eq(clk.next_quantized_frame(@clock.Quantize::Bar), 96000L)

  let stems = @clock.StemGroup::new(["explore", "combat"], fade_frames=1000L)
  let at = stems.switch_to(1, clk, quantize=@clock.Quantize::Bar)
  assert_eq(at, 96000L)
  assert_true(approx_eq(stems.gain_at(0, 96000L), 1.0, 1.0e-6))
  assert_true(approx_eq(stems.gain_at(1, 96000L), 0.0, 1.0e-6))
  let mid_l = stems.gain_at(0, 96500L)
  let mid_r = stems.gain_at(1, 96500L)
  assert_true(approx_eq(mid_l * mid_l + mid_r * mid_r, 1.0, 1.0e-6))
  stems.commit(97000L)
  assert_true(
    approx_eq(stems.gain_at(1, 98000L), 0.0, 1.0e-6) == false ||
    stems.active_index == 1,
  )
}

///|
test "fx eq convolver impulse compressor sidechain and limiter" {
  let eq = @fx.ParametricEq::new([
    { shape: @fx.EqShape::Peaking, norm_freq: 0.1, q: 1.0, gain_db: 0.0, },
  ])
  let sig = [0.2, 0.4, -0.3, 0.1, 0.5, -0.2, 0.0, 0.3]
  let eq_out = @spec.EffectNode::process(eq, sig)
  for i = 0; i < sig.length(); i = i + 1 {
    assert_true(approx_eq(eq_out[i], sig[i], 1.0e-9))
  }
  let conv = @fx.ConvolverEffect::new([1.0], mix=1.0)
  let conv_out = @spec.EffectNode::process(conv, sig)
  for i = 0; i < sig.length(); i = i + 1 {
    assert_true(approx_eq(conv_out[i], sig[i], 1.0e-9))
  }
  let comp = @fx.CompressorEffect::new(
    threshold_db=-12.0,
    ratio=4.0,
    attack_s=0.001,
    release_s=0.05,
  )
  assert_true(comp.gain_reduction_db(-6.0) < 0.0)
  assert_true(approx_eq(comp.gain_reduction_db(-24.0), 0.0, 1.0e-9))

  let lim = @moonaudio.new_limiter(ceiling=0.5)
  let loud = [0.1, 2.0, -3.5, 0.9, -0.8]
  let limited = @spec.EffectNode::process(lim, loud)
  for s in limited {
    assert_true(s.abs() <= 0.5 + 1.0e-12)
  }
}

///|
test "3d spatialize hrtf doppler occlusion and mixer dag cycle rejection" {
  let (lg, rg) = @moonaudio.spatialize((0.0, 0.0, 0.0), (2.0, 0.0, 0.0))
  assert_true(approx_eq(lg, 0.0, 1.0e-6))
  assert_true(approx_eq(rg, 0.5, 1.0e-6))

  let hrtf = @spatial.HrtfPanner::new(sample_rate=48000.0)
  assert_true(hrtf.itd_samples(1.5707963267948966) > 20.0)
  assert_true(approx_eq(hrtf.itd_samples(0.0), 0.0, 1.0e-6))

  let listener : @spatial.Listener = {
    position: (0.0, 0.0, 0.0),
    velocity: (0.0, 0.0, 0.0),
  }
  let approaching : @spatial.Emitter = {
    position: (10.0, 0.0, 0.0),
    velocity: (-30.0, 0.0, 0.0),
    ref_dist: 1.0,
    max_dist: 50.0,
    occlusion: 0.8,
  }
  let sp = @spatial.spatialize_emitter(listener, approaching)
  assert_true(sp.pitch > 1.0)
  assert_true(sp.occlusion.cutoff_norm < 0.2)

  let mixer = @moonaudio.new_mixer()
  let master = mixer.add_bus("master")
  let bgm = mixer.add_bus("bgm")
  mixer.connect_send(bgm, master)
  let mut caught = false
  mixer.connect_send(master, bgm) catch {
    @spec.AudioError::InvalidFormat(_) => caught = true
    _ => ()
  }
  assert_true(caught)

  mixer.add_effect(@spatial.GainEffect::new(0.5))
  mixer.add_effect(@spatial.LowpassEffect::new(0.25))
  let out = mixer.mix([[1.0, 1.0, 1.0, 1.0], [1.0, -1.0, 1.0, -1.0]])
  assert_eq(out.length(), 4)
  assert_true(out[0].abs() < 1.0)
}

///|
test "output sinks offline renderer command ring and device" {
  let ring = @moonaudio.new_ring_output(3)
  let written = @moonaudio.write_to_output(ring, [0.1, 0.2, 0.3, 0.4])
  assert_eq(written, 3)
  assert_eq(ring.buffer.length(), 3)

  let null_out = @out.NullOutput::new()
  assert_eq(@moonaudio.write_to_output(null_out, [0.1, 0.2]), 2)
  assert_eq(null_out.frames_written, 2)

  let off = @moonaudio.new_offline()
  assert_eq(@moonaudio.write_to_output(off, [0.25, -0.25]), 2)
  assert_eq(off.to_buffer().samples.length(), 2)

  let cmds = @out.CommandRing::new(capacity=4)
  assert_true(cmds.push(@out.AudioCmd::PlayVoice(1, 0.8)))
  assert_eq(cmds.len(), 1)
  assert_eq(cmds.drain(4).length(), 1)

  let dev = @out.DeviceOutput::new(backend=@out.BackendKind::Offline)
  assert_true(dev.is_open())
  assert_eq(@moonaudio.write_to_output(dev, [0.1, 0.2]), 2)
  assert_eq(dev.pull_callback(2).length(), 2)
  @moonsync.Closable::close_sync(dev)
  assert_true(!dev.is_open())
}
