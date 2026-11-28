# FlagPilot, explained simply

For you (the builder) to explain anything in a demo or a one-to-one call. Short answers, plain words.

## The one-line pitch
"You ask a product question. AI agents run the whole A/B test in Flagsmith (flag, code, experiment, results, rollout, cleanup), and a human approves every change."

## Flagsmith in 30 seconds
- A **feature flag** is a switch in your code. Change it in Flagsmith, the app changes, no redeploy.
- A **multivariate flag** has versions. Its own value is **control** (today's version). Each **variant** is a new version with a **key**.
- An **identity** is one user. Flagsmith always gives the same user the same variant.
- An **experiment** splits users between control and variants and measures one **metric** (e.g. "did they click checkout?").
- The app does 2 things: **getExperimentFlag** (which version do I show? this also records an "exposure") and **trackEvent** (the user did the goal thing).
- Events go to a **warehouse**. Flagsmith's **Bayesian** stats then say "variant B is +40%, 99% chance to beat control".
- **Complete** the experiment = everyone gets the winner. Then delete the old code and archive the flag.

## Two products in one repo

| | FlagPilot app (Tracks 01 + 02) | The Agent Skill (Track 04) |
|---|---|---|
| What | A web dashboard + 6 AI agents | A folder any coding agent can install |
| Who uses it | A product person, in a browser | A developer, inside Claude Code / Codex / Cursor |
| Talks to Flagsmith with | The Admin API (32 tools) + Node SDK | The **Flagsmith CLI** (`flagsmith ...`) |
| Install | `bun run dev` | `npx skills add RaunaK-cap/flag0smith` |
| Approvals | Approve / Reject cards in the dashboard | Dry run first, human says yes, then `--apply` |

Track 03 (self-hosted): `docker compose up` runs open-source Flagsmith with Experimentation locally. Both products work with it.

## How do the agents know what to do?
Not from the Skill. Three things in `apps/agent/src/`:
1. **Instructions** (`agents/*.ts`): each agent's job description in plain text, e.g. the janitor "never archive a flag while code uses it".
2. **Tool descriptions + inputs** (`tools/*.ts`): the model reads each tool's name, description and input schema (zod) to pick the right one.
3. **Tool code**: the exact Flagsmith API calls, already tested. The model never has to know URLs.
The **orchestrator** (manager) reads your question and hands steps to the others, one at a time.

## The 6 agents
| Agent | Job | Can change things? |
|---|---|---|
| Orchestrator | Runs the 7-step plan, talks to you, starts traffic | Starts experiment (approval) |
| Planner | Turns your question into a hypothesis, flag, variants, metric | No (read only) |
| Flag engineer | Creates flag, variants, metric, experiment in Flagsmith | Yes, with approval |
| Coder | Reads the app repo, opens a PR with the variant code | Opens PRs, never merges |
| Analyst | Refreshes and reads Flagsmith results, explains them simply | No |
| Janitor | Ends the experiment (= rollout), cleanup, stale flags | Yes, with approval |

## How approval works (FlagPilot app)
A tool marked `needsApproval` pauses the agent. The backend sends an `approval.needed` event, the dashboard shows a card, your click goes back, the agent continues or skips. Read-only tools never ask.

## How "live" works
Every step becomes an event (`agent.started`, `tool.called`, `approval.needed`, `pr.opened`, `results.updated`). The backend saves it in SQLite and pushes it over **Server-Sent Events** (one long HTTP connection). Refresh the page and the saved events replay, so nothing is lost.

## The Skill, step by step (Track 04)
`SKILL.md` is the guide the agent reads. `scripts/exp.sh` does the Flagsmith work through the CLI.
1. `check`: CLI v2+, logged in, which environment, warehouse there, which repo.
2. Plan: the agent writes hypothesis, flag, variants, metric (no tools).
3. `create`: flag + keyed variants + metric + experiment, not started. Dry run first.
4. `wire`: looks at the repo (package.json, go.mod, requirements.txt...) and prints the exact SDK code for that language. The agent edits the code and opens a PR with `gh`.
5. `start`: **refuses** if `git grep` finds no code reading the flag. Stops "started before deploy" bugs.
6. `verify`: asks `flagsmith evaluate` which variant 20 sample users get. Proves the split works.
7. `traffic` (test envs only): 1,000 fake users through the real Node SDK. Blocked on production.
8. `watch`: waits by itself, prints one result block at the end. The agent spends almost no tokens waiting.
9. `finish`: ends the experiment and rolls the choice out to everyone. Refuses on a broken split (sample ratio mismatch). Warns if you pick something the data did not choose.
10. `cleanup`: **refuses** while `git grep` still finds the flag in code; otherwise archives it (with the undo command).
Also `pause` (emergency stop), `stale` (flag debt), `log` (audit trail of every applied change).

## Why the Skill scores on each judging point
- **Completes the whole job**: idea to cleaned-up code, not just "create a flag". Flagsmith's own setup prompt stops at "start"; ours goes on to results, rollout and cleanup.
- **Token efficiency**: every command prints 1-6 lines. The CLI's `--jq` picks only needed fields. `watch` waits inside the script instead of the agent polling. References are only read when needed.
- **Creative CLI use**: chains `flagsmith` with `git grep` (code checks), `gh` (PRs), `flagsmith evaluate` (verify split), `flagsmith config` (env binding), `flagsmith feature update --archive` (cleanup), the audit API (stale flags).
- **Production safety**: dry run by default, extra `FLAGSMITH_CONFIRM_PROD=yes` for prod, no fake traffic on prod, start blocked without code, rollout blocked on broken split, archive blocked while code uses the flag, an audit log of every change, undo commands printed.

## Likely questions
- **"Is the traffic real?"** It is simulated users through the real Flagsmith SDK. The hackathon allows that. Flagsmith counts real exposures and events and runs real stats.
- **"Why does yearly win?"** The simulator gives non-control variants a hidden +40% lift so the demo has a clear result. The agents do not know that number.
- **"What if the result is unclear?"** The analyst says "no clear winner"; nothing is rolled out without you.
- **"Can it break production?"** Every change needs approval. The skill also needs an extra production confirmation and refuses unsafe steps.
- **"Which model?"** OpenAI gpt-5-mini, low reasoning effort: cheap and fast. Changeable with `OPENAI_MODEL`.
- **"Where is data stored?"** SQLite file (`flagpilot.sqlite`): chats and events. Keys from the Connect page are never saved.
