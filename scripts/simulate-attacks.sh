#!/usr/bin/env bash
# Demo SIEM : genere des attaques simulees contre la gateway pour declencher les alertes Loki.
# Usage : scripts/simulate-attacks.sh [http://localhost:8080]
set -uo pipefail
BASE="${1:-http://localhost:8080}"

echo ">> 1. Force brute : 12 echecs de connexion sur un meme compte (alerte BruteForceLogin)"
for i in $(seq 1 12); do
  curl -s -o /dev/null -X POST "$BASE/auth/login" -H 'Content-Type: application/json' \
    -d '{"email":"victime@example.com","password":"mauvais-mot-de-passe-'$i'"}'
  sleep 0.3   # sous le seuil du rate limiting de la gateway
done

echo ">> 2. Credential stuffing : 1 echec sur 15 comptes differents (alerte CredentialStuffing)"
for i in $(seq 1 15); do
  curl -s -o /dev/null -X POST "$BASE/auth/login" -H 'Content-Type: application/json' \
    -d '{"email":"user'$i'@example.com","password":"Password123!"}'
  sleep 0.3
done

echo ">> 3. Rafale de requetes (rate limiting -> HTTP 429)"
curl -s -o /dev/null -w '%{http_code}\n' --parallel --parallel-max 60 "$BASE/assujettis/actuator/health?n=[1-300]" | sort | uniq -c

echo "Termine. Ouvrir Grafana (http://localhost:3001) > DOP Security > Overview, et Alerting."
