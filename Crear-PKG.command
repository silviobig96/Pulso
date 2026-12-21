#!/bin/bash
# Finder shortcut. Source builds and signed distribution have explicit CLI modes.
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
    echo 'Para crear un instalador de macOS necesitas una Mac.' >&2
    exit 1
fi
if [[ $# -gt 0 ]]; then
    exec /bin/bash Instalador/crear.sh "$@"
fi
if [[ -f Iniciar.command && -d Sources ]]; then
    exec /bin/bash Instalador/crear.sh --compilar --mostrar
fi
# The standalone generator reuses an existing, signed app. Never runs its executable.
for candidate in "$HOME/Applications/Pulso.app" "/Applications/Pulso.app" "$HOME/Pulso/build/Pulso.app"; do
    if [[ -d "$candidate" ]]; then
        exec /bin/bash Instalador/crear.sh --app "$candidate" --salida "$HOME/Downloads" --mostrar
    fi
done
if [[ -f "$HOME/Pulso/Iniciar.command" && -d "$HOME/Pulso/Sources" ]]; then
    exec /bin/bash Instalador/crear.sh --proyecto "$HOME/Pulso" --compilar --salida "$HOME/Downloads" --mostrar
fi
chosen="$(/usr/bin/osascript -e 'POSIX path of (choose file of type {"com.apple.application-bundle"} with prompt "Elige la aplicación Pulso que quieres empaquetar")')" || exit 1
exec /bin/bash Instalador/crear.sh --app "$chosen" --salida "$HOME/Downloads" --mostrar
