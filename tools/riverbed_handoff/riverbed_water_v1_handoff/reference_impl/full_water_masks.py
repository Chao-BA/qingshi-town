"""Geometry helpers for the fixed full-water prototype.

The accepted dry master generator is used unchanged.  FINAL contains the
delivered tiles (bed, banks and loose pebbles).  WATER is the boolean wet mask
for each of the 16 dual-grid masks at the single fixed full-water level.
"""
from __future__ import annotations
import numpy as np
import generate_riverbed_master as g

FINAL = g.build_tiles()
_orig_scatter = g.scatter_pebbles
g.scatter_pebbles = lambda *args, **kwargs: None
PURE = [g.make_tile(m) for m in range(16)]
g.scatter_pebbles = _orig_scatter
g.build_tiles()  # restore pebble counters in the imported module


def _pack(rgb):
    return (int(rgb[0]) << 16) | (int(rgb[1]) << 8) | int(rgb[2])


def _colors(arr):
    return (arr[..., 0].astype(np.int32) << 16) | (arr[..., 1].astype(np.int32) << 8) | arr[..., 2].astype(np.int32)


OPAQUE = [FINAL[m][..., 3] > 0 for m in range(16)]
RIM_KEYS = {_pack(v) for v in g.RIM.values()}
BANK_KEYS = RIM_KEYS | {_pack(v) for v in g.WALL.values()}
PURE_RIM = [OPAQUE[m] & np.isin(_colors(PURE[m]), list(BANK_KEYS)) & np.isin(_colors(PURE[m]), list(RIM_KEYS)) for m in range(16)]

# Brim-full: every low pixel (bed + loose pebbles + the cut wall) is under
# water.  Only the raised, lit RIM tops remain dry.  This is a single fixed
# state, not an adjustable level.
WATER_FULL = [OPAQUE[m] & ~PURE_RIM[m] for m in range(16)]


def lowered(drop_px: int):
    """Retreat the waterline inward by a whole number of native pixels.

    A fixed lower surface exposes the top strip of submerged cut wall on
    camera-facing banks, and a narrow shelf of grey bed along the near banks
    where the wall is occluded.  Only water pixels within Euclidean distance
    `drop_px` of the currently exposed RIM are removed.  Tiles that meet
    across an outer tile edge keep their shared water pixels untouched.
    """
    if drop_px not in (0, 1, 2):
        raise ValueError("prototype accepts drop_px in {0, 1, 2}")
    if drop_px == 0:
        return [w.copy() for w in WATER_FULL]
    out = []
    r2 = drop_px * drop_px
    offsets = [(dx, dy) for dy in range(-drop_px, drop_px + 1) for dx in range(-drop_px, drop_px + 1) if 0 < dx * dx + dy * dy <= r2]
    for m in range(16):
        dry = OPAQUE[m] & ~WATER_FULL[m]
        padded = np.pad(dry, drop_px, constant_values=False)
        near_dry = np.zeros_like(dry)
        for dx, dy in offsets:
            near_dry |= padded[drop_px + dy:drop_px + dy + 32, drop_px + dx:drop_px + dx + 64]
        out.append(WATER_FULL[m] & ~near_dry)
    return out


# Baseline brim-full coverage; the renderer selects 0, 1 or 2 px lowering.
WATER = WATER_FULL
