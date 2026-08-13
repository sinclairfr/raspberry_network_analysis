#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

TARGET="192.168.10.1"
DURATION=60
OUTDIR="results/$(date +%Y%m%d_%H%M%S)_diagnose"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-s seconds] [-o outdir] [-v]
Capture tcpdump + résumés tshark + mtr pour diagnostiquer les pertes.

  -t TARGET    Adresse cible (défaut: $TARGET)
  -s SECONDS   Durée de capture/mtr (défaut: $DURATION)
  -o | -d DIR  Répertoire de sortie
  -v           Mode verbose (sortie détaillée en direct)
  -h           Aide
EOF
}

while getopts ":t:s:o:d:vh" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    s) DURATION=${OPTARG} ;;
    o|d) OUTDIR=${OPTARG} ;;
    v) VERBOSE=true ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"
PKT_FILTER="host $TARGET"

section "Diagnostic de pertes → $TARGET"
info "Sortie : $OUTDIR"
echo ""

CAPFILE="$OUTDIR/capture.pcap"

# --- Étape 1 : capture tcpdump (nécessite root) ---
if command -v tcpdump >/dev/null 2>&1; then
  if sudo -n true 2>/dev/null; then
    run_task "Capture tcpdump (${DURATION}s)" "$DURATION" "$OUTDIR/tcpdump.log" \
      sudo timeout "$DURATION" tcpdump -i any "$PKT_FILTER" -w "$CAPFILE" || true
  else
    warn "sudo non interactif indisponible — capture tcpdump ignorée"
    echo "sudo non interactif indisponible, capture tcpdump ignorée" > "$OUTDIR/diagnose.txt"
  fi
else
  warn "tcpdump absent — capture ignorée"
  echo "tcpdump missing, skipping capture" > "$OUTDIR/diagnose.txt"
fi

# --- Étape 2 : analyse tshark ---
if command -v tshark >/dev/null 2>&1 && [ -f "$CAPFILE" ]; then
  run_task "Analyse tshark (io/conv)" 5 "$OUTDIR/tshark_io.txt" \
    tshark -r "$CAPFILE" -q -z io,stat,1 || true
  tshark -r "$CAPFILE" -q -z conv,tcp > "$OUTDIR/tshark_conv_tcp.txt" 2>&1 || true
fi

# --- Étape 3 : MTR ---
if command -v mtr >/dev/null 2>&1; then
  run_task "MTR ($DURATION cycles)" "$((DURATION + 10))" "$OUTDIR/mtr.txt" \
    timeout "$((DURATION + 10))" mtr -r -c "$DURATION" "$TARGET" || true
else
  warn "mtr non installé — étape ignorée"
fi

# --- Étape 4 : iperf3 rapide ---
if command -v iperf3 >/dev/null 2>&1; then
  run_task "iperf3 (10s)" 20 "$OUTDIR/iperf_test.txt" \
    timeout 20 iperf3 -c "$TARGET" -t 10 $(iperf_verbose_opts) || true
fi

task_footer "$OUTDIR"
