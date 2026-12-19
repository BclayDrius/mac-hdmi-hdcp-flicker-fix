#!/bin/zsh
# hdcp-check.sh — cuenta fallos HDCP de las pantallas externas en un Mac con Apple Silicon.
# Counts HDCP re-authentication failures on external displays (Apple Silicon Macs).
#
# Uso / usage:  ./hdcp-check.sh [minutos]        (por defecto 5)
#               ./hdcp-check.sh --live           (en vivo, Ctrl+C para salir)
#
# Solo lee los registros del sistema; no cambia nada. Read-only.

set -u
pred='process == "kernel" AND (eventMessage CONTAINS "hdcpReauthenticationRequest" OR eventMessage CONTAINS "authenticated=1" OR eventMessage CONTAINS "Negotiation failed" OR eventMessage CONTAINS "VideoInterface::Unplug:")'

classify='
/hdcpReauthenticationRequest/ {t="reauth"}
/authenticated=1/             {t="auth_ok"}
/Negotiation failed/          {t="neg_fail"}
/VideoInterface::Unplug:/     {t="unplug"}
{ if (match($0, /DCPEXT[0-9]/)) port=substr($0, RSTART, RLENGTH); else port="?" }
'

if [[ "${1:-}" == "--live" ]]; then
  echo "Escuchando eventos HDCP en vivo (Ctrl+C para salir)..."
  /usr/bin/log stream --style compact --predicate "$pred" | awk "$classify"'
    /^20/ { print substr($2,1,8), port, t; fflush() }'
  exit 0
fi

mins="${1:-5}"
echo "Eventos HDCP de los últimos ${mins} min, por minuto y controlador (DCPEXT0 suele ser el HDMI interno):"
/usr/bin/log show --last "${mins}m" --style compact --predicate "$pred" 2>/dev/null | awk "$classify"'
  /^20/ { k=substr($2,1,5) " " port; c[k " " t]++; tot[t]++ }
  END {
    for (k in c) print k, c[k] | "sort"
    close("sort")
    printf "\nTotal: reauth=%d auth_ok=%d neg_fail=%d unplug=%d\n", tot["reauth"], tot["auth_ok"], tot["neg_fail"], tot["unplug"]
    if (tot["reauth"] == 0) print "Sin reautenticaciones: el enlace HDCP está estable."
    else printf "≈ %.1f reautenticaciones por minuto: cada una es un parpadeo/artefacto en la pantalla.\n", tot["reauth"]/'"$mins"'
  }'
