import ipaddress
import socket
from typing import Optional
from urllib.parse import urljoin, urlparse

ALLOWED_SCRAPE_HOSTS = frozenset({"anoboy7.com", "samehadaku.li"})


def _is_public_address(address: str) -> bool:
    try:
        ip = ipaddress.ip_address(address)
    except ValueError:
        return False
    return not (
        ip.is_private
        or ip.is_loopback
        or ip.is_link_local
        or ip.is_reserved
        or ip.is_multicast
        or ip.is_unspecified
    )


def is_safe_scrape_url(value: Optional[str]) -> bool:
    if not value:
        return False

    try:
        parsed = urlparse(value)
        hostname = (parsed.hostname or "").rstrip(".").lower()
        port = parsed.port
    except ValueError:
        return False

    if parsed.scheme != "https" or hostname not in ALLOWED_SCRAPE_HOSTS:
        return False
    if parsed.username or parsed.password or port not in (None, 443):
        return False

    try:
        addresses = {
            result[4][0]
            for result in socket.getaddrinfo(hostname, 443, type=socket.SOCK_STREAM)
        }
    except OSError:
        return False

    return bool(addresses) and all(_is_public_address(address) for address in addresses)


def next_scrape_url(
    current_url: str, location: str, require_same_host: bool = False
) -> Optional[str]:
    """Resolve a redirect target and return it only when it is still a safe scrape URL."""
    if not location:
        return None

    target = urljoin(current_url, location.strip())
    if require_same_host:
        current_host = (urlparse(current_url).hostname or "").rstrip(".").lower()
        target_host = (urlparse(target).hostname or "").rstrip(".").lower()
        if current_host != target_host:
            return None
    return target if is_safe_scrape_url(target) else None
