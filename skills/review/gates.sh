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
INTEGRATION_MAX_TESTS=5
TEST_RE='(^|/)(tests?|specs?|__tests__|e2e|cypress)/|[._-](test|spec)\.[^/]+$|(^|/)test_[^/]+$|Tests?\.[^/.]+$'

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
integration_ready=""
cleanup() {
  rm -f "$list" "$list.pkgs" "$list.rest" "$list.out" "$list.it" \
    "$list.tests" "$list.force" "$list.forced" "$list.rest.inc" "$list.rest.all"
  if [ "$integration_ready" = yes ] && command -v gates_integration_down >/dev/null 2>&1; then
    gates_integration_down || echo "gates: gates_integration_down failed" >&2
  fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM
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

integration_config() {
  for c in "$1"/vitest.integration.config.*; do
    [ -f "$c" ] && { basename "$c"; return 0; }
  done
  return 1
}

# Not `vitest related`: when the tests reach the file through a composition module, related
# picks up the whole integration suite for every mutant. Importers only stand in for a missing
# sibling, since a shared module is imported by most of the suite.
integration_tests_for() {
  _it_pkg="$2"
  integration_config "$_it_pkg" >/dev/null || return 0
  _it_stem="${1#"$_it_pkg"/}"
  _it_stem="${_it_stem%.*}"
  _it_name="$(basename "$_it_stem")"
  (
    cd "$_it_pkg" || exit 0
    _it_found=""
    for t in "$_it_stem".integration.test.*; do
      [ -f "$t" ] && { printf '%s\n' "$t"; _it_found=yes; }
    done
    [ -n "$_it_found" ] && exit 0
    grep -rlE --include='*.integration.test.*' --exclude-dir=node_modules \
      "from ['\"]\\.{1,2}/([^'\"]*/)?$_it_name(\\.[jt]sx?)?['\"]" . 2>/dev/null | sed 's#^\./##'
  ) | sort -u
}

# Integration tests need a database the gate may empty. ~/runs/<repo>/gates.env provides it:
# gates_integration_up exports the env for a throwaway database, gates_integration_down drops it.
# Without them the shared local database would be truncated once per mutant, so nothing runs.
integration_up() {
  case "$integration_ready" in
    yes) return 0 ;;
    no) return 1 ;;
  esac
  integration_ready=no
  command -v gates_integration_up >/dev/null 2>&1 || return 1
  if gates_integration_up; then
    integration_ready=yes
    return 0
  fi
  echo "gates: gates_integration_up failed; integration tests not run" >&2
  return 1
}

integration_skipped() {
  echo "gates: integration tests not run for $1: ~/runs/$repo/gates.env has no working gates_integration_up"
}

# The tools keep only the last record they read for a file, so two reports can't sit side by side.
merge_lcov() {
  awk '
    /^SF:/ { file = substr($0, 4); if (!(file in seen)) { seen[file] = 1; names[++n] = file }; next }
    /^DA:/ {
      split(substr($0, 4), a, ","); key = file SUBSEP a[1]
      if (!(key in da)) { lines[file] = lines[file] " " a[1]; da[key] = 0 }
      if (a[2] + 0 > da[key]) da[key] = a[2] + 0
      next
    }
    /^BRDA:/ {
      split(substr($0, 6), a, ","); id = a[1] "," a[2] "," a[3]; key = file SUBSEP id
      if (!(key in br)) { branches[file] = branches[file] " " id; br[key] = "-" }
      if (a[4] != "-" && (br[key] == "-" || a[4] + 0 > br[key] + 0)) br[key] = a[4]
      next
    }
    END {
      for (i = 1; i <= n; i++) {
        f = names[i]; print "SF:" f
        c = split(lines[f], ls, " "); for (j = 1; j <= c; j++) print "DA:" ls[j] "," da[f SUBSEP ls[j]]
        c = split(branches[f], bs, " "); for (j = 1; j <= c; j++) print "BRDA:" bs[j] "," br[f SUBSEP bs[j]]
        print "end_of_record"
      }
    }
  ' "$@"
}

