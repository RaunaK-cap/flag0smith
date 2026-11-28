# Demo video script (~3.5 min)

Record each part, then speed up the waiting 2–4×.
Keep the Flagsmith tab open to show that the changes are real.
Zoom to 125% (browser and terminal) so small text is readable.

## 0:00–0:20 · The problem

*Show: Flagsmith dashboard.*

> "Running one A/B test means flags, code, experiments, statistics and cleanup, across three tools. Most teams never finish. What if you could just ask a question?"

## 0:20–0:35 · Introduce FlagPilot

*Show: FlagPilot home page.*

> "This is FlagPilot. AI agents that run a whole Flagsmith experiment for you, from question to rollout. You approve every change."

## 0:35–1:30 · Live run (Tracks 01 + 02)

*Type: "Will showing yearly pricing first get more checkout clicks?"*

- Agents streaming: "The planner designs the test… the flag engineer wants to create a flag. I approve."
- Switch to Flagsmith → Features: "Here it is, created by the agent."
- PR card: "The coder opened a real PR on my landing page. I merge it, and Vercel deploys it."

## 1:30–2:10 · Experiment and results

- "The experiment starts in Flagsmith, and simulated visitors arrive through the real SDK." *Show: live traffic chart.*
- "The analyst reads Flagsmith's own Bayesian results: yearly first clearly wins, with a 99% chance to beat control."
- Approve the rollout: "The winner goes live, and the janitor opens a cleanup PR."

## 2:10–3:00 · The Agent Skill (Track 04)

*Show: terminal in the app repo.*

```bash
npx skills add RaunaK-cap/flag0smith -a claude-code -y
claude   # "A/B test 'Start free trial' vs 'Buy' on the pricing button with Flagsmith"
```

- "The same job, as an Agent Skill any coding agent can install. It runs on the Flagsmith CLI."
- Show a `DRY RUN:` line: "Nothing changes until I say yes."
- Show `start` refusing: "It won't start the experiment until code that reads the flag is in the repo. It checks with git grep."
- Show `verify`: "It asks `flagsmith evaluate` which variant sample users get, so the split is proven before we wait for data."
- Show `watch` → `WINNER`, then `finish` → `cleanup` refusing, then archiving: "It rolls out the winner and won't archive the flag while code still uses it."
- Show `/cost` (or the TEST-RUN token count): "The whole job took about N tokens of tool output, because every command prints only a few lines."

## 3:00–3:20 · How it's built

> "Six agents on the OpenAI Agents SDK, with 32 Flagsmith tools: flags, variants, segments, identities, metrics, experiments, rollouts and the audit log. Every change waits for a human. It also runs on self-hosted Flagsmith with Docker."

## 3:20–3:30 · Close

> "From a question to a shipped winner in minutes, not days. FlagPilot: ask, approve, ship."
