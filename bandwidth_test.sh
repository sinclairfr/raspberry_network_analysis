#!/usr/bin/env bash
# bandwidth_test.sh - Tests de bande passante complets avec iperf3

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

# Configuration par défaut
TARGET=""
DURATION=10
PORT=5201
PARALLEL=1
REVERSE=false
RESULTS_DIR="results"
PROTOCOL="tcp"
BANDWIDTH="0"  # 0 = illimité pour TCP, requis pour UDP

usage() {
    local exit_code="${1:-1}"
    cat << EOF
Usage: $0 -t TARGET [OPTIONS]

Tests de bande passante avec iperf3

Options obligatoires:
  -t TARGET       Adresse IP du serveur iperf3

Options:
  -d DURATION     Durée du test en secondes (défaut: 10)
  -p PORT         Port iperf3 (défaut: 5201)
  -P PARALLEL     Nombre de flux parallèles (défaut: 1)
  -r              Mode reverse (serveur -> client)
  -u              Utiliser UDP au lieu de TCP
  -b BANDWIDTH    Bande passante pour UDP en Mbps (défaut: 100)
  -o DIR          Répertoire de sortie (défaut: results)
  -v              Mode verbose (affiche la sortie iperf3 détaillée)
  -h              Afficher cette aide

Exemples:
  $0 -t 192.168.10.1                    # Test TCP basique
  $0 -t 192.168.10.1 -P 4 -d 30         # 4 flux parallèles, 30 secondes
  $0 -t 192.168.10.1 -u -b 100          # Test UDP à 100 Mbps
  $0 -t 192.168.10.1 -r                 # Test en mode reverse
  $0 -t 192.168.10.1 -v                 # Sortie détaillée en direct
EOF
    exit "$exit_code"
}

# Parse arguments
while getopts "t:d:p:P:rub:o:vh" opt; do
    case $opt in
        t) TARGET="$OPTARG" ;;
        d) DURATION="$OPTARG" ;;
        p) PORT="$OPTARG" ;;
        P) PARALLEL="$OPTARG" ;;
        r) REVERSE=true ;;
        u) PROTOCOL="udp" ;;
        b) BANDWIDTH="$OPTARG" ;;
        o) RESULTS_DIR="$OPTARG" ;;
        v) VERBOSE=true ;;
        h) usage 0 ;;
        *) usage ;;
    esac
done

if [ -z "$TARGET" ]; then
    err "TARGET requis"
    usage
fi

if ! command -v iperf3 &> /dev/null; then
    err "iperf3 n'est pas installé (sudo apt-get install iperf3)"
    exit 1
fi

# Répertoire de résultats
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
RESULTS_SUBDIR="${RESULTS_DIR}/${TIMESTAMP}_bandwidth"
mkdir -p "$RESULTS_SUBDIR"
SUMMARY_FILE="${RESULTS_SUBDIR}/summary.txt"

section "Test de Bande Passante - iperf3"
printf '%b\n' "${C_GREEN}Configuration:${C_NC}"
echo "  Cible:              $TARGET:$PORT"
echo "  Protocole:          $PROTOCOL"
echo "  Durée:              ${DURATION}s"
echo "  Flux parallèles:    $PARALLEL"
echo "  Mode reverse:       $REVERSE"
[ "$PROTOCOL" = "udp" ] && echo "  Bande passante UDP: ${BANDWIDTH} Mbps"
echo "  Résultats:          $RESULTS_SUBDIR"
echo ""

