import json
import threading
import unittest
import urllib.error
import urllib.request

from dairmocracy.adapter import SimulatedAirConditioner
from dairmocracy.hub import HubApp, is_ip_allowed, make_server, parse_networks
from dairmocracy.session import VotingSession

LAN = "192.168.1.50"


def make_app(**kw):
    ac = SimulatedAirConditioner()
    return HubApp(VotingSession(ac), **kw), ac


def post_vote(app, voter, value, unit="C", ip=LAN, **extra):
    body = json.dumps({"voter_id": voter, "value": value, "unit": unit, **extra}).encode()
    return app.handle("POST", "/api/v1/vote", ip, body)


class RedeTests(unittest.TestCase):
    def test_ip_publico_bloqueado(self):
        app, _ = make_app()
        status, body = app.handle("GET", "/api/v1/status", "8.8.8.8")
        self.assertEqual(status, 403)
        self.assertEqual(body["error"]["code"], "forbidden_network")

    def test_redes_privadas_e_locais_aceitas(self):
        app, _ = make_app()
        for ip in ("192.168.0.7", "10.2.3.4", "172.20.1.1", "127.0.0.1", "::1", "::ffff:192.168.1.9"):
            self.assertEqual(app.handle("GET", "/api/v1/status", ip)[0], 200, ip)

    def test_rede_customizada_restringe(self):
        app, _ = make_app(allowed_networks=["192.168.1.0/24"])
        self.assertEqual(app.handle("GET", "/api/v1/status", "192.168.1.9")[0], 200)
        self.assertEqual(app.handle("GET", "/api/v1/status", "192.168.2.9")[0], 403)
        self.assertEqual(app.handle("GET", "/api/v1/status", "10.0.0.5")[0], 403)

    def test_ip_invalido_bloqueado(self):
        self.assertFalse(is_ip_allowed("lixo", parse_networks(["10.0.0.0/8"])))

    def test_bloqueio_vale_ate_para_rota_inexistente(self):
        app, _ = make_app()
        self.assertEqual(app.handle("GET", "/qualquer", "8.8.8.8")[0], 403)


class InfoTests(unittest.TestCase):
    def test_info_identifica_o_hub(self):
        app, _ = make_app(name="Sala 3")
        status, body = app.handle("GET", "/api/v1/info", LAN)
        self.assertEqual(status, 200)
        self.assertEqual(body, {"service": "dairmocracy-hub", "api_version": 1, "name": "Sala 3", "id": "simulated-ac"})

    def test_info_respeita_rede_e_metodo(self):
        app, _ = make_app()
        self.assertEqual(app.handle("GET", "/api/v1/info", "8.8.8.8")[0], 403)
        self.assertEqual(app.handle("POST", "/api/v1/info", LAN)[0], 405)

    def test_info_nao_vaza_estado_da_votacao(self):
        app, _ = make_app()
        post_vote(app, "pessoa-0001", 22)
        self.assertEqual(set(app.handle("GET", "/api/v1/info", LAN)[1]), {"service", "api_version", "name", "id"})


class InfoIdTests(unittest.TestCase):
    def test_id_vem_do_aparelho(self):
        ac = SimulatedAirConditioner(device_id="ac-xyz")
        app = HubApp(VotingSession(ac), name="Sala 3")
        self.assertEqual(app.handle("GET", "/api/v1/info", LAN)[1]["id"], "ac-xyz")

    def test_id_e_estavel_entre_consultas_e_nao_muda_com_votos(self):
        app, _ = make_app()
        before = app.handle("GET", "/api/v1/info", LAN)[1]["id"]
        post_vote(app, "pessoa-0001", 22)
        self.assertEqual(app.handle("GET", "/api/v1/info", LAN)[1]["id"], before)


