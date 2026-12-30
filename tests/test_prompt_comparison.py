import contextlib
import io
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch, MagicMock
import urllib.error

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Tools"))
import compare_translation as comparison


class PromptComparisonTests(unittest.TestCase):
    def test_only_prompt_differs_and_pinning_applies_to_both(self):
        before, after = comparison.load_requests("example-provider")
        self.assertNotEqual(before["messages"][0], after["messages"][0])
        before["messages"][0] = after["messages"][0]
        self.assertEqual(before, after)
        self.assertEqual(before["provider"], {"require_parameters": True, "only": ["example-provider"], "allow_fallbacks": False})
        self.assertFalse(before["reasoning"]["enabled"])

    def test_dry_run_and_decline_never_read_key_or_send(self):
        for args in ([], ["--send"], ["--case", "data-residency"], ["--case", "data-residency", "--send"]):
            with patch.object(comparison, "load_key") as key, patch.object(comparison, "send_request") as send, patch("builtins.input", return_value="n"), contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(comparison.main(args), 0)
                key.assert_not_called()
                send.assert_not_called()

    def test_data_residency_case_keeps_logs_and_only_prompt_differs(self):
        before, after = comparison.load_requests("Fireworks", "data-residency")
        source = json.loads(before["messages"][1]["content"])["segments"][0]["mandarin"]
        self.assertIn("但日志目前还会发送到美国", source)
        self.assertNotIn("日至", source)
        self.assertEqual(before["messages"][1], after["messages"][1])
        before["messages"][0] = after["messages"][0]
        self.assertEqual(before, after)
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            self.assertEqual(comparison.main(["--case", "data-residency", "--provider", "Fireworks"]), 0)
        self.assertIn("--case data-residency --send --provider Fireworks", output.getvalue())
        self.assertIn("speech recognition is bypassed", output.getvalue())

    def test_two_calls_share_source_and_key_is_redacted(self):
        result = dict(model="example/model", provider="example", id="test", finish_reason="stop", cost=0.01, elapsed=0.1, error=None, text="fictional-secret-key 人工")
        output = io.StringIO()
        with patch("builtins.input", return_value="y"), patch.object(comparison, "load_key", return_value="fictional-secret-key"), patch.object(comparison, "send_request", return_value=result) as send, contextlib.redirect_stdout(output):
            self.assertEqual(comparison.main(["--send"]), 0)
        self.assertEqual(send.call_count, 2)
        first, second = [call.args[0] for call in send.call_args_list]
        self.assertEqual(first["messages"][1], second["messages"][1])
        self.assertNotIn("fictional-secret-key", output.getvalue())
        self.assertIn("[redacted]", output.getvalue())
        self.assertIn("do not match", output.getvalue())

    def test_first_failure_stops_without_retry_or_raw_error(self):
        error = urllib.error.HTTPError(comparison.URL, 401, "fictional-secret-key", {}, io.BytesIO(b"fictional-secret-key"))
        output = io.StringIO()
        with patch("builtins.input", return_value="y"), patch.object(comparison, "load_key", return_value="fictional-secret-key"), patch.object(comparison, "send_request", side_effect=error) as send, contextlib.redirect_stdout(output):
            self.assertEqual(comparison.main(["--send"]), 1)
        self.assertEqual(send.call_count, 1)
        self.assertNotIn("fictional-secret-key", output.getvalue())
        self.assertIn("HTTP 401", output.getvalue())

    def test_unfinished_response_retains_cost_and_invalid_id_fails(self):
        payload = {"usage": {"cost": 0.123}, "choices": [{"finish_reason": "length", "message": {"content": ""}}]}
        result = comparison.parse_response(payload)
        self.assertEqual(result["cost"], 0.123)
        self.assertIsNotNone(result["error"])
        payload["choices"][0].update(finish_reason="stop", message={"content": '{"translations":{"wrong":"hello"}}'})
        self.assertIsNotNone(comparison.parse_response(payload)["error"])
        payload["choices"][0]["message"]["content"] = '{"translations":{"term-reference":"人工 means manual."}}'
        self.assertIsNone(comparison.parse_response(payload)["error"])
        # Shape success is deliberately not a claim that the English is correct.

    def test_invalid_finished_answer_stops_second_call_but_reports_cost(self):
        result = dict(model="example/model", provider="example", id="test", finish_reason="stop", cost=0.123, elapsed=0.1, error="Invalid exact-ID response; no retry.", text=None)
        output = io.StringIO()
        with patch("builtins.input", return_value="y"), patch.object(comparison, "load_key", return_value="fictional-key"), patch.object(comparison, "send_request", return_value=result) as send, contextlib.redirect_stdout(output):
            self.assertEqual(comparison.main(["--send"]), 1)
        self.assertEqual(send.call_count, 1)
        self.assertIn("$0.12300000", output.getvalue())
        self.assertNotIn("AFTER\n", output.getvalue())

    def test_transport_uses_fixed_endpoint_no_redirects_and_bounded_read(self):
        opener = MagicMock()
        opener.open.return_value.__enter__.return_value.read.return_value = json.dumps({"choices": [], "usage": {"cost": 0}}).encode()
        request = comparison.load_requests()[0]
        with patch.object(comparison.urllib.request, "build_opener", return_value=opener) as build:
            comparison.send_request(request, "fictional-key")
        self.assertIsInstance(build.call_args.args[0], comparison.NoRedirects)
        sent = opener.open.call_args.args[0]
        self.assertEqual(sent.full_url, comparison.URL)
        self.assertEqual(sent.get_method(), "POST")
        self.assertEqual(sent.get_header("Authorization"), "Bearer fictional-key")
        self.assertEqual(json.loads(sent.data), request)
        opener.open.return_value.__enter__.return_value.read.assert_called_once_with(comparison.MAX_BYTES + 1)


if __name__ == "__main__":
    unittest.main()
