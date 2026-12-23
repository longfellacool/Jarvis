"""Everyday spoken requests that need no model: sites by name or address, a
new tab, the weather, and polite or Spanish ways to say "open".

Runs before the instant grammar (instant.py) and only ever answers with
something to open: an https address or an app name. Requests with more than
one part ("go to walmart.com and find a TV") return None and go to the model.
"""

from __future__ import annotations

import re
import unicodedata
from urllib.parse import quote_plus

from .open_links import instant_link

# Names people say for a site. Left out on purpose: names that are also common
# Mac apps (Messages, Maps, Spotify, Discord), which open as apps.
SITES = {
    "amazon": "amazon.com", "best buy": "bestbuy.com", "bestbuy": "bestbuy.com", "costco": "costco.com",
    "craigslist": "craigslist.org", "ebay": "ebay.com", "espn": "espn.com", "etsy": "etsy.com",
    "facebook": "facebook.com", "github": "github.com", "gmail": "mail.google.com", "google": "google.com",
    "google drive": "drive.google.com", "google maps": "maps.google.com", "home depot": "homedepot.com",
    "hulu": "hulu.com", "instagram": "instagram.com", "linkedin": "linkedin.com", "netflix": "netflix.com",
    "pinterest": "pinterest.com", "reddit": "reddit.com", "target": "target.com", "tiktok": "tiktok.com",
    "twitch": "twitch.tv", "twitter": "x.com", "walmart": "walmart.com", "wikipedia": "wikipedia.org",
    "yahoo": "yahoo.com", "youtube": "youtube.com",
}  # fmt: skip
# Spanish names of the Mac's own apps -> the app's file name.
APPS_ES = {
    "calculadora": "Calculator", "calendario": "Calendar", "notas": "Notes", "correo": "Mail", "mensajes": "Messages",
    "fotos": "Photos", "musica": "Music", "mapas": "Maps", "ajustes": "System Settings", "clima": "Weather",
    "recordatorios": "Reminders", "descargas": "Downloads", "documentos": "Documents", "escritorio": "Desktop",
}  # fmt: skip
NEW_TAB_PAGE = "https://www.google.com"

_LEAD = re.compile(
    r"^(?:(?:please|hey|ok|okay|jarvis|just|go ahead and|(?:can|could|would|will) you|i (?:want|need) you to"
    r"|por favor|oye|puedes|podrias|quiero que)[,\s]+)+",
    re.I,
)
_TAIL = re.compile(r"[,\s]+(?:please|for me|right now|now|por favor)$", re.I)
_NEW_TAB = r"(?:open|abre)\s+(?:up\s+)?(?:(?:a|another|una)\s+)?(?:new\s+tab|nueva\s+pestana)"
_ONLY_TAB = re.compile(rf"^{_NEW_TAB}$", re.I)
_TAB_THEN = re.compile(rf"^{_NEW_TAB}\s+(?:and|then|and then|y)\s+", re.I)
_GO = re.compile(r"^(?:go\s+(?:on\s+)?to|take\s+me\s+to|navigate\s+to|visit|ve\s+a|entra\s+a)\s+(.+)$", re.I)
_OPEN = re.compile(r"^(?:open(?:\s+up)?|launch|start|pull\s+up|bring\s+up|abre|abrir)\s+(.+)$", re.I)
_WEATHER = re.compile(
    r"^(?:check|show\s+me|open|see|look\s+up|pull\s+up|revisa|checa)\s+(?:the\s+|el\s+)?(?:weather|clima)"
    r"(?:\s+(?:app|forecast|today|tomorrow|outside|hoy))*(?:\s+(?:in|for|en)\s+([\w .'-]{2,40}))?$",
    re.I,
)


def _plain(s: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", s) if not unicodedata.combining(c))


def _site(name: str) -> str | None:
    """The https address for a spoken site name or a bare address."""
    n = re.sub(r"\s+dot\s+(com|org|net|gov|edu|tv)$", r".\1", name, flags=re.I)
    if known := SITES.get(n.lower()):
        return "https://www." + known if known.count(".") == 1 else "https://" + known
    if any(c.isspace() for c in n):
        return None
    link = instant_link(n)
    return link if link and link.startswith("https://") else None


def match(text: str, *, browser_in_front: bool = False) -> str | None:
    """What to open for `text` (an https address, an app or a folder), or None."""
    if not isinstance(text, str) or len(text) > 160 or "\n" in text or any(q in text for q in "\"“”‘«»"):
        return None
    s = _plain(text.replace("’", "'")).strip().lstrip("¡¿").rstrip(" .!?").strip()
    s = _LEAD.sub("", s)
    s = _TAIL.sub("", s).strip()
    if _ONLY_TAB.match(s):
        # In a browser the instant grammar presses Cmd+T; anywhere else a new
        # tab needs the browser first.
        return None if browser_in_front else NEW_TAB_PAGE
    after_tab = _TAB_THEN.sub("", s)
    s = after_tab
    if m := _WEATHER.match(s):
        place = re.sub(r"\s+(?:today|tomorrow|hoy)$", "", m[1] or "", flags=re.I)
        return f"https://www.google.com/search?q=weather+{quote_plus(place)}" if place else "Weather"
    go, opened = _GO.match(s), _OPEN.match(s)
    m = go or opened
    if not m:
        return None
    name = re.sub(r"^(?:the|my|el|la|los|las|mi|mis)\s+", "", m[1], flags=re.I).strip()
    name = re.sub(r"\s+(?:tab|website|web\s+site|site|web\s+page|page|homepage)$", "", name, flags=re.I).strip()
    if link := _site(name):
        return link
    if opened and (app := APPS_ES.get(name.lower())):
        return app
    return None


def as_open(text: str) -> str:
    """`text` with a polite start and other words for "open" made plain, for
    the instant grammar: "could you launch Calculator for me" -> "open Calculator"."""
    if len(text) > 160:
        return text  # never spoken; the patterns here are for short requests
    s = _TAIL.sub("", _LEAD.sub("", text.strip())).strip()
    return re.sub(r"^(?:open\s+up|launch|start|pull\s+up|bring\s+up)\s+", "open ", s, flags=re.I)
