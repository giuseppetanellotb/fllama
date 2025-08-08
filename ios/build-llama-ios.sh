#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LLAMA_DIR="${SCRIPT_DIR}/llama.cpp"
LIBS_DIR="${SCRIPT_DIR}/libs"
SIM_DIR="${LIBS_DIR}/simulator"
DEV_DIR="${LIBS_DIR}/device"

IOS_MIN_VER="14.0"
ARCH="arm64"

log() { echo -e "[$(basename "$0")] $*"; }
ensure_dir() { mkdir -p "$1"; }

if [[ ! -d "${LLAMA_DIR}" ]]; then
  git clone --depth 1 https://github.com/ggerganov/llama.cpp.git "${LLAMA_DIR}"
fi

build_one() {
  local sdk="$1"
  local out="$2"

  cmake -S "${LLAMA_DIR}" -B "${SCRIPT_DIR}/${out}" -G Xcode \
    -DGGML_METAL=ON \
    -DGGML_ACCELERATE=ON \
    -DLLAMA_CURL=OFF \
    -DCMAKE_C_STANDARD=11 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="${IOS_MIN_VER}" \
    -DCMAKE_OSX_ARCHITECTURES="${ARCH}" \
    -DCMAKE_OSX_SYSROOT="${sdk}" \
    -DCMAKE_C_FLAGS="-march=armv8.2-a+dotprod+fp16" \
    -DCMAKE_CXX_FLAGS="-march=armv8.2-a+dotprod+fp16"

  cmake --build "${SCRIPT_DIR}/${out}" --config Release
}

copy_libs() {
  local build_dir="$1"
  local dest_dir="$2"
  ensure_dir "${dest_dir}"
  find "${build_dir}" -type f -name "*.a" -print -exec cp {} "${dest_dir}/" \;
  if ! ls "${dest_dir}/libcommon.a" >/dev/null 2>&1; then
    local any_common
    any_common="$(ls "${dest_dir}/"libcommon*.a 2>/dev/null | head -n1 || true)"
    if [[ -n "${any_common}" ]]; then
      cp "${any_common}" "${dest_dir}/libcommon.a"
    fi
  fi
}

log "🔨 Building llama.cpp for iOS…"
ensure_dir "${SIM_DIR}"
ensure_dir "${DEV_DIR}"

build_one "iphonesimulator" "build-sim"
build_one "iphoneos" "build-dev"

log "📦 Copying static libraries…"
copy_libs "${SCRIPT_DIR}/build-sim" "${SIM_DIR}"
copy_libs "${SCRIPT_DIR}/build-dev" "${DEV_DIR}"

log "✅ Done."