# panel: running process — the highlighted primary panel (wide) and the
# narrow-layout single line. Shows handoff task command, pid, uptime, status.
panel_process() {
  local w=$1 done=$2
  if [[ -z $TASK_CMD ]]; then
    printf '%s process %snone running%s\n' "$C_B" "$C_D" "$C_X"
    return
  fi
  local el=0; [[ -n $TASK_START ]] && el=$(( $(date +%s) - TASK_START ))
  local status col
  if [[ -n $done ]]; then status="exit $done"; col=$C_D; else status="RUNNING"; col=$C_G; fi
  printf '%s▶ %s %s %s%s%s  pid %s  up %02d:%02d:%02d\n' \
    "$C_V" "$col" "$status" "$C_X" "$C_B" "${TASK_CMD:0:56}$C_X" \
    "$TASK_PID" $((el/3600)) $((el%3600/60)) $((el%60))
  printf '  gpu %s MiB (pid %s)  cpu %s%%  handoff %s\n' "$GPUMEM" "$GPUPID" "${TASK_CPU:-0}" "$SD"
}
panel_narrow() {
  local w=$1 r=$2 col=$3
  if [[ -z $TASK_CMD ]]; then
    printf '%s gpu %s%s%%  cpu %s%s%%  vram %s/%sM%s\n' "$C_V" "$col" "$GU" "$col" "$r" "$GU_MEM" "$GU_MEMT" "$C_X"
    return
  fi
  printf '%s▶ %s%s%s  gpu %s%s%%  cpu %s%s%%  vram %s/%sM%s\n' \
    "$C_V" "$C_G" "${TASK_CMD:0:36}" "$C_X" "$col" "$GU" "$col" "$r" "$GU_MEM" "$GU_MEMT" "$C_X"
}