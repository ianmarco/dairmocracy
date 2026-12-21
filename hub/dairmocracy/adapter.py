"""MOD-04 — Adaptador do ar-condicionado (genérico).

O resto do sistema só conhece `AirConditionerAdapter`. Para suportar um modelo real
no futuro, basta implementar esta interface (ADR-07). Enquanto isso, o
`SimulatedAirConditioner` permite rodar e demonstrar o app sem aparelho.
"""
from __future__ import annotations

from abc import ABC, abstractmethod
from enum import Enum
from typing import List, Optional


class AcState(str, Enum):
    ON = "on"
    OFF = "off"
    OFFLINE = "offline"   # sem conexão com o hub


class AirConditionerAdapter(ABC):
    @property
    @abstractmethod
    def device_id(self) -> str:
        """Identificador ESTÁVEL do aparelho (num ar real: serial, MAC ou id do fabricante)."""

    @abstractmethod
    def get_state(self) -> AcState: ...

    @abstractmethod
    def set_temperature(self, celsius: float) -> None: ...


class SimulatedAirConditioner(AirConditionerAdapter):
    """Ar de mentira: guarda estado e histórico de comandos. Útil para demo e testes."""

    def __init__(self, state: AcState = AcState.ON, device_id: str = "simulated-ac") -> None:
        self._state = state
        self._device_id = device_id
        self.target_c: Optional[float] = None
        self.commands: List[float] = []   # histórico de setpoints recebidos

    @property
    def device_id(self) -> str:
        return self._device_id

    def get_state(self) -> AcState:
        return self._state

    def set_temperature(self, celsius: float) -> None:
        if self._state is not AcState.ON:
            raise RuntimeError("Cannot set temperature while the AC is not ON.")
        self.target_c = celsius
        self.commands.append(celsius)

    # --- controles da simulação (não fazem parte da interface real) ---
    def power_on(self) -> None:
        self._state = AcState.ON

    def power_off(self) -> None:
        self._state = AcState.OFF
        self.target_c = None

    def disconnect(self) -> None:
        self._state = AcState.OFFLINE
        self.target_c = None
