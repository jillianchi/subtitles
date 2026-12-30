import contextlib
import importlib.util
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import urllib.error

spec = importlib.util.spec_from_file_location("check_realtime", Path(__file__).resolve().parents[1] / "Tools" / "check_realtime.py")
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)


class RealtimeCheckTests(unittest.TestCase):
    def test_local_key_and_environment_override(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / ".env"
            path.write_text('# comment\nOPENROUTER_API_KEY="fictional-local-key"\n')
            self.assertEqual(check.load_key(path, {}), "fictional-local-key")
            self.assertEqual(check.load_key(path, {"OPENROUTER_API_KEY": "fictional-environment-key"}), "fictional-environment-key")

    def test_missing_duplicate_and_invalid_keys(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / ".env"
            for content in ("", "OPENROUTER_API_KEY=\n", "OPENROUTER_API_KEY=a\nOPENROUTER_API_KEY=b\n", "OPENROUTER_API_KEY=bad value\n"):
                path.write_text(content)
                with self.assertRaises(ValueError):
                    check.load_key(path, {})

    def test_no_redirect_can_forward_key(self):
        self.assertIsNone(check.NoRedirects().redirect_request(None, None, 302, "Moved", {}, "https://example.com"))

    def test_catalog_request_uses_fixed_https_url_and_validates_response(self):
        opener = unittest.mock.MagicMock()
        response = opener.open.return_value.__enter__.return_value
        response.read.return_value = b'{"data":[{"id":"example/live-transcription"}]}'
        with patch.object(check.urllib.request, "build_opener", return_value=opener):
            self.assertEqual(check.fetch_catalog("fictional-key"), [{"id": "example/live-transcription"}])
            request = opener.open.call_args.args[0]
            self.assertEqual(request.full_url, check.CATALOG_URL)
            self.assertEqual(request.get_method(), "GET")
            self.assertIsNone(request.data)
            self.assertEqual(request.get_header("Authorization"), "Bearer fictional-key")
            response.read.return_value = b'{"data":[{"wrong":"shape"}]}'
            with self.assertRaises(ValueError):
                check.fetch_catalog("fictional-key")

    def test_error_body_and_key_are_never_displayed(self):
        key = "fictional-secret-key"
        error = urllib.error.HTTPError(check.CATALOG_URL, 403, key, {}, io.BytesIO(key.encode()))
        output = io.StringIO()
        with patch.object(check, "load_key", return_value=key), patch.object(check, "fetch_catalog", side_effect=error), contextlib.redirect_stdout(output):
            self.assertEqual(check.main(), 1)
        self.assertIn("HTTP 403", output.getvalue())
        self.assertNotIn(key, output.getvalue())

    def test_catalog_is_not_claimed_to_verify_sessions(self):
        output = io.StringIO()
        with patch.object(check, "load_key", return_value="fictional-secret-key"), patch.object(check, "fetch_catalog", return_value=[{"id": "example/live-transcription"}]), contextlib.redirect_stdout(output):
            self.assertEqual(check.main(), 0)
        self.assertIn("example/live-transcription", output.getvalue())
        self.assertIn("catalog access only", output.getvalue())


if __name__ == "__main__":
    unittest.main()
