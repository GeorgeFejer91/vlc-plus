#!/usr/bin/env bash
# Install the signed MinGW libraries still needed by VLC 3 after their
# removal from the current MSYS2 package index.
set -euo pipefail
[[ "$MSYSTEM" = MINGW64 ]] || { echo "Run inside MSYS2 MINGW64" >&2; exit 1; }
work=$(mktemp -d)
cd "$work"
packages=()
while read -r hash package; do
    file="mingw-w64-x86_64-${package}-any.pkg.tar.zst"
    for item in "$file" "$file.sig"; do
        curl --fail --location --retry 3 --silent --show-error --output "$item" "https://repo.msys2.org/mingw/mingw64/$item"
    done
    printf '%s  %s\n' "$hash" "$file" | sha256sum --check -
    packages+=("$file")
done <<'PACKAGES'
535a988846625db759ad65ecd3a3b5366301a08759e60d767146470a9bc9b293 libgpg-error-1.59-1
a036c74ebc6ea8493fd7274cd2d8eba445463356b86cd429aa5e4124c7d67033 libgcrypt-1.12.5-1
7e7859ddd92ce65ad38c8ea2ab2917d33a211ce2cff43207f7cadc15c99a2d3e qt5-svg-5.15.19+kde+r5-1
a96e2a38efe9ecba3ef9164b21bfc758c9b7dc0db7de061002f61398e0d00b95 qt5-tools-5.15.19-2
55c62783072575ffbbdedc40573c12de2b1317a1583d4f3c4672ef4dcd3b70f8 qt5-winextras-5.15.19-1
PACKAGES
# Require pacman's trusted-keyring validation for local files in this invocation.
sed -e '/^[[:space:]]*LocalFileSigLevel[[:space:]]*=/d' \
    -e '/^\[options\]$/a LocalFileSigLevel = Required TrustedOnly' /etc/pacman.conf > pinned.conf
grep -qx 'LocalFileSigLevel = Required TrustedOnly' pinned.conf
pacman --config "$work/pinned.conf" -U --needed --noconfirm "${packages[@]}"