integration_coverage() {
  _ic_pkg="$1"
  _ic_cfg="$(integration_config "$_ic_pkg")" || return 0
  if [ -n "$since" ]; then
    while IFS= read -r f; do
      [ "$(package_of "$f")" = "$_ic_pkg" ] || continue
      _ic_tests="$(integration_tests_for "$f" "$_ic_pkg")"
      [ "$(printf '%s\n' "$_ic_tests" | grep -c .)" -le "$INTEGRATION_MAX_TESTS" ] && printf '%s\n' "$_ic_tests"
    done <"$list" | grep . | sort -u >"$list.it"
  else
    (cd "$_ic_pkg" && find . -name '*.integration.test.*' -not -path '*/node_modules/*' | sed 's#^\./##') >"$list.it"
  fi
  if [ ! -s "$list.it" ]; then rm -f "$list.it"; return 0; fi
  if ! integration_up; then
    integration_skipped "$_ic_pkg"
    rm -f "$list.it"
    return 0
  fi
  _ic_out="$top/target/coverage-integration/$(printf '%s' "$_ic_pkg" | sed 's#/#__#g')"
  rm -rf "$_ic_out"
  # shellcheck disable=SC2046
  (cd "$_ic_pkg" && npx vitest run --config "$_ic_cfg" --coverage --coverage.reporter=lcov \
    "--coverage.reportsDirectory=$_ic_out" --coverage.reportOnFailure=true $(cat "$list.it") >/dev/null 2>&1) ||
    echo "gates: integration coverage run failed in $_ic_pkg" >&2
  if [ -f "$_ic_out/lcov.info" ]; then
    mkdir -p "$2"
    if [ -f "$2/lcov.info" ]; then
      merge_lcov "$2/lcov.info" "$_ic_out/lcov.info" >"$2/lcov.merged" && mv "$2/lcov.merged" "$2/lcov.info"
    else
      cp "$_ic_out/lcov.info" "$2/lcov.info"
    fi
  fi
  rm -rf "$_ic_out" "$list.it"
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
    integration_coverage "$pkg" "$out"
  done <"$list.pkgs"
}

if [ "$gate" != dry ] && workspace_coverage "$@"; then
  set -- --use-existing-coverage "$@"
fi

case "$gate" in
  crap)
    # Not xargs: it turns crapper's exit 2 (over the threshold) into 1.
    if [ -n "$since" ]; then
      set -f
      old_ifs=$IFS
      IFS='
