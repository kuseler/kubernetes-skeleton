#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
cd "${REPO_ROOT}"

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  BRANCH="$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  if [[ "${BRANCH}" == "main" || "${BRANCH}" == "master" ]]; then
    echo "ERROR: Refusing to run PR preflight on '${BRANCH}'. Create a feature branch first (e.g. git checkout -b feat/my-change)." >&2
    exit 1
  fi
  echo "Branch check passed: ${BRANCH:-<detached/unborn>}"
else
  echo "Not a git repository yet; skipping branch check."
fi

if [[ -z "${IN_NIX_SHELL:-}" ]] && [[ -f "${REPO_ROOT}/flake.nix" ]] && command -v nix >/dev/null 2>&1; then
  if ! command -v yamllint >/dev/null 2>&1 || ! command -v kubeconform >/dev/null 2>&1 || ! command -v task >/dev/null 2>&1; then
    echo "Entering Nix devShell for pinned linters..."
    exec nix develop "${REPO_ROOT}" -c "$0" "$@"
  fi
fi

if command -v flux >/dev/null 2>&1; then
  echo "Flux CLI detected: $(flux --version)"
fi

exec ./scripts/validate.sh "$@"
