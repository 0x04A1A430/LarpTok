"""Check the iPhone event catalogue against the reader and, optionally, the local backend."""
import ast
import io
import json
import os
import re
import unittest
from pathlib import Path
from unittest.mock import Mock

from Tools.device_logs import parse_report


def sample():
    source = (Path(__file__).parents[1] / "Sources/API/Events.h").read_text(encoding="utf-8")
    events = [[name, status, 999999]
              for status, keys in re.findall(r'@"(ok|error|cancel|call)": @"([^"]+)"', source)
              for name in keys.split()]
    return json.dumps(dict(app="LarpTok", schema=1, session="abcdef12", ios="18.2", sentAt=1704067200,
                           tiktok="48.3.0", version="0.1.0", events=events), separators=(",", ":"))


class ReportContract(unittest.TestCase):
    def test_full_catalogue_fits_endpoint(self):
        raw = sample()
        self.assertLessEqual(len(raw.encode()), 3900)
        events = parse_report(raw)["events"]
        self.assertEqual(len(events), len(json.loads(raw)["events"]))
        self.assertEqual(len(events), len({row[0] for row in events}))
        self.assertIn(("player.pipStarted", "ok", 999999), events)
        self.assertIn(("media.http403", "error", 999999), events)

    @unittest.skipUnless(os.environ.get("LARPTOK_SERVER_SOURCE"), "Local API source not configured")
    def test_local_handler_round_trip(self):
        # Load just the route methods. Importing the complete server opens live connections.
        path = Path(os.environ["LARPTOK_SERVER_SOURCE"])
        tree = ast.parse(path.read_text(encoding="utf-8"))
        handler = next(node for node in tree.body if isinstance(node, ast.ClassDef) and node.name == "Handler")
        methods = [fn for fn in handler.body if isinstance(fn, ast.FunctionDef)
                   and fn.name in {"_body", "_admin_ok", "do_POST", "do_GET"}]
        db = Mock()
        env = dict(json=json, rds=db, ADMIN_SECRET="test-only", print=Mock())
        exec(compile(ast.Module(body=methods, type_ignores=[]), str(path), "exec"), env)
        req = type("Request", (), {fn.name: env[fn.name] for fn in methods})()
        req._send = lambda code, body: (code, body)
        raw = sample().encode()
        req.path = "/api/v1/debug/log"
        req.headers = {"Content-Length": str(len(raw))}
        req.rfile = io.BytesIO(raw)
        self.assertEqual(req.do_POST(), (200, {"ok": True}))
        key, stored = db.lpush.call_args.args
        self.assertEqual(stored, raw.decode())
        db.ltrim.assert_called_once_with(key, 0, 499)
        req.path = "/admin/debug/logs"
        self.assertEqual(req.do_GET()[0], 401)
        db.lrange.assert_not_called()
        db.lrange.return_value = [stored]
        req.headers = {"X-Admin-Secret": "test-only"}
        code, result = req.do_GET()
        self.assertEqual(code, 200)
        db.lrange.assert_called_once_with(key, 0, 499)
        self.assertEqual(parse_report(result["logs"][0]), parse_report(sample()))
