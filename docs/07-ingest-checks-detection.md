# Ingest, data checks and appliance detection

Every upload goes through one Edge Function, `ingest-telemetry`. It checks the data, stores it, and works out which appliances switched on or off. Checks that need days of history run once a night in the database.

![When each check runs](diagrams/checks-live-and-daily.png)

## 1. The ingest function

The code is split so that the logic can be tested without a database:

| File | Contains |
|---|---|
| `supabase/functions/ingest-telemetry/checks.ts` | Pure functions for the Group 1 checks: parse the body, check one row, return a reason code or "ok" |
| `supabase/functions/ingest-telemetry/detect.ts` | The step detector as a pure function: previous state and new rows in, events and new state out |
| `supabase/functions/ingest-telemetry/handler.ts` | The steps below in order, written against a small store interface, so the tests run it with an in-memory store |
| `supabase/functions/ingest-telemetry/index.ts` | Connects the handler to Supabase: reads and writes with the service role and saves each detection result through the `apply_detection` database function |
| `checks_test.ts`, `detect_test.ts`, `handler_test.ts` | IN-01 to IN-15 and DE-01 to DE-15 from [10-testing.md](10-testing.md) |

## 2. Group 1: checks on every upload

The order matters. Steps 1 and 2 reject the whole upload; steps 3 to 5 reject only the failing row, so one bad row never punches a hole in the rows around it. Every failure is written to `flagged_readings` with the reason code, the value and the limit, for example `{"value": 31250, "limit": 15000, "unit": "W"}`.

| Step | Check | Code on failure | Answer |
|---|---|---|---|
| 1 | Bearer key present; its SHA-256 hash matches a device with `revoked_at` empty | `auth_invalid_key` | 401, nothing stored |
| 2 | At most 60 rows in the upload, at most 15 uploads a minute for this meter | `rate_limit_exceeded` | 429, nothing stored |
| 3 | `recorded_at` parses; numbers are finite | `schema_malformed` | Row flagged |
| 4 | `recorded_at` between 24 hours ago and 60 seconds ahead of server time | `ts_too_old`, `ts_future` | Row flagged |
| 5 | Voltage 180-260 V; power 0 up to the home's `max_power_w`; peak not below mean; power factor 0-1 and not below 0.1 above 10 W | `bounds_voltage`, `bounds_power`, `bounds_power_factor` | Row flagged |
| 6 | Insert with `on conflict (device_id, recorded_at) do nothing` | none (a repeat is counted as a duplicate) | |
| 7 | Run the step detector on the stored rows newer than the live-status row, oldest first, up to 900 at a time | | |
| 8 | Save the events and the live-status row in one transaction (`apply_detection`); update `devices.last_seen_at` and `firmware_version` | | 200 with counts |

The reading is the source of truth. If detection fails, the stored rows stay, the error is logged and the answer is still 200. The next upload runs every stored row newer than the live-status row, so a failed run is caught up. `apply_detection` also checks that the live-status row has not moved since it was read. If another upload from the same meter got there first, this run is dropped and the next upload picks up its rows, so an event is never counted twice. A row older than the live-status row (a late retry) is stored but not run through the detector.

Limits in steps 2 and 5 are starting values from the Design Document. The timestamp window is agreed.

## 3. Groups 2 to 4 and unusual use: once a night

`run_daily_checks()` runs after midnight Cairo time and looks at the Cairo day that just ended, for every home with a meter. Each finding writes one `flagged_readings` row (with `group_no`, the code and the details) and, where the user should know, one notification. The numbers are starting values to tune on the bench and in the first weeks of real data.

| Group | Code | Rule (starting value) | Who is told |
|---|---|---|---|
| 2 Time | `gap` | No rows for more than 5 minutes | Nobody on its own; feeds the next two |
| 2 Time | `house_outage` | A gap that overlaps gaps at two or more other homes in the same distribution area | User; with three or more homes the admin gets a suggested area alert |
| 2 Time | `device_offline` | Any other gap over 30 minutes. The meter cannot tell a power cut in one home from a Wi-Fi fault, so the user sees "meter offline: check power and Wi-Fi" | User |
| 2 Time | `clock_jump` | Rows whose `recorded_at` is more than 30 seconds after the time the server received them | Admin (flag list) |
| 3 Pattern | `stuck_value` | Exactly the same power for 30 minutes or more while above 0 W | User and admin |
| 3 Pattern | `spike_burst` | More than 20 lone spikes in the day (one row far from both neighbours) | Admin |
| 3 Pattern | `drift` | The day's always-on load (10th percentile of power) less than half or more than double its 28-day median, three days running. Usually the CT has moved | User and admin |
| 3 Pattern | `flat_zero` | 0 W for 2 hours or more. A home with a fridge never reads zero, so the CT is probably off the wire | User |
| 4 Logic | `sum_exceeds_total` | For more than 30 minutes, the appliances marked on add up to more than the measured total plus 15% and 50 W. An off step was missed | Admin |
| 4 Logic | `fake_saving` | 0 W or no rows for 24 hours or more while the home earned saving points. Saving points are not awarded for that day | Admin |
| Use | `unusual_use` (notification only, not a flag) | The day's kWh above 130% of the home's own 28-day daily average, with at least 7 days of history | User; the mascot shows concern |

A second pairing attempt, which the Design Document put in Group 4, is handled live: pairing a new meter to a home revokes the home's old key and writes an audit row.

