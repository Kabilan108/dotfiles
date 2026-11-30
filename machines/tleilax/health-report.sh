# shellcheck shell=bash

section() {
  printf '\n== %s\n' "$1"
}

section uptime
uptime

section boots
journalctl --list-boots --no-pager | tail -n 5

section "previous-boot-check (this boot)"
journalctl -b -u previous-boot-check.service -o cat --no-pager --quiet

section "vitals, end of previous boot"
journalctl -b -1 -t vitals -n 10 -o short-iso --no-pager --quiet || true

section "vitals, this boot (latest)"
journalctl -b -t vitals -n 3 -o short-iso --no-pager --quiet

section "vitals, this boot (summary)"
journalctl -b -t vitals -o cat --no-pager --quiet | awk '
  {
    for (i = 1; i <= NF; i++) {
      split($i, kv, "=")
      if (kv[1] == "throttled") throttled[kv[2]]++
      if (kv[1] == "temp_mC" && kv[2] + 0 > max_temp) max_temp = kv[2] + 0
    }
    samples++
  }
  END {
    print "samples=" samples + 0 " max_temp_mC=" max_temp + 0
    for (value in throttled) print "throttled=" value " count=" throttled[value]
  }'

section "failed units"
systemctl --failed --no-pager --no-legend --plain

section "pstore records"
if [ -d /var/lib/systemd/pstore ]; then
  find /var/lib/systemd/pstore -mindepth 1 -printf '%TY-%Tm-%Td %TH:%TM %p\n' | sort
else
  echo none
fi
