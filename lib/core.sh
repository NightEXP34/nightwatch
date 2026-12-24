# nightwatch core — GPU handoff lifecycle. Harness-agnostic: everything
# harness-specific lives in lib/adapter-*.sh (session discovery, resume command).
set -uo pipefail
NW_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Self-detach under the user manager so no shell-session reaping can kill the
# supervisor; setsid fallback when systemd-run is unavailable.
if [[ -z ${NW_DETACHED:-} ]]; then
  if command -v systemd-run >/dev/null; then
    exec systemd-run --user --collect --quiet env NW_DETACHED=1 bash "$0" "$@"
  fi
  exec setsid nohup bash "$0" "$@" </dev/null >/dev/null 2>&1 &
  exit 0
fi

. "$NW_ROOT/lib/config.sh"
. "$NW_ROOT/lib/adapter-omp.sh"

ts="$(date +%Y%m%dT%H%M%S)"
STATE="$state_dir/$ts"
mkdir -p "$STATE"
log() { echo "[$(date +%T)] $*" >> "$STATE/supervisor.log"; }

task="" delay=0 timeout=$task_timeout label="task"
while [[ $# -gt 0 ]]; do case "$1" in
  --task) task="$2"; shift 2;; --delay) delay="$2"; shift 2;;
  --timeout) timeout="$2"; shift 2;; --label) label="$2"; shift 2;;
  *) echo "nightwatch handoff: unknown arg $1" >&2; exit 2;; esac; done
[[ -n $task ]] || { echo "nightwatch handoff: --task required" >&2; exit 2; }

# 1. discover the GPU-holding service: walk ancestors of each compute app
#    until cmdline matches gpu_service_pattern; that ancestor is the root to stop.
gpids=$(nvidia-smi --query-compute-apps=pid --format=csv,noheader | tr -d ' ')
svc_pid=""
for p in $gpids; do
  q=$p
  while [[ -n $q && $q != 0 && $q != 1 ]]; do
    cl=$(tr '\0' ' ' < "/proc/$q/cmdline" 2>/dev/null)
    if [[ $cl == *"$gpu_service_pattern"* ]]; then svc_pid=$q; break; fi
    q=$(awk '{print $4}' "/proc/$q/stat" 2>/dev/null)
  done
  [[ -n $svc_pid ]] && break
done
[[ -n $svc_pid ]] || { log "no GPU service matching '$gpu_service_pattern'"; exit 3; }
svc_cmd=$(tr '\0' ' ' < "/proc/$svc_pid/cmdline")
svc_cwd=$(readlink "/proc/$svc_pid/cwd")
sid=$(nw_session_id)
agents=$(nw_agent_pids)
log "service pid=$svc_pid sid=$sid agents=$agents"
printf '{"label":"%s","service_pid":%s,"service_cmd":"%s","service_cwd":"%s","session":"%s"}\n' \
  "$label" "$svc_pid" "${svc_cmd//\"/\\\"}" "$svc_cwd" "$sid" > "$STATE/state.json"

# 2. let the agent finish its message, then stop service and agent session.
sleep "$delay"
pgid=$(ps -o pgid= -p "$svc_pid" | tr -d ' ')
kill -TERM -- "-$pgid" 2>/dev/null
for _ in $(seq "$stop_grace"); do
  ss -ltn 2>/dev/null | grep -q ":$health_port " || break
  sleep 1
done
ss -ltn 2>/dev/null | grep -q ":$health_port " && kill -KILL -- "-$pgid" 2>/dev/null
for a in $agents; do kill -TERM "$a" 2>/dev/null; done
log "service stopped, agents terminated"

# 3. launch the task detached; it survives the agent's death.
setsid nohup bash -c "$task; echo \$? > '$STATE/exit_code'" > "$STATE/train.log" 2>&1 &
task_pid=$!
log "task started pid=$task_pid"
printf '{"task_cmd":"%s","task_pid":%s,"task_start":%s}\n' "${task//\"/\\\"}" "$task_pid" "$(date +%s)" >> "$STATE/state.json"

# 4. monitor: exit_code file, process death, or timeout.
t0=$SECONDS
while :; do
  [[ -f $STATE/exit_code ]] && break
  if ! kill -0 "$task_pid" 2>/dev/null; then
    sleep 2
    if [[ ! -f $STATE/exit_code ]]; then
      echo 1 > "$STATE/exit_code" 2>/dev/null || log "exit code lost for pid $task_pid"
    fi
    [[ -f $STATE/exit_code ]] && break
  fi
  (( SECONDS - t0 > timeout )) && { echo 124 > "$STATE/exit_code"; break; }
  sleep "$monitor_interval"
done
code=$(cat "$STATE/exit_code" 2>/dev/null || echo 1)
log "task finished code=$code after $((SECONDS - t0))s"

# 5. restart the engine in its own terminal; failsafe: at this transition the
#    GPU may still be held by someone else (e.g. the user's own work). Wait for
#    it to free (bounded by gpu_free_timeout), then relaunch; if the health
#    port never opens, close that terminal and retry up to restart_attempts.
attempt=1; up=""; busy=""
while :; do
  busy=$(nvidia-smi --query-compute-apps=pid --format=csv,noheader | tr -d ' \n')
  waited=0
  while [[ -n $busy ]] && (( waited < gpu_free_timeout )); do
    sleep 5; waited=$((waited+5))
    busy=$(nvidia-smi --query-compute-apps=pid --format=csv,noheader | tr -d ' \n')
  done
  pkill -f -- '--title nightwatch-engine' 2>/dev/null
  kitty --title nightwatch-engine bash -lc "cd '$svc_cwd' && $svc_cmd" >/dev/null 2>&1 &
  up=""
  for _ in $(seq "$health_timeout"); do
    ss -ltn 2>/dev/null | grep -q ":$health_port " && { up=yes; break; }
    sleep 1
  done
  [[ -n $up ]] && break
  (( attempt >= restart_attempts )) && break
  log "restart attempt $attempt failed (gpu busy: ${busy:-none}); retry $((attempt+1))"
  attempt=$((attempt+1))
done
log "engine restart: ${up:-FAILED} after $attempt attempt(s); gpu busy at transition: ${busy:-none}"

# 6. reopen the harness in its own terminal with the continuation prompt.
{
  echo "nightwatch handoff '$label' finished. Task exit code: $code."
  echo "Train log: $STATE/train.log — supervisor log: $STATE/supervisor.log — state: $STATE/state.json"
  echo "Engine restart: ${up:-FAILED}. Read state.json and report a one-paragraph summary of this handoff to the user, then continue any unfinished work."
} > "$STATE/prompt.txt"
kitty --title nightwatch bash -lc "$(nw_resume_cmd "$sid" "$STATE/prompt.txt")" >/dev/null 2>&1 &
log "woken harness terminal for sid=$sid"
printf '{"exit_code":%s,"task_seconds":%s,"service_up":"%s","restart_attempts":%s,"gpu_busy_at_restart":"%s","woken":true}\n' \
  "$code" "$((SECONDS - t0))" "${up:-no}" "$attempt" "${busy:-none}" >> "$STATE/state.json"