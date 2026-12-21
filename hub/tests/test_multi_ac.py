"""Vários ares-condicionados simulados no mesmo Wi-Fi (--acs N): nomes, ids e votações independentes."""
import json
import threading
import unittest
import urllib.request

from dairmocracy.hub import build_hubs, main, make_server, slugify

LAN = "192.168.1.50"


def vote(app, voter, value):
    body = json.dumps({"voter_id": voter, "value": value}).encode()
    return app.handle("POST", "/api/v1/vote", LAN, body)


class SlugTests(unittest.TestCase):
    def test_ids_simples(self):
        self.assertEqual(slugify("ArCondicionado_1"), "arcondicionado-1")
        self.assertEqual(slugify("Escritório 3º andar"), "escritorio-3o-andar")
        self.assertEqual(slugify("  --  "), "ar-condicionado")


class BuildHubsTests(unittest.TestCase):
    def test_um_aparelho_usa_o_nome_padrao(self):
        (spec,) = build_hubs(1, None, 8080)
        self.assertEqual((spec.name, spec.port, spec.device_id), ("ArCondicionado_1", 8080, "arcondicionado-1"))

    def test_um_aparelho_com_nome_proprio(self):
        (spec,) = build_hubs(1, "Escritório", 8080)
        self.assertEqual((spec.name, spec.device_id), ("Escritório", "escritorio"))

    def test_varios_aparelhos_com_portas_seguidas_e_ids_unicos(self):
        specs = build_hubs(3, None, 9000)
        self.assertEqual([s.name for s in specs], ["ArCondicionado_1", "ArCondicionado_2", "ArCondicionado_3"])
        self.assertEqual([s.port for s in specs], [9000, 9001, 9002])
        self.assertEqual(len({s.device_id for s in specs}), 3)

    def test_prefixo_proprio(self):
        self.assertEqual([s.name for s in build_hubs(2, "Sala", 9000)], ["Sala_1", "Sala_2"])

    def test_cada_aparelho_tem_votacao_e_ar_proprios(self):
        a, b = build_hubs(2, None, 9000)
        self.assertEqual(vote(a.app, "pessoa-0001", 22)[0], 200)
        self.assertEqual(a.app.session.adapter.target_c, 22.0)
        _, status_b = b.app.handle("GET", "/api/v1/status", LAN)
        self.assertEqual((status_b["voters"], status_b["setpoint_c"]), (0, None))
        self.assertIsNone(b.app.session.adapter.target_c)

    def test_info_de_cada_um_traz_o_proprio_nome_e_id(self):
        a, b = build_hubs(2, None, 9000)
        info_a = a.app.handle("GET", "/api/v1/info", LAN)[1]
        info_b = b.app.handle("GET", "/api/v1/info", LAN)[1]
        self.assertEqual((info_a["name"], info_a["id"]), ("ArCondicionado_1", "arcondicionado-1"))
        self.assertEqual((info_b["name"], info_b["id"]), ("ArCondicionado_2", "arcondicionado-2"))

    def test_quantidade_invalida_e_recusada(self):
        with self.assertRaises(SystemExit):
            main(["--acs", "0"])


class ServidoresReaisTests(unittest.TestCase):
    def test_dois_servidores_respondem_cada_um_com_o_seu_id(self):
        specs = build_hubs(2, None, 0, enable_dev=True)
        servers = [make_server(spec.app, "127.0.0.1", 0) for spec in specs]
        for server in servers:
            threading.Thread(target=server.serve_forever, daemon=True).start()
            self.addCleanup(server.server_close)
            self.addCleanup(server.shutdown)
        ids = []
        for server in servers:
            url = f"http://127.0.0.1:{server.server_address[1]}/api/v1/info"
            with urllib.request.urlopen(url) as r:
                ids.append(json.loads(r.read().decode())["id"])
        self.assertEqual(ids, ["arcondicionado-1", "arcondicionado-2"])


if __name__ == "__main__":
    unittest.main()
