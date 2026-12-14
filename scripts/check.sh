#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> [1/3] Check for untracked .nix files (breaks flake evaluation)"
UNTRACKED_NIX="$(git ls-files --others --exclude-standard -- '*.nix')"
if [ -n "$UNTRACKED_NIX" ]; then
  echo "ERROR: Untracked .nix files found (run 'git add -N <file>' or 'git add'):" >&2
  echo "$UNTRACKED_NIX" >&2
  exit 1
fi
echo "OK (all .nix files are tracked by git)"

echo "==> [2/3] SOPS secrets encryption guard"
for f in secrets/*.yaml secrets/*.yml; do
  [ -f "$f" ] || continue
  if ! grep -q '^sops:' "$f"; then
    echo "ERROR: $f does not appear to be SOPS-encrypted (missing top-level 'sops:' block)!" >&2
    exit 1
  fi
done
echo "OK (all files in secrets/ are SOPS-encrypted)"

echo "==> [3/3] Nix flake evaluation check (delos + samos toplevel derivations)"
eval_drv() {
  local attr="$1"
  local out
  # Capture output without aborting on known macOS nix CLI teardown malloc quirk
  # after a valid /nix/store/*.drv path has already been printed.
  out="$(nix eval --raw "$ROOT#$attr" 2>&1 || true)"
  local drv
  drv="$(printf '%s\n' "$out" | grep -E '^/nix/store/.*\.drv$' | tail -n 1 || true)"
  if [ -z "$drv" ]; then
    echo "ERROR: nix eval failed for $attr:" >&2
    printf '%s\n' "$out" >&2
    exit 1
  fi
  echo "  [OK] $attr -> $drv"
}

eval_drv "nixosConfigurations.delos.config.system.build.toplevel.drvPath"
eval_drv "darwinConfigurations.samos.system.drvPath"

echo "✅ All nixconf checks passed."
