import io
import math
import struct
import wave


def main() -> None:
    samples = [0.0, 0.5, -0.5, 0.25, -0.25]
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(48000)
        pcm = b"".join(struct.pack("<h", int(round(s * 32767))) for s in samples)
        wf.writeframes(pcm)
    raw = buf.getvalue()
    assert raw[:4] == b"RIFF" and raw[8:12] == b"WAVE"
    with wave.open(io.BytesIO(raw), "rb") as wf:
        frames = wf.readframes(len(samples))
        decoded = [v[0] / 32767.0 for v in struct.iter_unpack("<h", frames)]
    print("WAV roundtrip decoded:", [round(x, 4) for x in decoded])

    # Equal-power pan at pan=+1.0 (full right) and distance=2.0 (ref=1.0, max=10.0)
    dist = 2.0
    atten = 1.0 / max(1.0, dist)
    pan = 1.0  # in [-1, 1] -> angle = (pan + 1) * pi / 4 = pi/2 -> L=0, R=1
    angle = (pan + 1.0) * math.pi / 4.0
    lg = atten * math.cos(angle)
    rg = atten * math.sin(angle)
    print(f"3D spatial (x=2, ref=1): L={lg:.6f} R={rg:.6f}")
    assert abs(lg) < 1e-6 and abs(rg - 0.5) < 1e-6
    print("verify_audio_ref OK")


if __name__ == "__main__":
    main()
