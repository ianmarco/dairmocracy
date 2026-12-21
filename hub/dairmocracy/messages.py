"""MOD-05 — Mensagens amigáveis (REQ-10). Texto de apresentação, separado da regra.

A regra devolve um `Reason`; aqui ele vira uma frase bem-humorada. Cada motivo tem
várias variantes (sorteadas) para não ficar repetitivo. Só mostramos o motivo da
*recusa* (faixa 14–30 °C); descarte estatístico de outlier nunca é exibido (ADR-06).
"""
from __future__ import annotations

import random
from typing import Dict, List, Optional

from .core import Reason, VotingConfig

_CATALOG: Dict[str, Dict[Reason, List[str]]] = {
    "pt-BR": {
        Reason.TOO_COLD: [
            "Opa! Isso aí é temperatura de câmara frigorífica. Escolha um valor entre {min} e {max} °C, os pinguins agradecem.",
            "Calma, isto é um escritório, não a Antártida. Vote entre {min} e {max} °C.",
            "Brrr! Nem o Frozen votaria nisso. Tente algo entre {min} e {max} °C.",
        ],
        Reason.TOO_HOT: [
            "Isso é temperatura de forno de pizza! Vote entre {min} e {max} °C, por favor.",
            "Quer assar um bolo? Escolha um valor entre {min} e {max} °C.",
            "Nem no Saara! Um valor entre {min} e {max} °C serve para humanos comuns.",
        ],
        Reason.NOT_A_NUMBER: [
            "Isso não parece uma temperatura. Digite um número entre {min} e {max} °C.",
        ],
        Reason.AC_UNAVAILABLE: [
            "O ar-condicionado está desligado ou fora de alcance. Votar agora seria falar com a parede.",
        ],
    },
    "en": {
        Reason.TOO_COLD: [
            "Whoa, that's meat-locker territory! Pick something between {min} and {max} °C. The penguins thank you.",
            "This is an office, not Antarctica. Vote between {min} and {max} °C.",
        ],
        Reason.TOO_HOT: [
            "That's pizza-oven weather! Please vote between {min} and {max} °C.",
            "Baking a cake? Pick a value between {min} and {max} °C that regular humans can survive.",
        ],
        Reason.NOT_A_NUMBER: [
            "That doesn't look like a temperature. Enter a number between {min} and {max} °C.",
        ],
        Reason.AC_UNAVAILABLE: [
            "The air conditioner is off or unreachable. Voting now would be shouting at a wall.",
        ],
    },
}

DEFAULT_LOCALE = "pt-BR"


def friendly_message(
    reason: Reason,
    locale: str = DEFAULT_LOCALE,
    config: Optional[VotingConfig] = None,
    rng: Optional[random.Random] = None,
) -> str:
    cfg = config or VotingConfig()
    pool = _CATALOG.get(locale, _CATALOG[DEFAULT_LOCALE])[reason]
    template = (rng or random).choice(pool)
    return template.format(min=f"{cfg.min_c:g}", max=f"{cfg.max_c:g}")


def supported_locales() -> List[str]:
    return list(_CATALOG)
