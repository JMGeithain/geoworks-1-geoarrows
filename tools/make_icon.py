#!/usr/bin/env python3
"""Draws icon/icon_geoarrows.pcx (64 x 40, 8-bit PCX): bent arrows on a dot
grid, one of them (light blue) on its way out. Index 0 is transparent for
build_icon.py; the other indices use GEOS colours."""
from pathlib import Path
import struct

W, H = 64, 40
T, BLACK, LBLUE, LGREY, WHITE, LRED, DGREY = 0, 1, 2, 3, 4, 5, 6
PAL = {BLACK: (0, 0, 0), LBLUE: (85, 85, 255), LGREY: (170, 170, 170),
       WHITE: (255, 255, 255), LRED: (255, 85, 85), DGREY: (85, 85, 85)}
img = [[T] * W for _ in range(H)]


def rect(x0, y0, x1, y1, c):
    for y in range(max(0, y0), min(H, y1)):
        for x in range(max(0, x0), min(W, x1)):
            img[y][x] = c


C, OX, OY = 6, 2, 2                     # 10 x 6 cells of 6 pixels
rect(0, 0, W, H, WHITE)
rect(0, 0, W, 1, DGREY); rect(0, H - 1, W, H, DGREY)
rect(0, 0, 1, H, DGREY); rect(W - 1, 0, W, H, DGREY)


def cx(c): return OX + c * C + 3


def cy(r): return OY + r * C + 3


def arrow(cells, col):
    for (r0, c0), (r1, c1) in zip(cells, cells[1:]):
        rect(min(cx(c0), cx(c1)) - 1, min(cy(r0), cy(r1)) - 1,
             max(cx(c0), cx(c1)) + 1, max(cy(r0), cy(r1)) + 1, col)
    (r0, c0), (r1, c1) = cells[-2], cells[-1]
    dr, dc = r1 - r0, c1 - c0
    x, y = cx(c1), cy(r1)
    for t in range(4):                  # head: 4 pixels, widening
        h = t
        if dc:
            xx = x + dc * (3 - t)
            rect(xx, y - 1 - h, xx + 1, y + 1 + h, col)
        else:
            yy = y + dr * (3 - t)
            rect(x - 1 - h, yy, x + 1 + h, yy + 1, col)


used = set()
arrows = [
    ([(0, 0), (1, 0), (2, 0), (2, 1), (2, 2), (1, 2), (0, 2), (0, 3)], BLACK),
    ([(5, 0), (5, 1), (5, 2), (5, 3), (4, 3), (3, 3)], BLACK),
    ([(1, 5), (1, 6), (2, 6), (3, 6), (3, 5), (4, 5), (5, 5), (5, 6), (5, 7)], BLACK),
    ([(0, 9), (0, 8), (1, 8), (2, 8), (3, 8)], BLACK),
    ([(3, 1), (3, 0)], LBLUE),
]
for cells, col in arrows:
    used.update(cells)
for r in range(6):
    for c in range(10):
        if (r, c) not in used:
            rect(cx(c) - 1, cy(r) - 1, cx(c) + 1, cy(r) + 1, LGREY)
for cells, col in arrows:
    arrow(cells, col)


def rle(row):
    out, i = bytearray(), 0
    while i < len(row):
        n = 1
        while i + n < len(row) and row[i + n] == row[i] and n < 63:
            n += 1
        if n > 1 or row[i] >= 0xC0:
            out += bytes((0xC0 | n, row[i]))
        else:
            out.append(row[i])
        i += n
    return out


hdr = struct.pack('<BBBBHHHHHH', 10, 5, 1, 8, 0, 0, W - 1, H - 1, 72, 72)
hdr += b'\0' * 48 + bytes((0, 1)) + struct.pack('<HH', W, 1) + b'\0' * 58
data = b''.join(rle(r) for r in img)
pal = bytearray(768)
for i, rgb in PAL.items():
    pal[3 * i:3 * i + 3] = bytes(rgb)
out = Path(__file__).resolve().parent.parent / 'icon' / 'icon_geoarrows.pcx'
out.write_bytes(hdr + data + b'\x0c' + pal)
print(out)
