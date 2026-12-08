#!/usr/bin/env bash
# Upstream's judge (npm run judge, unmodified) with every model call going through strata-models.
# Usage: runners/judge.sh <run-dir> <strata-models chat model> [extra judge args, e.g. --limit 1]
# Reads <run-dir>/findings, writes <run-dir>/scoring/results*.json. Needs STRATA_MODELS_URL (default http://localhost:8366).
set -euo pipefail
[ $# -ge 2 ] || { sed -n '2,4p' "$0" >&2; exit 2; }
run="$(cd "$1" && pwd)"; model="$2"; shift 2
here="$(cd "$(dirname "$0")/.." && pwd)"
url="${STRATA_MODELS_URL:-http://localhost:8366}"
agent_dir="$run/.judge"; mkdir -p "$agent_dir" "$run/scoring"
# The key is ignored by strata-models (it holds the provider keys); pi insists on one. Costs are read from the
# response's usage.cost_usd by strata-models itself, so pi's per-token cost stays zero.
cat > "$agent_dir/models.json" <<J
{ "providers": { "strata": {
    "baseUrl": "$url/v1", "api": "openai-completions", "apiKey": "strata-models",
    "headers": { "X-Strata-App": "reviewbench-judge" },
    "compat": { "supportsDeveloperRole": false, "supportsReasoningEffort": false },
    "models": [ { "id": "$model", "reasoning": false, "contextWindow": 200000, "maxTokens": 32000 } ] } } }
J
cd "$here"
PI_CODING_AGENT_DIR="$agent_dir" npm run judge -- --candidate "$run/findings" --provider strata --model "$model" \
  --repo-dir "${RB_REPOS:-$run/.judge-repos}" --output "$run/scoring/results.json" "$@"
