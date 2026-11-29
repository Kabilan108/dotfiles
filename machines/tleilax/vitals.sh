# shellcheck shell=bash

read_first_line() {
  local line
  if IFS= read -r line < "$1"; then
    printf '%s' "$line"
  else
    printf 'na'
  fi 2>/dev/null
}

psi_some_avg10() {
  local avg10
  if IFS=' ' read -r _ avg10 _ < "/proc/pressure/$1"; then
    printf '%s' "${avg10#avg10=}"
  else
    printf 'na'
  fi 2>/dev/null
}

undervolt_alarm() {
  local hwmon
  for hwmon in /sys/class/hwmon/hwmon*; do
    if [ "$(read_first_line "$hwmon/name")" = rpi_volt ]; then
      read_first_line "$hwmon/in0_lcrit_alarm"
      return
    fi
  done
  printf 'na'
}

throttled() {
  local out
  out=$(timeout 5 vcgencmd get_throttled 2>/dev/null) || out=na
  printf '%s' "${out#throttled=}"
}

ssd_inflight() {
  local reads writes
  if read -r reads writes < /sys/block/sda/inflight; then
    printf '%s/%s' "$reads" "$writes"
  else
    printf 'na'
  fi 2>/dev/null
}

mem_available_mb() {
  local key value
  while read -r key value _; do
    if [ "$key" = MemAvailable: ]; then
      printf '%s' "$((value / 1024))"
      return
    fi
  done < /proc/meminfo
  printf 'na'
}

while :; do
  load=$(read_first_line /proc/loadavg)
  printf 'temp_mC=%s throttled=%s undervolt=%s load1=%s mem_avail_MB=%s psi_cpu=%s psi_io=%s psi_mem=%s sda_inflight=%s\n' \
    "$(read_first_line /sys/class/thermal/thermal_zone0/temp)" \
    "$(throttled)" \
    "$(undervolt_alarm)" \
    "${load%% *}" \
    "$(mem_available_mb)" \
    "$(psi_some_avg10 cpu)" \
    "$(psi_some_avg10 io)" \
    "$(psi_some_avg10 memory)" \
    "$(ssd_inflight)"
  sleep 60
done
