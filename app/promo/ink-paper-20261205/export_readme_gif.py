"""Export the complete silent film as a compact, looping repository preview.

Uses Pillow and a local FFmpeg binary; no network or backend access.
Run from app/: python promo/ink-paper-20261205/export_readme_gif.py
"""
import argparse
import io
import json
import pathlib
import struct
import subprocess

from PIL import Image

APP = pathlib.Path(__file__).resolve().parents[2]
FILM = pathlib.Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("--ffmpeg", type=pathlib.Path, default=APP / "promo/node_modules/@remotion/compositor-win32-x64-msvc/ffmpeg.exe")
parser.add_argument("--width", type=int, default=800)
parser.add_argument("--fps", type=int, default=8)
args = parser.parse_args()
destination = APP / "promo/media"
destination.mkdir(parents=True, exist_ok=True)
source = FILM / "out/uniserve-product-silent.mp4"
palette = Image.open(FILM / "out/qa/final-contact-sheet.jpg").convert("RGB").quantize(colors=128)
process = subprocess.Popen([str(args.ffmpeg), "-v", "error", "-i", str(source), "-r", str(args.fps), "-frames:v", str(56 * args.fps), "-c:v", "png", "-f", "image2pipe", "-"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)


def read_exact(count):
    parts = bytearray()
    while len(parts) < count:
        chunk = process.stdout.read(count - len(parts))
        if not chunk:
            raise EOFError("Incomplete PNG stream")
        parts.extend(chunk)
    return bytes(parts)


frames = []
while True:
    signature = process.stdout.read(8)
    if not signature:
        break
    if signature != b"\x89PNG\r\n\x1a\n":
        raise ValueError("Unexpected FFmpeg PNG signature")
    data = bytearray(signature)
    while True:
        header = read_exact(8)
        length = struct.unpack(">I", header[:4])[0]
        data.extend(header)
        data.extend(read_exact(length + 4))
        if header[4:] == b"IEND":
            break
    frame = Image.open(io.BytesIO(data)).convert("RGB")
    frame = frame.resize((args.width, round(args.width * 9 / 16)), Image.Resampling.LANCZOS)
    frames.append(frame.quantize(palette=palette, dither=Image.Dither.NONE))
    if len(frames) % 80 == 0:
        print(f"Converted {len(frames)} frames", flush=True)
errors = process.stderr.read().decode(errors="replace")
if process.wait() != 0:
    raise RuntimeError(errors)
assert len(frames) == 56 * args.fps, len(frames)
# GIF durations are 10ms units: alternate 120/130ms at 8fps, preserving 56s.
durations = [round((i + 1) * 100 / args.fps) * 10 - round(i * 100 / args.fps) * 10 for i in range(len(frames))]
output = destination / "uniserve-product.gif"
frames[0].save(output, save_all=True, append_images=frames[1:], duration=durations, loop=0, optimize=True, disposal=1)
with Image.open(output) as gif:
    total = 0
    for i in range(gif.n_frames):
        gif.seek(i)
        total += gif.info["duration"]
    assert total == 56_000, total
    assert gif.info.get("loop") == 0
    result = {"file": str(output.relative_to(APP)), "width": gif.width, "height": gif.height, "frames": gif.n_frames, "duration_ms": total, "loop": 0, "sample_fps": args.fps, "bytes": output.stat().st_size}
(destination / "gif-info.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
print(json.dumps(result), flush=True)
