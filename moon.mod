name = "moonbitstack/moonaudio"

version = "0.4.0"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonaudio"

license = "Apache-2.0"

keywords = [
  "audio",
  "wav",
  "pcm16",
  "ogg",
  "mp3",
  "flac",
  "codec",
  "sniff",
  "mixer",
  "effect",
  "gain",
  "lowpass",
  "biquad",
  "spatial",
  "3d",
  "binaural",
  "equal-power",
  "panning",
  "ring-buffer",
  "spsc",
  "moonsync",
  "kira",
  "rodio",
  "miniaudio",
]

description = "MoonBit moonaudio library."

source = "src"

import {
  "moonbitstack/moondsp@0.3.0",
  "moonbitstack/moonmath@0.6.2",
  "moonbitstack/moonnum@0.7.1",
  "moonbitstack/moonsync@0.4.1",
  "moonbitstack/moonknob@0.5.1",
  "moonbitstack/moonward@0.5.1",
}
