# panel: GPU — utilization, temperature, VRAM, utilization history sparkline.
panel_gpu() {
  local w=$1 col; col=$(lvl "$GU" 60 85)
  local tcol; tcol=$(lvl "$GU_TEMP" 60 75)
  local vr=$(( GU_MEM * 100 / GU_MEMT )); local vcol; vcol=$(lvl "$vr" 70 90)
  printf '%s GPU %s%s\n' "$C_B" "$GU_NAME" "$C_X"
  printf ' util %s %s%s%%   temp %s%s°C%s\n' "$(bar "$GU" 20 "$col")" "$col" "$GU" "$tcol" "$GU_TEMP" "$C_X"
  printf ' vram %s %s%s/%s MiB\n' "$(bar "$vr" 20 "$vcol")" "$vcol" "$GU_MEM" "$GU_MEMT"
  printf ' hist %s\n' "$(spark "$hist")"
}