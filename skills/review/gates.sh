#!/bin/sh
# gates.sh — run a quality-gate tool (crapper, dryer, mutator) over a change
#
# Usage:
#   gates.sh <crap|dry|mutate> [--since <ref>] [-- <tool args>...]
#
# --since <ref>   Limit to non-test files added or modified since <ref>, working tree and
#                 untracked files included. Without it the whole tree is analysed.
#
# Prints "gates: not installed" and exits 0 when the tools are absent, so the calling
# skill falls back to its manual step. Otherwise exits with the tool's own code.
#
# The tools' own --changed reads `git status`, so it misses committed work. That is why
# the file list is built here.
# dry always scans the whole tree and keeps the pairs that touch a changed file: a new
# copy of code that already exists has only one side in the change.

set -eu

DIR="${UB_TOOLS_DIR:-$HOME/.local/share/ub-tools}"
CRAP_THRESHOLD=10
DRY_THRESHOLD=0.82

gate="${1:-}"
[ $# -gt 0 ] && shift
since=""
while [ $# -gt 0 ]; do
  case "$1" in
    --since) since="$2"; shift 2 ;;
    --) shift; break ;;
    *) echo "gates: unknown option: $1" >&2; exit 1 ;;
  esac
done

case "$gate" in
  crap) tool=crapper ;;
  dry) tool=dryer ;;
  mutate) tool=mutator ;;
  *) echo "usage: gates.sh <crap|dry|mutate> [--since <ref>] [-- <tool args>...]" >&2; exit 1 ;;
esac

if [ ! -x "$DIR/$tool/$tool" ] || [ ! -d "$DIR/crapper" ]; then
  echo "gates: not installed ($tool not in $DIR; run the skills repo's scripts/install-gates.sh)"
  exit 0
fi

top="$(git rev-parse --show-toplevel)"
cd "$top"

origin="$(git remote get-url origin 2>/dev/null || true)"
repo="$(basename "${origin:-$top}" .git)"
if [ -f "$HOME/runs/$repo/gates.env" ]; then
  . "$HOME/runs/$repo/gates.env"
fi

list="$(mktemp)"
trap 'rm -f "$list" "$list.pkgs" "$list.rest" "$list.out"' EXIT
if [ -n "$since" ]; then
  git rev-parse --verify --quiet "$since^{commit}" >/dev/null || {
    echo "gates: not a commit: $since" >&2
    exit 1
  }
  base="$(git merge-base "$since" HEAD)"
  {
    git diff --name-only --diff-filter=AM "$base"
    git ls-files --others --exclude-standard
  } | sort -u |
    grep -Ev '(^|/)(tests?|specs?|__tests__|e2e|cypress|node_modules|vendor)/|[._-](test|spec)\.[^/]+$|(^|/)test_[^/]+$|Tests?\.[^/.]+$' |
    while IFS= read -r f; do [ -f "$f" ] && printf '%s\n' "$f"; done >"$list" || true
  if [ ! -s "$list" ]; then
    echo "gates: no changed non-test files since $since"
    exit 0
  fi
fi

# In an npm workspace the tools look for @vitest/coverage-v8 only in the package's own
# node_modules. Hoisting puts it at the root, so they run `npm install` in the package, which
# re-resolves the whole tree away from the lockfile and still scores 0%. Write the coverage
# here instead and pass --use-existing-coverage.
in_workspace() { grep -q '"workspaces"' package.json 2>/dev/null; }

package_of() {
  d="$(dirname "$1")"
  while [ "$d" != "." ] && [ ! -f "$d/package.json" ]; do d="$(dirname "$d")"; done
  printf '%s\n' "$d"
}

