#!/bin/bash
# Native, per-user installer. Compatible with the Bash 3.2 included in macOS.
set -euo pipefail
fail() { printf 'Pulso · %s\n' "$*" >&2; exit 1; }
help_text() {
    cat <<'HELP'
Uso
  bash Crear-PKG.command --compilar [--proyecto RUTA] [--salida RUTA] [--mostrar]
  bash Crear-PKG.command --app RUTA/Pulso.app [--salida RUTA] [--mostrar]
  --notarizar  Firma una copia y envía el paquete a Apple usando perfiles locales.
               Requiere PULSO_APP_IDENTITY, PULSO_INSTALLER_IDENTITY y PULSO_NOTARY_PROFILE.
Sin --notarizar no hay envíos de archivos ni publicación.
HELP
}
assets="$(cd "$(dirname "$0")" && pwd -P)"
project="$(dirname "$assets")"
out=""
app=""
build=0
show=0
notarize=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --app|--proyecto|--salida)
            [[ $# -gt 1 && -n "$2" && "$2" != --* ]] || fail "Falta el valor para $1."
            case "$1" in
                --app) app="$2";;
                --proyecto) project="$2";;
                --salida) out="$2";;
            esac
            shift 2;;
        --compilar) build=1; shift;;
        --mostrar) show=1; shift;;
        --notarizar) notarize=1; shift;;
        -h|--help) help_text; exit 0;;
        *) fail "Opción desconocida: $1";;
    esac
done
if [[ "$build" == 1 && -n "$app" ]]; then fail 'Elige --compilar o --app.'; fi
if [[ "$build" == 0 && -z "$app" ]]; then help_text; exit 2; fi
[[ "$(uname -s)" == Darwin ]] || fail 'Necesitas macOS para generar el .pkg.'
for tool in pkgbuild productbuild pkgutil codesign plutil ditto shasum; do
    command -v "$tool" >/dev/null || fail "No se encuentra $tool en esta Mac."
done
if [[ "$notarize" == 1 ]]; then
    [[ "${PULSO_APP_IDENTITY:-}" == "Developer ID Application: "* ]] || fail 'Configura PULSO_APP_IDENTITY con tu identidad Developer ID Application.'
    [[ "${PULSO_INSTALLER_IDENTITY:-}" == "Developer ID Installer: "* ]] || fail 'Configura PULSO_INSTALLER_IDENTITY con tu identidad Developer ID Installer.'
    [[ -n "${PULSO_NOTARY_PROFILE:-}" ]] || fail 'Falta el nombre del perfil PULSO_NOTARY_PROFILE en el llavero.'
    xcrun --find notarytool >/dev/null && xcrun --find stapler >/dev/null || fail 'Instala las herramientas de notarización de Apple.'
fi
if [[ "$build" == 1 ]]; then
    [[ -f "$project/Iniciar.command" && -d "$project/Sources" ]] || fail 'No se encontró el proyecto de Pulso.'
    printf 'Compilando la copia del repositorio…\n'
    /bin/bash "$project/Iniciar.command" --solo-compilar
    app="$project/build/Pulso.app"
fi
[[ -d "$app" && ! -L "$app" ]] || fail 'Selecciona un paquete de aplicación real.'
app="$(cd "$app" && pwd -P)"
[[ -f "$app/Contents/Info.plist" && -x "$app/Contents/MacOS/Pulso" ]] || fail 'Falta el ejecutable o la información de Pulso.'
info() { plutil -extract "$1" raw -o - "$app/Contents/Info.plist"; }
[[ "$(info CFBundleIdentifier)" == local.pulsomac.monitor && "$(info CFBundleExecutable)" == Pulso ]] ||
    fail 'Esta app no tiene el identificador de Pulso.'
