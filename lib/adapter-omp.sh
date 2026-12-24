# nightwatch adapter: omp harness. Contract: nw_session_id, nw_agent_pids, nw_resume_cmd.
nw_session_id() {
  local p f
  for p in $(pgrep -x omp); do
    f=$(lsof -p "$p" 2>/dev/null | awk '/session-owners/ {print $NF; exit}')
    if [[ -n $f ]]; then basename "$f" .lock; return 0; fi
  done
  ls -t "$session_lock_dir"/*.lock 2>/dev/null | head -1 | xargs -r basename | sed 's/\.lock$//'
}
nw_agent_pids() { # pids whose cmdline is exactly the agent CLI name
  local p c
  for p in /proc/[0-9]*; do
    c=$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null)
    c=${c// /}
    [[ $c == "$agent_cmdline" ]] && echo "${p#/proc/}"
  done
}
nw_resume_cmd() { # $1=sid $2=prompt_file -> command string
  local cmd=${resume_cmd//\{sid\}/$1}
  cmd=${cmd//\{prompt_file\}/$2}
  printf '%s' "$cmd"
}