#!/bin/bash
# test_suite.sh - Script de test pour vérifier tous les scripts

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}    Test Suite - Vérification de tous les scripts${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo ""

PASS=0
FAIL=0
WARN=0

# Fonction de test
test_check() {
    local name="$1"
    local cmd="$2"
    local expected_result="${3:-0}"

    echo -n "Testing $name... "

    if eval "$cmd" > /dev/null 2>&1; then
        if [ "$expected_result" -eq 0 ]; then
            echo -e "${GREEN}✓ PASS${NC}"
            ((PASS+=1))
        else
            echo -e "${RED}✗ FAIL (attendu: erreur)${NC}"
            ((FAIL+=1))
        fi
    else
        if [ "$expected_result" -ne 0 ]; then
            echo -e "${GREEN}✓ PASS (erreur attendue)${NC}"
            ((PASS+=1))
        else
            echo -e "${RED}✗ FAIL${NC}"
            ((FAIL+=1))
        fi
    fi
}

test_warn() {
    local name="$1"
    local cmd="$2"

    echo -n "Checking $name... "

    if eval "$cmd" > /dev/null 2>&1; then
        echo -e "${GREEN}✓ OK${NC}"
    else
        echo -e "${YELLOW}⚠ WARNING${NC}"
        ((WARN+=1))
    fi
}

echo -e "${BLUE}1. Vérification syntaxe Bash${NC}"
for script in *.sh; do
    test_check "Syntaxe $script" "bash -n $script"
done

echo ""
echo -e "${BLUE}2. Vérification syntaxe Python${NC}"
test_check "Syntaxe network_exporter.py" "python3 -m py_compile network_exporter.py"

echo ""
echo -e "${BLUE}3. Vérification dépendances critiques${NC}"
test_check "ping installé" "command -v ping"
test_check "iperf3 installé" "command -v iperf3"
test_check "mtr installé" "command -v mtr"
test_check "tcpdump installé" "command -v tcpdump"
test_check "bc installé" "command -v bc"
test_check "jq installé" "command -v jq"
test_check "python3 installé" "command -v python3"
test_check "psutil module" "python3 -c 'import psutil'"

echo ""
echo -e "${BLUE}4. Vérification dépendances optionnelles${NC}"
test_warn "tshark installé" "command -v tshark"
test_warn "nmap installé" "command -v nmap"
test_warn "ethtool installé" "command -v ethtool"
test_warn "traceroute installé" "command -v traceroute"

echo ""
echo -e "${BLUE}5. Test des options d'aide${NC}"
test_check "bandwidth_test.sh -h" "./bandwidth_test.sh -h"
test_check "latency_monitor.sh -h" "./latency_monitor.sh -h"
test_check "run_all_tests.sh -h" "./run_all_tests.sh -h"

echo ""
echo -e "${BLUE}5b. Vérification convivialité (lib + verbose)${NC}"
test_check "lib_common.sh présente" "[ -f lib_common.sh ]"
test_check "lib_common.sh se source" "bash -c 'source ./lib_common.sh && type run_task progress_bar >/dev/null'"
test_check "run_all_tests -v documenté" "./run_all_tests.sh -h 2>&1 | grep -q -- '--verbose'"
for s in inter_vlan_test vpn_test compare_interfaces diagnose_loss gather_system_info test_firewall scan_lan simulate_load bandwidth_test; do
    test_check "$s.sh gère le verbose" "grep -q 'VERBOSE=true' $s.sh && grep -q 'lib_common.sh' $s.sh"
done

echo ""
echo -e "${BLUE}6. Test exécution scripts${NC}"
test_check "gather_system_info.sh" "./gather_system_info.sh -o /tmp/test_$(date +%s)"
test_check "latency_monitor.sh (3s)" "timeout 5 ./latency_monitor.sh -t 8.8.8.8 -i 1 -d 3 -o /tmp/test_$(date +%s)"

echo ""
echo -e "${BLUE}7. Test gestion d'erreurs${NC}"
test_check "bandwidth_test sans target" "./bandwidth_test.sh" 1
test_check "bandwidth_test target invalide" "timeout 5 ./bandwidth_test.sh -t 192.0.2.1 -d 1" 1

echo ""
echo -e "${BLUE}8. Vérification permissions${NC}"
for script in *.sh *.py; do
    if [ -x "$script" ]; then
        echo -e "  ✓ $script est exécutable"
    else
        echo -e "  ${YELLOW}⚠ $script n'est pas exécutable${NC}"
        ((WARN+=1))
    fi
done

echo ""
echo -e "${BLUE}9. Vérification structure répertoires${NC}"
test_check "Répertoire results existe" "[ -d results ]"

echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}    Résultats des Tests${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${GREEN}Tests réussis:     $PASS${NC}"
echo -e "${RED}Tests échoués:     $FAIL${NC}"
echo -e "${YELLOW}Avertissements:    $WARN${NC}"
echo ""

TOTAL=$((PASS + FAIL))
if [ $TOTAL -gt 0 ]; then
    PERCENT=$((PASS * 100 / TOTAL))
    echo -e "Taux de réussite: ${PERCENT}%"
fi

echo ""
if [ $FAIL -eq 0 ]; then
    echo -e "${GREEN}✓ Tous les tests critiques ont réussi !${NC}"
    if [ $WARN -gt 0 ]; then
        echo -e "${YELLOW}⚠ Il y a $WARN avertissement(s) (fonctionnalités optionnelles)${NC}"
    fi
    exit 0
else
    echo -e "${RED}✗ $FAIL test(s) ont échoué${NC}"
    exit 1
fi
