///|
test "SpscAudioOutput ring parity backpressure and Closable" {
  let spsc = @out.SpscAudioOutput::new(capacity=4)
  let rb = @out.RingBufferOutput::new(4)
  let samples : Array[Double] = [0.1, 0.2, 0.3, 0.4, 0.5]
  let n1 = @spec.AudioOutput::write_frames(spsc, samples[:])
  let n2 = @spec.AudioOutput::write_frames(rb, samples[:])
  assert_eq(n1, 4)
  assert_eq(n1, n2)
  assert_eq(spsc.buffered(), 4)
  assert_eq(spsc.capacity(), 4)
  let got = spsc.read_frames(2)
  assert_eq(got, [0.1, 0.2])
  let n3 = @spec.AudioOutput::write_frames(spsc, [0.5, 0.6][:])
  assert_eq(n3, 2)
  assert_eq(spsc.read_frames(4), [0.3, 0.4, 0.5, 0.6])
  @moonsync.Closable::close_sync(spsc)
  assert_eq(@spec.AudioOutput::write_frames(spsc, [0.7][:]), 0)
}
