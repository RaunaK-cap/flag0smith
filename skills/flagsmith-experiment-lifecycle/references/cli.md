# CLI and API calls behind exp.sh

Use these only to do a step by hand when `exp.sh` fails. Credentials stay inside the CLI. `E` = `api/v1/environments/<env key>` (`flagsmith config --jq .environment.value`).
Keep output small: always add `--jq` to pick only the fields you need.

| exp.sh | CLI / API |
|---|---|
| check | `flagsmith --version`, `flagsmith auth status`, `flagsmith config`, `flagsmith api E/warehouse-connections/ --jq '.[].status'` |
| create: flag | `flagsmith feature create <flag> --value control --enabled` |
| create: variant | `flagsmith feature variant add <flag> --key <key> --value <value> --weight 0` (keys are required; `--variants` on create cannot set keys) |
| create: ids | `flagsmith feature get <flag> --jq '{id, variants: [.variants[] \| {id, key}]}'` |
| create: metric | `flagsmith api E/experiment-metrics/ -X POST --input -` with `{"name","aggregation":"occurrence","direction":"up","definition":{"version":1,"event":"<event>"}}` |
| create: experiment | `flagsmith api E/experiments/ -X POST --input -` with `{"feature":<id>,"name","hypothesis","metrics":[{"metric":<id>,"expected_direction":"increase"}],"experiment_rollout":{"enabled":true,"rollout_percentage":100,"feature_state_value":{"type":"string","value":"control"},"multivariate_feature_state_values":[{"multivariate_feature_option":<variant id>,"percentage_allocation":50}]}}` |
| start / pause | `flagsmith api E/experiments/<id>/start/ -X POST`, `.../pause/` |
| verify | `flagsmith evaluate <flag> --identity <id> --jq .value` |
| results | `flagsmith api E/experiments/<id>/results/refresh/ -X POST` (1 per 5 min), then `flagsmith api E/experiments/<id>/results/ --jq '.results.payload.metrics[0]'` -> `variants{key:{n,sum}}`, `inference{key:{lift,ci_low,ci_high,chance_to_win}}`; `.results.payload.srm_p_value` |
| finish | `flagsmith api E/experiments/<id>/complete/ -X POST --input -` with `{"rollout_decision":"control"\|"disable"}` or `{"rollout_decision":"variant","rollout_variant":<variant id>}` |
| cleanup | `git grep -n <flag>`, then `flagsmith feature update <flag> --archive` (undo `--unarchive`) |
| stale | `flagsmith feature list --jq '.[].name'` + `flagsmith api api/v1/projects/<pid>/audit/?search=<flag>&page_size=1` |

Other useful commands:
- `flagsmith flag list` - every flag and its state in the environment.
- `flagsmith eval <flag> --test` - exits non-zero when the flag is off (gate CI steps).
- `flagsmith eval --js > state.json` - flag state a frontend SDK can hydrate from.
- Experiment link: `https://app.flagsmith.com/project/<pid>/environment/<env key>/experiments/<id>` (self-hosted: your dashboard URL).
