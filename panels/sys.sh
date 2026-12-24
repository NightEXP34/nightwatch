# panel: CPU — utilization bar, load averages, core count.
panel_cpu() {
  local w=$1 r=$2 col=$3 t=$4
  printf '%s CPU %s cores\n' "$C_B" "$NPROC"
  printf ' util %s %s%s%%   load %s %s %s\n' "$(bar "$r" 20 "$col")" "$col" "$r" "$L1" "$L5" "$L15"
}
# panel: memory — used/total bar.
panel_mem() {
  local w=$1 r=$2 col=$3
  printf '%s RAM %s\n' "$C_B" "$(( MT / 1024 / 1024 )) GiB"
  printf ' used %s %s%s/%s MiB\n' "$(bar "$r" 20 "$col")" "$col" "$MU" "$(( MT / 1024 ))"
}