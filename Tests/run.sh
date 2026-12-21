#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
cc -std=c11 -O2 -Wall -Wextra -Werror -ISources Sources/Trend.c Tests/test.c -lm -o "$temp/tests"
"$temp/tests"
cc -std=gnu11 -O2 -Wall -Wextra -Werror -Wno-unused-parameter -ISources -ITests Tests/Simulated.c Sources/Trend.c -lm -o "$temp/sensors"
"$temp/sensors"
cc -std=c11 -O2 -Wall -Wextra -Werror -ISources Tests/Topology.c -lm -o "$temp/topology"
"$temp/topology"
cc -std=c11 -O2 -Wall -Wextra -Werror -ISources Sources/Planning.c Tests/features.c -lm -o "$temp/features"
"$temp/features"
cc -std=gnu11 -O2 -Wall -Wextra -Werror -Wno-unused-parameter -ISources -ITests Tests/SimulatedProcesses.c -lm -o "$temp/procs"
"$temp/procs"
cc -std=gnu11 -O2 -Wall -Wextra -Werror -Wno-unused-parameter -ISources -ITests Tests/SimulatedClocks.c -lm -o "$temp/clocks"
"$temp/clocks"
if command -v python3 >/dev/null; then python3 Tests/HistorySQL.py; fi
bash Scripts/Medir.command --prueba
export LC_ALL=C
check() {
    local out
    out="$(printf '%s\n' "$1" | awk -f Sources/terminal.awk)"
    if [[ "$out" != "$2" ]]; then
        echo "Se esperaba $2, se obtuvo $out" >&2
        exit 1
    fi
}
check '"ExternalConnected" = Yes
    "AdapterDetails" = {"Watts"=60, "Voltage"=20000}
    "PowerTelemetryData" = {"AccumulatedSystemLoad"=12345678,"SystemLoad"=19100,"SystemPowerIn"=19380}' \
    'Mac 19.1 W  |  Entrada 19.4 W  |  Límite 60 W  |  En equilibrio'
check '"ExternalConnected" = Yes
    "PowerTelemetryData" = {"SystemPowerIn"=58000,"SystemLoad"=74000}' \
    'Mac 74.0 W  |  Entrada 58.0 W  |  Déficit aparente 16.0 W'
check '"ExternalConnected" = Yes
    "PowerTelemetryData" = {"SystemLoad"=11000,"SystemPowerIn"=40000}' \
    'Mac 11.0 W  |  Entrada 40.0 W  |  Excedente aparente 29.0 W'
check '"ExternalConnected" = No
    "PowerTelemetryData" = {"SystemPowerIn"=0,"SystemLoad"=33030}' \
    'Mac 33.0 W  |  Entrada —'
check '"PowerTelemetryData" = {"SystemLoad"=19100}' 'Mac 19.1 W  |  Entrada —'
if awk -f Sources/terminal.awk </dev/null > /dev/null; then exit 1; fi
echo 'Terminal · 6 casos superados'
