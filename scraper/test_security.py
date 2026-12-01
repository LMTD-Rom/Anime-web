import unittest
from unittest.mock import patch

from security import is_safe_scrape_url, next_scrape_url

PUBLIC_DNS = [(None, None, None, None, ("93.184.216.34", 443))]
PRIVATE_DNS = [(None, None, None, None, ("127.0.0.1", 443))]


class ScrapeUrlSecurityTests(unittest.TestCase):
    @patch("security.socket.getaddrinfo", return_value=PUBLIC_DNS)
    def test_allows_https_anoboy_url(self, _resolve):
        self.assertTrue(is_safe_scrape_url("https://anoboy7.com/anime/example"))

    @patch("security.socket.getaddrinfo", return_value=PUBLIC_DNS)
    def test_scheme_and_host_are_case_insensitive(self, _resolve):
        self.assertTrue(is_safe_scrape_url("HTTPS://ANOBOY7.COM/anime/example"))

    def test_rejects_non_https_and_untrusted_hosts(self):
        self.assertFalse(is_safe_scrape_url("http://anoboy7.com/anime/example"))
        self.assertFalse(is_safe_scrape_url("https://evil.example/anime/example"))

    @patch("security.socket.getaddrinfo", return_value=PRIVATE_DNS)
    def test_rejects_private_resolved_address(self, _resolve):
        self.assertFalse(is_safe_scrape_url("https://anoboy7.com/anime/example"))

    def test_rejects_userinfo_and_non_default_port(self):
        self.assertFalse(is_safe_scrape_url("https://user:pass@anoboy7.com/anime/example"))
        self.assertFalse(is_safe_scrape_url("https://anoboy7.com:8443/anime/example"))

    @patch("security.socket.getaddrinfo", return_value=PUBLIC_DNS)
    def test_redirect_target_must_stay_on_allowed_host(self, _resolve):
        self.assertEqual(
            next_scrape_url("https://anoboy7.com/page/1", "/page/2"),
            "https://anoboy7.com/page/2",
        )
        self.assertEqual(
            next_scrape_url("https://anoboy7.com/page/1", "../page/3"),
            "https://anoboy7.com/page/3",
        )
        self.assertIsNone(
            next_scrape_url("https://anoboy7.com/page/1", "http://anoboy7.com/page/2")
        )
        self.assertIsNone(
            next_scrape_url("https://anoboy7.com/page/1", "https://evil.example/steal")
        )
        self.assertIsNone(
            next_scrape_url("https://anoboy7.com/page/1", "//evil.example/steal")
        )
        self.assertIsNone(
            next_scrape_url("https://anoboy7.com/page/1", "https://anoboy7.com:8443/x")
        )

    @patch("security.socket.getaddrinfo", return_value=PUBLIC_DNS)
    def test_multiple_redirect_hops_are_each_validated(self, _resolve):
        second = next_scrape_url("https://anoboy7.com/page/1", "/page/2")
        self.assertEqual(second, "https://anoboy7.com/page/2")
        third = next_scrape_url(second, "HTTPS://samehadaku.li/anime/x")
        self.assertEqual(third, "https://samehadaku.li/anime/x")
        self.assertIsNone(next_scrape_url(third, "https://evil.example/steal"))

    @patch("security.socket.getaddrinfo", return_value=PUBLIC_DNS)
    def test_same_host_mode_rejects_cross_host_redirect(self, _resolve):
        self.assertIsNone(
            next_scrape_url(
                "https://anoboy7.com/page/1",
                "https://samehadaku.li/anime/x",
                require_same_host=True,
            )
        )
        self.assertEqual(
            next_scrape_url(
                "https://anoboy7.com/page/1",
                "/page/2",
                require_same_host=True,
            ),
            "https://anoboy7.com/page/2",
        )

    @patch("security.socket.getaddrinfo", return_value=PRIVATE_DNS)
    def test_redirect_target_rejects_private_resolved_address(self, _resolve):
        self.assertIsNone(
            next_scrape_url("https://anoboy7.com/page/1", "https://anoboy7.com/internal")
        )

    def test_empty_redirect_location_is_rejected(self):
        self.assertIsNone(next_scrape_url("https://anoboy7.com/page/1", ""))


if __name__ == "__main__":
    unittest.main()
