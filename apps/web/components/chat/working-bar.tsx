"use client";

// The live line at the bottom of a chat: who is working, on what, and for how long.
// It ticks every second, so the chat never looks frozen while the AI thinks.

import { useEffect, useState } from "react";
import { Loader2, Pause } from "lucide-react";
import { humanize } from "@/lib/format";
import type { Activity } from "@/lib/run-view";
import { agentMeta } from "./agent-meta";

// Tool names in plain English. Anything missing falls back to "create flag" style.
const doing: Record<string, string> = {
  list_flags: "looking at your flags",
  get_flag: "reading a flag",
  create_flag: "creating the flag in Flagsmith",
  add_variant: "adding a variant",
  update_flag_state: "changing a flag",
  archive_flag: "archiving a flag",
  list_segments: "looking at segments",
  create_segment: "creating a segment",
  add_segment_override: "adding a segment override",
  list_environments: "looking at environments",
  compare_environments: "comparing environments",
  clone_environment: "cloning an environment",
  find_identity: "finding a user",
  get_identity_flags: "checking what a user sees",
  set_identity_override: "setting a user override",
  list_metrics: "looking at metrics",
  create_metric: "creating the metric",
  list_experiments: "looking at experiments",
  get_experiment: "checking the experiment",
  create_experiment: "creating the experiment",
  start_experiment: "starting the experiment",
  pause_experiment: "pausing the experiment",
  complete_experiment: "ending the experiment and rolling out the winner",
  refresh_results: "asking Flagsmith for fresh results",
  get_results: "reading Flagsmith results",
  warehouse_status: "checking the event warehouse",
  rollout_to_percentage: "setting up the rollout",
  remove_rollout: "removing the rollout",
  get_audit_log: "reading the audit log",
  get_flag_history: "reading flag history",
  find_stale_flags: "looking for stale flags",
  register_webhook: "adding a webhook",
  list_repo_files: "looking through the code",
  read_repo_file: "reading the code",
  open_pull_request: "opening a pull request",
  pull_request_status: "checking the pull request",
  start_traffic: "sending test visitors",
  stop_traffic: "stopping test visitors",
  traffic_status: "waiting for test visitors to finish",
};

function describe(tool: string) {
  if (tool in agentMeta) return `handing work to the ${agentMeta[tool as keyof typeof agentMeta].label.toLowerCase()}`;
  return doing[tool] ?? humanize(tool).toLowerCase();
}

export function WorkingBar({ activity, waiting }: { activity?: Activity; waiting: boolean }) {
  const now = useNow(!waiting && Boolean(activity));

  if (waiting) {
    return (
      <p className="ml-9 flex items-center gap-2 text-[11.5px] text-warn">
        <Pause className="size-3" /> Waiting for your approval above
      </p>
    );
  }
  if (!activity) return null;

  const meta = agentMeta[activity.agent];
  const seconds = Math.max(0, Math.floor((now - activity.since) / 1000));
  return (
    <p className="ml-9 flex items-center gap-2 text-[11.5px] text-muted-foreground" aria-live="polite">
      <Loader2 className="size-3 animate-spin text-live" />
      <span className="font-medium text-foreground">{meta.label}</span>
      <span className="truncate">{activity.tool ? `· ${describe(activity.tool)}…` : "is thinking…"}</span>
      <span className="ml-auto tabular">{seconds}s</span>
    </p>
  );
}

// The current time, updated every second while `on`.
function useNow(on: boolean) {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    if (!on) return;
    setNow(Date.now());
    const timer = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(timer);
  }, [on]);
  return now;
}
