#!/bin/bash
cd ~/sat1-esphome
for d in theater garage piano; do
  echo "=== $d $(date +%H:%M:%S)"
  ~/.venv/esphome-2026.10/bin/esphome run config/$d.yaml --no-logs > /tmp/flash_$d.log 2>&1
  echo "$d rc=$? $(grep -c "OTA successful" /tmp/flash_$d.log) OTA"
  grep -E "ERROR" /tmp/flash_$d.log | head -3
done
echo ALLDONE
