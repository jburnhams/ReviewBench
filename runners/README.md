# runners/: running ReviewBench with strata-models, without Docker

This is a public fork of review-bench/ReviewBench, pinned to upstream commit `83b03d3`. **Everything under
`scripts/`, `docs/`, `golden/`, `corpus/` and `schema/` is upstream's and must stay unmodified**, so scores follow
their methodology exactly. Only `runners/` and `.gitignore` are ours.

**No result, finding, score, session log or checkpoint is ever committed here** (the repo is public). Outputs go to a
run directory outside the checkout (`RB_RUNS`, default `~/reviewbench-runs`), which is committed to the private
`jburnhams/reviewbench-results`.

## Judge through strata-models: `runners/judge.sh`

Their judge runs on the pi SDK, which takes custom providers from `models.json`. `judge.sh` writes one that points at
strata-models' `/v1/chat/completions` (tool calls included) and runs `npm run judge` with upstream's code untouched.

```sh
STRATA_MODELS_URL=http://localhost:8366 runners/judge.sh <run-dir> <model> [judge args...]
# model: a chat-role model in strata-models' registry, e.g. claude-sonnet-5-5-api (nearest to the leaderboard's Sonnet 5)
```

Known differences from upstream's direct provider call, to read results with: strata-models does not pass pi's
thinking level (the matcher asks for low, the classifier for medium) or temperature on to the model; it names the
model in the registry, so check that id is what you mean. Compare a few judgements with and without the gateway
before trusting a number.

## Reviewer without a container: `runners/run-local.sh`

Same checkout, diff, `pr.json` and `RB_*` variables as `scripts/try-agent.sh` (mirror first, upstream as fallback),
but runs a command on the host instead of `docker run`. It does not enforce the benchmark's network allowlist or time
limit, as upstream's script does not either. Findings land in `<run-dir>/findings/<pr key>.json`.

```sh
runners/run-local.sh <run-dir> [--set test|full] [--pr N] -- <command...>
```
