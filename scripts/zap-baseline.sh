#!/usr/bin/env bash
set -euo pipefail
mkdir -p reports/zap
cp .zap/rules.tsv reports/zap/rules.tsv
# ZAP runs as an unprivileged user; only this throwaway reports folder is writable.
chmod 777 reports/zap
# Passive baseline (no active SQL injection/XSS testing); warnings remain in artifacts.
# ZAP exit 1 = configured FAIL, 2 = warnings, 3 = scanner error.
rc=0
docker run --rm --network dop-net -v "$PWD/reports/zap:/zap/wrk/:rw" \
  ghcr.io/zaproxy/zaproxy:stable zap-baseline.py -t http://frontend:8080/ \
  -c rules.tsv -m 1 -r zap.html -J zap.json -w zap.md -I || rc=$?
test "$rc" -eq 0 || { echo "::error::ZAP returned $rc"; exit "$rc"; }
test -s reports/zap/zap.html && test -s reports/zap/zap.json
