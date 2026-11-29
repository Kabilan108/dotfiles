# shellcheck shell=bash

state_dir=${STATE_DIRECTORY:?}
boot_id=$(< /proc/sys/kernel/random/boot_id)
marker="$state_dir/${boot_id//-/}"

if [ -e "$marker" ]; then
  exit 0
fi

if ! journalctl -b -1 -n 0 --quiet > /dev/null 2>&1; then
  echo "The journal holds no previous boot."
  : > "$marker"
  exit 0
fi

for _ in $(seq 60); do
  [ -e /run/systemd/timesync/synchronized ] && break
  sleep 5
done
if [ -e /run/systemd/timesync/synchronized ]; then
  clock=synchronized
else
  clock="not synchronized, so the boot time below is unreliable"
fi

uptime_seconds=$(cut -d. -f1 /proc/uptime)
now=$(date +%s)
booted_at=$((now - uptime_seconds))
last_entry=$(journalctl -b -1 -n 1 -o short-unix --quiet | cut -d' ' -f1)
last_entry=${last_entry%.*}
cryptsetup_log=$(journalctl -b 0 -o short-monotonic --quiet -u systemd-cryptsetup@cryptroot.service)
unlock_wait=$(sed -nE '/Finished/{s/^\[ *([0-9]+)\..*/\1/p;q}' <<< "$cryptsetup_log")

echo "Previous boot's last journal entry: $(date -d "@$last_entry" --iso-8601=seconds)"
echo "This boot's kernel started: $(date -d "@$booted_at" --iso-8601=seconds) (clock $clock)"
echo "Gap between them: $((booted_at - last_entry))s"
echo "Seconds from kernel start to disk unlock: ${unlock_wait:-unknown}"

echo "Last vitals of the previous boot:"
journalctl -b -1 -t vitals -n 3 -o short-iso --quiet --no-pager || true

pstore_records=
if [ -d /var/lib/systemd/pstore ]; then
  pstore_records=$(find /var/lib/systemd/pstore -mindepth 1 -newermt "@$booted_at" | sort)
fi
if [ -n "$pstore_records" ]; then
  echo "Kernel crash records saved this boot (pstore):"
  printf '%s\n' "$pstore_records"
else
  echo "No kernel crash record (pstore) was saved this boot."
fi

: > "$marker"

if [ -n "$(journalctl -b -1 -t systemd-shutdown -n 1 -o cat --quiet)" ]; then
  echo "The previous boot shut down cleanly."
  exit 0
fi

echo "The previous boot ended without a clean shutdown."
exit 1
