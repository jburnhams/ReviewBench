#!/usr/bin/env bash
# try-agent.sh without Docker: the same mirror checkout, diff, pr.json, RB_* variables and findings checks, but the
# reviewer is a command run on the host. Usage: runners/run-local.sh <run-dir> [--set test|full] [--pr N] -- <cmd...>
# The command reads RB_REPO (checkout at head, .git kept), RB_DIFF, RB_PR_JSON, RB_BASE, RB_HEAD, RB_NWO,
# RB_PR_NUMBER and writes the findings JSON of AGENT_CONTRACT.md to RB_OUT.
set -euo pipefail
[ $# -ge 3 ] || { sed -n '2,5p' "$0" >&2; exit 2; }
run="$(mkdir -p "$1" && cd "$1" && pwd)"; shift
set_name=test; only=""
while [ $# -gt 0 ] && [ "$1" != "--" ]; do
  case "$1" in
    --set) set_name="$2"; shift 2 ;;
    --pr) only="$2"; shift 2 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
shift  # the --
[ $# -ge 1 ] || { echo "no reviewer command after --" >&2; exit 2; }
here="$(cd "$(dirname "$0")/.." && pwd)"
case "$set_name" in
  test) manifest="$here/corpus/test/test.json" ;;
  full) manifest="$here/corpus/manifest.json" ;;
  *) echo "--set must be test or full" >&2; exit 2 ;;
esac
work="${RB_WORK:-$run/.work}"; out_dir="$run/findings"
mkdir -p "$work/repos" "$out_dir"
mirror_org="${MIRROR_ORG:-review-bench}"

has_commits() { local d="$1"; shift; local s; for s in "$@"; do GIT_NO_LAZY_FETCH=1 git -C "$d" cat-file -e "$s^{commit}" 2>/dev/null || return 1; done; }

count=$(jq length "$manifest")
indices=$(if [ -n "$only" ]; then echo "$only"; else seq 0 $((count - 1)); fi)
passed=0; failed=0
for i in $indices; do
  entry=$(jq -c ".[$i]" "$manifest")
  nwo=$(jq -r .nwo <<<"$entry"); pr=$(jq -r .pr_number <<<"$entry")
  base=$(jq -r .base <<<"$entry"); head=$(jq -r .head <<<"$entry")
  key="${nwo/\//_}_${pr}-${head:0:8}"; repo="$work/repos/${nwo/\//_}"
  echo "== [$i] $nwo#$pr ($key)" >&2
  [ -d "$repo/.git" ] || git init -q "$repo"
  git -C "$repo" remote remove origin 2>/dev/null || true; git -C "$repo" remote remove upstream 2>/dev/null || true
  git -C "$repo" remote add origin "https://github.com/$mirror_org/${nwo/\//_}.git"
  git -C "$repo" remote add upstream "https://github.com/$nwo.git"
  if ! has_commits "$repo" "$base" "$head"; then
    GIT_LFS_SKIP_SMUDGE=1 git -C "$repo" fetch -q --filter=blob:none origin "$base" "$head" 2>/dev/null || true
  fi
  if ! has_commits "$repo" "$base" "$head"; then
    echo "   mirror lacks $base or $head; trying upstream" >&2
    GIT_LFS_SKIP_SMUDGE=1 git -C "$repo" fetch -q --filter=blob:none upstream "$base" "pull/$pr/head" 2>/dev/null \
      || GIT_LFS_SKIP_SMUDGE=1 git -C "$repo" fetch -q --filter=blob:none upstream "$base" "$head" 2>/dev/null || true
  fi
  has_commits "$repo" "$base" "$head" || { echo "   FAIL: could not fetch base and head" >&2; failed=$((failed+1)); continue; }
  GIT_LFS_SKIP_SMUDGE=1 git -C "$repo" checkout -q --force --detach "$head"; git -C "$repo" clean -qfdx
  pr_dir="$work/pr/$key"; out="$work/out/$key"; rm -rf "$pr_dir" "$out"; mkdir -p "$pr_dir" "$out"
  git -C "$repo" diff "$base...$head" > "$pr_dir/diff.patch"
  jq '{repo, pr_number: (.pr_number | tonumber), base, head, nwo, title, body}' <<<"$entry" > "$pr_dir/pr.json"
  status=0; started=$(date +%s%3N)
  RB_NWO="$nwo" RB_PR_NUMBER="$pr" RB_BASE="$base" RB_HEAD="$head" RB_AGENT="${RB_AGENT:-strata-agent}" RB_REPO="$repo" \
    RB_DIFF="$pr_dir/diff.patch" RB_PR_JSON="$pr_dir/pr.json" RB_OUT="$out/findings.json" RB_ATTEMPT=1 "$@" || status=$?
  ms=$(( $(date +%s%3N) - started ))
  file="$out/findings.json"
  [ "$status" -eq 0 ] || { echo "   FAIL: exit code $status" >&2; failed=$((failed+1)); continue; }
  jq -e . "$file" >/dev/null 2>&1 || { echo "   FAIL: no valid JSON at RB_OUT" >&2; failed=$((failed+1)); continue; }
  problem=$(jq -r --arg head "$head" --argjson pr "$pr" '
    if .pr.head != $head then "pr.head is not RB_HEAD"
    elif (.pr.pr_number | tonumber? // null) != $pr then "pr.pr_number is not RB_PR_NUMBER"
    elif (.findings | type) != "array" then "findings is not an array"
    else ([.findings[] | select((.file | type) != "string" or (.start_line | type) != "number" or (.end_line | type) != "number" or (.message | type) != "string" or (.file | startswith("./") or startswith("/")))] | length) as $bad
      | if $bad > 0 then "\($bad) bad finding(s)" else "" end end' "$file")
  [ -z "$problem" ] || { echo "   FAIL: $problem" >&2; failed=$((failed+1)); continue; }
  # usage.time_in_ms is a documented optional field (docs/JUDGING_INPUT.md); keep any usage the reviewer wrote.
  jq --argjson ms "$ms" '.usage = ((.usage // {}) + {time_in_ms: (.usage.time_in_ms // $ms)})' "$file" > "$out_dir/$key.json"
  echo "   ok: $(jq '.findings | length' "$file") finding(s), ${ms} ms" >&2; passed=$((passed+1))
done
echo "passed $passed, failed $failed; findings in $out_dir" >&2
[ "$failed" -eq 0 ]
