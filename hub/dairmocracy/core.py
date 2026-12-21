"""MOD-01 — Motor de votação (lógica pura, sem rede e sem I/O).

Regras (ver REQ-02..REQ-06 e ADR-03/04 em PROJECT.md):
- Voto em °C ou °F; °F é convertido para °C na entrada. Internamente só existe °C.
- Voto fora de 14–30 °C é REJEITADO (a pessoa precisa votar de novo).
- A partir de 3 votos válidos, remove-se outlier: |voto - mediana| > tolerância.
- Resultado = média dos votos restantes, arredondada ao passo do aparelho.
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field
from enum import Enum
from statistics import mean, median
from typing import Dict, Optional


class Unit(str, Enum):
    CELSIUS = "C"
    FAHRENHEIT = "F"


class Reason(str, Enum):
    """Códigos de recusa de voto. A UI traduz cada código em mensagem (ver messages.py)."""
    NOT_A_NUMBER = "not_a_number"
    TOO_COLD = "too_cold"
    TOO_HOT = "too_hot"
    AC_UNAVAILABLE = "ac_unavailable"


class InvalidVoteError(ValueError):
    """Voto recusado: a pessoa deve votar novamente. `reason` identifica o motivo."""

    def __init__(self, reason: Reason, message: str = "") -> None:
        super().__init__(message or reason.value)
        self.reason = reason


@dataclass(frozen=True)
class VotingConfig:
    min_c: float = 14.0               # REQ-04
    max_c: float = 30.0               # REQ-04
    min_votes_for_outlier: int = 3    # REQ-05
    outlier_tolerance_c: float = 4.0  # ADR-03 (configurável)
    round_step_c: float = 0.5         # ADR-04 (passo do aparelho)


@dataclass(frozen=True)
class VoteResult:
    setpoint_c: float                 # valor final a enviar ao ar
    mean_c: float                     # média antes do arredondamento
    total_votes: int
    counted_votes: int
    outliers: Dict[str, float] = field(default_factory=dict)  # voter_id -> °C


def to_celsius(value: float, unit: Unit) -> float:
    """Converte para °C e arredonda a 1 casa (evita ruído de ponto flutuante)."""
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise InvalidVoteError(Reason.NOT_A_NUMBER, "Vote must be a number.")
    if not math.isfinite(value):
        raise InvalidVoteError(Reason.NOT_A_NUMBER, "Vote must be a finite number.")
    unit = Unit(unit)
    celsius = value if unit is Unit.CELSIUS else (value - 32.0) * 5.0 / 9.0
    return round(float(celsius), 1)


def _round_to_step(value: float, step: float) -> float:
    return math.floor(value / step + 0.5) * step


class VotingRound:
    """Uma rodada de votação. Cada eleitor tem no máximo 1 voto (re-voto substitui)."""

    def __init__(self, config: Optional[VotingConfig] = None) -> None:
        self.config = config or VotingConfig()
        self._votes: Dict[str, float] = {}  # voter_id -> °C

    def cast(self, voter_id: str, value: float, unit: Unit = Unit.CELSIUS) -> float:
        """Registra o voto. Retorna o valor em °C. Lança InvalidVoteError se fora da faixa."""
        celsius = to_celsius(value, unit)
        c = self.config
        if celsius < c.min_c:
            raise InvalidVoteError(Reason.TOO_COLD, f"{celsius:g} C is below {c.min_c:g} C.")
        if celsius > c.max_c:
            raise InvalidVoteError(Reason.TOO_HOT, f"{celsius:g} C is above {c.max_c:g} C.")
        self._votes[voter_id] = celsius
        return celsius

    def reset(self) -> None:
        """Zera todos os votos (usado quando o ar desliga/perde conexão — REQ-09)."""
        self._votes.clear()

    def withdraw(self, voter_id: str) -> None:
        self._votes.pop(voter_id, None)

    @property
    def votes(self) -> Dict[str, float]:
        return dict(self._votes)

    def result(self) -> Optional[VoteResult]:
        if not self._votes:
            return None
        c = self.config
        outliers: Dict[str, float] = {}
        kept = dict(self._votes)

        if len(kept) >= c.min_votes_for_outlier:
            med = median(kept.values())
            outliers = {v: t for v, t in kept.items() if abs(t - med) > c.outlier_tolerance_c}
            kept = {v: t for v, t in kept.items() if v not in outliers}

        avg = mean(kept.values())
        return VoteResult(
            setpoint_c=_round_to_step(avg, c.round_step_c),
            mean_c=avg,
            total_votes=len(self._votes),
            counted_votes=len(kept),
            outliers=outliers,
        )
