#!/usr/bin/env bash
# exp.sh - a whole Flagsmith A/B experiment, from idea to cleaned-up code, on the Flagsmith CLI.
# Each command prints 1-6 short lines, so an agent reads very few tokens.
# Anything that changes Flagsmith is a DRY RUN unless --apply is given.
#
#   exp.sh check                                    is everything ready? (CLI, login, env, warehouse, repo)
#   exp.sh create  <flag> <event> <key>=<value>...  flag + keyed variants + metric + experiment (not started)
#                  [--hypothesis "..."] [--split 50] [--rollout 100] [--metric occurrence|count|sum|mean] [--lower-is-better]
#   exp.sh wire    <flag> <event>                   the SDK code to add, for this repo's stack
#   exp.sh start   <experiment_id>                  refuses if no code in the repo reads the flag
#   exp.sh verify  <flag> [users]                   which variant sample users get, via flagsmith evaluate
#   exp.sh traffic <experiment_id> [users]          test traffic (never on production)
#   exp.sh results <experiment_id>                  rates, lift, chance to win, verdict
#   exp.sh watch   <experiment_id> [minutes]        waits quietly, prints once there is a verdict
#   exp.sh pause   <experiment_id>                  emergency stop: everyone gets control
#   exp.sh finish  <experiment_id> <variant_key|control|disable>   end it, roll the choice out to everyone
#   exp.sh cleanup <flag>                           archive the flag, only once no code reads it
#   exp.sh stale   [days]                           flags untouched for N days (flag debt)
#   exp.sh log                                      every change this skill applied

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FS="flagsmith --no-input"
LOG="${FLAGSMITH_EXP_LOG:-.flagsmith-exp.log}"
PROD_PATTERN="${FLAGSMITH_PROD_PATTERN:-prod|live}"
APPLY=false
ARGS=()
for arg in "$@"; do
  if [[ "$arg" == "--apply" ]]; then APPLY=true; else ARGS+=("$arg"); fi
done
set -- "${ARGS[@]+"${ARGS[@]}"}"

die() { echo "ERROR: $*" >&2; exit 1; }

# A JSON string with quotes and backslashes escaped (no jq needed).
json_str() { local s="${1//\\/\\\\}"; s="${s//\"/\\\"}"; printf '"%s"' "$s"; }

env_key() {
  local key
  key=$($FS config --jq '.environment.value // empty')
  [[ -n "$key" ]] || die "no environment chosen. Run: flagsmith init --project <id> --environment <key>"
  echo "$key"
}
project_id() { $FS config --jq '.project.value // empty'; }
env_name() { $FS api "api/v1/environments/$(env_key)/" --jq '.name'; }
is_prod() { [[ "${1,,}" =~ $PROD_PATTERN ]]; }
api() { $FS api "api/v1/environments/$(env_key)/$1" "${@:2}"; }

# Name of the flag an experiment runs on.
experiment_flag() { api "experiments/$1/" --jq '.feature | if type == "object" then .name else (. | tostring) end'; }

# Where the code reads a string (git grep: tracked files only, so node_modules and builds are skipped).
code_refs() {
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  git grep -n -I -F "$1" -- ':!*.md' ':!*.log' ':!*.lock' ':!*lock.json' ':!*lock.yaml' 2>/dev/null || true
}

# Safety gate for every change: dry run first, an extra yes for production, then one audit line.
guard_write() {
  local what="$1" name
  if [[ "$APPLY" != true ]]; then
    echo "DRY RUN: would $what."
    echo "Show this to the human. Re-run with --apply only after they say yes."
    exit 0
  fi
  name=$(env_name)
  if is_prod "$name" && [[ "${FLAGSMITH_CONFIRM_PROD:-}" != "yes" ]]; then
    die "'$name' looks like production. Ask the human, then re-run with FLAGSMITH_CONFIRM_PROD=yes."
  fi
  printf '%s\t%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "$name" "${USER:-agent}" "$what" >> "$LOG"
}

