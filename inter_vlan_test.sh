#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

TARGET="192.168.10.1"
DURATION=10
COUNT=10
IPERF_TIME=10
PARALLELS=4
OUTDIR="results/$(date +%Y%m%d_%H%M%S)_inter_vlan"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-d duration] [-c ping_count] [-T iperf_time] [-P parallels] [-o outdir] [-v]
Tests de connectivité inter-VLAN (ping, mtr, iperf3).

  -t TARGET      Adresse cible (défaut: $TARGET)
  -d DURATION    Durée de référence en secondes (défaut: $DURATION)
  -c COUNT       Nombre de pings (défaut: $COUNT)
  -T IPERF_TIME  Durée iperf3 (défaut: $IPERF_TIME)
  -P PARALLELS   Flux iperf3 parallèles (défaut: $PARALLELS)
  -o OUTDIR      Répertoire de sortie
  -v             Mode verbose (sortie détaillée en direct)
  -h             Aide
EOF
}

while getopts ":t:c:T:P:o:d:vh" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    c) COUNT=${OPTARG} ;;
    d) DURATION=${OPTARG}; COUNT=${OPTARG}; IPERF_TIME=${OPTARG} ;;
    T) IPERF_TIME=${OPTARG} ;;
    P) PARALLELS=${OPTARG} ;;
    o) OUTDIR=${OPTARG} ;;
    v) VERBOSE=true ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

section "Tests Inter-VLAN → $TARGET"
info "Sortie : $OUTDIR"
[ "$VERBOSE" = true ] && info "Mode verbose activé"
echo ""

# --- Étape 1 : Ping ---
printf '# Ping (%s paquets) vers %s\n' "$COUNT" "$TARGET" > "$OUTDIR/ping.txt"
run_task "Ping ($COUNT paquets)" "$((DURATION + 5))" "$OUTDIR/ping.txt" \
  timeout "$((DURATION + 5))" ping -c "$COUNT" -W 2 "$TARGET" || true

# --- Étape 2 : MTR ---
printf '# MTR (report, %s cycles)\n' "$COUNT" > "$OUTDIR/mtr.txt"
if command -v mtr >/dev/null 2>&1; then
  run_task "MTR ($COUNT cycles)" "$((DURATION + 10))" "$OUTDIR/mtr.txt" \
    timeout "$((DURATION + 10))" mtr -r -c "$COUNT" "$TARGET" || true
else
  warn "mtr non installé — étape ignorée"
  echo "mtr non installé" >> "$OUTDIR/mtr.txt"
fi

# --- Étape 3 : iperf3 ---
if command -v iperf3 >/dev/null 2>&1; then
  printf '# iperf3 (%ss, %s flux)\n' "$IPERF_TIME" "$PARALLELS" > "$OUTDIR/iperf3_client.txt"
  run_task "iperf3 ($IPERF_TIME s, $PARALLELS flux)" "$((IPERF_TIME + 10))" "$OUTDIR/iperf3_client.txt" \
    timeout "$((IPERF_TIME + 10))" iperf3 -c "$TARGET" -P "$PARALLELS" -t "$IPERF_TIME" $(iperf_verbose_opts) \
    || warn "iperf3 a échoué, expiré, ou serveur absent (voir iperf3_client.txt)"
else
  warn "iperf3 non installé — étape ignorée"
  echo "iperf3 non installé — sauter iperf3" > "$OUTDIR/iperf3_client.txt"
fi

task_footer "$OUTDIR"
