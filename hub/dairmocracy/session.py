"""MOD-06 — Sessão de votação contínua (REQ-09).

Liga o motor de votação (MOD-01) ao ar (MOD-04):
- votação contínua enquanto o ar estiver LIGADO;
- se o ar desligar ou perder a conexão, todos os votos são zerados (ADR-08);
- a cada voto aceito, o novo setpoint é enviado ao ar se mudou.
"""
from __future__ import annotations

from typing import Optional

from .adapter import AcState, AirConditionerAdapter
from .core import InvalidVoteError, Reason, Unit, VoteResult, VotingConfig, VotingRound


class VotingSession:
    def __init__(self, adapter: AirConditionerAdapter, config: Optional[VotingConfig] = None) -> None:
        self.adapter = adapter
        self.config = config or VotingConfig()
        self._round = VotingRound(self.config)
        self._last_sent_c: Optional[float] = None

    def refresh(self) -> AcState:
        """Consulta o ar e zera a votação se ele não estiver ligado.
        O hub deve chamá-lo periodicamente (polling) e a cada requisição."""
        state = self.adapter.get_state()
        if state is not AcState.ON:
            self._round.reset()
            self._last_sent_c = None
        return state

    def cast(self, voter_id: str, value: float, unit: Unit = Unit.CELSIUS) -> VoteResult:
        if self.refresh() is not AcState.ON:
            raise InvalidVoteError(Reason.AC_UNAVAILABLE, "AC is not ON.")
        self._round.cast(voter_id, value, unit)
        result = self._round.result()
        if result.setpoint_c != self._last_sent_c:
            self.adapter.set_temperature(result.setpoint_c)
            self._last_sent_c = result.setpoint_c
        return result

    def result(self) -> Optional[VoteResult]:
        self.refresh()
        return self._round.result()

    def vote_of(self, voter_id: str) -> Optional[float]:
        """Voto atual (°C) de um eleitor, ou None. Não passa pelo filtro de outlier."""
        self.refresh()
        return self._round.votes.get(voter_id)
