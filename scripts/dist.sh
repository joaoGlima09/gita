#!/usr/bin/env bash
# Monta os arquivos de uma release em DIR (padrão: dist/):
#   gita, gita.bash, _gita, gita.fish e SHA256SUMS.
# Uso: scripts/dist.sh [DIR]
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
out=${1:-$root/dist}
rm -rf "$out"
mkdir -p "$out"
cp "$root/bin/gita" "$out/gita"
cp "$root/completions/gita.bash" "$root/completions/_gita" "$root/completions/gita.fish" "$out/"
chmod 755 "$out/gita"
cd "$out"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum gita gita.bash _gita gita.fish > SHA256SUMS
else
  shasum -a 256 gita gita.bash _gita gita.fish > SHA256SUMS
fi
echo "$out"
