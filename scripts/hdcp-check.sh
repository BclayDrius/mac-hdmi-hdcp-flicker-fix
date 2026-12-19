#!/bin/zsh
# hdcp-check.sh — cuenta fallos HDCP de las pantallas externas en un Mac con chip Apple (M1 o posterior).
# Counts HDCP re-authentication failures on external displays of Apple silicon Macs.
#
# Uso / usage:  zsh hdcp-check.sh [minutos/minutes]   (por defecto / default 5)
#               zsh hdcp-check.sh --live              (en vivo / live, Ctrl+C)
#
# Solo lee los registros del sistema; no cambia nada. Read-only: it only reads the system log.

set -u
pred='process == "kernel" AND (eventMessage CONTAINS "hdcpReauthenticationRequest" OR eventMessage CONTAINS "authenticated=1" OR eventMessage CONTAINS "Negotiation failed" OR eventMessage CONTAINS "VideoInterface::Unplug:")'

# Clasifica cada línea y detecta el controlador de pantalla (DCP, DCPEXT0, DCPEXT1...).
# El número DCPEXT lo asigna macOS al conectar: no es fijo por puerto. Las líneas del
# convertidor del puerto HDMI propio del Mac dicen AppleDCPMCDP29XX: se marcan con /HDMI.
classify='
/hdcpReauthenticationRequest/ {t="reauth"}
/authenticated=1/             {t="auth_ok"}
/Negotiation failed/          {t="neg_fail"}
/VideoInterface::Unplug:/     {t="unplug"}
{
  port="?"
  if (match($0, /\(DCP[A-Z0-9]*\)/)) port=substr($0, RSTART+1, RLENGTH-2)
  else if (match($0, /\[DCP[A-Z0-9]*:/)) port=substr($0, RSTART+1, RLENGTH-2)
  if ($0 ~ /AppleDCPMCDP29XX/) port=port "/HDMI"
}
'

if [[ "${1:-}" == "--live" ]]; then
  # El firmware de pantalla entrega estos eventos al registro con retraso, así que
  # `log stream` no los ve: se relee el último minuto cada 30 s.
  # The display firmware flushes these events late, so `log stream` misses them:
  # re-read the last minute every 30 s instead.
  echo "Cada 30 s, eventos HDCP del último minuto (Ctrl+C para salir) / Every 30 s, HDCP events in the last minute (Ctrl+C to quit)"
  while true; do
    /usr/bin/log show --last 1m --style compact --predicate "$pred" 2>/dev/null | awk "$classify"'
      /^20/ { c[port " " t]++ }
      END { s=""; for (k in c) s=s "  " k "=" c[k]; if (s=="") s="  sin eventos / no events"; cmd="date +%H:%M:%S"; cmd | getline now; print now s }'
    sleep 30
  done
fi

mins="${1:-5}"
if [[ "$mins" != <-> ]] || (( mins == 0 )); then
  echo "Uso / usage: zsh $0 [minutos > 0] | --live    (ej. / e.g.: zsh $0 2)" >&2
  exit 2
fi

out=$(/usr/bin/log show --last "${mins}m" --style compact --predicate "$pred" 2>&1)
if [[ $? -ne 0 ]]; then
  echo "No se pudo leer el registro del sistema / Could not read the system log:" >&2
  echo "$out" | head -3 >&2
  exit 1
fi

echo "Eventos HDCP de los últimos ${mins} min / HDCP events, last ${mins} min"
echo "(minuto, controlador, evento, veces; '/HDMI' = puerto HDMI propio del Mac)"
echo "(minute, controller, event, count; '/HDMI' = the Mac's built-in HDMI port)"
echo
echo "$out" | awk -v mins="$mins" "$classify"'
  /^20/ { n++; k=substr($1,6,5) " " substr($2,1,5) " " port; c[k " " t]++; tot[t]++; if (t=="reauth") rp[port]++ }
  END {
    for (k in c) print k, c[k] | "sort"
    close("sort")
    if (n > 0) print "(el primer y el último minuto pueden estar incompletos / first and last minute may be partial)"
    printf "\nTotal: reauth=%d auth_ok=%d neg_fail=%d unplug=%d\n", tot["reauth"], tot["auth_ok"], tot["neg_fail"], tot["unplug"]
    for (p in rp) printf "  reauth en / on %s: %d\n", p, rp[p]
    rate = tot["reauth"] / mins
    if (n == 0)
      print "No hubo eventos HDCP: no hay bucle en este periodo (o no hay pantalla externa con HDCP). Repite 3 veces en ~10 min antes de darlo por resuelto.\nNo HDCP events: no loop in this window (or no external display using HDCP). Repeat 3x over ~10 min before calling it fixed."
    else if (tot["reauth"] == 0)
      print "reauth=0: sin bucle HDCP en este periodo. Repite 3 veces en ~10 min antes de darlo por resuelto.\nreauth=0: no HDCP loop in this window. Repeat 3x over ~10 min before calling it fixed."
    else if (rate >= 10)
      printf "≈ %.1f reauth/min: es el bucle HDCP de este repo (típico ~30/min). Sigue «Qué hacer, en orden» del README.\n≈ %.1f reauth/min: this is the HDCP loop (typically ~30/min). See \"Fix, in order\" in the README.\n", rate, rate
    else
      printf "≈ %.1f reauth/min: fallos HDCP sueltos, no el bucle típico (~30/min). Mide otra vez en unos minutos.\n≈ %.1f reauth/min: sporadic HDCP failures, not the typical ~30/min loop. Measure again in a few minutes.\n", rate, rate
  }'
