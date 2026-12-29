///|
/// Resource limits enforced during container decoding.
#derive(Eq, Debug)
pub(all) struct DecodeLimits {
  /// Maximum input bytes accepted for one decode call.
  max_bytes : Int64
  /// Maximum decoded sample frames accepted (guards against decompression bombs).
  max_frames : Int64
  /// Maximum channel count allowed.
  max_channels : Int32
  /// Maximum sample rate in Hz allowed.
  max_sample_rate : Int32
}

///|
/// Conservative default decoding limits (256 MiB, ~1 hour stereo at 48 kHz).
pub let decode_limits : DecodeLimits = {
  max_bytes: 268_435_456L,
  max_frames: 172_800_000L,
  max_channels: 8,
  max_sample_rate: 192_000,
}

///|
/// Resolve a `DecodeLimits` configuration via `moonknob`.
#callsite(autofill(loc))
pub fn DecodeLimits::resolve(
  base~ : DecodeLimits = decode_limits,
  max_bytes? : Int64,
  max_frames? : Int64,
  max_channels? : Int32,
  max_sample_rate? : Int32,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  clash~ : @moonknob.OnClash[DecodeLimits] = @moonknob.OnClash::Ignore,
  loc~ : SourceLoc,
) -> DecodeLimits {
  let merge = @moonknob.Merge::new(wins)
  let merged : DecodeLimits = {
    max_bytes: merge.pick("max_bytes", base.max_bytes, max_bytes),
    max_frames: merge.pick("max_frames", base.max_frames, max_frames),
    max_channels: merge.pick("max_channels", base.max_channels, max_channels),
    max_sample_rate: merge.pick(
      "max_sample_rate",
      base.max_sample_rate,
      max_sample_rate,
    ),
  }
  merge.settle(clash, base, merged, "DecodeLimits::resolve", loc~)
}

///|
/// Audio engine configuration controlling mixer format and ring sizing.
#derive(Eq, Debug)
pub(all) struct EngineConfig {
  /// Output sample rate in Hz.
  sample_rate : Int32
  /// Output channel count.
  channels : Int32
  /// Processing block size in sample frames.
  block_size : Int32
  /// Maximum concurrent voices in the voice pool.
  max_voices : Int32
}

///|
/// Default engine preset (48 kHz stereo, 256-frame block, 64 voices).
pub let engine_config : EngineConfig = {
  sample_rate: 48_000,
  channels: 2,
  block_size: 256,
  max_voices: 64,
}

///|
/// Resolve an `EngineConfig` via `moonknob`.
#callsite(autofill(loc))
pub fn EngineConfig::resolve(
  base~ : EngineConfig = engine_config,
  sample_rate? : Int32,
  channels? : Int32,
  block_size? : Int32,
  max_voices? : Int32,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  clash~ : @moonknob.OnClash[EngineConfig] = @moonknob.OnClash::Ignore,
  loc~ : SourceLoc,
) -> EngineConfig {
  let merge = @moonknob.Merge::new(wins)
  let merged : EngineConfig = {
    sample_rate: merge.pick("sample_rate", base.sample_rate, sample_rate),
    channels: merge.pick("channels", base.channels, channels),
    block_size: merge.pick("block_size", base.block_size, block_size),
    max_voices: merge.pick("max_voices", base.max_voices, max_voices),
  }
  merge.settle(clash, base, merged, "EngineConfig::resolve", loc~)
}
