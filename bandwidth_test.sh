#!/bin/bash
# bandwidth_test.sh - Tests de bande passante complets avec iperf3

set -euo pipefail

# Couleurs pour le terminal
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration par défaut
TARGET=""
DURATION=10
PORT=5201
PARALLEL=1
REVERSE=false
RESULTS_DIR="results"
OUTPUT_FILE=""
PROTOCOL="tcp"
BANDWIDTH="0"  # 0 = unlimited for TCP, required for UDP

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
  -h              Afficher cette aide

Exemples:
  $0 -t 192.168.10.1                    # Test TCP basique
  $0 -t 192.168.10.1 -P 4 -d 30         # 4 flux parallèles, 30 secondes
  $0 -t 192.168.10.1 -u -b 100          # Test UDP à 100 Mbps
  $0 -t 192.168.10.1 -r                 # Test en mode reverse
EOF
    exit "$exit_code"
}

# Parse arguments
while getopts "t:d:p:P:rub:o:h" opt; do
    case $opt in
        t) TARGET="$OPTARG" ;;
        d) DURATION="$OPTARG" ;;
        p) PORT="$OPTARG" ;;
        P) PARALLEL="$OPTARG" ;;
        r) REVERSE=true ;;
        u) PROTOCOL="udp" ;;
        b) BANDWIDTH="$OPTARG" ;;
        o) RESULTS_DIR="$OPTARG" ;;
        h) usage 0 ;;
        *) usage ;;
    esac
done

if [ -z "$TARGET" ]; then
    echo -e "${RED}Erreur: TARGET requis${NC}"
    usage
fi

# Vérifier iperf3
if ! command -v iperf3 &> /dev/null; then
    echo -e "${RED}iperf3 n'est pas installé${NC}"
    echo "Installation: sudo apt-get install iperf3"
    exit 1
fi

# Créer le répertoire de résultats
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
RESULTS_SUBDIR="${RESULTS_DIR}/${TIMESTAMP}_bandwidth"
mkdir -p "$RESULTS_SUBDIR"
OUTPUT_FILE="${RESULTS_SUBDIR}/bandwidth_test.txt"
JSON_FILE="${RESULTS_SUBDIR}/bandwidth_test.json"
SUMMARY_FILE="${RESULTS_SUBDIR}/summary.txt"

echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}    Test de Bande Passante - iperf3${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${GREEN}Configuration:${NC}"
echo "  Cible:              $TARGET:$PORT"
echo "  Protocole:          $PROTOCOL"
echo "  Durée:              ${DURATION}s"
echo "  Flux parallèles:    $PARALLEL"
echo "  Mode reverse:       $REVERSE"
if [ "$PROTOCOL" = "udp" ]; then
    echo "  Bande passante UDP: ${BANDWIDTH} Mbps"
fi
echo "  Résultats:          $RESULTS_SUBDIR"
echo ""

# Fonction pour exécuter un test
run_test() {
    local test_name=$1
    local extra_opts=$2
    local output_prefix=$3

    echo -e "${YELLOW}► Exécution: $test_name${NC}"

    # Construire la commande iperf3
    local cmd="iperf3 -c $TARGET -p $PORT -t $DURATION -P $PARALLEL"

    if [ "$PROTOCOL" = "udp" ]; then
        cmd="$cmd -u -b ${BANDWIDTH}M"
    fi

    if [ "$REVERSE" = true ]; then
        cmd="$cmd -R"
    fi

    cmd="$cmd $extra_opts --json"

    # Exécuter et capturer
    local json_output="${RESULTS_SUBDIR}/${output_prefix}.json"
    local text_output="${RESULTS_SUBDIR}/${output_prefix}.txt"

    echo "  Commande: $cmd"
    echo ""

    if eval "$cmd" > "$json_output" 2>&1; then
        # Extraire les métriques du JSON
        extract_metrics "$json_output" "$text_output"
        echo -e "${GREEN}✓ Test terminé${NC}"
        return 0
    else
        echo -e "${RED}✗ Échec du test${NC}"
        cat "$json_output"
        return 1
    fi
}

# Fonction pour extraire et afficher les métriques
extract_metrics() {
    local json_file=$1
    local text_file=$2

    if ! command -v jq &> /dev/null; then
        echo "  (jq non installé - résultats bruts sauvegardés)"
        cp "$json_file" "$text_file"
        return
    fi

    # Extraire les métriques avec jq
    local bits_per_second=$(jq -r '.end.sum_received.bits_per_second // .end.sum.bits_per_second // 0' "$json_file")
    local mbps=$(echo "scale=2; $bits_per_second / 1000000" | bc)
    local retransmits=$(jq -r '.end.sum_sent.retransmits // 0' "$json_file")
    local jitter_ms=$(jq -r '.end.sum.jitter_ms // 0' "$json_file")
    local lost_packets=$(jq -r '.end.sum.lost_packets // 0' "$json_file")
    local packets=$(jq -r '.end.sum.packets // 0' "$json_file")
    local lost_percent=0

    if [ "$packets" != "0" ] && [ "$packets" != "null" ]; then
        lost_percent=$(echo "scale=2; ($lost_packets / $packets) * 100" | bc)
    fi

    # Afficher dans le terminal
    echo -e "  ${GREEN}Résultats:${NC}"
    echo "    Débit:           ${mbps} Mbps"

    if [ "$PROTOCOL" = "tcp" ]; then
        echo "    Retransmissions: $retransmits"
    else
        echo "    Jitter:          ${jitter_ms} ms"
        echo "    Paquets perdus:  ${lost_packets} / ${packets} (${lost_percent}%)"
    fi
    echo ""

    # Sauvegarder dans le fichier texte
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

# Test principal
{
    echo "═══════════════════════════════════════════════════════"
    echo "Test de Bande Passante - $(date)"
    echo "═══════════════════════════════════════════════════════"
    echo ""
    echo "Configuration:"
    echo "  Cible: $TARGET:$PORT"
    echo "  Protocole: $PROTOCOL"
    echo "  Durée: ${DURATION}s"
    echo "  Flux parallèles: $PARALLEL"
    echo "  Mode reverse: $REVERSE"
    echo ""
} > "$OUTPUT_FILE"

# Exécuter le test
if run_test "Test de bande passante" "" "bandwidth_main"; then
    # Créer un résumé
    {
        echo "═══════════════════════════════════════════════════════"
        echo "Résumé du Test de Bande Passante"
        echo "═══════════════════════════════════════════════════════"
        echo ""
        cat "${RESULTS_SUBDIR}/bandwidth_main.txt"
        echo ""
        echo "Fichiers générés:"
        ls -lh "$RESULTS_SUBDIR"
    } | tee "$SUMMARY_FILE"

    echo ""
    echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
    echo -e "${GREEN}✓ Tests terminés avec succès${NC}"
    echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
    echo ""
    echo "Résultats sauvegardés dans: $RESULTS_SUBDIR"
else
    echo -e "${RED}✗ Tests échoués${NC}"
    exit 1
fi
