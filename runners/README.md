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

Needs strata-models with the chat-endpoint changes of strata-models PR 284 (streaming, OpenAI finish reasons, `max_completion_tokens`,
`reasoning_effort`, `temperature`, `X-Strata-Priority`). By default the judge's calls are bulk work (`X-Strata-Priority: normal`:
a Claude model answers through its batch API at half price and the endpoint waits), so it runs 16 PRs at once and allows each
call two hours (`JUDGE_CONCURRENCY`, `JUDGE_TIMEOUT_MS`); `RB_PRIORITY=high` answers each call at once at full price, for a smoke
test of one PR. Remaining difference from upstream's direct call: the model is named in strata-models' registry, so check that id
is the one you mean (the leaderboard judge is Claude Sonnet 5; our nearest is `claude-sonnet-5-5-api`). Compare a few judgements
with and without the gateway before trusting a number.

## Reviewer without a container: `runners/run-local.sh`

Same checkout, diff, `pr.json` and `RB_*` variables as `scripts/try-agent.sh` (mirror first, upstream as fallback; full fetches, since a blobless clone breaks the reviewer's own checkout),
but runs a command on the host instead of `docker run`. It does not enforce the benchmark's network allowlist or time
limit, as upstream's script does not either. Findings land in `<run-dir>/findings/<pr key>.json`.

```sh
runners/run-local.sh <run-dir> [--set test|full] [--pr N] -- <command...>
```
