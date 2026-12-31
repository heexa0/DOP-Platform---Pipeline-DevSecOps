#!/usr/bin/env bash
# End-to-end security telemetry verification against the disposable local stack only.
set -euo pipefail
mkdir -p reports/siem
# Ensure log collection and rule evaluation started. No real credentials or users.
sleep 8
email="siem-health-$(date +%s)@example.invalid"
subject=$(printf '%s' "$email" | sha256sum | cut -c1-12)
for _ in $(seq 1 8); do
  code=$(curl --max-time 10 -sS -o /dev/null -w '%{http_code}' \
    -X POST http://127.0.0.1:8080/auth/login -H 'Content-Type: application/json' \
    -d "{\"email\":\"$email\",\"password\":\"Intentional-Test-Only-123!\"}")
  test "$code" = 401 || { echo "::error::Expected auth rejection (401), received $code"; exit 1; }
  sleep 0.5
done

# Query from the gateway within the Compose network, no extra exposed SIEM port.
query="sum(count_over_time({service=\"auth-service\",logger=\"SECURITY\"} |= \"type=LOGIN_FAILURE\" |= \"subject=$subject\" [5m]))"
for attempt in $(seq 1 15); do
  docker exec dop-gateway curl -fsSG --max-time 10 http://loki:3100/loki/api/v1/query \
    --data-urlencode "query=$query" > reports/siem/loki-query.json || true
  docker exec dop-gateway curl -fsS --max-time 10 http://alertmanager:9093/api/v2/alerts \
    > reports/siem/alertmanager.json || true
  if python3 scripts/siem-evidence.py reports/siem/loki-query.json reports/siem/alertmanager.json "$subject"
  then
    if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
      echo '## SIEM: authentication rejection → Alloy → Loki → Alertmanager: PASS' >> "$GITHUB_STEP_SUMMARY"
    fi
    exit 0
  fi
  echo "Waiting for event ingestion and alert evaluation ($attempt/15)"
  sleep 5
done
echo "::error::SIEM end-to-end detection did not succeed"
exit 1
