"""MOD-07 — Descoberta automática do hub na rede (mDNS / DNS-SD, a.k.a. Bonjour).

O hub ANUNCIA o serviço `_dairmocracy._tcp.local.`; o app PROCURA por ele e não precisa
que o usuário digite IP (ADR-14). Contrato em PROJECT.md (DAT-02).

`zeroconf` é dependência OPCIONAL: sem ela o hub funciona normalmente e o app usa
o endereço digitado como alternativa (ADR-15). Importações são feitas só quando necessárias.
"""
from __future__ import annotations

import re
import socket
from typing import Any, Callable, Optional

SERVICE_TYPE = "_dairmocracy._tcp.local."
_LOCAL_HOSTS = {"127.0.0.1", "localhost", "::1"}


def sanitize_name(name: str, fallback: str = "ArCondicionado") -> str:
    """Nome de instância seguro para DNS-SD (sem pontos, até 63 bytes)."""
    cleaned = re.sub(r"[^\w \-]", "", name, flags=re.UNICODE).strip()
    cleaned = cleaned.encode("utf-8")[:63].decode("utf-8", "ignore").strip()
    return cleaned or fallback


def detect_local_ip() -> Optional[str]:
    """IP desta máquina na rede local. Não envia nenhum pacote (só consulta a tabela de rotas)."""
    for target in ("8.8.8.8", "10.255.255.255", "192.168.255.255"):
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            sock.connect((target, 9))
            ip = sock.getsockname()[0]
            if ip and not ip.startswith("127."):
                return ip
        except OSError:
            continue
        finally:
            sock.close()
    return None


def resolve_advertise_ip(host: str, override: Optional[str] = None) -> Optional[str]:
    """Qual IP anunciar. None = não anunciar (hub escutando só em localhost ou IP não detectado)."""
    if override:
        return override
    if host in _LOCAL_HOSTS:
        return None
    if host not in ("0.0.0.0", "", "::"):
        return host            # o hub escuta num IP específico
    return detect_local_ip()


def build_service_info(
    name: str,
    port: int,
    address: str,
    api_path: str,
    api_version: int,
    device_id: Optional[str] = None,
) -> Any:
    from zeroconf import ServiceInfo
    instance = sanitize_name(name)
    host = re.sub(r"[^A-Za-z0-9\-]", "-", socket.gethostname().split(".")[0]) or "dairmocracy-hub"
    properties = {"v": str(api_version), "path": api_path, "name": instance}
    if device_id:
        properties["id"] = device_id  # id estável do aparelho (o app o usa para lembrar qual ar foi escolhido)
    return ServiceInfo(
        SERVICE_TYPE,
        f"{instance}.{SERVICE_TYPE}",
        port=port,
        addresses=[socket.inet_aton(address)],
        properties=properties,
        server=f"{host}.local.",
    )


class Advertiser:
    """Anuncia o hub na rede enquanto estiver ativo."""

    def __init__(
        self,
        name: str,
        port: int,
        address: str,
        api_path: str = "/api/v1",
        api_version: int = 1,
        zeroconf_factory: Optional[Callable[[], Any]] = None,
        device_id: Optional[str] = None,
    ) -> None:
        self._args = (name, port, address, api_path, api_version, device_id)
        self._factory = zeroconf_factory
        self._zc: Any = None
        self._info: Any = None

    @property
    def active(self) -> bool:
        return self._zc is not None

    def start(self) -> bool:
        """Retorna False (sem lançar erro) se `zeroconf` não está instalado ou a rede recusa."""
        try:
            factory = self._factory
            if factory is None:
                from zeroconf import Zeroconf
                factory = Zeroconf
            info = build_service_info(*self._args)
            zc = factory()
            # allow_name_change: se outro aparelho na rede já usa o nome, vira "Nome (2)" em vez de falhar.
            zc.register_service(info, allow_name_change=True)
        except ImportError:
            return False
        except Exception:  # rede recusou, nome em conflito etc.: o hub segue sem anúncio
            return False
        self._zc, self._info = zc, info
        return True

    def stop(self) -> None:
        if self._zc is None:
            return
        try:
            self._zc.unregister_service(self._info)   # avisa a rede que saiu ("goodbye")
        finally:
            self._zc.close()
            self._zc = self._info = None
