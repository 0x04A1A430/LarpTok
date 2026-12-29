import io
import json
import os
import unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest.mock import patch

from Tools import device_logs


def report(session="deadbeef", **values):
    row = dict(app="LarpTok", schema=1, session=session, ios="18.1", tiktok="48.3.0", version="0.1.0",
               events=[["player.pipStarted", "ok", 1]])
    row.update(values)
    return json.dumps(row)


class DeviceLogsTests(unittest.TestCase):
    def setUp(self):
        env = patch.dict(os.environ, {"LARPTOK_API_ORIGIN": "https://example.invalid:8443/",
                                      "LARPTOK_ADMIN_SECRET": "test-placeholder"}, clear=True)
        env.start()
        self.addCleanup(env.stop)
        connection = patch("Tools.device_logs.http.client.HTTPSConnection")
        self.connect = connection.start()
        self.addCleanup(connection.stop)
        self.client = self.connect.return_value
        self.response = self.client.getresponse.return_value
        self.response.status = 200

    def invoke(self, lines, *args):
        self.response.read.return_value = json.dumps({"ok": True, "logs": lines}).encode()
        out = io.StringIO()
        with redirect_stdout(out), redirect_stderr(out):
            status = device_logs.main(args)
        result = out.getvalue()
        self.assertNotIn("test-placeholder", result)
        self.assertNotIn("untrusted", result)
        return status, result

    def test_latest_valid_only(self):
        status, output = self.invoke(["untrusted", 42, report(app="other"), report(schema=True),
                                      report(ios="untrusted"), report(extra="untrusted"), report("12345678")])
        self.assertEqual(status, 0)
        self.assertIn("deadbeef", output)
        self.assertIn("player.pipStarted  ok  1", output)
        self.assertNotIn("12345678", output)
        self.connect.assert_called_once_with("example.invalid", 8443, timeout=15)
        self.client.request.assert_called_once_with("GET", "/admin/debug/logs",
                                                    headers={"X-Admin-Secret": "test-placeholder"})
        self.client.close.assert_called_once()

    def test_session_and_list(self):
        lines = [report(), report("DEADBEEF", ios="17.0"), report("cafebaBe")]
        status, output = self.invoke(lines, "--list")
        self.assertEqual(status, 0)
        self.assertEqual([line.split()[0] for line in output.splitlines()], ["deadbeef", "cafebabe"])
        self.assertNotIn("pipStarted", output)
        status, output = self.invoke(lines, "--session", "CAFEBABE")
        self.assertEqual(status, 0)
        self.assertNotIn("deadbeef", output)
        self.assertIn("cafebabe", output)
        self.assertEqual(self.invoke(lines, "--session", "00000000")[0], 1)

    def test_time_is_bounded_and_in_utc(self):
        status, output = self.invoke([report(sentAt="untrusted"), report(sentAt=10**100), report(sentAt=1704067200)])
        self.assertEqual(status, 0)
        self.assertIn("2024-01-01 00:00:00 UTC", output)

    def test_filters_events(self):
        events = [["player.a", value, 0] for value in device_logs.STATES]
        events += [["untrusted", "other", 1], ["untrusted\n", "ok", 1], ["untrusted", "ok", True],
                   ["untrusted", "ok", -1], ["untrusted", "call", "123"], ["untrusted"], None]
        status, output = self.invoke([report(events=events)])
        self.assertEqual(status, 0)
        self.assertEqual(output.count("player.a"), 5)

    def test_redirect_is_never_followed(self):
        self.response.status = 307
        self.assertEqual(self.invoke([report()])[0], 1)
        self.connect.assert_called_once()
        self.client.request.assert_called_once()
        self.response.read.assert_not_called()
        self.client.close.assert_called_once()

    def test_rejects_bad_origin(self):
        for origin in ("", "http://example.invalid", "https://user@example.invalid",
                       "https://example.invalid/logs", "https://example.invalid?ignored",
                       "https://example.invalid:65536", "https://example.invalid\n"):
            os.environ["LARPTOK_API_ORIGIN"] = origin
            self.assertEqual(self.invoke([])[0], 1)
        self.connect.assert_not_called()

    def test_no_error_body_or_transport_details(self):
        self.response.status = 403
        self.assertEqual(self.invoke(["untrusted"])[0], 1)
        self.response.status = 200
        self.client.request.side_effect = OSError("untrusted")
        self.assertEqual(self.invoke([])[0], 1)
        self.client.request.side_effect = ValueError("untrusted")
        self.assertEqual(self.invoke([])[0], 1)

    def test_bad_envelope_or_oversize(self):
        for body in (b"untrusted", b"[]", b'{"ok":1,"logs":[]}', b'{"ok":true,"logs":"untrusted"}',
                     b"x" * (device_logs.MAX_BODY + 1)):
            self.response.read.return_value = body
            with self.assertRaises(device_logs.LogError):
                device_logs.fetch()