cmd_check() {
  command -v flagsmith >/dev/null || die "Flagsmith CLI missing. Install: curl -fsSL https://get.flagsmith.com | sh"
  [[ "$(flagsmith --version 2>/dev/null)" =~ v?([0-9]+) ]] && (( BASH_REMATCH[1] >= 2 )) || die "Flagsmith CLI v2+ needed: curl -fsSL https://get.flagsmith.com | sh"
  $FS auth status >/dev/null 2>&1 || die "not logged in. Ask the human to run: flagsmith login (CI: set FLAGSMITH_API_KEY)"
  local name
  name=$(env_name)
  echo "env: $name (project $(project_id))$(is_prod "$name" && echo " - PRODUCTION: changes also need FLAGSMITH_CONFIRM_PROD=yes")"
  echo "warehouse: $(api warehouse-connections/ --jq '[.[]? | "\(.warehouse_type) \(.status), \(.total_events_received // 0) events so far"] | join("; ") | if . == "" then "NONE - connect one first: docs.flagsmith.com/experimentation/connect-a-warehouse" else . end')"
  echo "running: $(api 'experiments/?status=running' --jq '[.results[] | "\(.id) \(.name)"] | join(", ") | if . == "" then "none" else . end')"
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "repo: $(basename "$(git rev-parse --show-toplevel)") on $(git branch --show-current)"
  else
    echo "repo: not a git repo (code checks are skipped)"
  fi
}

cmd_create() {
  local flag="${1:?usage: create <flag> <event> <key>=<value>...}" event="${2:?usage: create <flag> <event> <key>=<value>...}"
  shift 2
  local split=50 rollout=100 aggregation=occurrence direction=up expected=increase hypothesis="" variants=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --split) split="$2"; shift 2 ;;
      --rollout) rollout="$2"; shift 2 ;;
      --metric) aggregation="$2"; shift 2 ;;
      --lower-is-better) direction=down expected=decrease; shift ;;
      --hypothesis) hypothesis="$2"; shift 2 ;;
      control=*) die "'control' is reserved: it is the flag's own value. Give the variant another key." ;;
      *=*) variants+=("$1"); shift ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [[ ${#variants[@]} -gt 0 ]] || die "give at least one variant as key=value"
  [[ "$aggregation" =~ ^(occurrence|count|sum|mean)$ ]] || die "--metric must be occurrence, count, sum or mean"
  [[ "$event" != \$* ]] || die "event names cannot start with \$"
  (( split > 0 && split < 100 && rollout > 0 && rollout <= 100 )) || die "--split must be 1-99 and --rollout 1-100"
  [[ -n "$hypothesis" ]] || hypothesis="Changing $flag will make $event go $direction"

  # A flag can only be in one active experiment.
  local busy
  busy=$(api experiments/ --jq "[.results[] | select(.status != \"completed\") | select((.feature | if type == \"object\" then .name else (. | tostring) end) == \"$flag\") | \"\(.id) (\(.status))\"][0] // empty")
  [[ -z "$busy" ]] || die "flag '$flag' is already in experiment $busy. Reuse it, or finish it first."

  local per_variant=$(( split / ${#variants[@]} ))
  guard_write "create flag '$flag' (control + ${variants[*]%%=*}), metric '$event' ($aggregation, $direction is good), experiment: ${rollout}% of users join, ${per_variant}% of them per variant (not started)"

  # 1. The flag. Its own value is control. Reuse it if it exists.
  $FS feature get "$flag" >/dev/null 2>&1 || $FS feature create "$flag" --value control --enabled --description "A/B test: $hypothesis" >/dev/null 2>&1 \
    || die "could not create flag '$flag' (try: flagsmith feature create $flag --value control --enabled)"

  # 2. Keyed variants at weight 0; the experiment sets the real split. A variant without a key records no exposures.
  local allocations="" pair key value option_id
  for pair in "${variants[@]}"; do
    key="${pair%%=*}" value="${pair#*=}"
    option_id=$($FS feature get "$flag" --jq "[.variants[]? | select(.key == \"$key\") | .id][0] // empty")
    if [[ -z "$option_id" ]]; then
      $FS feature variant add "$flag" --key "$key" --value "$value" --weight 0 >/dev/null 2>&1 \
        || die "could not add variant '$key' (is '$flag' locked by a running experiment?)"
      option_id=$($FS feature get "$flag" --jq "[.variants[] | select(.key == \"$key\") | .id][0]")
    fi
    allocations+="${allocations:+,}{\"multivariate_feature_option\":$option_id,\"percentage_allocation\":$per_variant}"
  done
  local feature_id
  feature_id=$($FS feature get "$flag" --jq '.id')

  # 3. The metric (reused if one already counts this event). The event name is case-sensitive.
  local metric_id
  metric_id=$(api experiment-metrics/ --jq "[.results[] | select(.definition.event == \"$event\" and .aggregation == \"$aggregation\") | .id][0] // empty")
  if [[ -z "$metric_id" ]]; then
    metric_id=$(api experiment-metrics/ -X POST --input - --jq '.id' <<JSON
{"name":$(json_str "$event"),"aggregation":"$aggregation","direction":"$direction","definition":{"version":1,"event":$(json_str "$event")}}
JSON
)
  fi

  # 4. The experiment, created but NOT started (starting locks the flag).
  local experiment_id
  experiment_id=$(api experiments/ -X POST --input - --jq '.id' <<JSON
{"feature":$feature_id,"name":$(json_str "${flag}_experiment"),"hypothesis":$(json_str "$hypothesis"),
 "metrics":[{"metric":$metric_id,"expected_direction":"$expected"}],
 "experiment_rollout":{"enabled":true,"rollout_percentage":$rollout,
   "feature_state_value":{"type":"string","value":"control"},
   "multivariate_feature_state_values":[$allocations]}}
JSON
)
  echo "created: experiment $experiment_id on flag $flag (id $feature_id), metric $event (id $metric_id). Not started."
  echo "next: exp.sh wire $flag $event -> code change + PR -> after deploy: exp.sh start $experiment_id"
}

cmd_wire() {
  local flag="${1:?usage: wire <flag> <event>}" event="${2:?usage: wire <flag> <event>}" stack=""
  if [[ -f package.json ]]; then
    if grep -q '"@flagsmith/nodejs"\|"flagsmith-nodejs"' package.json; then stack=node
    elif grep -q '"react"' package.json; then stack=react
    elif grep -q '"@flagsmith/flagsmith"\|"flagsmith"' package.json; then stack=js
    else stack=node; fi
  elif ls requirements*.txt pyproject.toml setup.py Pipfile >/dev/null 2>&1; then stack=python
  elif [[ -f go.mod ]]; then stack=go
  elif ls pom.xml build.gradle* >/dev/null 2>&1; then stack=java
  elif [[ -f pubspec.yaml ]]; then stack=flutter
  fi
  case "$stack" in
    react) cat <<EOF
stack: React (@flagsmith/flagsmith >= 12.4; FlagsmithProvider options: identity: userId, enableEvents: true)
  const flag = useExperiment('$flag')      // from '@flagsmith/flagsmith/react'; null until flags load; records the exposure
  const variant = flag?.value ?? 'control'
  useFlagsmith().trackEvent('$event')      // where success happens
  If you read it with flagsmith.getExperimentFlag yourself: flags load AFTER the first render, so read it in a useEffect.
EOF
    ;;
    js) cat <<EOF
stack: browser JS (@flagsmith/flagsmith >= 12.4; flagsmith.init({ environmentID, identity: userId, enableEvents: true }))
  const flag = flagsmith.getExperimentFlag('$flag')   // after init resolves; records the exposure
  flagsmith.trackEvent('$event')                      // where success happens; flushEvents() before unload
EOF
    ;;
    node) cat <<EOF
stack: Node (@flagsmith/nodejs >= 9.1; new Flagsmith({ environmentKey, enableEvents: true }))
  const flag = await flagsmith.getExperimentFlag('$flag', userId)   // records the exposure
  flagsmith.trackEvent('$event', { identifier: userId })            // where success happens; await close() on exit
EOF
    ;;
    python) cat <<EOF
stack: Python (flagsmith >= 6.3; Flagsmith(environment_key=..., enable_events=True))
  flag = flagsmith.get_experiment_flag("$flag", identifier=user_id)   # records the exposure
  flagsmith.track_event("$event", identifier=user_id)                 # where success happens
EOF
    ;;
    go) cat <<EOF
stack: Go (flagsmith-go-client/v5 >= 5.3; flagsmith.NewClient(key, flagsmith.WithEvents(ctx)))
  flag, err := client.GetExperimentFlag(ctx, "$flag", flagsmith.NewEvaluationContext(userID, nil))
  err = client.TrackEvent("$event", &flagsmith.EventOptions{Identifier: userID})   // FlushEvents(ctx) on exit
EOF
    ;;
    java) cat <<EOF
