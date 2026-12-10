#!/usr/bin/env bash
# Generate tiny synthetic rasters and run a Zonation 5 ABF smoke test.
# Requires: docker, python3 (stdlib only), and a built zonation5 image.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
VERSION="${ZONATION5_VERSION:-v3.0}"
TAG="${IMAGE_TAG:-zonation5:${VERSION#v}}"
PLATFORM="${DOCKER_PLATFORM:-linux/amd64}"
WORKDIR="${ROOT}/examples/smoke"
OUTDIR="${WORKDIR}/out"

if ! docker image inspect "${TAG}" >/dev/null 2>&1; then
  echo "Image ${TAG} not found. Build it first: ${ROOT}/build.sh" >&2
  exit 1
fi

rm -rf "${WORKDIR}"
mkdir -p "${WORKDIR}"

python3 - "${WORKDIR}" <<'PY'
import math
import struct
import sys
from pathlib import Path

outdir = Path(sys.argv[1])
rows = cols = 16


def write_float32_tiff(path: Path, values: list[float]) -> None:
    assert len(values) == rows * cols
    strip_offset = 8
    strip_byte_count = rows * cols * 4
    ifd_offset = strip_offset + strip_byte_count

    data = bytearray()
    data += b"II"
    data += struct.pack("<H", 42)
    data += struct.pack("<I", ifd_offset)
    data += struct.pack(f"<{rows * cols}f", *values)

    def short1(v: int) -> bytes:
        return struct.pack("<HH", v, 0)

    def long1(v: int) -> bytes:
        return struct.pack("<I", v)

    entries = [
        (256, 3, 1, short1(cols)),            # ImageWidth
        (257, 3, 1, short1(rows)),            # ImageLength
        (258, 3, 1, short1(32)),              # BitsPerSample
        (259, 3, 1, short1(1)),               # Compression=none
        (262, 3, 1, short1(1)),               # Photometric=minisblack
        (273, 4, 1, long1(strip_offset)),     # StripOffsets
        (277, 3, 1, short1(1)),               # SamplesPerPixel
        (278, 3, 1, short1(rows)),            # RowsPerStrip
        (279, 4, 1, long1(strip_byte_count)), # StripByteCounts
        (339, 3, 1, short1(3)),               # SampleFormat=float
    ]
    ifd = struct.pack("<H", len(entries))
    for code, typ, count, payload in entries:
        ifd += struct.pack("<HHI", code, typ, count) + payload
    ifd += struct.pack("<I", 0)

    assert len(data) == ifd_offset
    path.write_bytes(data + ifd)


def write_tfw(path: Path, pixel_size: float, ulx: float, uly: float) -> None:
    path.write_text(
        f"{pixel_size}\n0.0\n0.0\n{-pixel_size}\n{ulx}\n{uly}\n",
        encoding="ascii",
    )


patterns = {
    "feature_a": lambda r, c: (r + 1) * (c + 1) / 256.0,
    "feature_b": lambda r, c: math.sin((r + 1) / 3.0) * math.cos((c + 1) / 4.0) * 0.5 + 0.5,
}

for name, fn in patterns.items():
    values = [float(fn(r, c)) for r in range(rows) for c in range(cols)]
    write_float32_tiff(outdir / f"{name}.tif", values)
    write_tfw(outdir / f"{name}.tfw", 0.01, 150.0, -30.0)

(outdir / "feature_list.txt").write_text(
    '"weight" "filename"\n'
    "1.0 feature_a.tif\n"
    "1.0 feature_b.tif\n",
    encoding="ascii",
)
(outdir / "settings.z5").write_text(
    "feature list file = feature_list.txt\n",
    encoding="ascii",
)
print(f"Wrote synthetic fixtures under {outdir}")
PY

echo "Running ${TAG} ABF smoke test..."
docker run --rm \
  --platform "${PLATFORM}" \
  -v "${WORKDIR}:/work" \
  -w /work \
  "${TAG}" \
  -w --mode=ABF settings.z5 out

test -f "${OUTDIR}/rankmap.tif" || {
  echo "Smoke test failed: ${OUTDIR}/rankmap.tif not produced" >&2
  exit 1
}

echo "Smoke test passed: ${OUTDIR}/rankmap.tif"
