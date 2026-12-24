# nightwatch adapter: omp harness. Contract: nw_session_id, nw_agent_pids, nw_resume_cmd.
nw_agent_pids() { # agent TUI pids: cmdline basename omp, excluding the worker daemon
  local p a1 c
  for p in /proc/[0-9]*; do
    c=$(tr '\0' '\n' < "$p/cmdline" 2>/dev/null)
    a1=${c%%$'\n'*}
    [[ $(basename "$a1") == omp ]] || continue
    [[ $c == *__omp_worker_daemon* ]] && continue
    echo "${p#/proc/}"
  done
}
nw_session_id() { # sid from the live agent's cmdline, else its lock file, else newest lock
  local p c sid
  for p in $(nw_agent_pids); do
    c=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
    sid=$(sed -n 's/.*--\(resume\|session\)[= ]\([0-9a-f-]*\).*/\2/p' <<< "$c" | head -1)
    [[ -n $sid ]] && { echo "$sid"; return 0; }
  done
  for p in $(nw_agent_pids); do
    sid=$(lsof -p "$p" 2>/dev/null | awk '/session-owners/ {print $NF; exit}')
    [[ -n $sid ]] && { basename "$sid" .lock; return 0; }
  done
  ls -t "$session_lock_dir"/*.lock 2>/dev/null | head -1 | xargs -r basename | sed 's/\.lock$//'
}
nw_resume_cmd() { # $1=sid $2=prompt_file -> command string
  local cmd=${resume_cmd//\{sid\}/$1}
  cmd=${cmd//\{prompt_file\}/$2}
  printf '%s' "$cmd"
}