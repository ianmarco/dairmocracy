import unittest
from dairmocracy.adapter import AcState, SimulatedAirConditioner
from dairmocracy.core import InvalidVoteError, Reason, Unit
from dairmocracy.session import VotingSession


class SessaoTests(unittest.TestCase):
    def setUp(self):
        self.ac = SimulatedAirConditioner()
        self.s = VotingSession(self.ac)

    def test_voto_envia_setpoint_ao_ar(self):
        self.s.cast("a", 22)
        self.assertEqual(self.ac.target_c, 22.0)

    def test_votacao_e_continua_enquanto_ligado(self):
        self.s.cast("a", 22); self.s.cast("b", 24)
        self.assertEqual(self.s.result().total_votes, 2)
        self.assertEqual(self.s.result().setpoint_c, 23.0)  # nada expira sozinho

    def test_nao_reenvia_setpoint_igual(self):
        self.s.cast("a", 22); self.s.cast("b", 22)
        self.assertEqual(self.ac.commands, [22.0])

    def test_desligar_zera_votos(self):
        self.s.cast("a", 22)
        self.ac.power_off()
        self.assertIsNone(self.s.result())

    def test_perder_conexao_zera_votos(self):
        self.s.cast("a", 22)
        self.ac.disconnect()
        self.assertIsNone(self.s.result())

    def test_ao_religar_comeca_do_zero(self):
        self.s.cast("a", 16)
        self.ac.power_off(); self.s.refresh(); self.ac.power_on()
        self.assertIsNone(self.s.result())
        self.s.cast("b", 26)
        self.assertEqual(self.s.result().setpoint_c, 26.0)
        self.assertEqual(self.s.result().total_votes, 1)

    def test_voto_recusado_com_ar_desligado(self):
        self.ac.power_off()
        with self.assertRaises(InvalidVoteError) as c:
            self.s.cast("a", 22)
        self.assertEqual(c.exception.reason, Reason.AC_UNAVAILABLE)

    def test_voto_recusado_nao_mexe_no_ar(self):
        with self.assertRaises(InvalidVoteError):
            self.s.cast("a", 40)
        self.assertEqual(self.ac.commands, [])

    def test_fahrenheit_ponta_a_ponta(self):
        self.s.cast("a", 72, Unit.FAHRENHEIT)   # 22,2 °C
        self.assertEqual(self.ac.target_c, 22.0)

    def test_outlier_nao_chega_ao_ar(self):
        self.s.cast("a", 22); self.s.cast("b", 23); self.s.cast("troll", 30)
        self.assertEqual(self.ac.target_c, 22.5)


if __name__ == "__main__":
    unittest.main()
