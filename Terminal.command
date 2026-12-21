#!/bin/bash
set -eu
cd "$(dirname "$0")"
export LC_ALL=C
echo 'Lectura de macOS cada 10 s. Los sensores pueden tardar más en actualizarse. Ctrl+C para salir.'
while true; do
    printf '%s  ' "$(date +%T)"
    /usr/sbin/ioreg -r -c AppleSmartBattery -d 1 -w 0 | /usr/bin/awk -f Sources/terminal.awk
    /usr/bin/pmset -g batt | /usr/bin/awk 'match($0,/[0-9]+%/) {print "Batería " substr($0,RSTART,RLENGTH); exit}'
    if [[ "$#" -gt 0 && "$1" == "--una" ]]; then break; fi
    sleep 10
done
