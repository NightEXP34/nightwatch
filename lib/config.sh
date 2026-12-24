# nightwatch config loader: defaults + user conf.
NW_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
gpu_service_pattern='serve.server'
health_port=8080
health_timeout=180
stop_grace=15
monitor_interval=3
task_timeout=3600
terminal_cmd='kitty --title nightwatch {script}'
resume_cmd='omp --restore {sid} "$(cat {prompt_file})"'
session_lock_dir="$HOME/.omp/run/session-owners"
agent_cmdline='omp'
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nightwatch"
gpu_free_timeout=120
restart_attempts=3
width_threshold=100
refresh=1
[[ -f $NW_ROOT/conf/nightwatch.conf ]] && . "$NW_ROOT/conf/nightwatch.conf"
mkdir -p "$state_dir"