#!/usr/bin/env python3
"""Fail closed on malformed/incomplete reports and fixable critical CVEs.
Keep every vulnerability in the JSON artifact, including unfixed vulnerabilities.
"""
import json
import sys
from pathlib import Path

critical = []
if len(sys.argv) < 2:
    raise SystemExit("Usage: trivy-gate.py report.json [...]")
for filename in sys.argv[1:]:
    report = json.loads(Path(filename).read_text())
    if not isinstance(report, dict) or report.get("SchemaVersion") != 2:
        raise SystemExit(f"Invalid Trivy report: {filename}")
    results = report.get("Results")
    # Our images/manifests must actually have been analyzed; missing results are not a pass.
    if not isinstance(results, list) or not results:
        raise SystemExit(f"No analyzed targets in {filename}")
    for target in results:
        for v in target.get("Vulnerabilities") or []:
            if v.get("Severity") == "CRITICAL":
                ident = f"{filename}: {v.get('VulnerabilityID')} / {v.get('PkgName')}"
                if v.get("FixedVersion"):
                    critical.append(ident)
                else:
                    print(f"::warning::Unfixed CRITICAL: {ident}")
if critical:
    print("::error::Fixable CRITICAL vulnerabilities:\n" + "\n".join(critical))
    raise SystemExit(1)
print("Gate passed: no fixable CRITICAL vulnerabilities.")
