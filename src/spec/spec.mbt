///|
#derive(Eq, Debug)
pub(all) enum ContainerKind {
  Wav
  Ogg
  Mp3
  Flac
  Unknown
}

///|
#derive(Eq, Debug)
pub(all) struct AudioFormat {
  sample_rate : Int32
  channels : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct AudioBuffer {
  format : AudioFormat
  samples : Array[Double]
}

///|
pub(open) trait EffectNode {
  fn process(Self, Array[Double]) -> Array[Double]
}

///|
pub(open) trait AudioOutput {
  fn write_frames(Self, ArrayView[Double]) -> Int32
}
