# Parse only power fields. Nothing identifying is printed or stored.
function field(line, name,  needle, pos, item) {
  needle="\"" name "\"[[:space:]]*=[[:space:]]*"
  if (!match(line,needle)) return ""
  item=substr(line,RSTART+RLENGTH)
  if (!match(item,/^-?[0-9]+/)) return ""
  return substr(item,1,RLENGTH)
}
function watts(v) {
  return (v == "" || v+0<0 || v+0>500000) ? "—" : sprintf("%.1f W",v/1000)
}
/"PowerTelemetryData"[[:space:]]*=/ {
  load=field($0,"SystemLoad")
  incoming=field($0,"SystemPowerIn")
}
/"AdapterDetails"[[:space:]]*=/ { limit=field($0,"Watts") }
/"ExternalConnected"[[:space:]]*=/ {
  if ($0 ~ /=[[:space:]]*Yes/) power=1
  if ($0 ~ /=[[:space:]]*No/) power=-1
}
END {
  if (load=="" && incoming=="") {
    print "Sin lectura de PowerTelemetryData en esta versión de macOS."
    exit 2
  }
  printf "Mac %s  |  Entrada %s",watts(load), (power<0 ? "—" : watts(incoming))
  if (power>0 && limit+0>0) printf "  |  Límite %.0f W",limit
  if (power>0 && load!="" && incoming!="" && load+0>0 && load+0<=500000 && incoming+0>=0 && incoming+0<=500000) {
    net=(incoming-load)/1000
    if (net< -0.5) printf "  |  Déficit aparente %.1f W",-net
    else if (net>0.5) printf "  |  Excedente aparente %.1f W",net
    else printf "  |  En equilibrio"
  }
  printf "\n"
}