stack: Java (flagsmith-java-client >= 8.2; FlagsmithConfig.newBuilder().withEnableEvents(true))
  BaseFlag flag = flagsmith.getExperimentFlag("$flag", userId);
  flagsmith.trackEvent("$event", userId, null, null, null);   // close() on exit
EOF
    ;;
    flutter) cat <<EOF
stack: Flutter (flagsmith >= 6.2; FlagsmithConfig(enableEvents: true))
  final flag = await flagsmith.getExperimentFlag('$flag', user: Identity(identifier: userId));
  flagsmith.trackEvent('$event', user: Identity(identifier: userId));   // flushEvents() on close
EOF
    ;;
    *) echo "stack: not detected. See references/sdk-wiring.md (JS, React, Node, Python, Java, Go, Flutter)." ;;
  esac
  echo "rules: same user id for both calls; '$event' spelled exactly; control's code path unchanged; no Flagsmith key in git."
  local inits
  inits=$(code_refs "flagsmith" | grep -c -i -E "init\(|new Flagsmith|Flagsmith\(|NewClient|FlagsmithProvider|FlagsmithClient" || true)
  if (( inits > 0 )); then echo "the app already sets up Flagsmith in $inits place(s): reuse that client, just make sure events are on."
  else echo "no Flagsmith setup found in this repo: add the init above (see references/sdk-wiring.md)."; fi
}

