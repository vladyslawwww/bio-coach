#!/usr/bin/env bash
# Rebuild Vendor/CTinyASR.xcframework from pinned upstream source (needs rustup; app builds and CI do not).
# Usage: ./scripts/build-tinyasr.sh
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

UPSTREAM_REV="c2e03f26442ab2e4b9e14c3919a85eede2f86d84"
export RUSTUP_TOOLCHAIN="1.101.0"
export IPHONEOS_DEPLOYMENT_TARGET="18.0" MACOSX_DEPLOYMENT_TARGET="15.0"
TARGETS=(aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios aarch64-apple-darwin)

work="$REPO_ROOT/.build/tinyasr"
src="$work/src"
dest="$REPO_ROOT/Vendor/CTinyASR.xcframework"
mkdir -p "$work" "$REPO_ROOT/Vendor"

rustup toolchain install "$RUSTUP_TOOLCHAIN" --profile minimal --no-self-update
rustup target add "${TARGETS[@]}"

if [[ ! -d "$src/.git" ]]; then
  git clone --quiet --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr.git "$src"
  git -C "$src" sparse-checkout set --no-cone /src/ /include/ /Cargo.toml /LICENSE /README.md
fi
git -C "$src" cat-file -e "$UPSTREAM_REV^{commit}" 2>/dev/null || git -C "$src" fetch --quiet origin "$UPSTREAM_REV"
git -C "$src" checkout --quiet --detach "$UPSTREAM_REV"

# Keep local paths out of the committed binary.
rust_home="$(rustc --print sysroot)"
export RUSTFLAGS="--remap-path-prefix=$src=tinyasr --remap-path-prefix=$rust_home=rust"

pids=()
for target in "${TARGETS[@]}"; do
  CARGO_TARGET_DIR="$work/$target" cargo build --quiet --release --features c-api \
    --manifest-path "$src/Cargo.toml" --target "$target" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done

lib() { echo "$work/$1/$1/release/libtinyasr.a"; }
for target in "${TARGETS[@]}"; do strip -S "$(lib "$target")" 2>/dev/null; done
mkdir -p "$work/sim" "$work/headers/CTinyASR"
lipo -create "$(lib aarch64-apple-ios-sim)" "$(lib x86_64-apple-ios)" -output "$work/sim/libtinyasr.a"
cp "$src/include/"*.h "$work/headers/CTinyASR/"
cat > "$work/headers/CTinyASR/module.modulemap" <<'MAP'
module CTinyASR {
    header "tinyasr.h"
    header "tinylid.h"
    export *
}
MAP

rm -rf "$work/CTinyASR.xcframework"
xcodebuild -create-xcframework \
  -library "$(lib aarch64-apple-ios)" -headers "$work/headers" \
  -library "$work/sim/libtinyasr.a" -headers "$work/headers" \
  -library "$(lib aarch64-apple-darwin)" -headers "$work/headers" \
  -output "$work/CTinyASR.xcframework"
rm -rf "$dest"
mv "$work/CTinyASR.xcframework" "$dest"
cp "$src/LICENSE" "$REPO_ROOT/Vendor/CTinyASR-LICENSE.txt"
echo "Built $dest from tinyasr $UPSTREAM_REV"
