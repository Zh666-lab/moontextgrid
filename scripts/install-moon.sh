#!/usr/bin/env bash
# Official archived Linux x86-64 compiler + matching core, with fixed digests.
set -euo pipefail
root="${1:?usage: install-moon.sh EMPTY_TOOLCHAIN_DIRECTORY}"
if [[ -e "$root" ]]; then echo 'Toolchain target already exists; refusing to overwrite.' >&2; exit 1; fi
mkdir -p "$root"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
curl --fail --location --retry 2 --connect-timeout 15 --max-time 240 'https://cli.moonbitlang.com/binaries/1.0.0-rc2%2Bca74ebe6d/moonbit-linux-x86_64.tar.gz' -o "$work/moon.tar.gz"
curl --fail --location --retry 2 --connect-timeout 15 --max-time 120 'https://cli.moonbitlang.com/cores/core-1.0.0-rc2%2Bca74ebe6d.tar.gz' -o "$work/core.tar.gz"
printf '%s  %s\n' 'bfc70b6806cc3f4bee8a15ef5ead4b74f152982801168cee663de4cc77d2d4ca' "$work/moon.tar.gz" '34512ac4ba2847b4c372424dd068baf82a862a7c103bedac259f5b977cff8b64' "$work/core.tar.gz" | sha256sum --check
tar -xzf "$work/moon.tar.gz" -C "$root"
# Archived executables may lack their execute bit; normalize only known tools.
for tool in moon moonc moonrun mooncake moonfmt mooninfo moon-wasm-opt moon-cove-report moon_cove_report moonc-prove moon-cram moondoc moon-lsp moon-ide internal/tcc; do
  if [[ -f "$root/bin/$tool" ]]; then chmod u+x "$root/bin/$tool"; fi
done
mkdir -p "$root/lib"
tar -xzf "$work/core.tar.gz" -C "$root/lib"
root="$(cd "$root" && pwd)"
export MOON_HOME="$root" MOON_TOOLCHAIN_ROOT="$root"
export PATH="$root/bin:$PATH"
moon version --all
moonc -v | grep -F '1.0.0-rc2+ca74ebe6d'
grep -F 'version = "1.0.0-rc2+ca74ebe6d"' "$root/lib/core/moon.mod"
(cd "$root/lib/core" && moon bundle --all)
