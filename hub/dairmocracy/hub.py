"""MOD-02 — Hub local: API HTTP/JSON consumida pelo app móvel (só biblioteca padrão).

Contrato completo em PROJECT.md (DAT-01). Regras principais:
- REQ-01 / ADR-01: só atende IPs de redes permitidas (por padrão, redes privadas/locais).
  O cabeçalho X-Forwarded-For é IGNORADO de propósito (poderia ser forjado).
- ADR-06: a API nunca revela outliers (nem lista, nem contagem de votos descartados).
- Toda temperatura trafega e é exibida em °C.
"""
from __future__ import annotations

import argparse
import unicodedata
from dataclasses import dataclass
import ipaddress
import json
import re
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any, Dict, Iterable, List, Optional, Tuple
from urllib.parse import parse_qs, urlsplit

from .adapter import AcState, SimulatedAirConditioner
from .core import InvalidVoteError, Reason, Unit, VotingConfig
from .messages import DEFAULT_LOCALE, friendly_message
from .session import VotingSession

API = "/api/v1"
API_VERSION = 1
SERVICE_ID = "dairmocracy-hub"
DEFAULT_NAME = "ArCondicionado_1"
VOTER_ID_RE = re.compile(r"^[A-Za-z0-9_-]{8,64}$")
DEFAULT_NETWORKS = (
    "127.0.0.0/8", "::1/128",
    "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "169.254.0.0/16",
    "fe80::/10", "fc00::/7",
)
Response = Tuple[int, Dict[str, Any]]


def parse_networks(specs: Iterable[str]) -> List[Any]:
    return [ipaddress.ip_network(s, strict=False) for s in specs]


def is_ip_allowed(ip_str: str, networks: List[Any]) -> bool:
    try:
        ip = ipaddress.ip_address(ip_str.split("%")[0])  # remove zone id de IPv6
    except ValueError:
        return False
    if ip.version == 6 and ip.ipv4_mapped is not None:
        ip = ip.ipv4_mapped
    return any(ip.version == n.version and ip in n for n in networks)


def _error(status: int, code: str, message: str) -> Response:
    return status, {"error": {"code": code, "message": message}}