cmd_start() {
  local id="${1:?usage: start <experiment_id>}" flag status
  status=$(api "experiments/$id/" --jq '.status')
  [[ "$status" == "created" || "$status" == "paused" ]] || die "experiment $id is $status. Only created or paused experiments can start."
  flag=$(experiment_flag "$id")
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1 && [[ "${FORCE_START:-}" != "yes" ]]; then
    [[ -n "$(code_refs "$flag")" ]] || die "no code in this repo reads '$flag'. Merge and deploy the code first (FORCE_START=yes if it lives in another repo)."
  fi
  guard_write "start experiment $id on '$flag': real users start getting variants and the flag is locked"
  api "experiments/$id/start/" -X POST --jq '"started: experiment \(.id) is \(.status)"'
  echo "next: exp.sh verify $flag, then exp.sh watch $id"
}

cmd_verify() {
  local flag="${1:?usage: verify <flag> [users]}" users="${2:-20}" i
  for ((i = 1; i <= users; i++)); do
    $FS evaluate "$flag" --identity "exp-verify-$i" --jq '.value | tostring' 2>/dev/null || echo "error"
  done | sort | uniq -c | awk -v n="$users" '{ c = $1; $1 = ""; printf "%s%s=%d", (NR > 1 ? ", " : n " sample users get: "), substr($0, 2), c } END { print "" }'
}

cmd_traffic() {
  local id="${1:?usage: traffic <experiment_id> [users]}" users="${2:-1000}" name flag cache
  name=$(env_name)
  is_prod "$name" && die "never send fake traffic to '$name': it would pollute real results."
  [[ "$(api "experiments/$id/" --jq '.status')" == "running" ]] || die "experiment $id is not running. Start it first."
  flag=$(experiment_flag "$id")
  guard_write "send $users fake users to experiment $id in '$name' (test environments only)"
  cache="${XDG_CACHE_HOME:-$HOME/.cache}/flagsmith-exp"
  if [[ ! -d "$cache/node_modules/@flagsmith/nodejs" ]]; then
    command -v npm >/dev/null || die "traffic needs Node.js 18+ and npm"
    mkdir -p "$cache" && npm install --prefix "$cache" --silent --no-audit --no-fund "@flagsmith/nodejs@^9.1" >/dev/null
  fi
  cp "$HERE/simulate.mjs" "$cache/simulate.mjs"
  local event
  event=$(api "experiments/$id/" --jq '.metrics[0].metric' | xargs -I{} $FS api "api/v1/environments/$(env_key)/experiment-metrics/{}/" --jq '.definition.event')
  node "$cache/simulate.mjs" "$(env_key)" "$($FS config --jq '.apiUrl.value')" "$flag" "$event" "$users"
  echo "next: wait ~1 minute for events to land, then exp.sh watch $id"
}

