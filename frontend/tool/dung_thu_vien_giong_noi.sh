#!/usr/bin/env bash
# Dựng lại libtnp_asr.so (nhận giọng nói trên máy) từ native/tnp_asr. Chỉ cần chạy khi sửa mã Rust;
# bản dựng sẵn đã nằm trong android/app/src/main/jniLibs nên build app thường không cần Rust hay NDK.
#
# Cần: Rust (rustup) và Android NDK 28. Chạy trên Linux/macOS/WSL:
#   ANDROID_NDK_HOME=~/Android/Sdk/ndk/28.2.13676358 bash tool/dung_thu_vien_giong_noi.sh
set -euo pipefail
: "${ANDROID_NDK_HOME:?Đặt ANDROID_NDK_HOME tới thư mục NDK}"
goc="$(cd "$(dirname "$0")/.." && pwd)"
bin="$(echo "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin)"
# Trang nhớ 16 KB: bắt buộc với Android 15 trở lên trên một số máy.
export RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384 --remap-path-prefix=$HOME=~"
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$bin/aarch64-linux-android24-clang"
export CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER="$bin/x86_64-linux-android24-clang"
cd "$goc/native/tnp_asr"
while read -r dich abi; do
  rustup target add "$dich"
  cargo build --release --locked --lib --target "$dich"
  mkdir -p "$goc/android/app/src/main/jniLibs/$abi"
  cp "target/$dich/release/libtnp_asr.so" "$goc/android/app/src/main/jniLibs/$abi/"
done <<< "aarch64-linux-android arm64-v8a
x86_64-linux-android x86_64"
ls -l "$goc"/android/app/src/main/jniLibs/*/
