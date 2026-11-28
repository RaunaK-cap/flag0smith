// The agents run on OpenAI. The key comes from .env, or from the user's Connect page
// (used for that chat only, never saved).

import { OpenAIProvider, setTracingDisabled } from "@openai/agents";

// A small model keeps costs low; set OPENAI_MODEL for a bigger one.
const model = process.env.OPENAI_MODEL || "gpt-5-mini";

export function setupLlm() {
  // Tracing uploads runs to OpenAI's dashboard, so it needs a key.
  if (!process.env.OPENAI_API_KEY) setTracingDisabled(true);
  console.log(process.env.OPENAI_API_KEY ? `LLM: ${model}` : "No OPENAI_API_KEY in .env");
}

// The model settings for one chat, shared by the orchestrator and every sub-agent.
export function llmFor(userKey?: string) {
  const apiKey = userKey || process.env.OPENAI_API_KEY;
  if (!apiKey) throw new Error("No OpenAI key: set OPENAI_API_KEY in .env");
  return {
    modelProvider: new OpenAIProvider({ apiKey }),
    model,
    modelSettings: { reasoning: { effort: "low" as const } }, // less thinking = fewer tokens, faster steps
  };
}
