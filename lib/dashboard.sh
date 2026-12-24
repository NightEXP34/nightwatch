# nightwatch dashboard — colored ASCII terminal UI, modular panels.
# Wide layout (COLUMNS >= width_threshold): gpu, cpu, mem, process panels.
# Narrow layout: highlighted running process with inline badges.
set -uo pipefail
NW_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$NW_ROOT/lib/config.sh"
for p in "$NW_ROOT"/panels/*.sh; do . "$p"; done

C_G=$'\e[32m'; C_Y=$'\e[33m'; C_R=$'\e[31m'; C_C=$'\e[36m'
C_D=$'\e[2m'; C_B=$'\e[1m'; C_V=$'\e[7m'; C_X=$'\e[0m'

bar() { # $1=ratio 0..1 $2=width $3=color -> colored bar
  local n=$(( ${1%.*} * $2 / 100 )); (( n > $2 )) && n=$2
  local s="" i
  for ((i=0; i<$2; i++)); do (( i < n )) && s+="${3}█" || s+="${C_D}░"; done
  printf '%s' "$s$C_X"
}
lvl() { # $1=value $2=warn $3=crit -> color
  (( $1 < $2 )) && printf '%s' "$C_G" || { (( $1 < $3 )) && printf '%s' "$C_Y" || printf '%s' "$C_R"; }
}
spark() { # $1=space-separated 0..100 values -> sparkline
  local out="" v i chars='▁▂▃▄▅▆▇█'
  for v in $1; do
    i=$(( v * 8 / 101 )); (( i > 8 )) && i=8
    out+="${C_C}${chars:$i:1}$C_X"
  done
  printf '%s' "$out"
}

collect() {
  read -r GU GU_TEMP GU_MEM GU_MEMT _ <<< "$(nvidia-smi --query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total --format=csv,noheader,nounits | head -1 | tr ',' ' ')"
  GU_NAME=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1)
  GPUPROC=$(nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader,nounits | head -1)
  GPUPID=${GPUPROC%%,*}; GPUMEM=${GPUPROC##*, }
  local c1 c2
  c1=$(awk '/^cpu /{u=$2+$3+$4+$6+$7+$8; print u, u+$5}' /proc/stat)
  sleep 0.3
  c2=$(awk '/^cpu /{u=$2+$3+$4+$6+$7+$8; print u, u+$5}' /proc/stat)
  CPUU=$(( ( $(cut -d' ' -f1 <<< "$c2") - $(cut -d' ' -f1 <<< "$c1") ) * 100 / ( $(cut -d' ' -f2 <<< "$c2") - $(cut -d' ' -f2 <<< "$c1") ) ))
  read -r L1 L5 L15 <<< "$(awk '{print $1, $2, $3}' /proc/loadavg)"
  NPROC=$(nproc)
  read -r MT MA <<< "$(awk '/MemTotal/{t=$2}/MemAvailable/{a=$2}END{print t, a}' /proc/meminfo)"
  MU=$(( (MT - MA) / 1024 ))
  # latest handoff state: running task
  SD=$(ls -t "$state_dir" 2>/dev/null | head -1)
  TASK_CMD=""; TASK_PID=""; TASK_START=""; TASK_DONE=""
  if [[ -n $SD ]]; then
    TASK_CMD=$(sed -n 's/.*"task_cmd":"\([^"]*\)".*/\1/p' "$state_dir/$SD/state.json")
    TASK_PID=$(sed -n 's/.*"task_pid":\([0-9]*\).*/\1/p' "$state_dir/$SD/state.json")
    TASK_START=$(sed -n 's/.*"task_start":\([0-9]*\).*/\1/p' "$state_dir/$SD/state.json")
    [[ -f $state_dir/$SD/exit_code ]] && TASK_DONE=$(cat "$state_dir/$SD/exit_code")
  fi
  TASK_CPU=""; [[ -n $TASK_PID ]] && kill -0 "$TASK_PID" 2>/dev/null && TASK_CPU=$(ps -o %cpu= -p "$TASK_PID" | tr -d ' ')
}

render() {
  local w=$1 out=""
  local gpu_col; gpu_col=$(lvl "$GU" 60 85)
  local tmp_col; tmp_col=$(lvl "$GU_TEMP" 60 75)
  local vram_r=$(( GU_MEM * 100 / GU_MEMT )); local vram_col; vram_col=$(lvl "$vram_r" 70 90)
  local cpu_r=${CPUU%% *}; local cpu_t=${CPUU##* }; local cpu_col; cpu_col=$(lvl "$cpu_r" 60 85)
  local mem_r=$(( MU * 100 / MT )); local mem_col; mem_col=$(lvl "$mem_r" 70 90)
  if (( w >= width_threshold )); then
    out+="${C_B}nightwatch${C_X} $(date +%H:%M:%S)  ${C_D}state: ${SD:-none}${C_X}\n"
    out+="$(panel_gpu "$w")\n"
    out+="$(panel_cpu "$w" "$cpu_r" "$cpu_col" "$cpu_t")\n"
    out+="$(panel_mem "$w" "$mem_r" "$mem_col")\n"
    out+="$(panel_process "$w" "$TASK_DONE")\n"
  else
    out+="$(panel_narrow "$w" "$cpu_r" "$cpu_col")\n"
  fi
  printf '%b' "$out"
}

hist=""
[[ ${BASH_SOURCE[0]} == "$0" ]] || return 0
while :; do
  collect
  hist="$hist $GU"
  hist=$(awk '{for(i=1;i<=NF;i++) if(i>30) printf "%s ", $i}' <<< "$hist")
  w=${NIGHTWATCH_COLS:-$(tput cols 2>/dev/null || echo 120)}; (( w > 0 )) || w=120
  printf '\e[H\e[2J%s' "$(render "$w")"
  sleep "$refresh"
done