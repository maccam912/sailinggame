"""Bake linear PBR detail maps for the boat. Requires NumPy and FFmpeg on PATH."""
from pathlib import Path
import struct
import subprocess
import zlib

import numpy as np

DEST = Path(__file__).resolve().parents[1] / "assets/textures"
SIZE = 512


def albedo_luma(name):
    raw = subprocess.check_output([
        "ffmpeg", "-loglevel", "error", "-i", str(DEST / name),
        "-vf", f"scale={SIZE}:{SIZE}:flags=lanczos", "-f", "rawvideo", "-pix_fmt", "gray", "-"
    ])
    return np.frombuffer(raw, dtype=np.uint8).reshape(SIZE, SIZE).astype(float) / 255


def write_linear_png(name, channels):
    height, width, count = channels.shape
    assert count == 3
    rgb = np.clip(channels * 255 + 0.5, 0, 255).astype(np.uint8)
    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload))
    raw = b"".join(b"\0" + row.tobytes() for row in rgb)
    data = b"\x89PNG\r\n\x1a\n"
    data += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    (DEST / (name + ".png")).write_bytes(data)


def normal_from_height(height, x_gain, y_gain):
    # Scanlines run down, while tangent-space +Y points up the UV island.
    dx = 0.5 * x_gain * (np.roll(height, -1, 1) - np.roll(height, 1, 1))
    dy = 0.5 * y_gain * (np.roll(height, -1, 0) - np.roll(height, 1, 0))
    norm = np.sqrt(1.0 + dx*dx + dy*dy)
    return np.stack((-dx/norm, dy/norm, 1.0/norm), axis=-1) * 0.5 + 0.5


def orm(ambient, roughness):
    return np.stack((ambient, roughness, np.zeros_like(roughness)), axis=-1)


def main():
    timber = albedo_luma("teak.webp")
    seam = np.clip((0.27 - timber) * 7.0, 0, 1)
    height = timber * 0.37 - seam * 0.7
    write_linear_png("teak_normal", normal_from_height(height, 3.8, 2.1))
    write_linear_png("teak_orm", orm(1.0 - seam*0.23,
        np.clip(0.41 + (0.52-timber)*0.34 + seam*0.22, 0.31, 0.84)))

    y, x = np.mgrid[:SIZE, :SIZE] / SIZE
    # A fine molded diamond tread, with a shallow channel between raised lozenges.
    a = np.abs(np.sin(np.pi * 10 * (x+y)))
    b = np.abs(np.sin(np.pi * 10 * (x-y)))
    emboss = np.clip(np.minimum(a, b)*2.2, 0.0, 1.0)
    emboss = emboss**2 * (3-2*emboss)
    write_linear_png("tread_normal", normal_from_height(emboss, 1.45, 1.45))
    write_linear_png("tread_orm", orm(0.9 + 0.1*emboss, 0.74-0.16*emboss))

    cloth = albedo_luma("sailcloth.webp")
    low, high = np.percentile(cloth,[4,96])
    fiber = np.clip((cloth-low)/max(0.04,high-low), 0, 1)
    detail = normal_from_height(fiber, 1.05, 0.85)
    detail[:,:,2] = 0.78 + 0.19*(1-fiber)
    write_linear_png("sail_surface", detail)


if __name__ == "__main__":
    main()
