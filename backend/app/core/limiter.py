"""
Instance partagée du rate limiter slowapi.
Importée dans main.py et dans chaque router pour éviter les doublons.
"""

from slowapi import Limiter
from slowapi.util import get_remote_address

# Limite basée sur l'IP du client (X-Forwarded-For pris en compte derrière un proxy)
limiter = Limiter(key_func=get_remote_address)
