import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location("siem_evidence", Path(__file__).resolve().parents[1] / "siem-evidence.py")
siem = importlib.util.module_from_spec(spec)
spec.loader.exec_module(siem)


class SiemEvidenceTests(unittest.TestCase):
    subject = "0123456789ab"

    def query(self, count):
        return {"status": "success", "data": {"resultType": "vector", "result": [{"value": [0, str(count)]}]}}

    def alert(self, subject=None, state="active"):
        return {"labels": {"alertname": "BruteForceLogin", "subject": subject or self.subject}, "status": {"state": state}}

    def test_correlated(self):
        self.assertEqual(siem.evaluate(self.query(8), [self.alert()], self.subject), (8, True))

    def test_unrelated_alert(self):
        self.assertEqual(siem.evaluate(self.query(8), [self.alert("ffffffffffff")], self.subject), (8, False))

    def test_inactive_alert(self):
        self.assertEqual(siem.evaluate(self.query(8), [self.alert(state="suppressed")], self.subject), (8, False))

    def test_missing_events(self):
        self.assertEqual(siem.evaluate(self.query(0), [self.alert()], self.subject), (0, True))

    def test_invalid_query(self):
        with self.assertRaises(ValueError):
            siem.evaluate(self.query("NaN"), [self.alert()], self.subject)


if __name__ == "__main__":
    unittest.main()
