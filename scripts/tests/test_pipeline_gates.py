import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPTS = ROOT / "scripts"
spec = importlib.util.spec_from_file_location("release_manifest", SCRIPTS / "release-manifest.py")
manifest = importlib.util.module_from_spec(spec)
spec.loader.exec_module(manifest)

class ReleaseManifestTests(unittest.TestCase):
    sha = "a" * 40
    repo = "Owner/Repo"
    def records(self):
        return [
            {"service": svc, "image": "ghcr.io/owner/repo/" + svc,
             "digest": "sha256:" + "b" * 64, "github_sha": self.sha}
            for svc in manifest.SERVICES
        ]

    def test_complete(self):
        images = manifest.create_manifest(self.records(), self.repo, self.sha)
        self.assertEqual(len(images), 12)
        self.assertTrue(all("@sha256:" in image for image in images.values()))

    def test_missing(self):
        with self.assertRaises(ValueError):
            manifest.create_manifest(self.records()[:-1], self.repo, self.sha)

    def test_duplicate(self):
        items = self.records()
        with self.assertRaises(ValueError):
            manifest.create_manifest(items + [items[0]], self.repo, self.sha)

    def test_wrong_commit(self):
        items = self.records()
        items[0]["github_sha"] = "c" * 40
        with self.assertRaises(ValueError):
            manifest.create_manifest(items, self.repo, self.sha)

    def test_wrong_registry(self):
        items = self.records()
        items[0]["image"] = "example.com/invalid"
        with self.assertRaises(ValueError):
            manifest.create_manifest(items, self.repo, self.sha)

    def test_mutable_tag(self):
        items = self.records()
        items[0]["digest"] = "latest"
        with self.assertRaises(ValueError):
            manifest.create_manifest(items, self.repo, self.sha)

class TrivyGateTests(unittest.TestCase):
    def run_gate(self, report):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "report.json"
            path.write_text(json.dumps(report))
            return subprocess.run([sys.executable, str(SCRIPTS/"trivy-gate.py"), str(path)], capture_output=True, text=True)
    def report(self, severity=None, fixed=""):
        vulns = [] if severity is None else [{"Severity": severity, "FixedVersion": fixed, "VulnerabilityID": "TEST-CVE", "PkgName": "test"}]
        return {"SchemaVersion": 2, "Results": [{"Target": "image", "Vulnerabilities": vulns}]}

    def test_clean(self):
        self.assertEqual(self.run_gate(self.report()).returncode, 0)

    def test_high_reported_not_gate(self):
        self.assertEqual(self.run_gate(self.report("HIGH", "2")).returncode, 0)

    def test_critical_fixable_fails(self):
        self.assertNotEqual(self.run_gate(self.report("CRITICAL", "2")).returncode, 0)

    def test_critical_unfixed_warns(self):
        result = self.run_gate(self.report("CRITICAL"))
        self.assertEqual(result.returncode, 0)
        self.assertIn("::warning::", result.stdout)

    def test_missing_report_targets_fails(self):
        self.assertNotEqual(self.run_gate({"SchemaVersion": 2, "Results": []}).returncode, 0)

    def test_wrong_schema_fails(self):
        self.assertNotEqual(self.run_gate({"SchemaVersion": 1}).returncode, 0)

if __name__ == "__main__":
    unittest.main()
