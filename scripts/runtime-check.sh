#!/usr/bin/env bash
set -euo pipefail
# Validate only DOP Compose containers; SIEM itself has documented exceptions.
for svc in $(docker compose -f docker-compose.yml config --services); do
  id=$(docker compose ps -q "$svc")
  test -n "$id"
  case "$svc" in
    api-gateway|frontend) ;;
    *)
      # ExposedPorts metadata is not a published host port.
      published=$(docker inspect --format '{{range $p, $bindings := .NetworkSettings.Ports}}{{if $bindings}}{{$p}} {{end}}{{end}}' "$id")
      test -z "$published" || { echo "::error::$svc unexpectedly publishes $published"; exit 1; }
      ;;
  esac
  if [ "$svc" != redis ]; then
    user=$(docker inspect -f '{{.Config.User}}' "$id")
    case "${user%%:*}" in ''|root|0) echo "::error::$svc runs as root"; exit 1;; esac
    test "$(docker inspect -f '{{.HostConfig.ReadonlyRootfs}}' "$id")" = true
  fi
  echo "OK: $svc"
done
# Grafana may be published only on localhost; other SIEM services must not be exposed.
if docker compose config --services | grep -qx grafana; then
  id=$(docker compose ps -q grafana)
  binding=$(docker inspect -f '{{range $p, $bindings := .NetworkSettings.Ports}}{{range $bindings}}{{.HostIp}}{{end}}{{end}}' "$id")
  test "$binding" = 127.0.0.1
  for svc in loki alloy alertmanager; do
    id=$(docker compose ps -q "$svc")
    test -z "$(docker inspect --format '{{range $p, $bindings := .NetworkSettings.Ports}}{{if $bindings}}{{$p}} {{end}}{{end}}' "$id")"
  done
fi
