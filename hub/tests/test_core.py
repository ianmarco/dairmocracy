import unittest
from dairmocracy.core import InvalidVoteError, Unit, VotingConfig, VotingRound, to_celsius


class ConversaoTests(unittest.TestCase):
    def test_f_para_c(self):
        self.assertEqual(to_celsius(68, Unit.FAHRENHEIT), 20.0)
        self.assertEqual(to_celsius(77, Unit.FAHRENHEIT), 25.0)

    def test_sempre_devolve_float(self):
        self.assertIsInstance(to_celsius(22, Unit.CELSIUS), float)
        self.assertIsInstance(to_celsius(72, Unit.FAHRENHEIT), float)

    def test_c_inalterado(self):
        self.assertEqual(to_celsius(22.5, Unit.CELSIUS), 22.5)

    def test_entradas_invalidas(self):
        for bad in (float("nan"), float("inf"), "22", None, True):
            with self.assertRaises(InvalidVoteError):
                to_celsius(bad, Unit.CELSIUS)


class FaixaTests(unittest.TestCase):
    def test_limites_aceitos(self):
        r = VotingRound()
        r.cast("a", 14); r.cast("b", 30)

    def test_fora_da_faixa_rejeitado_e_nao_registrado(self):
        r = VotingRound()
        for v in (13.9, 30.1, 5, 40):
            with self.assertRaises(InvalidVoteError):
                r.cast("a", v)
        self.assertEqual(r.votes, {})

    def test_faixa_vale_para_fahrenheit_convertido(self):
        r = VotingRound()
        r.cast("a", 58, Unit.FAHRENHEIT)       # 14,4 °C
        with self.assertRaises(InvalidVoteError):
            r.cast("b", 50, Unit.FAHRENHEIT)   # 10 °C
        with self.assertRaises(InvalidVoteError):
            r.cast("c", 90, Unit.FAHRENHEIT)   # 32,2 °C


class MediaTests(unittest.TestCase):
    def test_sem_votos(self):
        self.assertIsNone(VotingRound().result())

    def test_media_simples_com_dois_votos_sem_filtro(self):
        r = VotingRound(); r.cast("a", 16); r.cast("b", 28)
        res = r.result()
        self.assertEqual(res.setpoint_c, 22.0)
        self.assertEqual(res.outliers, {})

    def test_revoto_substitui(self):
        r = VotingRound(); r.cast("a", 16); r.cast("a", 24)
        self.assertEqual(r.result().setpoint_c, 24.0)
        self.assertEqual(r.result().total_votes, 1)

    def test_mistura_c_e_f(self):
        r = VotingRound(); r.cast("a", 20); r.cast("b", 77, Unit.FAHRENHEIT)
        self.assertEqual(r.result().setpoint_c, 22.5)

    def test_arredondamento_meio_grau(self):
        r = VotingRound(); r.cast("a", 22); r.cast("b", 23); r.cast("c", 23)
        self.assertEqual(r.result().setpoint_c, 22.5)  # média 22,67


class OutlierTests(unittest.TestCase):
    def test_tres_votos_remove_extremo(self):
        r = VotingRound()
        r.cast("a", 22); r.cast("b", 23); r.cast("troll", 30)
        res = r.result()
        self.assertEqual(res.outliers, {"troll": 30.0})
        self.assertEqual(res.counted_votes, 2)
        self.assertEqual(res.setpoint_c, 22.5)

    def test_extremo_baixo(self):
        r = VotingRound()
        for v, t in (("a", 24), ("b", 25), ("c", 24), ("troll", 14)):
            r.cast(v, t)
        self.assertEqual(list(r.result().outliers), ["troll"])
        self.assertEqual(r.result().setpoint_c, 24.5)

    def test_divergencia_legitima_nao_e_removida(self):
        r = VotingRound()
        for v, t in (("a", 18), ("b", 18), ("c", 26), ("d", 26)):
            r.cast(v, t)
        res = r.result()
        self.assertEqual(res.outliers, {})
        self.assertEqual(res.setpoint_c, 22.0)

    def test_todos_iguais(self):
        r = VotingRound()
        for v in "abc":
            r.cast(v, 21)
        self.assertEqual(r.result().setpoint_c, 21.0)

    def test_nunca_remove_a_maioria(self):
        r = VotingRound()
        for i, t in enumerate((14, 14, 14, 30, 30)):
            r.cast(str(i), t)
        res = r.result()
        self.assertGreaterEqual(res.counted_votes, 3)

    def test_nao_filtra_abaixo_de_3(self):
        r = VotingRound(); r.cast("a", 14); r.cast("b", 30)
        self.assertEqual(r.result().counted_votes, 2)

    def test_tolerancia_configuravel(self):
        r = VotingRound(VotingConfig(outlier_tolerance_c=10))
        r.cast("a", 22); r.cast("b", 23); r.cast("c", 30)
        self.assertEqual(r.result().outliers, {})


if __name__ == "__main__":
    unittest.main()
