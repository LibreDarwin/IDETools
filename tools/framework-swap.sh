#!/bin/sh
# Compare the observable xcodebuild output of the C, libre-framework and
# Apple-framework builds.  All three are built into their own directory so the
# swap can be checked without rebuilding over the current result.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=${TMPDIR:-/tmp}/idetools-framework-swap.$$
mkdir -p "$OUT"
trap 'rm -rf "$OUT"' EXIT HUP INT TERM

build_and_capture() {
	name=$1
	shift
	make -C "$ROOT" CONFIG=release BUILD_DIR="build/$name" "$@" >/dev/null
	tool=$ROOT/build/$name/xcodebuild
	"$tool" -version > "$OUT/$name.version" 2>&1
	"$tool" -showsdks > "$OUT/$name.sdks" 2>&1 || true
	"$tool" -project "$ROOT/IDETools.xcodeproj" -showBuildSettings 2>&1 |
	    sed 's|^    .*/xcodebuild |    xcodebuild |' > "$OUT/$name.settings"
}

build_and_capture swap_c USE_FRAMEWORKS=0
build_and_capture swap_libre USE_FRAMEWORKS=1 FRAMEWORKS=libre
build_and_capture swap_apple USE_FRAMEWORKS=1 FRAMEWORKS=apple

for surface in version sdks settings; do
	cmp "$OUT/swap_c.$surface" "$OUT/swap_libre.$surface"
	cmp "$OUT/swap_c.$surface" "$OUT/swap_apple.$surface"
	printf '  ok   framework swap keeps %s identical\n' "$surface"
done
