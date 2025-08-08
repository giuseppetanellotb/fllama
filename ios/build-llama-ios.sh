#!/usr/bin/env bash
set -euo pipefail

# --- Resolve paths ---
# Where this script lives (ios/)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LLAMA_DIR="${SCRIPT_DIR}/llama.cpp"
LIBS_DIR="${SCRIPT_DIR}/libs"
SIM_DIR="${LIBS_DIR}/simulator"
DEV_DIR="${LIBS_DIR}/device"

# --- Config ---
IOS_MIN_VER="14.0"
ARCH="arm64"

# --- Helpers ---
log() { echo -e "[$(basename "$0")] $*"; }
ensure_dir() { mkdir -p "$1"; }

# --- Ensure llama.cpp sources exist (git submodule often missing in Flutter git deps) ---
if [[ ! -d "${LLAMA_DIR}" ]]; then
  log "llama.cpp not found; cloning into ${LLAMA_DIR}"
  git clone --depth 1 https://github.com/ggerganov/llama.cpp.git "${LLAMA_DIR}"
fi

# --- Build function (sim or device) ---
build_one() {
  local sdk="$1"        # iphonesimulator | iphoneos
  local out="$2"        # build-sim | build-dev
  log "Configuring CMake for ${sdk} -> ${out}"
  cmake -S "${LLAMA_DIR}" -B "${SCRIPT_DIR}/${out}" -G Xcode \
    -DGGML_METAL=ON \
    -DGGML_ACCELERATE=ON \
    -DLLAMA_CURL=OFF \            # disable CURL on iOS
    -DCMAKE_C_STANDARD=11 \       # be explicit
    -DCMAKE_OSX_DEPLOYMENT_TARGET="${IOS_MIN_VER}" \
    -DCMAKE_OSX_ARCHITECTURES="${ARCH}" \
    -DCMAKE_OSX_SYSROOT="${sdk}"

  log "Building ${out} (Release)"
  cmake --build "${SCRIPT_DIR}/${out}" --config Release
}

# --- Copy all produced static libs into libs/{simulator,device} ---
copy_libs() {
  local build_dir="$1"
  local dest_dir="$2"
  ensure_dir "${dest_dir}"

  # Collect *.a from common Xcode build locations
  find "${build_dir}" -type f -name "*.a" -print -exec cp {} "${dest_dir}/" \;

  # Ensure libcommon.a exists (the pod links with -lcommon)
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

# Build simulator and device
build_one "iphonesimulator" "build-sim"
build_one "iphoneos"       "build-dev"

# Copy artifacts where CocoaPods expects them
log "📦 Copying static libraries to ${SIM_DIR} and ${DEV_DIR}"
copy_libs "${SCRIPT_DIR}/build-sim" "${SIM_DIR}"
copy_libs "${SCRIPT_DIR}/build-dev" "${DEV_DIR}"

# Summary
log "✅ Done. Contents:"
log "  - ${SIM_DIR}: $(ls -1 "${SIM_DIR}" | wc -l) files"
log "  - ${DEV_DIR}: $(ls -1 "${DEV_DIR}" | wc -l) files"