## 4. Appliance detection: step-change matching

![Step-change detection, worked example](diagrams/step-change-detection.png)

The meter sees the whole home. When an appliance switches on, the total jumps up by about that appliance's power; when it switches off, the total drops by the same amount. Guided setup measures each appliance's jump once. Detection then matches every new jump against those saved jumps.

### What is saved per appliance

| Column | Meaning | Where it comes from |
|---|---|---|
| `appliance_states.active_power_w`, `reactive_power_var` | The measured jump for each state | Guided setup: the user switches the appliance on and off while the meter is quiet |
| `kind` | `single` (kettle), `multi_state` (washing machine phases) or `variable` (inverter AC, at most one per meter) | User picks it |
| `on_threshold_w` | Smallest jump this appliance can explain; used for the variable appliance | Default: half the smallest measured state |
| `min_on_s` | An event shorter than this is discarded | Default by appliance type, below |
| `min_off_s` | An off gap shorter than this is joined to the event before it | Default by appliance type, below |
| `max_power_w` | Largest jump this appliance can explain | Setup reading plus 20% |

Default durations, from goruck/nilm, which took them from the BERT4NILM paper:

| Type | `min_on_s` | `min_off_s` |
|---|---|---|
| Kettle | 12 | 0 |
| Microwave | 12 | 30 |
| Fridge | 60 | 12 |
| Washing machine | 1800 | 160 |
| Dishwasher | 1800 | 1800 |
| Anything else (heater, iron, fan) | 16 | 16 |

### The rule

```
for each new row, oldest first:
    if the gap since the previous row is over 5 minutes:
        close every open event at the previous row's time
        level = this row's power
        continue

    if |power - previous power| >= max(50 W, 3% of power):
        moved_at = this row's time, unless already set
        continue                                 # mid-switch row or a lone spike

    step = power - level                         # the row is stable
    if |step| >= 50 W:                           # smaller steps are noise
        at = moved_at, or this row's time
        tolerance = max(50 W, 12% of |step|)
        candidates, each within tolerance of the step:
            step up:   saved states of appliances that are off
            step down: open events (their power, negative)
            any step:  an open multi-state appliance moving to another of its states
        several: the closest reactive power wins if every candidate has one,
                 otherwise the closest power
        none, step up, on_threshold_w <= step <= max_power_w:
                 the variable appliance
        switch on:    reopen the same appliance and state if it closed less than
                      min_off_s ago, otherwise open an event at `at`
        switch off:   close the event at `at`; if the whole run (every state of
                      it) lasted less than min_on_s, delete it    # debounce
        change state: close the old state's event and open the new one at `at`

        if the open events add up to more than power + max(50 W, 12% of power):
            close the newest open events until they fit          # missed off step
        level = power
    moved_at = empty

unknown_power_w = max(0, last power - sum of open events)
```

Two details make it work on 8-second averages:
- A switch in the middle of a window splits the jump across two rows. The rule waits for a **stable** row, so the two halves are measured as one jump from the old level to the new one, timed from the row where the power started to move.
- A one-row spike is never stable before the power returns, so it never becomes a step.

The detector's state lives in the database, so each upload carries on where the last one stopped, even when a switch is split across two uploads: the open and recent `appliance_events` (the last 3 hours, longer than any `min_off_s`), and on `device_live_status` the last row, the stable level (`level_w`, `level_var`) and `change_at`, the time the power started to move.

### Limits, stated plainly

- At most 5 appliances per meter. More saved jumps means more near-matches.
- Two appliances with jumps within the tolerance of each other cannot be told apart. Guided setup warns when a new appliance is within 15% of an existing one.
- Appliances switching within the same 8 seconds show as one combined jump. If no single appliance matches, it is shown as unknown load.
- Loads under 50 W are not separated.
- Switching an appliance off in the app does not close an event it has open. The next matching off step, the missed-off rule or a gap closes it.

## 5. Measuring accuracy

The ground-truth logger (UC-13) records when a person switched each appliance on and off. Accuracy is measured per appliance on the bench board, using the definitions in goruck/nilm's `nilm_metric.py`:

| Metric | Meaning | Target |
|---|---|---|
| F1 | On/off agreement, row by row, between detected events and logged events (2-second collar each side) | 0.8 or more for kettle, heater, washing-machine heating |
| MAE | Mean absolute error of the appliance's estimated power while on, against the plug-in meter | Reported per appliance |
| SAE | Error in total energy over the test: \|estimated kWh - true kWh\| / true kWh | Reported per appliance |

The results table and the raw CSVs go into the report. The fridge result is reported as measured, even if it is low: its 100 W jump is close to other small loads.

## 6. What EcoWatt takes from goruck/nilm, with credit

goruck/nilm (Lindo St. Angel, MIT licence) estimates appliance power with a neural network per appliance, trained on the UK REFIT dataset at an 8-second sample period. EcoWatt does not train or run those networks. It takes three ideas, credited in the code comments and in the report:

1. The per-appliance parameters: on threshold, maximum power, minimum on and off durations (`ml/common.py`, `params_appliance`).
2. The on/off debounce rule (`compute_status`), applied here to detected events.
3. The evaluation metrics F1, MAE and SAE (`ml/nilm_metric.py`).

Keeping the same 8-second period means data recorded by EcoWatt can later train a model of that kind; see [11-roadmap.md](11-roadmap.md).
