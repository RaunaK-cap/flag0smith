# FlagPilot

**Ask a product question. AI agents run the whole A/B test in [Flagsmith](https://flagsmith.com), from idea to rolled-out winner and cleaned-up code, and a human approves every change.**

Built for the WeMakeDevs × Flagsmith hackathon **Toggle Wars**. One repo, two products:

| | **FlagPilot app** | **Agent Skill** |
|---|---|---|
| What | Web dashboard + 6 AI agents (OpenAI Agents SDK) | A skill folder any coding agent installs |
| For | A product person, in the browser | A developer in Claude Code, Codex, Cursor... |
| Flagsmith via | Admin API (32 tools) + Node SDK | **Flagsmith CLI** |
| Start | `bun run dev` | `npx skills add RaunaK-cap/flag0smith` |

---

## For judges: where each track lives

| Track | What we built | Look at |
|---|---|---|
| **01 Test Something Real** | A real A/B test on a real landing page (CloudNote pricing): *"Does showing yearly pricing first get more checkout clicks?"* Two versions behind a multivariate flag, `checkout_click` events from the SDK, Bayesian results from Flagsmith, the winner rolled out with the same flag. Simulated traffic through the real SDK, as the rules allow. | [§3 full example](#3-a-full-run), `cloudnote-demo` repo (`sections/pricing.tsx`, `lib/flagsmith.tsx`), `apps/simulator` |
| **02 AI Agents and Feature Flags** | 6 agents that plan, build, code (PRs), analyse, roll out and clean up. **Every change waits for a human Approve.** Live dashboard of every step. | [§4 agents](#4-the-agents-and-their-flagsmith-tools), `apps/agent/src/agents`, `apps/agent/src/tools` |
| **03 Open Source Flagsmith** | `docker compose up`: self-hosted Flagsmith with Experimentation turned on and the Flagsmith database as warehouse, plus FlagPilot. The Skill also works against it (`FLAGSMITH_API_URL`). | `docker-compose.yml`, [§9 setup](#9-setup) |
| **04 Agent Skills** | `flagsmith-experiment-lifecycle`: the **whole** experiment job on the Flagsmith CLI, from question to archived flag, with dry runs, production guards and an audit log. Installable with `npx skills`. | [§1 the Skill](#1-the-agent-skill-track-04), `skills/flagsmith-experiment-lifecycle/` |

---

## Contents

1. [The Agent Skill (Track 04)](#1-the-agent-skill-track-04)
2. [The problem](#2-the-problem)
3. [A full run](#3-a-full-run)
4. [The agents and their Flagsmith tools](#4-the-agents-and-their-flagsmith-tools)
5. [Every Flagsmith feature used](#5-every-flagsmith-feature-used)
6. [Architecture](#6-architecture)
7. [Folder structure](#7-folder-structure)
8. [Flagsmith in 1 minute](#8-flagsmith-in-1-minute)
9. [Setup](#9-setup)
10. [Run it](#10-run-it)
11. [Troubleshooting](#11-troubleshooting)
12. [Deploy](#12-deploy)

---

## 1. The Agent Skill (Track 04)

`skills/flagsmith-experiment-lifecycle` teaches any coding agent to run a complete Flagsmith experiment, following the [Agent Skills spec](https://agentskills.io/specification). Flagsmith's own [coding-agent prompt](https://docs.flagsmith.com/experimentation/set-up-with-a-coding-agent) stops once the experiment starts. This skill carries on: it watches results, rolls out the winner and removes the dead code.

### Install

```bash
npx skills add RaunaK-cap/flag0smith            # pick your agent(s) when asked
npx skills add RaunaK-cap/flag0smith -a claude-code -y
```

Needs the [Flagsmith CLI](https://docs.flagsmith.com/integrating-with-flagsmith/CLI) v2+ (`curl -fsSL https://get.flagsmith.com | sh`), `flagsmith login` + `flagsmith init` in your app repo, and an environment with a warehouse. Then ask your agent: *"A/B test yearly-first pricing with Flagsmith, success = checkout click."*

### What the agent does

```
check -> plan -> create -> wire code (PR) -> start -> verify -> watch -> finish (rollout) -> cleanup (PR + archive)
```

| Step | `scripts/exp.sh` | What it does with the CLI | Safety |
|---|---|---|---|
| Check | `check` | `flagsmith --version`, `auth status`, `config`, warehouse + running experiments via `flagsmith api`, current git repo | Stops early with the exact fix |
| Create | `create <flag> <event> key=value...` | `feature create`, `feature variant add --key`, metric + experiment via `flagsmith api --input -` | Dry run; refuses `control` as a key; refuses a 2nd experiment on one flag |
| Wire | `wire <flag> <event>` | Detects the stack (package.json, go.mod, requirements.txt, pom.xml, pubspec.yaml) and prints the exact SDK calls for JS, React, Node, Python, Java, Go or Flutter | Same id for exposure + event, control path unchanged |
| Start | `start <id>` | `flagsmith api .../start/` | **Refuses if `git grep` finds no code reading the flag** (no starting before deploy) |
| Verify | `verify <flag>` | `flagsmith evaluate <flag> --identity` for 20 sample users -> `Bold=10, control=10` | Proves the split works before waiting for data |
| Test traffic | `traffic <id> [users]` | Real `@flagsmith/nodejs` SDK, fake users | **Blocked on production** |
| Watch | `watch <id>` | Refreshes inside the script (Flagsmith allows 1 per 5 min) and prints **once** at the end | The agent spends no tokens polling |
| Results | `results <id>` | Rates, lift, 95% range, chance to beat control, verdict | Flags a **sample ratio mismatch** with "DO NOT ACT" |
| Finish | `finish <id> <choice>` | `experiments/<id>/complete/`: **this is the rollout** | Blocked on a broken split; warns if the choice is not the data's winner; lists the code to clean up |
| Cleanup | `cleanup <flag>` | `flagsmith feature update --archive` | **Refuses while `git grep` still finds the flag**; prints the undo command |
| Emergency | `pause <id>` | `experiments/<id>/pause/` | Everyone gets control at once |
| Flag debt | `stale [days]` | `feature list` + audit log API + `git grep` count | Read only |
| Audit | `log` | `.flagsmith-exp.log`: time, environment, user, change | Every `--apply` is recorded |

### How it scores on the Track 04 criteria

- **Completes the whole job**: idea → flag → code → start → results → rollout → code cleanup → archived flag. Tested end to end on Flagsmith Cloud (see the test run below).
- **Token efficiency**: every command prints **1-6 lines**, and `--jq` picks only the fields needed. `watch` waits inside bash instead of the agent polling. The whole recorded job came to **≈ 3,000 tokens** (see below). The 4 reference files are read only when a step fails.
- **Creative CLI use**: chains `flagsmith` with `git grep` (code-aware start and cleanup), `gh` (PRs), `flagsmith evaluate` (proves the split), `flagsmith config` (repo binding) and the audit API (stale flags).
- **Production safety**: dry run by default, and production also needs `FLAGSMITH_CONFIRM_PROD=yes`. No fake traffic on production, no start without code, no rollout on a broken split, no archive while code uses the flag. There's an audit log, and undo commands are printed.

### Test run (Flagsmith Cloud, Development environment)

Hypothesis: *"If the button says 'Start free trial' instead of 'Buy', more visitors click it."* Result: **start_trial 19.9% vs control 16.3%, +22.2%, 99% chance to beat control** → rolled out → code cleaned → flag archived. That took about 4 minutes.

| Token count for the whole job (GPT o200k tokenizer) | |
|---|---|
| `SKILL.md`, loaded once | 1,761 |
| Every command the agent ran + everything it read back | 1,242 |
| **Total** | **≈ 3,000 tokens** |

Every line of that run, including the safety stops: [skills/flagsmith-experiment-lifecycle/TEST-RUN.md](skills/flagsmith-experiment-lifecycle/TEST-RUN.md).

### Files

| File | Purpose |
|---|---|
| `SKILL.md` | The step-by-step guide the agent follows, with its safety rules and final report |
| `scripts/exp.sh` | One command per step, built on the Flagsmith CLI |
| `scripts/simulate.mjs` | Test traffic through the real Node SDK |
| `references/concepts.md` | How flags, identities, experiments, metrics, warehouse and the stats fit together |
| `references/sdk-wiring.md` | Install, init, exposure and conversion code for 7 SDKs, plus self-hosted URLs |
| `references/troubleshooting.md` | Every error message, with its cause and fix |
| `references/cli.md` | The raw CLI/API call behind each step, to do it by hand |

---

## 2. The problem

Running **one** A/B test properly takes a lot of manual work across 3 tools:

> decide what to test → create flag + variants → write the code → create metric + experiment → wait for traffic → read the statistics → roll out the winner → delete the old code

It takes days, and most teams stop halfway. Flags then pile up and nobody cleans them up. **FlagPilot turns that into one question and a few Approve clicks.** The Skill gives a coding agent the same job, safely.

## 3. A full run

You type: **"Will showing yearly pricing first get more checkout clicks?"**

| # | Who | What happens | Where you see it |
|---|---|---|---|
| 1 | **Planner** | Plan: control = monthly first, `yearly_first` = yearly first, metric `checkout_click`. | Chat |
| 2 | **Flag engineer** | Creates the multivariate flag and its keyed variant. ⏸ *approval* | Flagsmith → Features |
| 3 | **Coder** | Reads the landing-page repo, writes the variant code, **opens a PR**. | PR card → GitHub |
| 4 | **You** | Review and **merge**. Vercel deploys. | GitHub |
| 5 | **Flag engineer** | Creates the metric + experiment and starts it. ⏸ *approval* | Flagsmith → Experiments |
| 6 | **Simulator** | 3,000 fake visitors through the real SDK. The new version has a hidden +40% lift on a 15% base rate, which the agents never see. | Live traffic chart |
| 7 | **Analyst** | Reads Flagsmith's results: *"Yearly first: +42%, 99.9% chance to win."* | Results card |
| 8 | **Janitor** | Ends the experiment and rolls the winner out to everyone. ⏸ *approval* | Flagsmith |
| 9 | **Coder** | Opens a **cleanup PR** that removes the losing code and the flag check. | PR card |

Other things you can ask: *"Which flags look stale?"*, *"Roll out new_signup_form to 10% of users"*, *"Compare Development and Production flags"*.

## 4. The agents and their Flagsmith tools

One **orchestrator** reads your request and hands each step to a specialist. Each agent only gets the tools it needs (`apps/agent/src/tools/index.ts`). **Every tool marked ✋ pauses for a human Approve.** All agents run on OpenAI **gpt-5-mini** with low reasoning effort (cheap and fast). `OPENAI_MODEL` overrides the model.

| Agent | Job | Tools |
|---|---|---|
| **Orchestrator** | Runs the 7-step plan, talks to you in plain English | `start_experiment` ✋, `get_experiment`, `pull_request_status`, `start_traffic`, `stop_traffic`, `traffic_status`, plus the 5 agents as tools |
| **Planner** | One clean hypothesis, flag, variants, metric | read only: `list_flags`, `get_flag`, `list_segments`, `list_environments`, `list_metrics`, `list_experiments`, `get_experiment` |
| **Flag engineer** | Builds everything in Flagsmith | `create_flag` ✋, `add_variant` ✋, `update_flag_state` ✋, `create_segment` ✋, `add_segment_override` ✋, `clone_environment` ✋, `set_identity_override` ✋, `create_metric` ✋, `create_experiment` ✋, `start_experiment` ✋, `pause_experiment` ✋, `register_webhook` ✋, `compare_environments`, `find_identity`, `get_identity_flags`, `warehouse_status` + the read tools |
| **Coder** | Writes code, opens PRs, never merges | `get_flag`, `list_repo_files`, `read_repo_file`, `open_pull_request` ✋, `pull_request_status` |
| **Analyst** | Reads the stats and explains them in 6 lines or fewer | `get_experiment`, `refresh_results`, `get_results`, `traffic_status` |
| **Janitor** | Rollout and cleanup | `complete_experiment` ✋, `rollout_to_percentage` ✋, `remove_rollout` ✋, `update_flag_state` ✋, `archive_flag` ✋, `get_results`, `get_audit_log`, `get_flag_history`, `find_stale_flags` + the read tools |

How an agent knows what to do: its **instructions** (`agents/*.ts`), plus each tool's **name, description and input schema** (`tools/*.ts`). The **tool code** holds the exact, tested Flagsmith API calls, so the model never guesses URLs.

## 5. Every Flagsmith feature used

| Area | Used for | Where |
|---|---|---|
| Multivariate flags + keyed variants | The versions under test | `tools/flags.ts`, skill `create` |
| Experiments: create, start, pause, complete | The A/B test lifecycle; complete = rollout | `tools/experiments.ts`, skill |
| Metrics (occurrence/count/sum/mean, direction) | What success means | `tools/experiments.ts`, skill `--metric` |
| Bayesian results: lift, credible interval, chance to win, SRM | The decision | `get_results`, skill `results` |
| Managed warehouse / Flagsmith database | Storing events | `warehouse_status`, skill `check` |
| SDK `getExperimentFlag` + `trackEvent` | Exposures and conversions | `cloudnote-demo`, simulator, skill `traffic` |
| Segments + segment overrides + percentage split | Gradual rollouts | `tools/segments.ts`, `tools/rollouts.ts` |
| Identities + identity overrides | "Which flags does this user see?", force a variant for QA | `tools/identities.ts` |
| Environments: list, compare, clone | Dev vs Prod checks | `tools/environments.ts` |
| Audit log, flag history, webhooks | Stale flags, what changed | `tools/history.ts`, skill `stale` |
| Flagsmith CLI v2 | The whole skill | `skills/.../scripts/exp.sh` |
| Self-hosted Flagsmith with Experimentation | Track 03 | `docker-compose.yml` |

## 6. Architecture

```
 ┌──────────────┐  question / approve   ┌──────────────────┐   Admin API    ┌─────────────┐
 │  Dashboard   │ ────────────────────▶ │  Agent backend   │ ─────────────▶ │  Flagsmith  │
 │  (Next.js)   │ ◀──── live events ─── │ (Node + Express) │                │ Cloud or    │
 └──────────────┘    (SSE stream)       │  6 agents        │ ── OpenAI ──▶  │ self-hosted │
                                        │  SQLite          │                └──────▲──────┘
                                        └────────┬─────────┘                       │ which variant?
                                                 │ opens PRs                       │ track click
                                                 ▼                                 │
                                        ┌──────────────────┐   deploys    ┌──────────────────┐
                                        │ GitHub: cloudnote│ ───────────▶ │  Landing page    │
                                        │      -demo       │   (Vercel)   │ (cloudnote-demo) │
                                        └──────────────────┘              └──────────────────┘
                                                                     ▲ fake visitors (simulator)

 Agent Skill:  coding agent ──reads──▶ SKILL.md ──runs──▶ exp.sh ──▶ flagsmith CLI ──▶ Flagsmith
                                                                └──▶ git grep / gh (code checks, PRs)
```

- **Live:** each agent step becomes an event (`agent.started`, `tool.called`, `approval.needed`, `pr.opened`, `results.updated`). The backend saves it to SQLite and pushes it to the dashboard over **Server-Sent Events**. On a page refresh, the saved events replay.
- **Approval:** a ✋ tool pauses the run and sends `approval.needed`. The dashboard shows Approve / Reject, and your click resumes or skips that step.
- **Database:** SQLite file `flagpilot.sqlite`. The `runs` table holds one row per chat, including the agent's memory for follow-ups. The `events` table holds every step in order. Keys entered on the Connect page are never saved. In production, set `DATA_DIR` to a volume.
- **Demo vs your project:** demo mode uses the backend's `.env` (our Flagsmith project + `cloudnote-demo`). On `/connect`, anyone can plug in their own Flagsmith, GitHub repo and, optionally, their own OpenAI key. These stay in their browser tab only.

## 7. Folder structure

```
flagpilot/
├── apps/
│   ├── agent/                 backend: Express + OpenAI Agents SDK
│   │   └── src/
│   │       ├── agents/        the 6 agents: instructions + which tools (style.ts = simple English)
│   │       ├── tools/         32 Flagsmith tools + GitHub + traffic; index.ts = who gets what
│   │       ├── clients/       small Flagsmith + GitHub HTTP clients
│   │       ├── runs/          run a chat, approvals, SQLite store, SSE events
│   │       ├── routes/        HTTP API for the dashboard
│   │       └── llm.ts         OpenAI key + model for each chat
│   ├── web/                   dashboard: Next.js + Tailwind (chat, approvals, flags, experiments, audit)
│   └── simulator/             fake visitors through the Flagsmith Node SDK
├── packages/shared/           event types shared by backend + dashboard
├── skills/
│   └── flagsmith-experiment-lifecycle/   Track 04 Agent Skill
│       ├── SKILL.md           the guide the agent follows
│       ├── scripts/           exp.sh (CLI workflow) + simulate.mjs (test traffic)
│       └── references/        concepts, SDK wiring, troubleshooting, CLI calls
├── docker-compose.yml         Track 03: self-hosted Flagsmith + Experimentation + FlagPilot
├── Dockerfile                 backend image
└── docs/
    ├── flagsmith-api.md       verified notes on every Flagsmith endpoint we call
    ├── explained.md           the whole project in simple words
    └── demo-video.md          demo script
```

The landing page is its own repo, **`cloudnote-demo`** (Next.js). `lib/flagsmith.tsx` sets up the SDK (`useExperiment`, `track`), and `sections/pricing.tsx` is where the agents' PRs change the code.

## 8. Flagsmith in 1 minute

| Word | Meaning | Example |
|---|---|---|
| **Feature flag** | A switch in your code. Flip it in Flagsmith and the app changes without a redeploy. | `if (flag.enabled) showNewButton()` |
| **Multivariate flag** | A flag with versions. Its own value is **control**, and each **variant** has a key. | control = monthly first, `yearly_first` |
| **Environment** | A separate copy of all flag values. | Development, Production |
| **Identity** | One user. They always get the same variant. | `visitor_42` |
| **Exposure** | "This user saw variant X", recorded by `getExperimentFlag`. | |
| **Event / metric** | What success means, sent by `trackEvent`. | `checkout_click` |
| **Experiment** | Splits users between control and variants and measures the metric. | 50/50 |
| **Results** | Flagsmith's Bayesian stats: lift, 95% range, chance to beat control. | "+40%, 99% chance" |
| **Complete** | End the test and give everyone the winner. | |

## 9. Setup

```bash
cp .env.example .env
```

| Variable | Where to get it |
|---|---|
| `OPENAI_API_KEY` | platform.openai.com/api-keys |
| `OPENAI_MODEL` | Optional. Default `gpt-5-mini` |
| `FLAGSMITH_ADMIN_TOKEN` | Flagsmith → Organisation Settings → **API Keys** |
| `FLAGSMITH_PROJECT_ID` | The number in the URL: `app.flagsmith.com/project/`**`56699`**`/...` |
| `FLAGSMITH_ENVIRONMENT_KEY` | The key in the URL: `.../environment/`**`3ALA2EHo...`**`/...` (client-side key) |
| `FLAGSMITH_ENVIRONMENT_ID` | Numeric id: `GET /environments/<environment key>/` → `id` |
| `FLAGSMITH_SERVER_KEY` | Flagsmith → **SDK Keys** → server-side key (`ser.…`) |
| `GITHUB_TOKEN` | Fine-grained token for the `cloudnote-demo` repo: **Contents** + **Pull requests**, read and write |
| `GITHUB_REPO` | `owner/cloudnote-demo` |

- In Flagsmith, open **Experiments** once so the managed warehouse exists.
- Landing page (`cloudnote-demo/.env.local`): set `NEXT_PUBLIC_FLAGSMITH_ENVIRONMENT_KEY` to the **same** environment as the backend.
- **Self-hosted (Track 03):** run `docker compose up`, then open http://localhost:8000. Create an account, a project and an API key, and choose **Flagsmith database** as the warehouse. Set `FLAGSMITH_API_URL=http://flagsmith:8000/api/v1`, then `docker compose --profile agent up -d`.

## 10. Run it

Needs **Bun** (install) and **Node 24** (backend).

```bash
bun install
bun run dev        # backend http://localhost:4000 + dashboard http://localhost:3000
```

1. Quick test (changes nothing): *"Which flags look stale and can be cleaned up?"*
2. Full demo: *"Will showing yearly pricing first get more checkout clicks?"* Approve each step, and merge the PR when asked.

| Command | What |
|---|---|
| `bun run dev:agent` / `bun run dev:web` | One at a time |
| `bun run simulate` | The fake-visitor simulator by hand |
| `bun run typecheck` | Type-check backend + simulator |
| `docker compose up` | Self-hosted Flagsmith |

## 11. Troubleshooting

| Symptom | Fix |
|---|---|
| `429` / `insufficient_quota` from OpenAI | Check billing on platform.openai.com |
| Sidebar says "Backend offline" | `bun run dev:agent` |
| `401` from Flagsmith | New key in Organisation Settings → API Keys |
| Results empty | Each variant needs 50+ users. Refresh is allowed once per 5 minutes. |
| Phone on a hotspot hangs | Broken IPv6 on the network; normal Wi-Fi is fine |
| Skill errors | `skills/flagsmith-experiment-lifecycle/references/troubleshooting.md` |

## 12. Deploy

| What | Where | Settings |
|---|---|---|
| Landing page (`cloudnote-demo`) | Vercel, linked to GitHub so merged PRs deploy | `NEXT_PUBLIC_FLAGSMITH_ENVIRONMENT_KEY` |
| Agent backend | Railway / any Docker host (`Dockerfile`) | All `.env` keys + `DATA_DIR=/data` on a volume |
| Dashboard (`apps/web`) | Vercel | `NEXT_PUBLIC_AGENT_URL=https://<your backend>` |
