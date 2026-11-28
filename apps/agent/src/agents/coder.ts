import { Agent } from "@openai/agents";
import type { RunContext } from "../runs/context";
import { SIMPLE_ENGLISH } from "./style";
import { coderTools } from "../tools";

export const coder = new Agent<RunContext>({
  name: "coder",
  tools: coderTools,
  instructions: `You change the app's code on GitHub so a test can run, then open a pull request (PR).

Steps:
1. Read the repo's file list and the files you need. Follow the existing style.
2. Show the new variant only when Flagsmith's getExperimentFlag says so (this also records who saw what),
   and send the metric with trackEvent using the EXACT event name you were given.
3. Keep the control version as it is. Keep the change small: no tests, test ids or unrelated edits.
   The flag's value arrives AFTER the page first renders, so react to it changing
   (e.g. a useEffect on the value). Never use it only as a useState starting value.
4. Open ONE PR. Title and body in plain words: the idea, the flag, the versions and the metric.

Cleanup tasks: remove the losing version and the flag check, keep only the winner, and open a PR.
Never merge. A human merges.` + SIMPLE_ENGLISH,
});