# Extraction des métriques depuis le JSON
extract_metrics() {
    local json_file=$1 text_file=$2
    if ! command -v jq &> /dev/null; then
        warn "jq non installé - résultats bruts sauvegardés"
        cp "$json_file" "$text_file"
        return
    fi
    local bits_per_second mbps retransmits jitter_ms lost_packets packets lost_percent=0
    bits_per_second=$(jq -r '.end.sum_received.bits_per_second // .end.sum.bits_per_second // 0' "$json_file")
    mbps=$(echo "scale=2; $bits_per_second / 1000000" | bc)
    retransmits=$(jq -r '.end.sum_sent.retransmits // 0' "$json_file")
    jitter_ms=$(jq -r '.end.sum.jitter_ms // 0' "$json_file")
    lost_packets=$(jq -r '.end.sum.lost_packets // 0' "$json_file")
    packets=$(jq -r '.end.sum.packets // 0' "$json_file")
    if [ "$packets" != "0" ] && [ "$packets" != "null" ]; then
        lost_percent=$(echo "scale=2; ($lost_packets / $packets) * 100" | bc)
    fi

    printf '%b\n' "  ${C_GREEN}Résultats:${C_NC}"
    echo "    Débit:           ${mbps} Mbps"
    if [ "$PROTOCOL" = "tcp" ]; then
        echo "    Retransmissions: $retransmits"
    else
        echo "    Jitter:          ${jitter_ms} ms"
        echo "    Paquets perdus:  ${lost_packets} / ${packets} (${lost_percent}%)"
    fi
    echo ""

    {
        echo "=== Test de Bande Passante ==="
        echo "Date: $(date)"
        echo "Cible: $TARGET:$PORT"
        echo "Protocole: $PROTOCOL"
        echo ""
        echo "Résultats:"
        echo "  Débit: ${mbps} Mbps"
        if [ "$PROTOCOL" = "tcp" ]; then
            echo "  Retransmissions: $retransmits"
        else
            echo "  Jitter: ${jitter_ms} ms"
            echo "  Paquets perdus: ${lost_packets} / ${packets} (${lost_percent}%)"
        fi
    } > "$text_file"
}

# Construire la commande iperf3 (sans --json : options communes)
build_cmd() {
    local c="iperf3 -c $TARGET -p $PORT -t $DURATION -P $PARALLEL"
    [ "$PROTOCOL" = "udp" ] && c="$c -u -b ${BANDWIDTH}M"
    [ "$REVERSE" = true ] && c="$c -R"
    echo "$c"
}

JSON_OUT="${RESULTS_SUBDIR}/bandwidth_main.json"
TEXT_OUT="${RESULTS_SUBDIR}/bandwidth_main.txt"
IPERF_CMD="$(build_cmd)"

printf '%b▶ Test en cours%b %b(~%ss)%b\n' "$C_CYAN" "$C_NC" "$C_DIM" "$DURATION" "$C_NC"
vlog "Commande : $IPERF_CMD"

start=$(date +%s)
status=0
if [ "$VERBOSE" = true ]; then
    # Sortie iperf3 en direct (intervalles par seconde) + JSON pour les métriques
    set +e
    $IPERF_CMD --verbose -i 1 2>&1 | tee "${RESULTS_SUBDIR}/bandwidth_live.txt"
    live_status=${PIPESTATUS[0]}
    $IPERF_CMD --json > "$JSON_OUT" 2>&1
    status=$?
    set -e
    [ "$live_status" -ne 0 ] && status=$live_status
else
    # Barre de progression temporisée pendant que iperf3 tourne en tâche de fond
    set +e
    $IPERF_CMD --json > "$JSON_OUT" 2>&1 &
    pid=$!
    _watch_pid "$pid" "$start" "$DURATION" "iperf3"
    wait "$pid"
    status=$?
    set -e
fi

if [ "$status" -eq 0 ]; then
    extract_metrics "$JSON_OUT" "$TEXT_OUT"
    {
        echo "═══════════════════════════════════════════════════════"
        echo "Résumé du Test de Bande Passante"
        echo "═══════════════════════════════════════════════════════"
        echo ""
        cat "$TEXT_OUT"
        echo ""
        echo "Fichiers générés:"
        ls -lh "$RESULTS_SUBDIR"
    } > "$SUMMARY_FILE"
    ok "Test terminé — résultats : $RESULTS_SUBDIR"
else
    err "Échec du test iperf3 (voir $JSON_OUT)"
    [ "$VERBOSE" != true ] && cat "$JSON_OUT"
    exit 1
fi
