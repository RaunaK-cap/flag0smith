# How Flagsmith Experimentation works

Read this only if a step is unclear. Source: docs.flagsmith.com/experimentation.

## The pieces

| Piece | What it is | Where it lives |
|---|---|---|
| Organisation -> Project -> Environment | An org has projects; a project has environments (Development, Production...). Flags are defined per project; their values are per environment. | `flagsmith.json` (from `flagsmith init`) binds a repo to one project + environment. |
| Environment key | The client-side SDK key of an environment. The app's SDK uses it; it is public (safe in a browser). | App config / env vars, never committed if server-side. |
| Feature flag | A switch plus an optional value. A **multivariate** flag also has variants. | `flagsmith feature ...` |
| Control | The flag's own value. Users who are not given a variant get it. It is not a variant. | `--value control` |
| Variant (variation) | An alternative value with a **key** (label). Exposures are counted by key: a variant with no key records nothing. | `flagsmith feature variant add --key` |
| Identity | One user, by an identifier you choose (user id, or a stable anonymous id). Bucketing is deterministic on it: the same identity always gets the same variant. | SDK `identity` / `identifier` |
| Exposure | The moment an identity is served a variant. It is what enrols them. The SDK's experiment call (`getExperimentFlag`, `useExperiment`) records it. Deduplicated per identity. | SDK |
| Event | Something the user did, e.g. `checkout_click`, sent with `trackEvent`. Case-sensitive. Only counts after the identity's first exposure. | SDK |
| Warehouse | Where events are stored and queried. Cloud has a managed one; self-hosted can use the Flagsmith database, ClickHouse, Databricks or PostgreSQL. Without one, events are rejected. | Environment settings |
| Metric | How events are scored per identity: **occurrence** (happened at least once), **count**, **sum** or **mean** (of the event `value`). Has a direction (up or down is good). Reusable. | `experiment-metrics` API |
| Experiment | Flag + metric + rollout. **Rollout %** = share of all identities who join; **split** = how joiners are shared between control and variants (control gets the rest). | `experiments` API |

## Lifecycle

```
created --start--> running --pause--> paused --start--> running --complete--> completed
```
- While **running**, the flag and its variants are **locked** (rollout % can still change, but that hurts validity).
- **Complete** ("End experiment") picks what everyone gets next: control, one variant, or disable (flag off). That choice becomes the environment default, results are frozen, the flag unlocks. A completed experiment **cannot restart**; make a new one.
- A flag can be in only **one** active experiment at a time.

## Results (Bayesian)

Results are computed on demand: refresh at most **once every 5 minutes**.
- **Lift / delta**: how much better the variant did than control, in %.
- **95% credible interval**: the range the true lift is in, with 95% certainty. If it crosses 0, it is inconclusive.
- **Chance to beat control** (win probability): at **95%+** Flagsmith recommends rolling the variant out.
- **Collecting data**: under 50 identities per variant (or under 5 conversions for occurrence metrics). Keep running.
- **Sample ratio mismatch (SRM)**: traffic did not split as configured (e.g. one variant crashes, or code reads the flag differently). Do not act on the results.
- Identities served more than one variant are quarantined (excluded). A few is normal; a growing number means users slip between variants.

## Good experiments

- One change, one primary metric, one clear hypothesis with the change, metric and expected size: "Showing yearly first increases checkout clicks by 15%."
- Pick a metric that fires early in a visit (a click, a first action) so you get data fast.
- Keep control's code path exactly as it was.
- After rolling out, delete the losing code and the flag call, then archive the flag. Old experiment flags are flag debt.
