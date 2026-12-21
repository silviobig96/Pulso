#!/bin/bash
set -euo pipefail
export LC_ALL=C

# ps prints accumulated CPU time, not elapsed wall time. Accept both the
# macOS minutes:seconds.hundredths form and the longer [days-]hh:mm:ss form.
parse_sample() {
    awk '
        NF == 2 && $2 ~ /^[0-9]+$/ {
            days = 0
            stamp = $1
            if (stamp ~ /^[0-9]+-/) {
                split(stamp, parts, "-")
                days = parts[1] + 0
                stamp = parts[2]
            }
            if (stamp !~ /^([0-9]+:)?[0-9]+:[0-9]+([.][0-9]+)?$/) next
            n = split(stamp, a, ":")
            cpu = 0
            for (i=1; i<=n; i++) cpu = cpu*60 + a[i]
            printf "%.4f %d\n", cpu+days*86400, $2
            found++
        }
        END { if (found != 1) exit 1 }
    '
}

report() {
    # Keep comparisons outside printf. Some awk versions parse them as
    # redirection when an unparenthesized conditional follows the format.
    awk -v first="$1" -v last="$2" -v elapsed="$3" -v kb1="$4" -v kb2="$5" '
        BEGIN {
            if (elapsed < 1 || last < first || kb1 <= 0 || kb2 <= 0) exit 1
            cpu = (last-first)*100/elapsed
            initial = kb1/1024
            final = kb2/1024
            cpuResult = "revisar"
            memResult = "revisar"
            if (cpu < 1) cpuResult = "dentro"
            if (final < 50) memResult = "dentro"
            printf "CPU media de un núcleo %.2f %% (%d s)\n", cpu, elapsed
            printf "Memoria residente (RSS) de %.1f a %.1f MiB\n", initial, final
            printf "Meta de CPU < 1 %% · %s\n", cpuResult
            printf "Meta de RSS final < 50 MiB · %s\n", memResult
        }
    '
}

# Run both awk programs before waiting, including on macOS CI.
preflight() {
    local value summary
    value="$(printf '  0:12.34  40960\n' | parse_sample)" || return 1
    [[ "$value" == '12.3400 40960' ]] || return 1
    value="$(printf '1-01:02:03.50 51200\n' | parse_sample)" || return 1
    [[ "$value" == '90123.5000 51200' ]] || return 1
    summary="$(report 12 12.3 60 40960 46080)" || return 1
    [[ "$summary" == *'0.50 %'* && "$summary" == *'40.0 a 45.0 MiB'* && "$summary" != *revisar* ]] || return 1
    summary="$(report 1 2 100 40960 51200)" || return 1
    [[ "$summary" == *'1.00 %'* && "$summary" == *'50.0 MiB'* && "$summary" != *dentro* ]] || return 1
    if report 3 1 60 40960 40960 >/dev/null; then return 1; fi
    if printf 'sin lectura\n' | parse_sample >/dev/null; then return 1; fi
    return 0
}

if ! preflight; then
    echo 'El medidor no pudo validar el formato de ps y awk. No se inició la espera.' >&2
    exit 1
fi
seconds=60
if (( $# )); then seconds="$1"; fi
if [[ "$seconds" == --prueba ]]; then
    echo 'Medidor · formato y umbrales verificados con datos simulados'
    exit 0
fi
[[ "$seconds" =~ ^[1-9][0-9]?[0-9]?$ ]] && (( seconds >= 10 )) || { echo 'Elige entre 10 y 999 segundos.' >&2; exit 1; }
pid="$(pgrep -u "$(id -u)" -x Pulso || true)"
if [[ ! "$pid" =~ ^[0-9]+$ ]]; then echo 'Abre una sola instancia de Pulso y repite la prueba.' >&2; exit 1; fi
snapshot() {
    ps -p "$pid" -o time= -o rss= | parse_sample
}
first="$(snapshot)" || { echo 'No se pudo leer el proceso de Pulso.' >&2; exit 1; }
read -r cpu1 mem1 <<<"$first"
echo "Deja el panel cerrado durante $seconds s. Pulso sigue en la barra."
start="$(date +%s)"
sleep "$seconds"
last="$(snapshot)" || { echo 'Pulso se cerró o cambió de proceso durante la medición.' >&2; exit 1; }
elapsed=$(( $(date +%s) - start ))
read -r cpu2 mem2 <<<"$last"
report "$cpu1" "$cpu2" "$elapsed" "$mem1" "$mem2" || { echo 'Intervalo o lecturas inválidos. Repite la prueba.' >&2; exit 1; }
echo 'La memoria residente incluye páginas compartidas. Equipo muestra la huella física.'