class HubApp:
    """Núcleo da API, sem sockets: `handle()` recebe e devolve dados simples (fácil de testar)."""

    def __init__(
        self,
        session: VotingSession,
        allowed_networks: Optional[Iterable[str]] = None,
        enable_dev: bool = False,
        max_body: int = 4096,
        name: str = DEFAULT_NAME,
    ) -> None:
        self.session = session
        self.name = name
        self.networks = parse_networks(allowed_networks or DEFAULT_NETWORKS)
        self.enable_dev = enable_dev
        self.max_body = max_body
        self._lock = threading.RLock()

    # ------------------------------------------------------------------ roteamento
    def handle(self, method: str, target: str, client_ip: str, body: bytes = b"") -> Response:
        if not is_ip_allowed(client_ip, self.networks):
            return _error(403, "forbidden_network", "This device is not on the air conditioner's network.")
        if len(body) > self.max_body:
            return _error(413, "payload_too_large", "Request body too large.")

        url = urlsplit(target)
        path, query = url.path.rstrip("/") or "/", parse_qs(url.query)
        method = method.upper()

        with self._lock:
            if path == f"{API}/info":
                return self._info() if method == "GET" else _error(405, "method_not_allowed", "Use GET.")
            if path == f"{API}/status":
                return self._status(query) if method == "GET" else _error(405, "method_not_allowed", "Use GET.")
            if path == f"{API}/vote":
                return self._vote(body) if method == "POST" else _error(405, "method_not_allowed", "Use POST.")
            if path.startswith(f"{API}/dev/ac/") and self.enable_dev:
                return self._dev(method, path.rsplit("/", 1)[1])
        return _error(404, "not_found", "Unknown route.")

    # ------------------------------------------------------------------ rotas
    def _snapshot(self, voter_id: Optional[str]) -> Dict[str, Any]:
        state = self.session.refresh()
        result = self.session.result()
        cfg = self.session.config
        return {
            "ac_state": state.value,
            "setpoint_c": result.setpoint_c if result else None,
            "voters": result.total_votes if result else 0,   # sem contagem de descartados (ADR-06)
            "range_c": {"min": cfg.min_c, "max": cfg.max_c},
            "your_vote_c": self.session.vote_of(voter_id) if voter_id else None,
        }

    def _info(self) -> Response:
        """Identifica o hub (usada pelo app para validar um endereço, achado ou digitado)."""
        return 200, {
            "service": SERVICE_ID,
            "api_version": API_VERSION,
            "name": self.name,
            "id": self.session.adapter.device_id,
        }

    def _status(self, query: Dict[str, List[str]]) -> Response:
        voter_id = (query.get("voter_id") or [None])[0]
        if voter_id is not None and not VOTER_ID_RE.match(voter_id):
            return _error(400, "bad_request", "Invalid voter_id.")
        return 200, self._snapshot(voter_id)

    def _vote(self, body: bytes) -> Response:
        try:
            data = json.loads(body.decode("utf-8") or "null")
        except (UnicodeDecodeError, json.JSONDecodeError):
            return _error(400, "bad_request", "Body must be valid JSON.")
        if not isinstance(data, dict):
            return _error(400, "bad_request", "Body must be a JSON object.")

        voter_id = data.get("voter_id")
        if not isinstance(voter_id, str) or not VOTER_ID_RE.match(voter_id):
            return _error(400, "bad_request", "voter_id must be 8-64 chars: letters, digits, '-' or '_'.")
        if "value" not in data:
            return _error(400, "bad_request", "Missing 'value'.")
        try:
            unit = Unit(data.get("unit", "C"))
        except ValueError:
            return _error(400, "bad_request", "unit must be 'C' or 'F'.")
        locale = data.get("locale") if isinstance(data.get("locale"), str) else DEFAULT_LOCALE

        try:
            self.session.cast(voter_id, data["value"], unit)
        except InvalidVoteError as exc:
            status = 409 if exc.reason is Reason.AC_UNAVAILABLE else 422
            return _error(status, exc.reason.value, friendly_message(exc.reason, locale, self.session.config))
        return 200, self._snapshot(voter_id)

    def _dev(self, method: str, action: str) -> Response:
        ac = self.session.adapter
        if method != "POST" or not isinstance(ac, SimulatedAirConditioner):
            return _error(404, "not_found", "Unknown route.")
        actions = {"on": ac.power_on, "off": ac.power_off, "disconnect": ac.disconnect}
        if action not in actions:
            return _error(404, "not_found", "Unknown route.")
        actions[action]()
        return 200, self._snapshot(None)


# ---------------------------------------------------------------------- servidor HTTP
def make_server(app: HubApp, host: str = "0.0.0.0", port: int = 8080) -> ThreadingHTTPServer:
    class Handler(BaseHTTPRequestHandler):
        def _respond(self, method: str) -> None:
            length = int(self.headers.get("Content-Length") or 0)
            body = self.rfile.read(min(length, app.max_body + 1)) if length else b""
            status, payload = app.handle(method, self.path, self.client_address[0], body)
            raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def do_GET(self) -> None: self._respond("GET")
        def do_POST(self) -> None: self._respond("POST")
        def do_PUT(self) -> None: self._respond("PUT")
        def do_DELETE(self) -> None: self._respond("DELETE")

        def log_message(self, *args: Any) -> None:  # silencioso; evita logar IPs/IDs
            pass

    return ThreadingHTTPServer((host, port), Handler)


def start_poller(session: VotingSession, interval_s: float = 2.0, lock: Optional[threading.RLock] = None):
    """Consulta o ar periodicamente para zerar os votos mesmo sem requisições (REQ-09)."""
    stop = threading.Event()

    def loop() -> None:
        while not stop.wait(interval_s):
            if lock:
                with lock:
                    session.refresh()
            else:
                session.refresh()

    thread = threading.Thread(target=loop, daemon=True, name="ac-poller")
    thread.start()
    return thread, stop


def slugify(text: str) -> str:
    """Texto -> id simples (sem acento, minúsculas, hífens). "ArCondicionado_1" -> "arcondicionado-1"."""
    ascii_text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode("ascii")
    return re.sub(r"[^a-z0-9]+", "-", ascii_text.lower()).strip("-") or "ar-condicionado"


