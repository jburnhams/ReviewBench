#!/usr/bin/env bash
# Upstream's judge (npm run judge, unmodified) with every model call going through strata-models.
# Usage: runners/judge.sh <run-dir> <strata-models chat model> [extra judge args, e.g. --limit 1]
# Calls go to strata-models as bulk work by default (priority normal: a Claude model answers through its batch API at
# half price, usually within minutes, and the endpoint waits for it). Nothing is in a hurry. Because every call then waits,
# the judge runs many PRs at once (JUDGE_CONCURRENCY, default 16) and each call may wait up to JUDGE_TIMEOUT_MS (default
# two hours). RB_PRIORITY=high answers each call at once at full price (a smoke test of one PR).
# Reads <run-dir>/findings, writes <run-dir>/scoring/results*.json. Needs STRATA_MODELS_URL (default http://localhost:8366).
set -euo pipefail
[ $# -ge 2 ] || { sed -n '2,4p' "$0" >&2; exit 2; }
run="$(cd "$1" && pwd)"; model="$2"; shift 2
here="$(cd "$(dirname "$0")/.." && pwd)"
url="${STRATA_MODELS_URL:-http://localhost:8366}"
priority="${RB_PRIORITY:-normal}"; timeout_ms="${JUDGE_TIMEOUT_MS:-7200000}"
agent_dir="$run/.judge"; mkdir -p "$agent_dir" "$run/scoring"
# The key is ignored by strata-models (it holds the provider keys); pi insists on one. Costs are read from the
# response's usage.cost_usd by strata-models itself, so pi's per-token cost stays zero.
cat > "$agent_dir/models.json" <<J
{ "providers": { "strata": {
    "baseUrl": "$url/v1", "api": "openai-completions", "apiKey": "strata-models",
    "headers": { "X-Strata-App": "reviewbench-judge", "X-Strata-Priority": "$priority", "X-Strata-Timeout": "$((timeout_ms / 1000))" },
    "compat": { "supportsDeveloperRole": false, "supportsReasoningEffort": true },
    "models": [ { "id": "$model", "reasoning": true, "contextWindow": 200000, "maxTokens": 32000 } ] } } }
J
cd "$here"
REVIEW_BENCH_JUDGE_TIMEOUT_MS="$timeout_ms" PI_CODING_AGENT_DIR="$agent_dir" npm run judge -- --candidate "$run/findings" --provider strata --model "$model" \
  --repo-dir "${RB_REPOS:-$run/.judge-repos}" --output "$run/scoring/results.json" --concurrency "${JUDGE_CONCURRENCY:-16}" "$@"
