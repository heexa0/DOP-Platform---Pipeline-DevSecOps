#!/usr/bin/env python3
"""Fail closed unless Loki and Alertmanager confirm the same synthetic subject."""
import json
import math
import re
import sys
from pathlib import Path


def evaluate(query, alerts, subject):
    if not re.fullmatch(r"[0-9a-f]{12}", subject):
        raise ValueError("Invalid test subject")
    if query["status"] != "success" or query["data"]["resultType"] != "vector":
        raise ValueError("Loki did not return a successful instant vector")
    values = [float(row["value"][1]) for row in query["data"]["result"]]
    if any(not math.isfinite(value) or value < 0 for value in values):
        raise ValueError("Invalid event count")
    count = sum(values)
    detected = any(
        alert["labels"].get("alertname") == "BruteForceLogin"
        and alert["labels"].get("subject") == subject
        and alert["status"]["state"] == "active"
        for alert in alerts
    )
    return count, detected


def main():
    try:
        query, alerts = (json.loads(Path(p).read_text()) for p in sys.argv[1:3])
        count, detected = evaluate(query, alerts, sys.argv[3])
    except (ValueError, KeyError, TypeError, OSError, IndexError) as exc:
        print(f"SIEM evidence not ready: {exc}")
        return 1
    print(f"SIEM check: correlated events={int(count)}, matching alert={detected}")
    if count < 8 or not detected:
        return 1
    print(f"SIEM verified: {int(count)} correlated events and active BruteForceLogin alert.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
