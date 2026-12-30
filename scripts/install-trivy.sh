#!/usr/bin/env bash
set -euo pipefail
VERSION=0.71.0
asset="trivy_${VERSION}_Linux-64bit.tar.gz"
checksums="trivy_${VERSION}_checksums.txt"
base="https://github.com/aquasecurity/trivy/releases/download/v${VERSION}"
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
cd "$temp"
curl --retry 3 -fsSLO "$base/$asset"
curl --retry 3 -fsSLO "$base/$checksums"
awk -v name="$asset" '$2==name || $2=="*"name {print}' "$checksums" > selected.sha256
test "$(wc -l < selected.sha256)" -eq 1
sha256sum --strict -c selected.sha256
sudo tar -xzf "$asset" -C /usr/local/bin trivy
trivy --version
