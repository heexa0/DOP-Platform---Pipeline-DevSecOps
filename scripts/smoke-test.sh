#!/usr/bin/env bash
# Test de fumee de la stack docker compose, via la gateway (seul point d'entree).
# Usage : scripts/smoke-test.sh [http://localhost:8080]
set -uo pipefail
BASE="${1:-http://localhost:8080}"
fail=0
ok()  { echo "OK   - $1"; }
ko()  { echo "FAIL - $1"; fail=1; }
code() { curl -s --max-time 15 -o /dev/null -w '%{http_code}' "$@"; }

# 1. La gateway route vers les services (sante via StripPrefix)
c=$(code "$BASE/assujettis/actuator/health"); [ "$c" = 200 ] && ok "gateway -> assujettis-service (health 200)" || ko "gateway -> assujettis health ($c)"

# 1b. Frontend (nginx) : page servie et proxy /api -> gateway (meme origine, sans CORS)
FRONT="${FRONTEND_URL:-http://localhost:3000}"
c=$(code "$FRONT/"); [ "$c" = 200 ] && ok "frontend sert la page d'accueil (200)" || ko "frontend / ($c)"
c=$(code "$FRONT/api/assujettis/actuator/health"); [ "$c" = 200 ] && ok "frontend /api -> gateway -> assujettis (200)" || ko "proxy /api ($c)"
c=$(code "$FRONT/une-route-spa"); [ "$c" = 200 ] && ok "routage SPA (index.html en repli)" || ko "repli SPA ($c)"

# 2. Inscription + connexion (auth-service)
EMAIL="smoke-$(date +%s)-$RANDOM@example.com"; PASS="Smoke-Test-123!"
c=$(code -X POST "$BASE/auth/register" -H 'Content-Type: application/json' -d "{\"email\":\"$EMAIL\",\"password\":\"$PASS\"}")
[ "$c" = 200 ] || [ "$c" = 201 ] && ok "register ($c)" || ko "register ($c)"
TOKEN=$(curl -s --max-time 15 -X POST "$BASE/auth/login" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PASS\"}" | sed -n 's/.*"accessToken":"\([^"]*\)".*/\1/p')
[ -n "$TOKEN" ] && ok "login : JWT recu" || ko "login : pas de JWT"

# 3. Securite : sans jeton 401, avec jeton accepte (declaration-service valide le JWT d'auth-service)
c=$(code "$BASE/declarations"); [ "$c" = 401 ] && ok "GET /declarations sans jeton -> 401" || ko "sans jeton attendu 401, recu $c"
c=$(code "$BASE/declarations" -H "Authorization: Bearer $TOKEN"); [ "$c" = 200 ] && ok "GET /declarations avec jeton -> 200" || ko "avec jeton attendu 200, recu $c"
c=$(code "$BASE/declarations" -H "Authorization: Bearer invalide.jeton.xxx"); [ "$c" = 401 ] && ok "jeton falsifie -> 401" || ko "jeton falsifie attendu 401, recu $c"

# 3b. MFA (TOTP) : setup refuse sans jeton, accepte avec jeton ; le compte n'est pas encore protege
c=$(code -X POST "$BASE/auth/mfa/setup"); [ "$c" = 401 ] && ok "MFA setup sans jeton -> 401" || ko "MFA setup sans jeton attendu 401, recu $c"
c=$(code -X POST "$BASE/auth/mfa/setup" -H "Authorization: Bearer $TOKEN"); [ "$c" = 200 ] && ok "MFA setup avec jeton -> 200" || ko "MFA setup avec jeton attendu 200, recu $c"

# 4. Seule la gateway est exposee : les services internes ne repondent pas depuis l'hote
for port in 8081 8082 8083; do
  c=$(code --max-time 2 "http://localhost:$port/actuator/health" || true)
  [ "$c" = 000 ] && ok "port $port non expose" || ko "port $port accessible depuis l'hote ($c)"
done

# 5. Rate limiting : une rafale doit produire au moins un HTTP 429
codes=$(curl -s --max-time 30 -o /dev/null -w '%{http_code}\n' --parallel --parallel-max 60 "$BASE/assujettis/actuator/health?n=[1-400]" | sort | uniq -c | tr '\n' ' ')
echo "INFO - repartition des codes sur la rafale : $codes"
n429=$(echo "$codes" | grep -o '[0-9]* 429' | cut -d' ' -f1)
n429=${n429:-0}
[ "$n429" -ge 1 ] && ok "rate limiting actif ($n429 reponses 429)" || ko "aucun 429 sur une rafale de 400 requetes"

exit $fail