workspace_coverage() {
  in_workspace || return 1
  case " $* " in
    *" --no-coverage "* | *" --use-existing-coverage "* | *" --reuse-coverage "* | *" --coverage-command "*) return 1 ;;
  esac
  if [ -n "$since" ]; then cat "$list"; else git ls-files '*.ts' '*.tsx'; fi |
    while IFS= read -r f; do
      d="$(package_of "$f")"
      [ "$d" != "." ] && printf '%s\n' "$d"
    done | sort -u >"$list.pkgs" || true
  [ -s "$list.pkgs" ] || return 1
  rm -rf target/coverage/typescript
  while IFS= read -r pkg; do
    ls "$pkg"/vitest.config.* >/dev/null 2>&1 || continue
    out="$top/target/coverage/typescript/$(printf '%s' "$pkg" | sed 's#/#__#g')"
    (cd "$pkg" && npx vitest run --coverage --coverage.reporter=lcov \
      "--coverage.reportsDirectory=$out" --coverage.reportOnFailure=true >/dev/null 2>&1) ||
      echo "gates: coverage run failed in $pkg; its files score 0%" >&2
  done <"$list.pkgs"
}

if [ "$gate" != dry ] && workspace_coverage "$@"; then
  set -- --use-existing-coverage "$@"
fi

case "$gate" in
  crap)
    if [ -n "$since" ]; then
      tr '\n' '\0' <"$list" | xargs -0 "$DIR/crapper/crapper" --threshold "$CRAP_THRESHOLD" "$@"
    else
      "$DIR/crapper/crapper" --threshold "$CRAP_THRESHOLD" "$@"
    fi
    ;;
  mutate)
    worst=0
    # mutator exits 2 for a failed baseline and for a worker that can't build. Name the second,
    # so the caller reports a broken gate instead of falling back to the hand check unnoticed.
    mutate_run() {
      code=0
      "$DIR/mutator/mutator" "$@" >"$list.out" 2>&1 || code=$?
      cat "$list.out"
      if grep -q 'Worker build failed' "$list.out"; then
        why="$(sed -n '/Worker build failed/,$p' "$list.out" | sed 1d | grep -m1 -E 'Error|Cannot find' ||
          grep -m1 'Worker build failed' "$list.out")"
        echo "gates: build failed: $why"
      fi
      [ "$code" -gt "$worst" ] && worst=$code
      return 0
    }
    if [ -z "$since" ]; then
      mutate_run "$@"
      exit "$worst"
    fi
    # Each worker is a copy of the repo with most files linked, so turbo and commands that
    # run several packages fail inside it. In a workspace, each Vitest package's files get
    # their own run with only the tests that import them, unless the caller gave a command.
    : >"$list.rest"
    case " $* " in
      *" --test-command "* | *" --test-command="*) cp "$list" "$list.rest" ;;
      *)
        while IFS= read -r f; do
          pkg="$(package_of "$f")"
          if in_workspace && [ "$pkg" != "." ] &&
            { ls "$pkg"/vitest.config.* >/dev/null 2>&1 || grep -q '"vitest"' "$pkg/package.json"; }; then
            mutate_run "$f" "$@" --test-command "cd $pkg && npx vitest related --run ${f#"$pkg"/}"
          else
            printf '%s\n' "$f" >>"$list.rest"
          fi
        done <"$list"
        ;;
    esac
    if [ -s "$list.rest" ]; then
      set -f
      old_ifs=$IFS
      IFS='
'
      set -- $(cat "$list.rest") "$@"
      IFS=$old_ifs
      set +f
      mutate_run "$@"
    fi
    exit "$worst"
    ;;
  dry)
    if [ -z "$since" ]; then
      "$DIR/dryer/dryer" --threshold "$DRY_THRESHOLD" "$@"
    else
      "$DIR/dryer/dryer" --threshold "$DRY_THRESHOLD" "$@" |
        awk -v list="$list" '
          BEGIN { while ((getline f < list) > 0) changed[f] = 1 }
          function flush() { if (keep) printf "%s", block; block = ""; keep = 0 }
          /^DUPLICATE/ { flush() }
          {
            block = block $0 "\n"
            path = $1
            sub(/:[0-9]+-[0-9]+$/, "", path)
            if (path in changed) keep = 1
          }
          END { flush() }
        '
    fi
    ;;
esac
