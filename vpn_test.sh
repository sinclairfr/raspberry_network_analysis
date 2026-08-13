#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

TARGET="192.168.10.1"
COUNT=10
IPERF_TIME=10
OUTDIR="results/$(date +%Y%m%d_%H%M%S)_vpn"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-c ping_count] [-T iperf_time] [-s duration] [-o outdir] [-v]
Tests utiles pour tunnels VPN (MTU, ping, mtr, iperf3).

  -t TARGET      Adresse cible (défaut: $TARGET)
  -c COUNT       Nombre de pings (défaut: $COUNT)
  -T IPERF_TIME  Durée iperf3 (défaut: $IPERF_TIME)
  -s DURATION    Durée de référence (règle ping + iperf3)
  -o | -d OUTDIR Répertoire de sortie
  -v             Mode verbose (sortie détaillée en direct)
  -h             Aide
EOF
}

while getopts ":t:c:T:s:d:o:vh" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    c) COUNT=${OPTARG} ;;
    T) IPERF_TIME=${OPTARG} ;;
    s) COUNT=${OPTARG}; IPERF_TIME=${OPTARG} ;;
    d|o) OUTDIR=${OPTARG} ;;
    v) VERBOSE=true ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

section "Tests VPN → $TARGET"
info "Sortie : $OUTDIR"
[ "$VERBOSE" = true ] && info "Mode verbose activé"
echo ""

# --- Étape 1 : Ping long ---
printf '# Ping long-run (%s paquets)\n' "$COUNT" > "$OUTDIR/ping_long.txt"
run_task "Ping long ($COUNT paquets)" "$((COUNT + 5))" "$OUTDIR/ping_long.txt" \
  timeout "$((COUNT + 5))" ping -c "$COUNT" -W 2 "$TARGET" || true

# --- Étape 2 : Découverte MTU (boucle avec barre de progression) ---
SIZES=(1472 1400 1200 900)
printf '# MTU tests (ping -M do)\n' > "$OUTDIR/mtu.txt"
printf '%b▶ Découverte MTU (%d tailles)%b\n' "$C_CYAN" "${#SIZES[@]}" "$C_NC"
idx=0
for SIZE in "${SIZES[@]}"; do
  idx=$((idx + 1))
  progress_bar "$idx" "${#SIZES[@]}" "taille $SIZE"
  out="$(timeout 10 ping -M do -s "$SIZE" -c 3 -W 2 "$TARGET" 2>&1 || echo "(fragmentation nécessaire ou pas de réponse à $SIZE octets)")"
  {
    echo "--- ping -M do -s $SIZE -c 3 $TARGET ---"
    echo "$out"
    echo ""
  } >> "$OUTDIR/mtu.txt"
  [ "$VERBOSE" = true ] && printf '%b\n' "${C_DIM}    [$SIZE octets] $(echo "$out" | tail -1)${C_NC}"
done
ok "Découverte MTU terminée"

# --- Étape 3 : iperf3 ---
if command -v iperf3 >/dev/null 2>&1; then
  printf '# iperf3 (%ss)\n' "$IPERF_TIME" > "$OUTDIR/iperf3.txt"
  run_task "iperf3 ($IPERF_TIME s)" "$((IPERF_TIME + 10))" "$OUTDIR/iperf3.txt" \
    timeout "$((IPERF_TIME + 10))" iperf3 -c "$TARGET" -t "$IPERF_TIME" $(iperf_verbose_opts) \
    || warn "iperf3 a échoué ou expiré (voir iperf3.txt)"
else
  warn "iperf3 non installé — étape ignorée"
fi

# --- Étape 4 : MTR ---
if command -v mtr >/dev/null 2>&1; then
  printf '# MTR (%s cycles)\n' "$COUNT" > "$OUTDIR/mtr.txt"
  run_task "MTR ($COUNT cycles)" "$((COUNT + 10))" "$OUTDIR/mtr.txt" \
    timeout "$((COUNT + 10))" mtr -r -c "$COUNT" "$TARGET" || true
else
  warn "mtr non installé — étape ignorée"
fi

task_footer "$OUTDIR"
