#!/bin/bash
# Runs btmobile25a_control_pull.R and restarts it whenever its log shows no progress
# for 3 minutes. Parallel requests occasionally stalled forever inside curl; the
# pull is resumable, so a restart loses at most one unfinished chunk. Stops once
# a run reports nothing left to fetch.
#
# Usage (from repo root): bash data_generation/btmobile25a_control_pull_watchdog.sh <logfile>
cd "$(dirname "$0")/.."
log=${1:-control_pull.log}
stall_s=180
while true; do
  Rscript data_generation/btmobile25a_control_pull.R >> "$log" 2>&1 &
  pid=$!
  while kill -0 $pid 2>/dev/null; do
    sleep 20
    age=$(( $(date +%s) - $(stat -f %m "$log") ))
    if [ $age -gt $stall_s ]; then
      echo "WATCHDOG $(date +%H:%M:%S): no progress for ${age}s, restarting" >> "$log"
      pkill -f "exec/R.*btmobile25a_control_pull.R"; kill $pid 2>/dev/null
      sleep 5
      break
    fi
  done
  wait $pid 2>/dev/null
  if grep -q "cells; 0 to fetch" "$log"; then echo "ALL CELLS DONE" >> "$log"; break; fi
done
