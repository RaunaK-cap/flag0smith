# Wiring the SDK

Source: docs.flagsmith.com/experimentation/run-an-experiment. Three jobs: **init with events on**, **experiment call where the user sees it** (records the exposure), **trackEvent where success happens**. Same identifier for both. Event name exact (case-sensitive).

| SDK | Minimum version | Install |
|---|---|---|
| JavaScript / React | `@flagsmith/flagsmith` 12.4.0 | `npm install @flagsmith/flagsmith@^12.4.0` |
| Node.js | `@flagsmith/nodejs` 9.1.0 (old `flagsmith-nodejs` cannot) | `npm install @flagsmith/nodejs@^9.1.0` |
| Python | `flagsmith` 6.3.0 | `pip install "flagsmith>=6.3.0"` |
| Java | `com.flagsmith:flagsmith-java-client` 8.2.0 | Maven/Gradle |
| Go | `flagsmith-go-client/v5` 5.3.0 | `go get github.com/Flagsmith/flagsmith-go-client/v5@v5.3.0` |
| Flutter | `flagsmith` 6.2.0 | `flutter pub add flagsmith:^6.2.0` |

If the app uses none of these, stop and tell the human.

## JavaScript (browser)
```js
import flagsmith from '@flagsmith/flagsmith';
await flagsmith.init({ environmentID: ENV_KEY, enableEvents: true });
await flagsmith.identify(userId);
const flag = flagsmith.getExperimentFlag('<flag>');      // records the exposure
if (flag?.value === '<variant value>') { /* new version */ } else { /* control */ }
flagsmith.trackEvent('<event>');                          // optional: { value: 99.5 } for sum/mean metrics
await flagsmith.flushEvents();                            // before unload / SSR response
```

## React
```jsx
import flagsmith from '@flagsmith/flagsmith';
import { FlagsmithProvider, useExperiment, useFlagsmith } from '@flagsmith/flagsmith/react';

<FlagsmithProvider flagsmith={flagsmith} options={{ environmentID: ENV_KEY, identity: userId, enableEvents: true }}>
  <App />
</FlagsmithProvider>

function Thing() {
  const flag = useExperiment('<flag>');                   // null until flags load; records the exposure on render
  const fs = useFlagsmith();
  return <button onClick={() => fs.trackEvent('<event>')}>{flag?.value === '<variant value>' ? 'New' : 'Old'}</button>;
}
```
Flags arrive **after** the first render. If you call `flagsmith.getExperimentFlag` yourself, do it in a `useEffect` (or after `init` resolves), never only as a `useState` starting value.

## Node.js
```js
import { Flagsmith } from '@flagsmith/nodejs';
const flagsmith = new Flagsmith({ environmentKey: ENV_KEY, enableEvents: true });
const flag = await flagsmith.getExperimentFlag('<flag>', userId);
flagsmith.trackEvent('<event>', { identifier: userId });
await flagsmith.close();                                  // before exit: sends buffered events
```
Do not enable local evaluation: experiment data comes from remote evaluation.

## Python
```python
from flagsmith import Flagsmith
flagsmith = Flagsmith(environment_key=ENV_KEY, enable_events=True)
flag = flagsmith.get_experiment_flag("<flag>", identifier=user_id)
flagsmith.track_event("<event>", identifier=user_id)
```
Short scripts: `event_processor_config=EventProcessorConfig(max_buffer_items=1)`, or buffered events are lost on exit.

## Java
```java
FlagsmithClient flagsmith = FlagsmithClient.newBuilder().setApiKey(ENV_KEY)
    .withConfiguration(FlagsmithConfig.newBuilder().withEnableEvents(true).build()).build();
BaseFlag flag = flagsmith.getExperimentFlag("<flag>", userId);
flagsmith.trackEvent("<event>", userId, null, null, null);
flagsmith.close();
```

## Go
```go
client := flagsmith.NewClient(ENV_KEY, flagsmith.WithEvents(eventsCtx))
flag, err := client.GetExperimentFlag(ctx, "<flag>", flagsmith.NewEvaluationContext(userID, nil))
err = client.TrackEvent("<event>", &flagsmith.EventOptions{Identifier: userID})
client.FlushEvents(flushCtx)                              // before exit
```

## Flutter
```dart
final flagsmith = await FlagsmithClient.init(apiKey: ENV_KEY, config: const FlagsmithConfig(enableEvents: true));
final user = Identity(identifier: userId);
final flag = await flagsmith.getExperimentFlag('<flag>', user: user);
flagsmith.trackEvent('<event>', user: user);
await flagsmith.flushEvents();
```

## Evaluate in one place, show in another
The experiment call records the exposure immediately. If you read the flag early (e.g. on the server) but show it later, use the normal flag call and record the exposure at display time, only for enrolled identities:
```js
const flag = flagsmith.getAllFlags()['<flag>'];
if (flag?.experiment?.inExperiment) flagsmith.trackExposureEvent('<flag>', { value: flag.variant });
```

## Self-hosted Flagsmith
Point the SDK at your API and events URL (JS: `api`, `eventProcessorConfig.eventsApiUrl`; Node: `apiUrl`, `eventProcessorConfig`; Python: `api_url`, `EventProcessorConfig(events_api_url=...)`).
- API: `https://<host>/api/v1/`
- Events with the Flagsmith database as warehouse: `https://<host>/api/` (the API receives events itself).
- CLI: `export FLAGSMITH_API_URL=https://<host>`; static key variable is scoped to the host, e.g. `FLAGSMITH_API_KEY_flagsmith_example_com`.