'
      set -- "$@" $(cat "$list")
      IFS=$old_ifs
      set +f
    fi
    "$DIR/crapper/crapper" --threshold "$CRAP_THRESHOLD" "$@"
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
    # mutator's snapshot keys on a function's text, so a mutant killed before stays KILLED after
    # its test is weakened or deleted. A file whose tests changed gets --mutate-all; the rest
    # keep the differential run.
    unit_of() {
      _uo_d="$(dirname "$1")"
      while [ "$_uo_d" != "." ] && [ ! -f "$_uo_d/package.json" ] && [ ! -f "$_uo_d/Cargo.toml" ] &&
        [ ! -f "$_uo_d/go.mod" ] && [ ! -f "$_uo_d/pyproject.toml" ]; do
        _uo_d="$(dirname "$_uo_d")"
      done
      printf '%s\n' "$_uo_d"
    }
    test_key() {
      _tk_dir="$(dirname "$1")"
      _tk_base="$(basename "$1")"
      case "$_tk_dir" in
        */__tests__) _tk_dir="${_tk_dir%/__tests__}" ;;
        __tests__) _tk_dir=. ;;
      esac
      case "$_tk_base" in
        test_*) _tk_stem="${_tk_base#test_}"; _tk_stem="${_tk_stem%.*}" ;;
        *) _tk_stem="$(printf '%s\n' "$_tk_base" |
          sed -E 's/([._-]integration)?[._-](test|spec)\.[^.]+$//; s/Tests?\.[^.]+$//')" ;;
      esac
      printf '%s/%s\n' "$_tk_dir" "$_tk_stem"
    }
    inline_tests_changed() {
      case "$1" in *.rs) ;; *) return 1 ;; esac
      _itc_line="$(grep -n -m1 '#\[cfg(test)\]' "$1" | cut -d: -f1)"
      if [ -z "$_itc_line" ]; then
        git show "$base:$1" 2>/dev/null | grep -q '#\[cfg(test)\]'
        return
      fi
      git diff -U0 "$base" -- "$1" | awk -v t="$_itc_line" '
        /^@@/ {
          split($3, a, ","); c = substr(a[1], 2) + 0; d = (a[2] == "") ? 1 : a[2] + 0
          if (c + (d > 0 ? d - 1 : 0) >= t) found = 1
        }
        END { exit found ? 0 : 1 }'
    }
    : >"$list.force"
    case " $* " in
      *" --mutate-all "* | *" --scan "*) ;;
      *)
        {
          git diff --name-only --diff-filter=AMDR "$base"
          git ls-files --others --exclude-standard
        } | sort -u | grep -E "$TEST_RE" | grep -Ev '(^|/)(node_modules|vendor)/' >"$list.tests" || true
        while IFS= read -r t; do
          key="$(test_key "$t")"
          hit=""
          while IFS= read -r f; do
            if [ "$(dirname "$f")/$(basename "${f%.*}")" = "$key" ]; then
              printf '%s\t%s\n' "$f" "$t" >>"$list.force"
              hit=yes
            fi
          done <"$list"
          if [ -z "$hit" ]; then
            unit="$(unit_of "$t")"
            while IFS= read -r f; do
              if [ "$(unit_of "$f")" = "$unit" ]; then printf '%s\t%s\n' "$f" "$t" >>"$list.force"; fi
            done <"$list"
          fi
        done <"$list.tests"
        while IFS= read -r f; do
          if inline_tests_changed "$f"; then printf '%s\t%s\n' "$f" "its inline tests" >>"$list.force"; fi
        done <"$list"
        ;;
    esac
    cut -f1 "$list.force" | sort -u >"$list.forced"
    while IFS= read -r f; do
      why="$(awk -F '\t' -v f="$f" '$1 == f { print $2 }' "$list.force" | sort -u | head -3 | paste -sd, -)"
      echo "gates: killed mutants re-run for $f: tests changed ($why)"
    done <"$list.forced"
    # Each worker is a copy of the repo with most files linked, so turbo and commands that
    # run several packages fail inside it. In a workspace, each Vitest package's files get
    # their own run with only the tests that import them, unless the caller gave a command.
    : >"$list.rest"
    case " $* " in
      *" --test-command "* | *" --test-command="*) cp "$list" "$list.rest" ;;
      *)
        while IFS= read -r f; do
          pkg="$(package_of "$f")"
          if grep -qxF "$f" "$list.forced"; then all=--mutate-all; else all=""; fi
          if in_workspace && [ "$pkg" != "." ] &&
            { ls "$pkg"/vitest.config.* >/dev/null 2>&1 || grep -q '"vitest"' "$pkg/package.json"; }; then
            cmd="cd $pkg && npx vitest related --run ${f#"$pkg"/}"
            tests="$(integration_tests_for "$f" "$pkg" | tr '\n' ' ')"
            count="$(printf '%s' "$tests" | wc -w | tr -d ' ')"
            if [ -z "$tests" ]; then
              mutate_run "$f" $all "$@" --test-command "$cmd"
            elif [ "$count" -gt "$INTEGRATION_MAX_TESTS" ]; then
              echo "gates: integration tests not run for $f: $count import it, over INTEGRATION_MAX_TESTS=$INTEGRATION_MAX_TESTS"
              mutate_run "$f" $all "$@" --test-command "$cmd"
            elif integration_up; then
              # One worker: every mutant's tests empty the same database.
              mutate_run "$f" $all "$@" --max-workers 1 --test-command \
                "$cmd --passWithNoTests && npx vitest run --config $(integration_config "$pkg") $tests"
            else
              integration_skipped "$f"
              mutate_run "$f" $all "$@" --test-command "$cmd"
            fi
          else
            printf '%s\n' "$f" >>"$list.rest"
          fi
        done <"$list"
        ;;
    esac
    run_rest() {
      _rr_list="$1"
      shift
      [ -s "$_rr_list" ] || return 0
      set -f
      old_ifs=$IFS
      IFS='
'
      set -- $(cat "$_rr_list") "$@"
      IFS=$old_ifs
      set +f
      mutate_run "$@"
    }
    grep -vxFf "$list.forced" "$list.rest" >"$list.rest.inc" || true
    grep -xFf "$list.forced" "$list.rest" >"$list.rest.all" || true
    run_rest "$list.rest.inc" "$@"
    run_rest "$list.rest.all" --mutate-all "$@"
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
