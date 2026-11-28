import { randomUUID } from "node:crypto";
import { Flag, Flagsmith } from "@flagsmith/nodejs";

export type TrafficOptions = {
  environmentKey: string;
  apiUrl?: string;
  flag: string;
  event: string;
  visitors: number;
  baseRate: number; // conversion rate of control, e.g. 0.15 = 15%
  lift: number; // extra conversions for every other variant, e.g. 0.3 = +30%
};

const PARALLEL = 10; // visitors arriving at the same time

export type TrafficStats = Record<string, { exposures: number; conversions: number }>;

function sdkEndpoint(apiUrl?: string) {
  if (!apiUrl) {
    return {};
  }
  const base = new URL(apiUrl.replace(/\/+$/, "") + "/");
  // The SDK chooses its own events endpoint for Flagsmith Cloud.
  if (
    base.href === "https://api.flagsmith.com/api/v1/" ||
    base.href === "https://edge.api.flagsmith.com/api/v1/"
  ) {
    return {};
  }
  if (!base.pathname.endsWith("/api/v1/")) {
    throw new Error("The Flagsmith API URL must end in /api/v1/.");
  }
  return { apiUrl: base.href, eventProcessorConfig: { eventsApiUrl: new URL("../", base).href } };
}

export async function runTraffic(
  options: TrafficOptions,
  onTick: (variant: string, stats: TrafficStats) => void,
  signal?: AbortSignal,
): Promise<TrafficStats> {
  const { environmentKey, flag, event, visitors, baseRate, lift } = options;
  if (!environmentKey || !flag || !event) {
    throw new Error("Supply an environment key, flag, and event name.");
  }

  const sdk = new Flagsmith({
    environmentKey,
    enableEvents: true,
    ...sdkEndpoint(options.apiUrl),
  });
  const runId = randomUUID();
  const stats: TrafficStats = Object.create(null);

  // One visitor: Flagsmith picks their variant, then they maybe click.
  async function visit(i: number) {
    const identifier = `sim-${runId}-${i}`;
    const result = await sdk.getExperimentFlag(flag, identifier);
    if (!(result instanceof Flag) || !result.enabled || !result.experiment?.inExperiment) return;

    const variant = result.variant ?? "control";
    stats[variant] ??= { exposures: 0, conversions: 0 };
    stats[variant].exposures++;
    const rate = variant === "control" ? baseRate : baseRate * (1 + lift);
    if (!signal?.aborted && Math.random() < rate) {
      sdk.trackEvent(event, { identifier, value: 1 });
      stats[variant].conversions++;
    }
    onTick(variant, stats);
  }

  try {
    for (let i = 0; i < visitors && !signal?.aborted; i += PARALLEL) {
      const batch = Array.from({ length: Math.min(PARALLEL, visitors - i) }, (_, j) => visit(i + j));
      await Promise.all(batch);
    }
    return stats;
  } finally {
    await sdk.close();
  }
}
