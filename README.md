# nightwatch

GPU handoff supervisor for agent harnesses whose inference service shares the
GPU with the work the agent kicks off. When an agent needs the whole GPU for a
long task (training, batch scoring), nightwatch stops the inference service,
runs the task detached, watches it from a surviving monitor process, restarts
the inference service, and relaunches the agent session with a continuation
prompt — so the agent resumes exactly where it left off.

## Lifecycle

```mermaid
flowchart LR
  A[handoff start] --> B[capture service cmdline, session id]
  B --> C[stop inference service + agent session]
  C --> D[wait: port closed, GPU free]
  D --> E[launch task detached, log + exit code]
  E --> F{monitor: exit file? dead? timeout?}
  F -- running --> F
  F -- done --> G[restart service, wait health port]
  G --> H[relaunch session in fresh terminal with continuation prompt]
  F -- failed/timeout --> G
```

The supervisor is launched detached before the agent's turn ends, so it
outlives both the inference service and the agent process.

## Usage

```bash
bin/nightwatch handoff --task '<command>' [--delay SEC] [--timeout SEC] [--label NAME]
bin/nightwatch status            # latest handoff state.json
```

`--delay` lets the agent finish writing its message before the service dies.
State lands in `$state_dir/<timestamp>/`: `state.json`, `train.log`,
`supervisor.log`, `exit_code`, `prompt.txt`, `wake.sh`.

## Configuration

`conf/nightwatch.conf` (shell-sourceable): service discovery pattern, health
port and timeouts, monitor interval, task timeout, resume command template,
session lock directory, state directory. The engine and the harness are
relaunched in their own kitty windows (titles `nightwatch-engine` and
`nightwatch`); the supervisor itself runs under `systemd-run --user` so no
shell-session reaping can kill it.

## Adapter contract

The core is harness-agnostic. An adapter (`lib/adapter-<harness>.sh`) provides:

- `nw_session_id` — id of the live agent session;
- `nw_agent_pids` — pids of the agent session processes to stop;
- `nw_resume_cmd <sid> <prompt_file>` — command that resumes the session with
  the continuation prompt.

`lib/adapter-omp.sh` implements this for the omp harness (session lock
discovery via `lsof`, resume via `omp --restore`).

## CLI dashboard

`bin/nightwatch dashboard` — colored ASCII terminal UI, refreshed every
`refresh` seconds, shown in the relaunch terminal:

- Wide layout (COLUMNS >= `width_threshold`): GPU panel (utilization,
  temperature, VRAM used/total, utilization sparkline), CPU panel (utilization,
  load, cores), memory panel, and the highlighted running-process panel
  (handoff task command, pid, uptime, status, GPU/CPU share) — the process
  panel is the primary one.
- Narrow layout: only the highlighted running process with inline GPU/CPU/VRAM
  percentages.
- Each panel is an independent module in `panels/` emitting lines for a given
  width; add a module and call it from the layout to customize. Colors are
  threshold-based (green/yellow/red) and can be disabled by setting the color
  variables empty.

## Restart failsafe

At the task-done → service-restart transition the GPU may still be held by
someone else (e.g. the user's own work). The supervisor waits for the GPU to
free (bounded by `gpu_free_timeout`), restarts the service, and retries up to
`restart_attempts` times if the health port never opens. Attempts and whether
the GPU was busy at the transition are recorded in `state.json`.