# One-word verdict: WINNER <key> | control wins | inconclusive | not enough data | no results yet.
verdict() {
  api "experiments/$1/results/" --jq '
    .results.payload as $p | ($p.metrics[0] // null) as $m
    | if $m == null then "no results yet"
      elif ($p.srm_p_value // 1) < 0.001 then "sample ratio mismatch"
      else [($m.inference // {}) | to_entries[] | select(.value != null)] as $inf
      | if ($inf | length) == 0 then "not enough data"
        elif ($inf | map(select(.value.chance_to_win >= 0.95)) | length) > 0 then "WINNER " + ($inf | max_by(.value.chance_to_win) | .key)
        elif ($inf | all(.value.chance_to_win <= 0.05)) then "control wins"
        else "inconclusive" end end'
}

cmd_results() {
  local id="${1:?usage: results <experiment_id>}"
  api "experiments/$id/results/refresh/" -X POST >/dev/null 2>&1 || true  # allowed once per 5 min; a 429 just means "use the last snapshot"
  api "experiments/$id/results/" --jq '
    .results as $r
    | if ($r.payload.metrics[0] // null) == null then "no results yet (needs traffic; the first refresh can take a minute)"
      else ($r.payload.metrics[0]) as $m
      | ([$m.variants | to_entries[] | "\(.key) \(.value.sum)/\(.value.n) = \(if .value.n > 0 then (.value.sum / .value.n * 1000 | round / 10) else 0 end)%"] | join(" | ")),
        ([($m.inference // {}) | to_entries[] | select(.value != null)
          | "\(.key) vs control: \(if .value.lift >= 0 then "+" else "" end)\(.value.lift * 1000 | round / 10)% (95% range \(.value.ci_low * 1000 | round / 10) to \(.value.ci_high * 1000 | round / 10)), \(.value.chance_to_win * 1000 | round / 10)% chance to beat control"] | .[]),
        "as of \($r.as_of)" end'
  local v
  v=$(verdict "$id")
  case "$v" in
    WINNER*) echo "verdict: $v. Ask the human, then: exp.sh finish $id ${v#WINNER }" ;;
    "control wins") echo "verdict: control wins. Ask the human, then: exp.sh finish $id control" ;;
    "sample ratio mismatch") echo "verdict: DO NOT ACT - traffic did not split as configured (sample ratio mismatch). Check the code and rollout." ;;
    inconclusive) echo "verdict: inconclusive - no variant has a 95% chance yet. Keep it running: exp.sh watch $id" ;;
    *) echo "verdict: $v - each variant needs 50+ users and 5+ conversions. Keep it running: exp.sh watch $id" ;;
  esac
}

cmd_watch() {
  local id="${1:?usage: watch <experiment_id> [minutes]}" minutes="${2:-8}" v end
  end=$(( $(date +%s) + minutes * 60 ))
  while :; do
    api "experiments/$id/results/refresh/" -X POST >/dev/null 2>&1 || true
    v=$(verdict "$id")
    [[ "$v" == WINNER* || "$v" == "control wins" || "$v" == "sample ratio mismatch" ]] && break
    (( $(date +%s) + 60 < end )) || break
    sleep 60
  done
  if [[ "$v" == WINNER* || "$v" == "control wins" || "$v" == "sample ratio mismatch" ]]; then cmd_results "$id"
  else echo "still '$v' after ${minutes}m. Tell the human and run watch again later; do not poll results in a loop."; fi
}

cmd_pause() {
  local id="${1:?usage: pause <experiment_id>}"
  guard_write "pause experiment $id: everyone gets control until it starts again"
  api "experiments/$id/pause/" -X POST --jq '"paused: experiment \(.id) is \(.status). Resume: exp.sh start \(.id)"'
}

cmd_finish() {
  local id="${1:?usage: finish <experiment_id> <variant_key|control|disable>}" decision="${2:?usage: finish <experiment_id> <variant_key|control|disable>}" body flag v
  flag=$(experiment_flag "$id")
  v=$(verdict "$id")
  [[ "$v" != "sample ratio mismatch" ]] || die "results have a sample ratio mismatch. Do not roll anything out; fix the split first."
  if [[ "$decision" == "control" || "$decision" == "disable" ]]; then
    body="{\"rollout_decision\":\"$decision\"}"
  else
    local option_id
    option_id=$($FS feature get "$flag" --jq "[.variants[] | select(.key == \"$decision\") | .id][0] // empty")
    [[ -n "$option_id" ]] || die "flag '$flag' has no variant '$decision'. Variants: $($FS feature get "$flag" --jq '[.variants[].key] | join(", ")')"
    body="{\"rollout_decision\":\"variant\",\"rollout_variant\":$option_id}"
  fi
  [[ "$v" == "WINNER $decision" || ( "$decision" == "control" && "$v" == "control wins" ) ]] \
    || echo "note: the results say '$v', not '$decision'. Only go on if the human chose this on purpose."
  guard_write "end experiment $id and give '$decision' to everyone. This cannot be undone: an ended experiment cannot restart"
  api "experiments/$id/complete/" -X POST --input - --jq '"finished: experiment \(.id) is \(.status)"' <<< "$body"
  echo "rolled out: everyone now gets '$decision'"
  local refs
  refs=$(code_refs "$flag")
  if [[ -n "$refs" ]]; then
    echo "code to clean up ($(wc -l <<< "$refs") line(s)):"
    head -n 5 <<< "$refs"
  fi
  echo "next: PR that keeps only the '$decision' path and removes the flag calls; after merge: exp.sh cleanup $flag"
}

cmd_cleanup() {
  local flag="${1:?usage: cleanup <flag>}" refs live
  refs=$(code_refs "$flag")
  if [[ -n "$refs" ]]; then
    echo "refusing: code still reads '$flag':"
    head -n 5 <<< "$refs"
    echo "remove these (keep the winning path), merge, pull, then run cleanup again."
    exit 1
  fi
  live=$(api experiments/ --jq "[.results[] | select(.status == \"running\" or .status == \"paused\" or .status == \"created\") | select((.feature | if type == \"object\" then .name else (. | tostring) end) == \"$flag\") | \"\(.id) (\(.status))\"][0] // empty")
  [[ -z "$live" ]] || die "experiment $live still uses '$flag'. Finish it first: exp.sh finish <id> <choice>"
  guard_write "archive flag '$flag' (hidden everywhere; undo with: flagsmith feature update $flag --unarchive)"
  $FS feature update "$flag" --archive >/dev/null 2>&1 || die "could not archive '$flag' (run: flagsmith feature update $flag --archive)"
  echo "archived: $flag. Undo: flagsmith feature update $flag --unarchive"
}

cmd_stale() {
  local days="${1:-30}" pid since name created last when label
  pid=$(project_id)
  since=$(date -u -d "-$days days" +%s 2>/dev/null || date -u -v-"$days"d +%s)
  # Last audit-log change, or the creation date when the plan has no audit log. (Flagsmith's own stale tag needs a paid plan.)
  $FS api "api/v1/projects/$pid/features/?page_size=100" --jq '.results[] | select(.is_archived | not) | "\(.name) \(.created_date)"' |
    while read -r name created; do
      last=$($FS api "api/v1/projects/$pid/audit/?search=$name&page_size=1" --jq '.results[0].created_date // empty' 2>/dev/null || true)
      when="${last:-$created}" label=$([[ -n "$last" ]] && echo "last change" || echo "created")
      if (( $(date -u -d "$when" +%s 2>/dev/null || echo 0) < since )); then
        echo "stale? $name ($label ${when:0:10}, $(code_refs "$name" | wc -l | tr -d ' ') code refs)"
      fi
    done | { grep . || echo "no flags untouched for $days+ days"; }
}

cmd_log() { if [[ -f "$LOG" ]]; then tail -n 20 "$LOG"; else echo "no changes applied yet"; fi; }

case "${1:-}" in
  check|preflight) shift; cmd_check "$@" ;;
  create|wire|start|verify|traffic|results|watch|pause|finish|cleanup|stale|log) c="$1"; shift; "cmd_$c" "$@" ;;
  *) sed -n '2,20p' "$0"; exit 1 ;;
esac
