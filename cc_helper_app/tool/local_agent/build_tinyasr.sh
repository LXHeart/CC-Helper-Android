#!/usr/bin/env bash
# Rebuild the three bundled decoders (not the optional model weights).
# Tested with Rust 1.101.0 and Android NDK 28.2.13676358.
# rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
# ANDROID_NDK_HOME=/path/to/ndk bash tool/local_agent/build_tinyasr.sh
set -eu
app=$(cd "$(dirname "$0")/../../android/app/src/main" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
source_url=https://raw.githubusercontent.com/dkaraush/tinyasr/c2e03f26442ab2e4b9e14c3919a85eede2f86d84
files=(Cargo.toml LICENSE src/{compat,context,fbank,ffi,file,kernels,lib,lid/ffi,lid/gemm,lid/mod,model,no_std_runtime,onnx,par,pool,session,text,tinypar,vad,zapformer}.rs)
mkdir -p src/lid
for file in "${files[@]}"; do
  curl -fsSL --retry 3 --max-time 60 "$source_url/$file" -o "$file"
done
digest=$(cat "${files[@]}" | shasum -a 256 | cut -d' ' -f1)
if [ "$digest" != 6ccffaf11e5d3068c8b7b8bd0b6258b5e562c3b63fb393d75e8725948be2d0a3 ]; then
  echo 'TinyASR source checksum mismatch' >&2
  exit 1
fi
export PATH=$(echo "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin):$PATH
build() {
  local abi=$1 target=$2 linker=$3
  shift 3
  cargo rustc --offline --release --features c-api --target="$target" --crate-type=cdylib -- \
    -C linker="$linker" -C link-arg=-Wl,-z,max-page-size=16384 -C strip=symbols "$@"
  mkdir -p "$app/jniLibs/$abi"
  cp "target/$target/release/libtinyasr.so" "$app/jniLibs/$abi/"
}
build arm64-v8a aarch64-linux-android aarch64-linux-android26-clang
build x86_64 x86_64-linux-android x86_64-linux-android26-clang
build armeabi-v7a armv7-linux-androideabi armv7a-linux-androideabi26-clang -C target-feature=+neon
mkdir -p "$app/assets/licenses"
cp LICENSE "$app/assets/licenses/tinyasr.txt"
shasum -a 256 "$app"/jniLibs/*/libtinyasr.so
