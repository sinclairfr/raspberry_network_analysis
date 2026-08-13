#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

TARGET="192.168.10.1"
PARALLELS=20
TIME=120
OUTDIR="results/$(date +%Y%m%d_%H%M%S)_load"
NETEM_ACTION=""

usage(){
  cat <<EOF
Usage: $0 [-t target] [-P parallels] [-T time] [-o outdir] [-n netem] [-v]
Génère une charge réseau contrôlée (iperf3) + netem optionnel.

  -t TARGET      Cible iperf3 (défaut: $TARGET)
  -P PARALLELS   Flux parallèles (défaut: $PARALLELS)
  -T TIME        Durée en secondes (défaut: $TIME)
  -o | -d OUTDIR Répertoire de sortie
  -n NETEM       Action netem, ex: "delay 50ms" ou "loss 1%"
  -v             Mode verbose (sortie détaillée en direct)
  -h             Aide
EOF
}

while getopts ":t:P:T:d:o:n:vh" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    P) PARALLELS=${OPTARG} ;;
    T) TIME=${OPTARG} ;;
    d|o) OUTDIR=${OPTARG} ;;
    n) NETEM_ACTION=${OPTARG} ;;
    v) VERBOSE=true ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

section "Simulation de charge → $TARGET"
info "Sortie : $OUTDIR"
echo ""

if command -v iperf3 >/dev/null 2>&1; then
  printf '# iperf3 : %s flux pendant %ss\n' "$PARALLELS" "$TIME" > "$OUTDIR/iperf3.txt"
  run_task "Charge iperf3 ($PARALLELS flux, ${TIME}s)" "$((TIME + 5))" "$OUTDIR/iperf3.txt" \
    iperf3 -c "$TARGET" -P "$PARALLELS" -t "$TIME" $(iperf_verbose_opts) || true
else
  warn "iperf3 non installé — charge non générée"
  echo "iperf3 non installé" >> "$OUTDIR/iperf3.txt"
fi

if [[ -n "$NETEM_ACTION" ]]; then
  IFACE="eth0"
  echo "Applying netem: $NETEM_ACTION on $IFACE (requires sudo)" > "$OUTDIR/netem.txt"
  info "Application netem « $NETEM_ACTION » sur $IFACE pendant ${TIME}s (sudo requis)…"
  # shellcheck disable=SC2086
  if sudo tc qdisc add dev "$IFACE" root netem $NETEM_ACTION 2>>"$OUTDIR/netem.txt"; then
    start=$(date +%s)
    while [ "$(( $(date +%s) - start ))" -lt "$TIME" ]; do
      progress_bar "$(( $(date +%s) - start ))" "$TIME" "netem actif"
      sleep 1
    done
    progress_bar "$TIME" "$TIME" "netem actif"
    sudo tc qdisc del dev "$IFACE" root netem 2>>"$OUTDIR/netem.txt" || true
    ok "netem retiré"
  else
    warn "Impossible d'appliquer netem (voir netem.txt)"
  fi
fi

task_footer "$OUTDIR"