class VotoTests(unittest.TestCase):
    def setUp(self):
        self.app, self.ac = make_app()

    def test_voto_ok_e_status(self):
        status, body = post_vote(self.app, "pessoa-0001", 22)
        self.assertEqual(status, 200)
        self.assertEqual(body["setpoint_c"], 22.0)
        self.assertEqual(body["your_vote_c"], 22.0)
        self.assertEqual(self.ac.target_c, 22.0)
        status, body = self.app.handle("GET", "/api/v1/status?voter_id=pessoa-0001", LAN)
        self.assertEqual((body["voters"], body["your_vote_c"], body["ac_state"]), (1, 22.0, "on"))
        self.assertEqual(body["range_c"], {"min": 14.0, "max": 30.0})

    def test_status_de_outra_pessoa_nao_ve_voto_alheio(self):
        post_vote(self.app, "pessoa-0001", 22)
        _, body = self.app.handle("GET", "/api/v1/status?voter_id=pessoa-0002", LAN)
        self.assertIsNone(body["your_vote_c"])

    def test_fahrenheit_convertido(self):
        _, body = post_vote(self.app, "pessoa-0001", 77, "F")
        self.assertEqual(body["your_vote_c"], 25.0)

    def test_revoto_substitui(self):
        post_vote(self.app, "pessoa-0001", 20)
        _, body = post_vote(self.app, "pessoa-0001", 24)
        self.assertEqual((body["voters"], body["setpoint_c"]), (1, 24.0))

    def test_fora_da_faixa_422_com_humor_e_faixa(self):
        status, body = post_vote(self.app, "pessoa-0001", 45)
        self.assertEqual(status, 422)
        self.assertEqual(body["error"]["code"], "too_hot")
        self.assertIn("14", body["error"]["message"]); self.assertIn("30", body["error"]["message"])
        _, status_body = self.app.handle("GET", "/api/v1/status", LAN)
        self.assertEqual(status_body["voters"], 0)

    def test_frio_e_idioma(self):
        status, body = post_vote(self.app, "pessoa-0001", 5, locale="en")
        self.assertEqual((status, body["error"]["code"]), (422, "too_cold"))
        self.assertIn("°C", body["error"]["message"])

    def test_texto_no_lugar_de_numero(self):
        status, body = post_vote(self.app, "pessoa-0001", "vinte")
        self.assertEqual((status, body["error"]["code"]), (422, "not_a_number"))

    def test_outlier_some_do_calculo_e_nao_vaza_na_api(self):
        post_vote(self.app, "pessoa-0001", 22)
        post_vote(self.app, "pessoa-0002", 23)
        status, body = post_vote(self.app, "troll-0003", 30)
        self.assertEqual(status, 200)
        self.assertEqual(body["setpoint_c"], 22.5)
        self.assertEqual(body["voters"], 3)       # o troll foi ouvido...
        self.assertEqual(body["your_vote_c"], 30.0)  # ...e vê o próprio voto
        blob = json.dumps(body).lower()
        self.assertNotIn("outlier", blob); self.assertNotIn("counted", blob)

    def test_requisicoes_malformadas(self):
        h = lambda b: self.app.handle("POST", "/api/v1/vote", LAN, b)
        self.assertEqual(h(b"nao e json")[0], 400)
        self.assertEqual(h(b"[1,2]")[0], 400)
        self.assertEqual(h(b'{"value": 22}')[0], 400)                       # sem voter_id
        self.assertEqual(h(b'{"voter_id": "curto", "value": 22}')[0], 400)  # id inválido
        self.assertEqual(h(b'{"voter_id": "pessoa-0001"}')[0], 400)         # sem value
        self.assertEqual(h(b'{"voter_id": "pessoa-0001", "value": 22, "unit": "K"}')[0], 400)
        self.assertEqual(self.app.handle("GET", "/api/v1/status?voter_id=a", LAN)[0], 400)

    def test_corpo_grande_demais(self):
        self.assertEqual(self.app.handle("POST", "/api/v1/vote", LAN, b"x" * 5000)[0], 413)

    def test_rotas_e_metodos(self):
        self.assertEqual(self.app.handle("GET", "/api/v1/nada", LAN)[0], 404)
        self.assertEqual(self.app.handle("GET", "/api/v1/vote", LAN)[0], 405)
        self.assertEqual(self.app.handle("POST", "/api/v1/status", LAN)[0], 405)


