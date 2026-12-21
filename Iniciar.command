#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
    echo 'La interfaz de Pulso requiere macOS 13 o posterior en una Mac con Apple Silicon.' >&2
    exit 1
fi
if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
    echo 'Faltan las herramientas de Apple. Ejecuta xcode-select --install y vuelve a lanzar este archivo al terminar.' >&2
    echo 'Mientras tanto, bash Terminal.command funciona sin compiladores.' >&2
    exit 1
fi
if [[ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" != 1 ]]; then
    echo 'Esta versión está preparada para Apple Silicon.' >&2
    exit 1
fi
if (( $(sw_vers -productVersion | cut -d. -f1) < 13 )); then
    echo 'Se necesita macOS 13 o posterior.' >&2
    exit 1
fi
echo 'Compilando Pulso localmente con las herramientas de Apple…'
mkdir -p build
temp="$(mktemp -d "$PWD/build/.pulso.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
app="$temp/Pulso.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$temp/Pulso.iconset"
cp Info.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
flags=(-target arm64-apple-macos13.0 -isysroot "$sdk" -std=gnu11 -O2 -Wall -Wextra -ISources)
xcrun clang "${flags[@]}" -c Sources/Trend.c -o "$temp/Trend.o"
xcrun clang "${flags[@]}" Tests/test.c "$temp/Trend.o" -o "$temp/check"
"$temp/check"
for unit in Sensors Processes Hardware Clocks Planning; do
    xcrun clang "${flags[@]}" -c "Sources/$unit.c" -o "$temp/$unit.o"
done
xcrun clang "${flags[@]}" Tests/features.c "$temp/Planning.o" -o "$temp/features"
"$temp/features"
xcrun swiftc -swift-version 5 -sdk "$sdk" -target arm64-apple-macosx13.0 \
    Scripts/Icon.swift -o "$temp/icon"
"$temp/icon" "$temp/Pulso.iconset"
/usr/bin/iconutil -c icns "$temp/Pulso.iconset" -o "$app/Contents/Resources/Pulso.icns"
xcrun swiftc -swift-version 5 -parse-as-library -O -sdk "$sdk" -target arm64-apple-macosx13.0 \
    -import-objc-header Sources/Meter.h Sources/*.swift Tests/Presentation.swift \
    "$temp"/*.o -lsqlite3 -framework SwiftUI -framework AppKit \
    -framework IOKit -framework CoreFoundation -framework ServiceManagement -o "$app/Contents/MacOS/Pulso"
/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --strict "$app"
"$app/Contents/MacOS/Pulso" --pruebas
if [[ "${PULSO_NO_SAMPLE:-0}" != 1 ]]; then
    echo 'Lectura local de prueba (el uso de CPU necesita dos muestras)'
    "$app/Contents/MacOS/Pulso" --muestra
fi
dest="$PWD/build/Pulso.app"
if [[ -e "$dest" ]]; then
    if [[ -L "$dest" || ! -f "$dest/Contents/Info.plist" ]] ||
       [[ "$(plutil -extract CFBundleIdentifier raw -o - "$dest/Contents/Info.plist")" != local.pulsomac.monitor ]]; then
        echo "Ya existe otra app en $dest. No se modificó." >&2
        exit 1
    fi
    mv "$dest" "$temp/Anterior.app"
fi
if ! mv "$app" "$dest"; then
    if [[ -d "$temp/Anterior.app" ]]; then
        if ! mv "$temp/Anterior.app" "$dest"; then
            trap - EXIT
            echo "La copia anterior está en $temp/Anterior.app" >&2
        fi
    fi
    exit 1
fi
echo "Listo. La app está en $dest"
if [[ "$#" -eq 0 || "$1" != "--solo-compilar" ]]; then /usr/bin/open "$dest"; fi
