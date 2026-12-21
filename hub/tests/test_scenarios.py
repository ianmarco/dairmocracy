"""Cenários de regra compartilhados com o app (shared/scenarios.json).
Se este teste passa no hub e o equivalente em Dart passa no app, os dois seguem as mesmas regras."""
import json
import unittest
from pathlib import Path

from dairmocracy.adapter import SimulatedAirConditioner
from dairmocracy.core import InvalidVoteError, Unit
from dairmocracy.session import VotingSession

PATH = Path(__file__).resolve().parents[2] / "shared" / "scenarios.json"


class CenariosCompartilhadosTests(unittest.TestCase):
    def test_todos_os_cenarios(self):
        doc = json.loads(PATH.read_text(encoding="utf-8"))
        self.assertGreaterEqual(len(doc["scenarios"]), 10)
        for sc in doc["scenarios"]:
            with self.subTest(sc["name"]):
                session = VotingSession(SimulatedAirConditioner())
                for step in sc["steps"]:
                    unit = Unit(step["unit"])
                    if "error" in step:
                        with self.assertRaises(InvalidVoteError) as ctx:
                            session.cast(step["voter"], step["value"], unit)
                        self.assertEqual(ctx.exception.reason.value, step["error"])
                    else:
                        session.cast(step["voter"], step["value"], unit)
                res = session.result()
                self.assertEqual(res.setpoint_c if res else None, sc["final"]["setpoint_c"])
                self.assertEqual(res.total_votes if res else 0, sc["final"]["voters"])


if __name__ == "__main__":
    unittest.main()
