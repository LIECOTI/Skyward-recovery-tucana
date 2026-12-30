#!/usr/bin/env bash
# Build Skyward recovery image for Xiaomi Mi Note 10 / Mi CC9 Pro (tucana).
#
# Standard A-only partition layout (header_version = 2, 128 MiB).
# Usage:
#   ./scripts/build.sh
#   STOCK=/path/to/recovery.img ./scripts/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE=tucana
API=28
PARTITION_SIZE=134217728

STOCK=${STOCK:-stock/recovery.img}
OUT=${OUT:-out/skyward-$DEVICE.img}

need() { command -v "$1" >/dev/null 2>&1 || { echo "Missing $1" >&2; exit 1; }; }
need cargo
need cargo-ndk
need lz4

echo "==> Building skyward for device (aarch64, API $API)"
cargo ndk -t arm64-v8a --platform "$API" build --release -p skyward

echo "==> Building static skyward-system-init"
RUSTFLAGS="-C target-feature=+crt-static" \
  cargo ndk -t arm64-v8a --platform "$API" build --release -p skyward-system-init \
  --target-dir target/system-init

echo "==> Building host packer skyward-pack"
cargo build --release -p skyward-pack

if [ ! -f "$STOCK" ]; then
  echo "Stock recovery not found at $STOCK." >&2
  echo "Place the official MIUI Fastboot images/recovery.img there or set STOCK=..." >&2
  exit 1
fi

echo "==> Packing recovery image"
mkdir -p "$(dirname "$OUT")"
pack() {
  target/release/skyward-pack recovery \
    --stock "$STOCK" \
    --binary target/aarch64-linux-android/release/skyward \
    --system-init target/system-init/aarch64-linux-android/release/system-init \
    --config "devices/$DEVICE.toml" \
    --font "$1" \
    --mono resources/fonts/KirkMono-Regular.ttf \
    --mono-license resources/fonts/KirkMono-OFL.txt \
    --partition-size "$PARTITION_SIZE" \
    --out "$OUT"
}

if ! pack resources/fonts/MiSansVF.ttf; then
  echo "==> Full font did not fit, subsetting font"
  pack "$(./scripts/subset-font.sh | tail -1)"
fi

echo
echo "Done: $OUT ($(stat -c%s "$OUT") bytes)"
echo "sha256: $(sha256sum "$OUT" | cut -d' ' -f1)"
echo
echo "Flash: fastboot flash recovery $OUT"
