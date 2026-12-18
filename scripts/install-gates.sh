#!/usr/bin/env bash
set -euo pipefail

# install-gates.sh — Install the quality-gate tools the skills use when present
#
# mutator reads ../crapper, so the three tools must stay siblings in one directory.
# skills/review/gates.sh looks for them in the same directory this script installs to.
#
# Patches in scripts/patches/<tool>/*.patch are applied after each clone or update. The clone
# is reset first, so a rerun reapplies them cleanly. A patch that no longer applies is
# reported and skipped; check whether upstream now does the same thing, then delete it.
#
# Usage:
#   ./scripts/install-gates.sh [options]
#
# Options:
#       --dir <path>      Install directory (default: $UB_TOOLS_DIR or ~/.local/share/ub-tools)
#       --remove          Delete the install directory (gitignore lines are left)
#   -h, --help            Show this help

DIR="${UB_TOOLS_DIR:-$HOME/.local/share/ub-tools}"
REMOVE=0
TOOLS=(crapper dryer mutator)
IGNORES=(".metrics/" "target/mutation-workers/" "target/coverage/")

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)     DIR="$2"; shift 2 ;;
    --remove)  REMOVE=1; shift ;;
    -h|--help)
      sed -n '/^# Usage:/,/^[^#]/p' "$0" | grep '^#' | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "error: unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ "$REMOVE" == 1 ]]; then
  for tool in "${TOOLS[@]}"; do
    rm -rf "${DIR:?}/$tool"
    echo "removed $DIR/$tool"
  done
  exit 0
fi

PATCHES="$(cd "$(dirname "$0")" && pwd)/patches"

mkdir -p "$DIR"
for tool in "${TOOLS[@]}"; do
  if [[ -d "$DIR/$tool/.git" ]]; then
    git -C "$DIR/$tool" reset --hard --quiet
    git -C "$DIR/$tool" pull --ff-only --quiet
    echo "updated   $tool @ $(git -C "$DIR/$tool" rev-parse --short HEAD)"
  else
    git clone --quiet "https://github.com/unclebob/$tool" "$DIR/$tool"
    echo "installed $tool @ $(git -C "$DIR/$tool" rev-parse --short HEAD)"
  fi
  for patch in "$PATCHES/$tool"/*.patch; do
    [[ -f "$patch" ]] || continue
    if git -C "$DIR/$tool" apply "$patch"; then
      echo "patched   $tool with $(basename "$patch")"
    else
      echo "warning: $(basename "$patch") no longer applies to $tool; skipped" >&2
    fi
  done
  # Each tool's launcher builds .venv with whatever `python3` is, and the tools need 3.11+.
  # Build it here so a too-old default python fails at install, not inside a skill run.
  if ! "$DIR/$tool/.venv/bin/python" -c "import $tool" 2>/dev/null; then
    rm -rf "$DIR/$tool/.venv"
    if command -v uv >/dev/null; then
      uv venv --quiet --seed --python '>=3.11' "$DIR/$tool/.venv"
    else
      PY="$(command -v python3.13 || command -v python3.12 || command -v python3.11 || true)"
      [[ -n "$PY" ]] || { echo "error: need uv or python >= 3.11 on PATH" >&2; exit 1; }
      "$PY" -m venv "$DIR/$tool/.venv"
    fi
    "$DIR/$tool/.venv/bin/pip" install --quiet -e "$DIR/$tool"
    echo "built     $tool venv ($("$DIR/$tool/.venv/bin/python" --version))"
  fi
done

if command -v cargo >/dev/null && ! cargo llvm-cov --version >/dev/null 2>&1 &&
  ! command -v cargo-tarpaulin >/dev/null; then
  if command -v rustup >/dev/null; then rustup component add llvm-tools-preview; fi
  cargo install cargo-llvm-cov --locked --quiet
  echo "installed cargo-llvm-cov (Rust coverage for crap and mutate)"
fi

IGNORE_FILE="$(git config --global core.excludesfile || true)"
IGNORE_FILE="${IGNORE_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/git/ignore}"
IGNORE_FILE="${IGNORE_FILE/#\~/$HOME}"
mkdir -p "$(dirname "$IGNORE_FILE")"
touch "$IGNORE_FILE"
for line in "${IGNORES[@]}"; do
  if ! grep -qxF "$line" "$IGNORE_FILE"; then
    echo "$line" >> "$IGNORE_FILE"
    echo "ignored   $line (in $IGNORE_FILE)"
  fi
done

echo "done — tools in $DIR"
