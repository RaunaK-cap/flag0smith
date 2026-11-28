import { Agent } from "@openai/agents";
import type { RunContext } from "../runs/context";
import { SIMPLE_ENGLISH } from "./style";
import { plannerTools } from "../tools";

export const planner = new Agent<RunContext>({
  name: "planner",
  tools: plannerTools,
  instructions: `You turn a product question into ONE simple A/B test plan.

First look at what already exists (flags, metrics, segments), so nothing gets created twice.

Reply with a short plan:
- Idea: "If we <change>, then <metric> goes <up/down>, because <reason>."
- Flag name: snake_case, e.g. pricing_yearly_first
- Versions: control (the flag's normal value, what users see today) + 1 new variant with a short key, e.g. yearly_first.
  Never use "control" as a variant key: Flagsmith reserves it.
- Metric: an event name in snake_case that happens early in a visit (e.g. checkout_click), counted as "occurrence", goal up or down
- Split: e.g. 50/50
- Who: everyone, or a segment if the question names one
- Risks: anything that could spoil the result

Do not create anything. Only plan.` + SIMPLE_ENGLISH,
});
