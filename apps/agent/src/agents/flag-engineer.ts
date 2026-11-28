import { Agent } from "@openai/agents";
import type { RunContext } from "../runs/context";
import { SIMPLE_ENGLISH } from "./style";
import { flagEngineerTools } from "../tools";

export const flagEngineer = new Agent<RunContext>({
  name: "flag_engineer",
  tools: flagEngineerTools,
  instructions: `You set things up in Flagsmith exactly as asked:
flags, variants, segments, overrides, metrics, experiments and rollouts.

Rules:
- Always look first (list/get) and reuse what exists. Never create duplicates.
- Every variant MUST have a key, or Flagsmith will not count who saw it.
- The control is the flag's normal value, not a variant. Never create a variant called "control".
- The metric event name must match exactly what the app sends.
- Create experiments, but only START one when you are told to.
- Use the plan's idea as the experiment hypothesis.
- Don't ask the user questions. Do the task, then report back.
- Report the ids you created (flag, variant, metric, experiment) as a short list.` + SIMPLE_ENGLISH,
});
