// Test traffic for a running experiment: N fake users get the flag (an exposure) and some convert.
// Non-control variants convert `lift` better, so a working setup shows a winner.
// Usage: node simulate.mjs <environmentKey> <apiUrl> <flag> <event> [users=1000] [baseRate=0.15] [lift=0.4]
// Needs @flagsmith/nodejs >= 9.1 (exp.sh traffic installs it in a cache folder).

import { randomUUID } from "node:crypto";
import { Flagsmith } from "@flagsmith/nodejs";

const [environmentKey, apiUrl, flag, event, users = "1000", base = "0.15", lift = "0.4"] =
  process.argv.slice(2);
if (!environmentKey || !flag || !event) {
  console.error("usage: simulate.mjs <environmentKey> <apiUrl> <flag> <event> [users] [baseRate] [lift]");
  process.exit(1);
}

// Flagsmith Cloud picks its own events URL; a self-hosted API receives events at <host>/api/.
const api = (apiUrl || "https://api.flagsmith.com").replace(/\/+$/, "").replace(/\/api\/v1$/, "");
const selfHosted = !/^https:\/\/(edge\.)?api\.flagsmith\.com$/.test(api);
const sdk = new Flagsmith({
  environmentKey,
  enableEvents: true,
  ...(selfHosted && { apiUrl: `${api}/api/v1/`, eventProcessorConfig: { eventsApiUrl: `${api}/api/` } }),
});

const run = randomUUID().slice(0, 8);
const stats = {};
let outside = 0;

async function visit(i) {
  const identifier = `sim-${run}-${i}`;
  const result = await sdk.getExperimentFlag(flag, identifier); // records the exposure
  if (!result?.enabled || !result.experiment?.inExperiment) return void outside++;
  const variant = result.variant ?? "control";
  stats[variant] ??= { users: 0, conversions: 0 };
  stats[variant].users++;
  const rate = variant === "control" ? Number(base) : Number(base) * (1 + Number(lift));
  if (Math.random() < rate) {
    sdk.trackEvent(event, { identifier });
    stats[variant].conversions++;
  }
}

try {
  const total = Number(users);
  for (let i = 0; i < total; i += 10) {
    await Promise.all(Array.from({ length: Math.min(10, total - i) }, (_, j) => visit(i + j)));
  }
} finally {
  await sdk.close(); // sends the buffered events
}

const line = Object.entries(stats).map(([k, s]) => `${k} ${s.conversions}/${s.users}`).join(" | ");
console.log(`sent: ${line || "nobody was in the experiment - is it running?"}${outside ? ` (${outside} outside the rollout)` : ""}`);
