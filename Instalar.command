#!/bin/bash
# Compile first. Never change another program or terminate an active process.
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
    echo 'Se requiere macOS con Apple Silicon.' >&2
    exit 1
fi
if /usr/bin/pgrep -u "$(id -u)" -x Pulso >/dev/null; then
    echo 'Cierra Pulso desde su menú con Salir y vuelve a ejecutar este archivo.' >&2
    exit 1
fi
dir="$HOME/Applications"
dest="$dir/Pulso.app"
mkdir -p "$dir"
if [[ -e "$dest" || -L "$dest" ]]; then
    if [[ -L "$dest" || ! -f "$dest/Contents/Info.plist" ]] ||
       [[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$dest/Contents/Info.plist")" != local.pulsomac.monitor ]]; then
        echo "Ya existe otra aplicación en $dest. Se conserva sin cambios." >&2
        exit 1
    fi
fi
/bin/bash ./Iniciar.command --solo-compilar
temp="$(mktemp -d "$dir/.pulso.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
/usr/bin/ditto "$PWD/build/Pulso.app" "$temp/Pulso.app"
/usr/bin/codesign --verify --strict "$temp/Pulso.app"
backup=""
if [[ -e "$dest" ]]; then
    backups="$HOME/Library/Application Support/Pulso/Backups"
    mkdir -p "$backups"
    backup="$(mktemp -d "$backups/Anterior.XXXXXXXX")/Pulso.app"
    mv "$dest" "$backup"
    echo "Copia anterior en $backup"
fi
if ! mv "$temp/Pulso.app" "$dest"; then
    if [[ -n "$backup" ]]; then mv "$backup" "$dest"; fi
    exit 1
fi
echo "Pulso está en $dest"
echo 'Busca sus métricas arriba, en la barra de menús.'
/usr/bin/open "$dest"
