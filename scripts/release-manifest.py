#!/usr/bin/env python3
"""Validate the 12 release records, and render an override using immutable digests."""
import json
import re
import sys
from pathlib import Path

SERVICES = (
    "api-gateway", "auth-service", "assujettis-service", "declaration-service",
    "document-service", "workflow-service", "reconciliation-service",
    "notification-service", "audit-service", "reporting-service",
    "scoring-service", "frontend",
)

def create_manifest(records, repository, sha):
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise ValueError("Expected full commit SHA")
    prefix = "ghcr.io/" + repository.lower()
    images = {}
    for record in records:
        service, image, digest = (record.get(k) for k in ("service", "image", "digest"))
        if service not in SERVICES or service in images:
            raise ValueError(f"Unknown/duplicate service: {service}")
        if record.get("github_sha") != sha or image != f"{prefix}/{service}":
            raise ValueError(f"Wrong commit or registry image for {service}")
        if not isinstance(digest, str) or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
            raise ValueError(f"Invalid digest for {service}")
        images[service] = image + "@" + digest
    if set(images) != set(SERVICES):
        raise ValueError(f"Missing records: {set(SERVICES) - set(images)}")
    return images

def main():
    folder, repository, sha, output = sys.argv[1:]
    records = [json.loads(p.read_text()) for p in Path(folder).rglob("*.json")]
    images = create_manifest(records, repository, sha)
    # JSON is valid YAML. Remove build via --no-build at deployment.
    config = {"services": {name: {"image": image, "pull_policy": "always"} for name, image in images.items()}}
    Path(output).write_text(json.dumps(config, indent=2) + "\n")
    Path(output + ".images").write_text("\n".join(images.values()) + "\n")

if __name__ == "__main__":
    main()
