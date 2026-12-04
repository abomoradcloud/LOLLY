"""Build the PWA icons around the supplied 32×32 idle sprite."""
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]


def sprite_pixels(path):
    data = path.read_bytes()
    if struct.unpack_from('>2I5B', data, 16) != (32, 32, 8, 6, 0, 0, 0):
        raise ValueError('Expected a 32×32, 8-bit, non-interlaced RGBA PNG.')
    position, chunks = 8, []
    while position + 12 <= len(data):
        size, tag = struct.unpack_from('>I4s', data, position)
        if tag == b'IDAT':
            chunks.append(data[position + 8:position + size + 8])
        position += size + 12
    filtered = zlib.decompress(b''.join(chunks))
    stride = 32 * 4
    prior = bytes(stride)
    for y in range(32):
        start = y * (stride + 1)
        method = filtered[start]
        row = bytearray(filtered[start + 1:start + stride + 1])
        for i in range(stride):
            a = row[i - 4] if i >= 4 else 0
            b = prior[i]
            c = prior[i - 4] if i >= 4 else 0
            if method == 4:
                estimate = a + b - c
                prediction = min((a, b, c), key=lambda x: abs(estimate - x))
            else:
                prediction = (0, a, b, (a + b) // 2)[method]
            row[i] = (row[i] + prediction) & 255
        yield row
        prior = row


def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data))


def png(size, sprite):
    background, stage, star = (40, 28, 56), (59, 40, 86), (101, 226, 190)
    grid = [[stage if (x - 23.5)**2 + (y - 23.5)**2 < 18**2 else background
             for x in range(48)] for y in range(48)]
    for x, y in [(11, 21), (35, 14), (36, 30)]:
        for dx, dy in [(0, 0), (0, 1), (0, -1), (-1, 0), (1, 0)]:
            grid[y + dy][x + dx] = star
    for y, row in enumerate(sprite):
        for x in range(32):
            r, g, b, alpha = row[x * 4:x * 4 + 4]
            under = grid[y + 6][x + 8]
            grid[y + 6][x + 8] = tuple(
                (new * alpha + old * (255 - alpha) + 127) // 255
                for new, old in zip((r, g, b), under)
            )
    rows = [b'\0' + b''.join(bytes(grid[y * 48 // size][x * 48 // size])
                            for x in range(size)) for y in range(size)]
    return (b'\x89PNG\r\n\x1a\n' +
            chunk(b'IHDR', struct.pack('>2I5B', size, size, 8, 2, 0, 0, 0)) +
            chunk(b'IDAT', zlib.compress(b''.join(rows))) + chunk(b'IEND', b''))


if __name__ == '__main__':
    sprite = list(sprite_pixels(ROOT / 'assets/characters/lolly/idle_00.png'))
    for size in (192, 512):
        destination = ROOT / 'web' / 'icons' / f'icon-{size}.png'
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(png(size, sprite))
