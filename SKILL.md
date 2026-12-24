# nightwatch handoff (agent runbook)

Use when a task you are about to run needs the GPU and your inference service
holds it.

1. Finish your message first; the handoff waits `--delay` seconds before
   stopping anything.
2. Launch: `bin/nightwatch handoff --task '<cmd>' --delay 25 --label <name>`.
   The command runs detached; your turn ends when the service stops.
3. You are relaunched in a fresh terminal with a continuation prompt pointing
   at `<state_dir>/<ts>/state.json`. On resume: read state.json (task exit
   code, timings, service restart status), report a one-paragraph summary, then
   continue unfinished work.
4. `bin/nightwatch status` prints the latest state without a handoff.

Failure paths: task exit code != 0 or timeout (124) still restarts the service
and wakes you with the failure summary; a failed service restart is reported
in state.json as `service_up: no`.

Restart failsafe: if the GPU is still held by another process when the task
finishes, the supervisor waits up to `gpu_free_timeout` for it to free, then
restarts and retries up to `restart_attempts` times; attempts and GPU busy
state land in state.json.