name = "moonbitstack/moonaudio"

version = "0.3.0"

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
  "moonbitstack/moondsp@0.1.7",
  "moonbitstack/moonmath@0.6.0",
  "moonbitstack/moonnum@0.7.0",
  "moonbitstack/moonsync@0.4.0",
  "moonbitstack/moonknob@0.5.0",
  "moonbitstack/moonward@0.5.0",
}
