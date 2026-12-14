///|
pub fn encode_wav(buf : @spec.AudioBuffer) -> Bytes {
  @codec.encode_wav_pcm16(buf)
}

///|
pub fn decode_wav(data : BytesView) -> Result[@spec.AudioBuffer, String] {
  @codec.decode_wav_pcm16(data)
}

///|
pub fn sniff(data : BytesView) -> @spec.ContainerKind {
  @codec.sniff_container(data)
}

///|
pub fn spatialize(
  listener : (Double, Double, Double),
  source : (Double, Double, Double),
  ref_dist~ : Double = 1.0,
  max_dist~ : Double = 50.0,
) -> (Double, Double) {
  @spatial.spatialize_3d(listener, source, ref_dist~, max_dist~)
}

///|
pub fn write_to_output(
  sink : &@spec.AudioOutput,
  frames : ArrayView[Double],
) -> Int32 {
  sink.write_frames(frames)
}

///|
pub fn new_ring_output(capacity : Int32) -> @out.RingBufferOutput {
  @out.RingBufferOutput::new(capacity)
}
