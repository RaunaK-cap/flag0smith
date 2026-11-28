---
name: flagsmith-experiment-lifecycle
description: Run a complete A/B test with Flagsmith Experimentation through the Flagsmith CLI, from a product question to a rolled-out winner and cleaned-up code. Plans the hypothesis, creates the multivariate flag, keyed variants, metric and experiment, wires the SDK into the app (JS, React, Node, Python, Java, Go, Flutter), starts it only after the code ships, verifies the split, reads Bayesian results, rolls the winner out to everyone after a human says yes, removes the dead code and archives the flag. Use when someone asks to A/B test, experiment, split test, compare two versions, "see which converts better", roll out an experiment winner, or clean up an experiment flag with Flagsmith.
license: MIT
compatibility: Needs the Flagsmith CLI v2+ (logged in, or FLAGSMITH_API_KEY), bash, git, and a Flagsmith environment with a connected warehouse (Experimentation beta). Works with Flagsmith Cloud and self-hosted (FLAGSMITH_API_URL). Optional test traffic needs Node.js 18+.
metadata:
  author: Raunak
  version: "2.0"
---

# Flagsmith experiment lifecycle

You take an experiment from idea to finished: **plan -> create -> wire code -> start -> watch -> decide -> roll out -> clean up**.
All Flagsmith work goes through `scripts/exp.sh` (paths below are relative to this skill's folder). It wraps the Flagsmith CLI and prints 1-6 short lines per command. Run it; do not read its source, and do not call the raw API unless a step fails. Run `scripts/exp.sh` with no arguments for the command list.

## Safety rules (never skip)

1. Every command that changes Flagsmith is a **dry run** unless `--apply` is added. Show the human the `DRY RUN:` line and wait for a clear "yes" before re-running with `--apply`. One yes covers one command.
2. Production (environment name contains `prod` or `live`): `--apply` also needs `FLAGSMITH_CONFIRM_PROD=yes`. Set it only after the human confirms production by name. `traffic` never runs on production.
3. Never start an experiment before the code that reads the flag is merged and deployed. `start` refuses if no code in the repo reads the flag.
4. Never roll out on a `sample ratio mismatch` - the split is broken. Never archive a flag while code still reads it. `finish` and `cleanup` enforce both.
5. Never print, commit or copy keys. The CLI holds the credentials.
6. `finish` cannot be undone (an ended experiment cannot restart). Say so when you ask.
7. If a command fails, stop and show the human the exact error line. Check `references/troubleshooting.md` before trying anything else; do not guess.

## Steps

**1. Check.** `scripts/exp.sh check`
Stop and tell the human if: the CLI is missing or older than v2 (install: `curl -fsSL https://get.flagsmith.com | sh`), not logged in (they run `flagsmith login`), no environment (`flagsmith init`), or `warehouse: NONE`.

**2. Plan** (no tools, 4 lines). If the human did not say, ask ONE question: what to change, and what counts as success.
- Hypothesis: "If we <change>, <metric> goes up because <reason>."
- Flag: snake_case, e.g. `pricing_yearly_first`.
- Variants: 1-2 as `key=value` besides control. The flag's own value is **control**; `control` is not a variant key.
- Metric: ONE event that fires early in a visit (a click, a signup start), e.g. `checkout_click`. Find in the code where it happens.

**3. Create.** `scripts/exp.sh create <flag> <event> <key>=<value> --hypothesis "..."` -> human says yes -> same with `--apply`.
Options: `--split 50` (share of users who get variants), `--rollout 100` (share of all users in the test), `--metric count|sum|mean` (default `occurrence` = did it happen at least once), `--lower-is-better`. Note the experiment id it prints.

**4. Wire the app.** `scripts/exp.sh wire <flag> <event>` prints the exact SDK calls for this repo's stack. Then change the code:
- Read the flag with the **experiment** call (`getExperimentFlag` / `useExperiment` / `get_experiment_flag`) exactly where the user sees the change. It records the exposure.
- Call `trackEvent('<event>')` where success happens. Same user id for both. Event name exactly as created.
- Show variant only when the value matches; everything else keeps today's (control) behaviour.
- No unrelated edits. More languages and setup code: `references/sdk-wiring.md`.
Commit on a branch and open a PR (`gh pr create`). The human reviews, merges and deploys.

**5. Start.** After deploy, `git pull` then `scripts/exp.sh start <id>` -> yes -> `--apply`. Then `scripts/exp.sh verify <flag>` and check both variants appear.
Test environment and no real users yet? Offer `scripts/exp.sh traffic <id> 1000` (dry run, then `--apply`) to see it work in minutes.

**6. Watch.** `scripts/exp.sh watch <id>` waits on its own (up to 8 min) and prints results once there is a verdict. Results refresh at most every 5 minutes and need 50+ users and 5+ conversions per variant. If it prints "still ...", tell the human and check later. **Do not poll `results` in a loop**; that wastes tokens and hits the rate limit.

**7. Decide.** Read the `verdict:` line:
| Verdict | Do |
|---|---|
| `WINNER <key>` (>= 95% chance to beat control) | Ask: "Roll out <key> to everyone?" -> `finish <id> <key>` |
| `control wins` | Ask, then `finish <id> control` |
| `inconclusive` / `not enough data` | Keep running, or the human stops it with `finish <id> control` |
| `DO NOT ACT` (sample ratio mismatch) | Do nothing. Report it; check the code reads the flag the same way for everyone |

Problem in production while it runs? `scripts/exp.sh pause <id>` (everyone gets control) and tell the human.

**8. Roll out.** `scripts/exp.sh finish <id> <choice>` -> yes -> `--apply`. This IS the rollout: Flagsmith makes the choice the flag's value for everyone. No other step needed.

**9. Clean up.** `finish` lists the code lines that still read the flag. Open a PR that keeps only the winning path and removes the flag calls (keep `trackEvent` if the event is still useful). After it is merged and pulled: `scripts/exp.sh cleanup <flag>` -> yes -> `--apply` archives the flag (undo: `flagsmith feature update <flag> --unarchive`).
Optional flag-debt sweep: `scripts/exp.sh stale 30`.

## Final report to the human

End with one short block, plain words:
```
Tested: <hypothesis>
Experiment <id>: <variant> <rate>% vs control <rate>% (<lift>%, <chance>% chance to beat control)
Rolled out: <choice> to everyone. Cleanup PR: <link>. Flag archived: yes/no
Changes made: scripts/exp.sh log
```

## More (read only when needed)
- `references/concepts.md` - how Flagsmith flags, identities, experiments, metrics and the warehouse fit together.
- `references/sdk-wiring.md` - install, init, exposure and conversion code for JS, React, Node, Python, Java, Go, Flutter; self-hosted URLs.
- `references/troubleshooting.md` - every error this skill prints, and the fix.
- `references/cli.md` - the CLI and API calls `exp.sh` makes, to do a step by hand.
