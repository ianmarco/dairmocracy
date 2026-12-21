import json
import socket
import threading
import unittest
import urllib.request

from dairmocracy.discovery import (SERVICE_TYPE, Advertiser, build_service_info,
                               resolve_advertise_ip, sanitize_name)

try:
    import zeroconf  # noqa: F401
    HAS_ZC = True
except ImportError:
    HAS_ZC = False


class FakeZeroconf:
    def __init__(self):
        self.registered, self.unregistered, self.closed = [], [], False

    def register_service(self, info, **kwargs):
        self.registered.append(info)
        self.kwargs = kwargs
    def unregister_service(self, info): self.unregistered.append(info)
    def close(self): self.closed = True


class NomeTests(unittest.TestCase):
    def test_sanitiza(self):
        self.assertEqual(sanitize_name("Sala 3 - Térreo"), "Sala 3 - Térreo")
        self.assertEqual(sanitize_name("a.b/c\\d"), "abcd")
        self.assertEqual(sanitize_name("...."), "ArCondicionado")
        self.assertLessEqual(len(sanitize_name("x" * 200).encode()), 63)


class IpTests(unittest.TestCase):
    def test_localhost_nao_anuncia(self):
        for h in ("127.0.0.1", "localhost", "::1"):
            self.assertIsNone(resolve_advertise_ip(h))

    def test_ip_especifico_e_override(self):
        self.assertEqual(resolve_advertise_ip("192.168.1.20"), "192.168.1.20")
        self.assertEqual(resolve_advertise_ip("0.0.0.0", "10.0.0.9"), "10.0.0.9")
        self.assertEqual(resolve_advertise_ip("127.0.0.1", "10.0.0.9"), "10.0.0.9")


@unittest.skipUnless(HAS_ZC, "zeroconf não instalado")
class AnuncioTests(unittest.TestCase):
    def test_service_info_segue_o_contrato(self):
        info = build_service_info("Sala 3", 8080, "192.168.1.20", "/api/v1", 1)
        self.assertEqual(info.type, SERVICE_TYPE)
        self.assertEqual(info.name, f"Sala 3.{SERVICE_TYPE}")
        self.assertEqual(info.port, 8080)
        self.assertEqual(info.addresses, [socket.inet_aton("192.168.1.20")])
        self.assertEqual(info.properties, {b"v": b"1", b"path": b"/api/v1", b"name": b"Sala 3"})

    def test_ciclo_de_vida_registra_e_desregistra(self):
        fake = FakeZeroconf()
        adv = Advertiser("Sala 3", 8080, "192.168.1.20", zeroconf_factory=lambda: fake)
        self.assertTrue(adv.start()); self.assertTrue(adv.active)
        self.assertEqual(len(fake.registered), 1)
        adv.stop()
        self.assertEqual(fake.unregistered, fake.registered)
        self.assertTrue(fake.closed); self.assertFalse(adv.active)
        adv.stop()  # idempotente

    def test_falha_de_rede_nao_derruba_o_hub(self):
        def boom(): raise OSError("sem rede")
        adv = Advertiser("x", 1, "10.0.0.1", zeroconf_factory=boom)
        self.assertFalse(adv.start()); self.assertFalse(adv.active)


@unittest.skipUnless(HAS_ZC, "zeroconf não instalado")
class IdDoAparelhoTests(unittest.TestCase):
    def test_id_vai_no_anuncio(self):
        info = build_service_info("ArCondicionado_1", 8080, "192.168.1.20", "/api/v1", 1, device_id="arcondicionado-1")
        self.assertEqual(info.properties[b"id"], b"arcondicionado-1")
        self.assertEqual(info.properties[b"name"], b"ArCondicionado_1")

    def test_sem_id_nao_cria_a_chave(self):
        info = build_service_info("x", 8080, "192.168.1.20", "/api/v1", 1)
        self.assertNotIn(b"id", info.properties)

    def test_anunciante_repassa_o_id_e_aceita_nome_repetido(self):
        fake = FakeZeroconf()
        adv = Advertiser("ArCondicionado_2", 8081, "192.168.1.20", device_id="arcondicionado-2", zeroconf_factory=lambda: fake)
        self.assertTrue(adv.start())
        self.assertEqual(fake.registered[0].properties[b"id"], b"arcondicionado-2")
        self.assertTrue(fake.kwargs["allow_name_change"])  # nome repetido na rede vira "Nome (2)"

    def test_qualquer_falha_no_registro_nao_derruba_o_hub(self):
        class Boom(FakeZeroconf):
            def register_service(self, info, **kwargs):
                raise RuntimeError("NonUniqueNameException")

        self.assertFalse(Advertiser("x", 1, "10.0.0.1", zeroconf_factory=Boom).start())


class SemZeroconfTests(unittest.TestCase):
    def test_start_devolve_false_se_biblioteca_ausente(self):
        import builtins
        real = builtins.__import__

        def fake_import(name, *a, **k):
            if name.startswith("zeroconf"):
                raise ImportError(name)
            return real(name, *a, **k)

        builtins.__import__ = fake_import
        try:
            self.assertFalse(Advertiser("x", 1, "10.0.0.1").start())
        finally:
            builtins.__import__ = real


@unittest.skipUnless(HAS_ZC, "zeroconf não instalado")
class PontaAPontaTests(unittest.TestCase):
    """Um 'app' de mentira acha o hub pela rede (loopback) e confirma via /info."""

    def test_app_descobre_hub_e_valida(self):
        from zeroconf import ServiceBrowser, Zeroconf
        from dairmocracy.adapter import SimulatedAirConditioner
        from dairmocracy.hub import HubApp, make_server
        from dairmocracy.session import VotingSession

        try:
            zc_hub = Zeroconf(interfaces=["127.0.0.1"])
            zc_app = Zeroconf(interfaces=["127.0.0.1"])
        except Exception as exc:  # ambiente sem multicast
            self.skipTest(f"multicast indisponível: {exc}")
        self.addCleanup(zc_app.close)

        app = HubApp(VotingSession(SimulatedAirConditioner()), name="Sala 3")
        srv = make_server(app, "127.0.0.1", 0)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        self.addCleanup(srv.server_close); self.addCleanup(srv.shutdown)
        port = srv.server_address[1]

        adv = Advertiser("Sala 3", port, "127.0.0.1", zeroconf_factory=lambda: zc_hub)
        self.assertTrue(adv.start()); self.addCleanup(adv.stop)

        found, got = threading.Event(), {}

        class Listener:
            def add_service(self, zc, type_, name):
                i = zc.get_service_info(type_, name, timeout=3000)
                if i:
                    got["host"] = socket.inet_ntoa(i.addresses[0]); got["port"] = i.port
                    got["path"] = i.properties[b"path"].decode(); found.set()
            def update_service(self, *a): pass
            def remove_service(self, *a): pass

        ServiceBrowser(zc_app, SERVICE_TYPE, Listener())
        self.assertTrue(found.wait(8), "o app não encontrou o hub")

        with urllib.request.urlopen(f"http://{got['host']}:{got['port']}{got['path']}/info") as r:
            info = json.loads(r.read().decode())
        self.assertEqual(info["service"], "dairmocracy-hub")
        self.assertEqual(info["name"], "Sala 3")


if __name__ == "__main__":
    unittest.main()