@dataclass(frozen=True)
class HubSpec:
    name: str
    port: int
    device_id: str
    app: "HubApp"


def build_hubs(
    count: int,
    name: Optional[str],
    base_port: int,
    allowed_networks: Optional[Iterable[str]] = None,
    enable_dev: bool = False,
) -> List[HubSpec]:
    """Monta `count` ares simulados, cada um com nome, id, porta e votação PRÓPRIOS.

    Um aparelho: usa `name` (padrão "ArCondicionado_1"). Vários: "ArCondicionado_1".."_N"
    (ou "<name>_1".."_N"), em portas consecutivas a partir de `base_port`.
    """
    specs: List[HubSpec] = []
    for i in range(1, count + 1):
        hub_name = (name or DEFAULT_NAME) if count == 1 else f"{name or 'ArCondicionado'}_{i}"
        device_id = slugify(hub_name)
        session = VotingSession(SimulatedAirConditioner(AcState.ON, device_id=device_id), VotingConfig())
        app = HubApp(session, allowed_networks=allowed_networks, enable_dev=enable_dev, name=hub_name)
        specs.append(HubSpec(hub_name, base_port + i - 1, device_id, app))
    return specs


def main(argv: Optional[List[str]] = None) -> None:
    ap = argparse.ArgumentParser(prog="python -m dairmocracy", description="dAIRmocracy — hub de votação do ar-condicionado")
    ap.add_argument("--host", default="0.0.0.0")
    ap.add_argument("--port", type=int, default=8080, help="porta (com --acs N, usa N portas seguidas a partir desta)")
    ap.add_argument("--ac", choices=["simulated"], default="simulated", help="tipo de ar (por ora só simulado)")
    ap.add_argument("--acs", type=int, default=1, metavar="N",
                    help="simula N ares-condicionados no mesmo Wi-Fi: ArCondicionado_1..N, um por porta")
    ap.add_argument("--allow", action="append", metavar="CIDR",
                    help="rede permitida (repita para várias). Padrão: redes privadas/locais")
    ap.add_argument("--dev", action="store_true", help="habilita /dev/ac/{on,off,disconnect} no simulador")
    ap.add_argument("--poll", type=float, default=2.0, help="intervalo (s) de consulta ao ar")
    ap.add_argument("--name", default=None, help="nome do ar-condicionado mostrado no app (padrão: ArCondicionado_1)")
    ap.add_argument("--no-discovery", action="store_true", help="não anunciar na rede (mDNS/Bonjour)")
    ap.add_argument("--advertise-ip", metavar="IP", help="IP a anunciar (padrão: detectado automaticamente)")
    args = ap.parse_args(argv)
    if args.acs < 1:
        ap.error("--acs precisa ser 1 ou mais")

    specs = build_hubs(args.acs, args.name, args.port, args.allow, args.dev)
    servers = []
    advertisers = []
    address = None
    if not args.no_discovery:
        from .discovery import resolve_advertise_ip
        address = resolve_advertise_ip(args.host, args.advertise_ip)
        if address is None:
            print("Descoberta automática desativada: o hub escuta só em localhost. Use --host 0.0.0.0.")

    for spec in specs:
        start_poller(spec.app.session, args.poll, spec.app._lock)
        servers.append(make_server(spec.app, args.host, spec.port))
        if address is not None:
            from .discovery import Advertiser
            advertiser = Advertiser(spec.name, spec.port, address, API, API_VERSION, device_id=spec.device_id)
            if advertiser.start():
                advertisers.append(advertiser)
                print(f"Descoberta automática ativa: '{spec.name}' (id {spec.device_id}) em {address}:{spec.port}")
            else:
                print(f"Descoberta automática indisponível para '{spec.name}' "
                      "(instale com: pip install zeroconf). O app ainda funciona digitando o IP.")
        print(f"Hub '{spec.name}' no ar em http://{args.host}:{spec.port}{API}/status "
              f"(ar simulado{', modo dev' if args.dev else ''})")

    for server in servers[:-1]:
        threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        servers[-1].serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        for advertiser in advertisers:
            advertiser.stop()
        for server in servers:
            server.server_close()
