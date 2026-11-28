# Troubleshooting

## Messages from exp.sh

| Message | Meaning | Fix |
|---|---|---|
| `Flagsmith CLI missing` / `v2+ needed` | No CLI, or the old npm one | `curl -fsSL https://get.flagsmith.com | sh` (or `brew install Flagsmith/tap/flagsmith`) |
| `not logged in` | No credentials | Human runs `flagsmith login`. CI: `FLAGSMITH_API_KEY` (Master API key) |
| `no environment chosen` | Repo not bound | `flagsmith project list`, `flagsmith environment list`, then `flagsmith init --project <id> --environment <key>` |
| `warehouse: NONE` | Events would be rejected | Human connects one: docs.flagsmith.com/experimentation/connect-a-warehouse |
| `'control' is reserved` | A variant was called control | Rename it; control is the flag's own value |
| `already in experiment N` | One flag, one active experiment | Use experiment N, or `finish` it first |
| `no code in this repo reads '<flag>'` | Starting before the code ships | Merge + deploy + `git pull`. Code in another repo: `FORCE_START=yes` |
| `looks like production` | Safety stop | Ask the human; then `FLAGSMITH_CONFIRM_PROD=yes` for that one command |
| `never send fake traffic` | `traffic` on production | Use a test environment |
| `sample ratio mismatch` / `DO NOT ACT` | Split is broken | Do not finish with a variant. Check every path reads the flag the same way, nothing crashes for one variant, the rollout was not edited mid-test |
| `refusing: code still reads` | Archiving too early | Remove the listed lines (keep the winner), merge, pull, re-run |
| `still 'not enough data'` | Under 50 users / 5 conversions per variant | Wait. More traffic or a metric that fires earlier |
| `verify` shows only `control` | Experiment not running, or variants at 0% | `exp.sh check`; experiment must be `running` |

## No exposures in results
- Warehouse not connected (events are rejected).
- User not identified before the experiment call (exposures without identity are skipped).
- A variant has no key (create variants with `--key`; `exp.sh create` always does).
- Identity outside the rollout %.
- App exited before buffered events were sent (`flushEvents()` / `close()` / `max_buffer_items=1`).
- Used the normal flag call (`getValue`, `get_identity_flags`) instead of the experiment call.

## Conversions not counted
- Event name differs from the metric (case-sensitive), or a different identifier than the exposure.
- Event sent before the identity's first exposure (only post-exposure events count).
- Timestamps older than 10 days or more than 24h in the future; batch over 2 MiB.
- Self-hosted: SDK still sends events to Flagsmith Cloud. Set the events URL to `https://<host>/api/`.

## API errors
- `429` on results refresh: once per 5 minutes. Read the last snapshot (`exp.sh results` already does).
- `404` on an experiment: wrong id, or wrong environment bound (`flagsmith config`).
- Turn on the SDK's debug logging to see why an event was skipped (SDKs skip silently).
