import random
import unittest
from dairmocracy.core import InvalidVoteError, Reason, VotingConfig, VotingRound
from dairmocracy.messages import friendly_message, supported_locales


class MensagensTests(unittest.TestCase):
    def test_todo_motivo_tem_mensagem_em_todo_idioma(self):
        for loc in supported_locales():
            for reason in Reason:
                msg = friendly_message(reason, loc)
                self.assertTrue(msg)
                self.assertNotIn("{", msg)  # placeholder resolvido

    def test_mensagem_traz_a_faixa_em_celsius(self):
        msg = friendly_message(Reason.TOO_HOT, "pt-BR", VotingConfig(min_c=16, max_c=28))
        self.assertIn("16", msg); self.assertIn("28", msg)

    def test_varias_variantes_para_frio_e_calor(self):
        for loc in supported_locales():
            seen = {friendly_message(Reason.TOO_COLD, loc, rng=random.Random(i)) for i in range(50)}
            self.assertGreaterEqual(len(seen), 2)

    def test_locale_desconhecido_cai_no_padrao(self):
        self.assertTrue(friendly_message(Reason.TOO_COLD, "xx"))

    def test_erro_do_motor_carrega_o_motivo(self):
        r = VotingRound()
        with self.assertRaises(InvalidVoteError) as c:
            r.cast("a", 10)
        self.assertEqual(c.exception.reason, Reason.TOO_COLD)
        with self.assertRaises(InvalidVoteError) as c:
            r.cast("a", 35)
        self.assertEqual(c.exception.reason, Reason.TOO_HOT)
        with self.assertRaises(InvalidVoteError) as c:
            r.cast("a", float("nan"))
        self.assertEqual(c.exception.reason, Reason.NOT_A_NUMBER)


if __name__ == "__main__":
    unittest.main()
