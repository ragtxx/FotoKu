#!/bin/bash
# Memasang XcodeGen di runner GitHub Actions (macOS).
#
# Di runner Intel, "brew install xcodegen" dikompilasi dari sumber (tidak ada bottle) dan makan
# 25 menit lebih. Maka biner universal diunduh dari rilis resmi XcodeGen di GitHub; bila gagal,
# baru Homebrew sebagai cadangan. Folder biner ditambahkan ke $GITHUB_PATH untuk langkah berikutnya.
set -uo pipefail

DL="${RUNNER_TEMP:-/tmp}/xcodegen-dl"
rm -rf "$DL" && mkdir -p "$DL"
OK=0
for V in 2.49.1 2.49.0; do
  echo "Mencoba XcodeGen $V dari rilis resmi..."
  rm -rf "${DL:?}"/*
  if curl -fsSL --retry 3 --retry-delay 2 \
       "https://github.com/yonaskolb/XcodeGen/releases/download/${V}/xcodegen.zip" \
       -o "$DL/xcodegen.zip" && unzip -q "$DL/xcodegen.zip" -d "$DL"; then
    XG="$(find "$DL" -type f -path '*/bin/xcodegen' | head -n 1)"
    if [ -n "$XG" ] && chmod +x "$XG" && "$XG" --version; then
      file "$XG" || true
      if [ -n "${GITHUB_PATH:-}" ]; then
        echo "$(dirname "$XG")" >> "$GITHUB_PATH"
      fi
      OK=1
      break
    fi
  fi
done

if [ "$OK" != "1" ]; then
  echo "Unduhan rilis tidak bisa dipakai; memakai Homebrew (bisa lama di runner Intel)."
  HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew install xcodegen
  xcodegen --version
fi
