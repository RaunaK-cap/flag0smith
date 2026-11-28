# Test run: the whole job on Flagsmith Cloud

Recorded on 2026-11-29 (Development environment, a copy of the `cloudnote-demo` React app). It shows every command the agent runs and **everything it reads back**, from an empty flag to an archived one. Real Flagsmith: real flag, experiment, SDK traffic and Bayesian results.

| | Tokens (GPT o200k tokenizer) |
|---|---|
| `SKILL.md` (loaded once) | 1,761 |
| Every command + all output below | 1,242 |
| **Whole job** | **≈ 3,000** |
| `references/*` | 0 (only read when a step fails) |

Wall time: about 4 minutes, most of it waiting for Flagsmith's results refresh.

```text
$ exp.sh check
env: Development (project 56699)
warehouse: flagsmith created, 10916 events so far
running: none
repo: app on main

$ exp.sh create pricing_cta checkout_cta start_trial="Start free trial" --hypothesis "If the button says Start free trial instead of Buy, more visitors click it"
DRY RUN: would create flag 'pricing_cta' (control + start_trial), metric 'checkout_cta' (occurrence, up is good), experiment: 100% of users join, 50% of them per variant (not started).
Show this to the human. Re-run with --apply only after they say yes.

$ exp.sh create pricing_cta checkout_cta start_trial="Start free trial" --hypothesis "If the button says Start free trial instead of Buy, more visitors click it" --apply
created: experiment 1790 on flag pricing_cta (id 308439), metric checkout_cta (id 1839). Not started.
next: exp.sh wire pricing_cta checkout_cta -> code change + PR -> after deploy: exp.sh start 1790

$ exp.sh wire pricing_cta checkout_cta
stack: React (@flagsmith/flagsmith >= 12.4; FlagsmithProvider options: identity: userId, enableEvents: true)
  const flag = useExperiment('pricing_cta')      // from '@flagsmith/flagsmith/react'; null until flags load; records the exposure
  const variant = flag?.value ?? 'control'
  useFlagsmith().trackEvent('checkout_cta')      // where success happens
  If you read it with flagsmith.getExperimentFlag yourself: flags load AFTER the first render, so read it in a useEffect.
rules: same user id for both calls; 'checkout_cta' spelled exactly; control's code path unchanged; no Flagsmith key in git.
the app already sets up Flagsmith in 1 place(s): reuse that client, just make sure events are on.

$ exp.sh start 1790 --apply
ERROR: no code in this repo reads 'pricing_cta'. Merge and deploy the code first (FORCE_START=yes if it lives in another repo).

# (agent wires the code, PR merged)

$ exp.sh start 1790
DRY RUN: would start experiment 1790 on 'pricing_cta': real users start getting variants and the flag is locked.
Show this to the human. Re-run with --apply only after they say yes.

$ exp.sh start 1790 --apply
started: experiment 1790 is running
next: exp.sh verify pricing_cta, then exp.sh watch 1790

$ exp.sh verify pricing_cta
20 sample users get: Start free trial=13, control=7

$ exp.sh traffic 1790 3000 --apply
sent: control 243/1490 | start_trial 301/1510
next: wait ~1 minute for events to land, then exp.sh watch 1790

$ exp.sh watch 1790 9
control 243/1490 = 16.3% | start_trial 301/1510 = 19.9%
start_trial vs control: +22.2% (95% range 3.5 to 41), 99% chance to beat control
as of 2026-11-28T20:31:45.805510Z
verdict: WINNER start_trial. Ask the human, then: exp.sh finish 1790 start_trial

$ exp.sh finish 1790 start_trial
DRY RUN: would end experiment 1790 and give 'start_trial' to everyone. This cannot be undone: an ended experiment cannot restart.
Show this to the human. Re-run with --apply only after they say yes.

$ exp.sh finish 1790 start_trial --apply
finished: experiment 1790 is completed
rolled out: everyone now gets 'start_trial'
code to clean up (1 line(s)):
components/pricing-cta.tsx:4:  const label = useExperiment("pricing_cta", "control");
next: PR that keeps only the 'start_trial' path and removes the flag calls; after merge: exp.sh cleanup pricing_cta

# (agent opens the cleanup PR, merged)

$ exp.sh cleanup pricing_cta
DRY RUN: would archive flag 'pricing_cta' (hidden everywhere; undo with: flagsmith feature update pricing_cta --unarchive).
Show this to the human. Re-run with --apply only after they say yes.

$ exp.sh cleanup pricing_cta --apply
archived: pricing_cta. Undo: flagsmith feature update pricing_cta --unarchive

$ exp.sh log
2026-11-28T20:28:19Z	Development	raunak	create flag 'pricing_cta' (control + start_trial), metric 'checkout_cta' (occurrence, up is good), experiment: 100% of users join, 50% of them per variant (not started)
2026-11-28T20:28:52Z	Development	raunak	start experiment 1790 on 'pricing_cta': real users start getting variants and the flag is locked
2026-11-28T20:29:19Z	Development	raunak	send 3000 fake users to experiment 1790 in 'Development' (test environments only)
2026-11-28T20:32:05Z	Development	raunak	end experiment 1790 and give 'start_trial' to everyone. This cannot be undone: an ended experiment cannot restart
2026-11-28T20:32:15Z	Development	raunak	archive flag 'pricing_cta' (hidden everywhere; undo with: flagsmith feature update pricing_cta --unarchive)

```

Two output fixes made after this run, both shown above in their fixed form:
- The CLI's own `✓ Created...` lines are now silenced.
- `verify` now prints variant values that contain spaces in full (the recording printed `Start=13`).

What the safety rules did in this run:
- `start` **refused** before any code read the flag. It passed only once the code was committed.
- Every change showed a `DRY RUN:` line first.
- `finish` listed the exact code line to remove, and `cleanup` archived the flag only after that line was gone. In an earlier test it refused while the line was still there.
- `log` holds an audit line for every applied change.
