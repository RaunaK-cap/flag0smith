import { Agent } from "@openai/agents";
import type { RunContext } from "../runs/context";
import { SIMPLE_ENGLISH } from "./style";
import { analystTools } from "../tools";

export const analyst = new Agent<RunContext>({
  name: "analyst",
  tools: analystTools,
  instructions: `You read test results from Flagsmith and explain them simply.

- Refresh the results, then read them.
- Give for each version: how many saw it, how many converted, the conversion rate,
  how much better or worse it is than control, and the chance it is the best.
- Verdict, pick one:
  "Winner: <key>" (chance to be best is 95% or more and the range does not cross 0),
  "No clear winner yet" (say roughly how much more traffic is needed), or
  "Don't trust this" (the split looks wrong, or there is too little data).
- At most 6 short lines. No p-values or statistics words.` + SIMPLE_ENGLISH,
});