version="$(info CFBundleShortVersionString)"
minos="$(info LSMinimumSystemVersion)"
valid_version() { [[ "$1" =~ ^[0-9]+[.][0-9]+([.][0-9]+)?$ ]]; }
valid_version "$version" && valid_version "$minos" || fail 'La versión de la app o la de macOS tiene un formato inválido.'
printf '\n1/4   Verificando Pulso %s\n      %s\n' "$version" "$app"
codesign --verify --strict "$app" || fail 'La firma local no es válida. Compila la app desde el repositorio.'
# file(1) is shipped with macOS. No developer tools are needed to inspect an installed application.
file -b "$app/Contents/MacOS/Pulso" | grep -Eq 'Mach-O.*arm64' || fail 'El ejecutable debe incluir Apple Silicon (arm64).'
if [[ -z "$out" ]]; then out="$project/build/instaladores"; fi
mkdir -p "$out"
out="$(cd "$out" && pwd -P)"
name="Pulso-$version-arm64"
if [[ "$notarize" == 1 ]]; then name="$name-notarizado"; fi
if [[ -e "$out/$name.pkg" || -L "$out/$name.pkg" || -e "$out/$name.pkg.sha256" || -L "$out/$name.pkg.sha256" ]]; then
    name="$name-$(date '+%Y%m%d-%H%M%S')-$$"
fi
work="$(mktemp -d "$out/.Pulso-pkg.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir "$work/root" "$work/Recursos" "$work/componentes"
staged="$work/root/Pulso.app"
ditto "$app" "$staged"
if [[ "$notarize" == 1 ]]; then
    codesign --force --sign "$PULSO_APP_IDENTITY" --options runtime --timestamp "$staged"
fi
codesign --verify --strict "$staged"
printf '2/4   Preparando el asistente de instalación\n'
render() { sed -e "s/@VERSION@/$version/g" -e "s/@MINOS@/$minos/g" "$1" > "$2"; }
render "$assets/Distribution.xml" "$work/Distribution.xml"
for page in Inicio Listo; do render "$assets/Recursos/$page.html" "$work/Recursos/$page.html"; done
plutil -lint "$assets/Componentes.plist" >/dev/null
pkgbuild --root "$work/root" --install-location /Applications \
    --identifier local.pulsomac.monitor.pkg --version "$version" \
    --component-plist "$assets/Componentes.plist" "$work/componentes/PulsoCore.pkg"
pkg="$work/$name.pkg"
product=(--distribution "$work/Distribution.xml" --resources "$work/Recursos" --package-path "$work/componentes")
if [[ "$notarize" == 1 ]]; then product+=(--sign "$PULSO_INSTALLER_IDENTITY" --timestamp); fi
productbuild "${product[@]}" "$pkg"
printf '3/4   Comprobando el paquete y su contenido\n'
pkgutil --expand-full "$pkg" "$work/extraido"
[[ -f "$work/extraido/Distribution" ]] || fail 'Falta el asistente en el paquete.'
packed="$(find "$work/extraido" -type d -name Pulso.app -prune -print)"
[[ -d "$packed" && -f "$packed/Contents/MacOS/Pulso" ]] || fail 'El paquete no contiene una única copia de Pulso.'
cmp "$staged/Contents/MacOS/Pulso" "$packed/Contents/MacOS/Pulso" || fail 'El ejecutable extraído no coincide.'
cmp "$staged/Contents/Info.plist" "$packed/Contents/Info.plist" || fail 'Los metadatos extraídos no coinciden.'
codesign --verify --strict "$packed"
for page in Inicio Listo; do
    [[ -n "$(find "$work/extraido" -type f -name "$page.html" -print)" ]] || fail "Falta la página $page."
done
if [[ "$notarize" == 1 ]]; then
    pkgutil --check-signature "$pkg"
    printf 'Enviando el instalador firmado al servicio notarial de Apple…\n'
    xcrun notarytool submit "$pkg" --keychain-profile "$PULSO_NOTARY_PROFILE" --wait
    xcrun stapler staple "$pkg"
    xcrun stapler validate "$pkg"
    spctl --assess --type install --verbose=2 "$pkg"
else
    printf 'Paquete local sin firma Developer ID ni notarización.\n'
fi
printf '4/4   Verificando la suma SHA-256\n'
(
    cd "$work"
    shasum -a 256 "$name.pkg" > "$name.pkg.sha256"
    shasum -a 256 -c "$name.pkg.sha256"
)
# Publish complete files on this volume without ever overwriting another build.
ln "$pkg" "$out/$name.pkg" || fail 'Ya existe un archivo con ese nombre o el volumen no admite enlaces locales.'
ln "$pkg.sha256" "$out/$name.pkg.sha256"
printf '\nInstalador listo\n%s/%s.pkg\n' "$out" "$name"
if [[ "$show" == 1 ]]; then /usr/bin/open -R "$out/$name.pkg"; fi