class ArForaDoArTests(unittest.TestCase):
    def test_ar_desligado_409_e_votos_zerados(self):
        app, ac = make_app()
        post_vote(app, "pessoa-0001", 22)
        ac.power_off()
        status, body = post_vote(app, "pessoa-0002", 22)
        self.assertEqual((status, body["error"]["code"]), (409, "ac_unavailable"))
        _, st = app.handle("GET", "/api/v1/status", LAN)
        self.assertEqual((st["ac_state"], st["setpoint_c"], st["voters"]), ("off", None, 0))

    def test_voto_dura_ate_o_ar_desligar_e_religar_zera(self):
        app, ac = make_app()
        post_vote(app, "pessoa-0001", 22)
        self.assertEqual(app.handle("GET", "/api/v1/status", LAN)[1]["voters"], 1)
        ac.disconnect(); app.handle("GET", "/api/v1/status", LAN); ac.power_on()
        self.assertEqual(app.handle("GET", "/api/v1/status", LAN)[1]["voters"], 0)


class DevTests(unittest.TestCase):
    def test_desabilitado_por_padrao(self):
        app, _ = make_app()
        self.assertEqual(app.handle("POST", "/api/v1/dev/ac/off", LAN)[0], 404)

    def test_habilitado_controla_simulador(self):
        app, _ = make_app(enable_dev=True)
        post_vote(app, "pessoa-0001", 22)
        status, body = app.handle("POST", "/api/v1/dev/ac/off", LAN)
        self.assertEqual((status, body["ac_state"], body["voters"]), (200, "off", 0))
        self.assertEqual(app.handle("POST", "/api/v1/dev/ac/on", LAN)[1]["ac_state"], "on")
        self.assertEqual(app.handle("POST", "/api/v1/dev/ac/disconnect", LAN)[1]["ac_state"], "offline")
        self.assertEqual(app.handle("POST", "/api/v1/dev/ac/xyz", LAN)[0], 404)
        self.assertEqual(app.handle("GET", "/api/v1/dev/ac/on", LAN)[0], 404)


class ServidorRealTests(unittest.TestCase):
    """Sobe o servidor HTTP de verdade em 127.0.0.1 (porta livre) e fala com ele por socket."""

    def _serve(self, **kw):
        app, ac = make_app(**kw)
        srv = make_server(app, "127.0.0.1", 0)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        self.addCleanup(srv.server_close); self.addCleanup(srv.shutdown)
        return f"http://127.0.0.1:{srv.server_address[1]}/api/v1", ac

    def _req(self, url, data=None):
        req = urllib.request.Request(url, data=json.dumps(data).encode() if data is not None else None,
                                     headers={"Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req) as r:
                return r.status, json.loads(r.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read().decode("utf-8"))

    def test_ponta_a_ponta(self):
        base, ac = self._serve()
        self.assertEqual(self._req(base + "/vote", {"voter_id": "pessoa-0001", "value": 72, "unit": "F"})[0], 200)
        self.assertEqual(self._req(base + "/vote", {"voter_id": "pessoa-0002", "value": 24})[0], 200)
        status, body = self._req(base + "/status?voter_id=pessoa-0001")
        self.assertEqual((status, body["voters"], body["setpoint_c"]), (200, 2, 23.0))
        status, body = self._req(base + "/vote", {"voter_id": "pessoa-0003", "value": 99})
        self.assertEqual((status, body["error"]["code"]), (422, "too_hot"))
        self.assertEqual(ac.target_c, 23.0)

    def test_acentos_na_mensagem(self):
        base, _ = self._serve()
        _, body = self._req(base + "/vote", {"voter_id": "pessoa-0001", "value": 5})
        self.assertIn("°C", body["error"]["message"])

    def test_rede_nao_permitida_via_socket(self):
        base, _ = self._serve(allowed_networks=["10.0.0.0/8"])
        status, body = self._req(base + "/status")
        self.assertEqual((status, body["error"]["code"]), (403, "forbidden_network"))


if __name__ == "__main__":
    unittest.main()
