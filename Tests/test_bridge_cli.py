"""Offline unit and end-to-end stub tests for Tests/bridge_cli.py.

Run with: python3 -m unittest discover -s Tests -p 'test_*.py'
"""
import contextlib
import copy
import io
import json
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

_TESTS_DIR = str(Path(__file__).resolve().parent)
if _TESTS_DIR not in sys.path:
    sys.path.insert(0, _TESTS_DIR)

import bridge_cli

FEEDBACK_URL = "https://kan.2-38.com/feedback"
SERVER_INFO = {
    "name": "satoyama",
    "version": "1.0.0",
    "description": f"Local Satoyama game controls. Bugs and requests for kandotrun/satoyama: {FEEDBACK_URL}",
}
HELP_HEADER = (
    "satoyama observe | satoyama mcp | satoyama <tool> '<JSON arguments>'    "
    f"不具合・要望 (kandotrun/satoyama) {FEEDBACK_URL}"
)


def valid_tools():
    return [{"name": name} for name in sorted(bridge_cli.EXPECTED_TOOLS)]


def valid_modern_replies():
    meta = {"io.modelcontextprotocol/serverInfo": copy.deepcopy(SERVER_INFO)}
    return [
        {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "Parse error", "data": {}}},
        {"jsonrpc": "2.0", "id": 1, "error": {"code": -32600, "message": "Invalid Request", "data": {}}},
        {"jsonrpc": "2.0", "id": 2, "error": {"code": -32602, "message": "Invalid params", "data": {}}},
        {"jsonrpc": "2.0", "id": 3, "error": {"code": -32602, "message": "Invalid params", "data": {}}},
        {"jsonrpc": "2.0", "id": 4, "error": {"code": -32602, "message": "Invalid params", "data": {}}},
        {
            "jsonrpc": "2.0",
            "id": 5,
            "error": {
                "code": -32022,
                "message": "Unsupported protocol version",
                "data": {"supported": ["2026-07-28"], "requested": "2100-01-01"},
            },
        },
        {
            "jsonrpc": "2.0",
            "id": 6,
            "result": {
                "supportedVersions": ["2026-07-28"],
                "capabilities": {"tools": {}},
                "cacheScope": "private",
                "ttlMs": 0,
                "resultType": "complete",
                "_meta": copy.deepcopy(meta),
            },
        },
        {
            "jsonrpc": "2.0",
            "id": 7,
            "result": {
                "tools": valid_tools(),
                "cacheScope": "private",
                "ttlMs": 0,
                "resultType": "complete",
                "_meta": copy.deepcopy(meta),
            },
        },
        {
            "jsonrpc": "2.0",
            "id": 8,
            "result": {"resultType": "complete", "_meta": copy.deepcopy(meta)},
        },
        {"jsonrpc": "2.0", "id": 9, "error": {"code": -32601, "message": "Method not found", "data": {}}},
        {"jsonrpc": "2.0", "id": 10, "error": {"code": -32602, "message": "Unknown tool or invalid arguments", "data": {}}},
        {"jsonrpc": "2.0", "id": 11, "error": {"code": -32602, "message": "Unknown tool or invalid arguments", "data": {}}},
        {"jsonrpc": "2.0", "id": 12, "error": {"code": -32602, "message": "Unknown tool or invalid arguments", "data": {}}},
    ]


def valid_legacy_replies():
    return [
        {
            "jsonrpc": "2.0",
            "id": 1,
            "result": {
                "serverInfo": copy.deepcopy(SERVER_INFO),
                "capabilities": {"tools": {}},
                "protocolVersion": "2025-11-25",
            },
        },
        {"jsonrpc": "2.0", "id": 2, "error": {"code": -32602, "message": "Invalid params", "data": {}}},
        {"jsonrpc": "2.0", "id": 3, "result": {}},
        {"jsonrpc": "2.0", "id": 4, "result": {"tools": valid_tools()}},
    ]


STUB_HELPER_SOURCE = """#!/usr/bin/env python3
import json
import sys

API = "2026-07-28"
PREFIX = "io.modelcontextprotocol/"
FEEDBACK = "https://kan.2-38.com/feedback"
INFO = {
    "name": "satoyama",
    "version": "1.0.0",
    "description": f"Local Satoyama game controls. Bugs and requests for kandotrun/satoyama: {FEEDBACK}",
}
VERSIONS = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
TOOLS = sorted([
    "observe", "water_result", "water", "food",
    "weather", "time", "follow", "sculpt", "demolish", "meteor",
])
TOOL_SET = set(TOOLS)
DEFINITIONS = [{"name": name} for name in TOOLS]


def cli_fail(reason):
    print(json.dumps({"ok": False, "error": reason}))
    sys.exit(2)


def serve():
    legacy = False
    for line in sys.stdin:
        line = line.rstrip("\\n")
        try:
            msg = json.loads(line)
        except json.JSONDecodeError:
            msg = None
        if not isinstance(msg, dict):
            msg = None
        req_id = msg.get("id") if msg is not None else None
        base = {"id": req_id, "jsonrpc": "2.0"}

        def emit_error(code, message, detail=None):
            out = dict(base)
            out["error"] = {"code": code, "message": message, "data": detail or {}}
            print(json.dumps(out), flush=True)

        if msg is None:
            emit_error(-32700, "Parse error")
            continue
        if msg.get("jsonrpc") != "2.0" or not isinstance(msg.get("method"), str):
            emit_error(-32600, "Invalid Request")
            continue
        if "id" not in msg:
            continue
        raw_params = msg.get("params")
        if raw_params is not None and not isinstance(raw_params, dict):
            emit_error(-32602, "Invalid params")
            continue
        params = raw_params if isinstance(raw_params, dict) else {}
        raw_meta = params.get("_meta")
        if raw_meta is not None and not isinstance(raw_meta, dict):
            emit_error(-32602, "Invalid params")
            continue
        meta = raw_meta if isinstance(raw_meta, dict) else None
        raw_ver = meta.get(PREFIX + "protocolVersion") if meta is not None else None
        if meta is not None and (PREFIX + "protocolVersion") in meta and not isinstance(raw_ver, str):
            emit_error(-32602, "Invalid params")
            continue
        version = raw_ver if isinstance(raw_ver, str) else None
        method = msg["method"]
        modern = version is not None or (not legacy and method != "initialize")
        if modern and version != API:
            emit_error(-32022, "Unsupported protocol version", {"supported": [API], "requested": version or ""})
            continue
        result = {}
        if method == "initialize":
            v = params.get("protocolVersion") if isinstance(params.get("protocolVersion"), str) else ""
            legacy = True
            result = {
                "serverInfo": INFO,
                "capabilities": {"tools": {}},
                "protocolVersion": v if v in VERSIONS else VERSIONS[0],
            }
        elif method == "server/discover":
            result = {"supportedVersions": [API], "capabilities": {"tools": {}}}
        elif method == "ping":
            pass
        elif method == "tools/list":
            result["tools"] = DEFINITIONS
        elif method == "tools/call":
            name = params.get("name")
            arguments = params.get("arguments", {})
            if not isinstance(name, str) or name not in TOOL_SET or not isinstance(arguments, dict) or "op" in arguments:
                emit_error(-32602, "Unknown tool or invalid arguments")
                continue
            result = {"content": [{"type": "text", "text": json.dumps({"ok": True})}], "isError": False}
        else:
            emit_error(-32601, "Method not found")
            continue
        if modern and method in ("tools/list", "server/discover"):
            result["cacheScope"] = "private"
            result["ttlMs"] = 0
        if modern:
            result["resultType"] = "complete"
            result["_meta"] = {PREFIX + "serverInfo": INFO}
        out = dict(base)
        out["result"] = result
        print(json.dumps(out), flush=True)


args = sys.argv[1:]
testing = bool(args) and args[0] == "--study"
if testing:
    args = args[1:]

if (not testing and not args) or args in (["--help"], ["-h"]):
    print(f"satoyama observe | satoyama mcp | satoyama <tool> '<JSON arguments>'    不具合・要望 (kandotrun/satoyama) {FEEDBACK}")
    print(json.dumps(DEFINITIONS))
elif args and args[0] == "mcp":
    if len(args) != 1:
        cli_fail("unexpected arguments for mcp")
    serve()
elif args:
    tool = args[0]
    if tool not in TOOL_SET:
        cli_fail(f"unknown tool: {tool}")
    if len(args) != 2:
        cli_fail(f"expected '<JSON arguments>' for {tool}")
    try:
        parsed = json.loads(args[1])
    except json.JSONDecodeError:
        parsed = None
    if not isinstance(parsed, dict):
        cli_fail("arguments must be a JSON object")
    if "op" in parsed:
        cli_fail("reserved argument: op")
    print(json.dumps({"ok": True}))
else:
    cli_fail("missing command")
"""


class BridgeCliTests(unittest.TestCase):
    def test_has_expected_tools_validates_structure_and_rejects_malformed_entries(self):
        self.assertTrue(bridge_cli.has_expected_tools(valid_tools()))
        self.assertTrue(bridge_cli.has_expected_tools(list(reversed(valid_tools()))))

        dup = valid_tools() + [{"name": "observe"}]
        swapped_dup = valid_tools()[:-1] + [{"name": "observe"}]
        missing = valid_tools()[:-1]
        extra = valid_tools() + [{"name": "extra"}]
        malformed_cases = [
            ("duplicate extra", dup),
            ("duplicate same length", swapped_dup),
            ("missing tool", missing),
            ("extra tool", extra),
            ("None", None),
            ("dict instead of list", {"name": "observe"}),
            ("string instead of list", "observe"),
            ("int instead of list", 123),
            ("non-dict item", [123]),
            ("missing name key", [{}]),
            ("unhashable list name at exact length", [{"name": ["observe"]}] * len(bridge_cli.EXPECTED_TOOLS)),
            ("non-string name", [{"name": 1}] * len(bridge_cli.EXPECTED_TOOLS)),
        ]
        for label, entries in malformed_cases:
            with self.subTest(case=label):
                self.assertFalse(bridge_cli.has_expected_tools(entries))

    def test_check_feedback_rejects_non_string_and_missing_fields(self):
        bridge_cli.check_feedback(SERVER_INFO["description"])
        for bad in (
            None,
            123,
            [FEEDBACK_URL, "kandotrun/satoyama"],
            "",
            FEEDBACK_URL,
            "kandotrun/satoyama",
        ):
            with self.subTest(bad=bad):
                with self.assertRaises(SystemExit):
                    bridge_cli.check_feedback(bad)

    def test_run_mcp_rejects_bad_exit_invalid_json_blank_lines_and_non_objects(self):
        for label, proc in [
            ("non-zero exit", subprocess.CompletedProcess([], 1, stdout="", stderr="boom")),
            ("invalid json", subprocess.CompletedProcess([], 0, stdout="{bad\n", stderr="")),
            ("blank line", subprocess.CompletedProcess([], 0, stdout='{"jsonrpc":"2.0"}\n\n', stderr="")),
            ("json list", subprocess.CompletedProcess([], 0, stdout="[]\n", stderr="")),
            ("json null", subprocess.CompletedProcess([], 0, stdout="null\n", stderr="")),
            ("json int", subprocess.CompletedProcess([], 0, stdout="123\n", stderr="")),
        ]:
            with self.subTest(case=label):
                with patch("bridge_cli.subprocess.run", return_value=proc):
                    with self.assertRaises(SystemExit):
                        bridge_cli.run_mcp("fake", [])

        # Unicode line separators inside a JSON string must not split one NDJSON line.
        row = '{"jsonrpc": "2.0", "id": 1, "result": {"note": "a\u2028b\u2029c"}}\n'
        ok_proc = subprocess.CompletedProcess([], 0, stdout=row, stderr="")
        with patch("bridge_cli.subprocess.run", return_value=ok_proc):
            replies = bridge_cli.run_mcp("fake", [])
        self.assertEqual(replies, [{"jsonrpc": "2.0", "id": 1, "result": {"note": "a\u2028b\u2029c"}}])

    def test_check_help_rejects_malformed_json_and_tool_payloads(self):
        tools_with_ls = valid_tools()
        tools_with_ls[0]["description"] = "line\u2028separator"
        good_out = f"{HELP_HEADER}\n{json.dumps(tools_with_ls, ensure_ascii=False)}\n"
        with patch.object(
            bridge_cli,
            "run_cli",
            return_value=subprocess.CompletedProcess([], 0, stdout=good_out, stderr=""),
        ):
            self.assertEqual(bridge_cli.check_help("fake"), 4)

        bad_outputs = [
            ("non-zero exit", subprocess.CompletedProcess([], 1, stdout=good_out, stderr="")),
            ("one line only", subprocess.CompletedProcess([], 0, stdout=f"{HELP_HEADER}\n", stderr="")),
            ("wrong prefix", subprocess.CompletedProcess([], 0, stdout=f"other kandotrun/satoyama {FEEDBACK_URL}\n[]\n", stderr="")),
            ("missing feedback", subprocess.CompletedProcess([], 0, stdout=f"satoyama observe | satoyama mcp\n{json.dumps(valid_tools())}\n", stderr="")),
            ("invalid json line", subprocess.CompletedProcess([], 0, stdout=f"{HELP_HEADER}\n{{bad\n", stderr="")),
            ("non-list tools", subprocess.CompletedProcess([], 0, stdout=f"{HELP_HEADER}\n{{}}\n", stderr="")),
            (
                "unhashable tool names",
                subprocess.CompletedProcess(
                    [],
                    0,
                    stdout=f"{HELP_HEADER}\n{json.dumps([{'name': ['observe']}] * 9)}\n",
                    stderr="",
                ),
            ),
        ]
        for label, proc in bad_outputs:
            with self.subTest(case=label):
                with patch.object(bridge_cli, "run_cli", return_value=proc):
                    with self.assertRaises(SystemExit):
                        bridge_cli.check_help("fake")

    def test_check_cli_errors_rejects_malformed_error_payloads(self):
        bad_cases = [
            ("exit 0", subprocess.CompletedProcess([], 0, stdout='{"ok": false, "error": "JSON object"}\n', stderr="")),
            ("invalid json", subprocess.CompletedProcess([], 2, stdout="not json\n", stderr="")),
            ("json list", subprocess.CompletedProcess([], 2, stdout="[]\n", stderr="")),
            ("json null", subprocess.CompletedProcess([], 2, stdout="null\n", stderr="")),
            ("ok true", subprocess.CompletedProcess([], 2, stdout='{"ok": true, "error": "JSON object"}\n', stderr="")),
            ("ok int zero", subprocess.CompletedProcess([], 2, stdout='{"ok": 0, "error": "JSON object"}\n', stderr="")),
            ("error null", subprocess.CompletedProcess([], 2, stdout='{"ok": false, "error": null}\n', stderr="")),
            ("error int", subprocess.CompletedProcess([], 2, stdout='{"ok": false, "error": 123}\n', stderr="")),
            ("wrong fragment", subprocess.CompletedProcess([], 2, stdout='{"ok": false, "error": "unrelated"}\n', stderr="")),
        ]
        for label, proc in bad_cases:
            with self.subTest(case=label):
                with patch.object(bridge_cli, "run_cli", return_value=proc):
                    with self.assertRaises(SystemExit):
                        bridge_cli.check_cli_errors("fake")

    def test_check_mcp_protocol_accepts_conformant_transcript(self):
        with patch.object(
            bridge_cli,
            "run_mcp",
            side_effect=[valid_modern_replies(), valid_legacy_replies()],
        ):
            self.assertEqual(bridge_cli.check_mcp_protocol("fake"), 19)

    def test_check_mcp_protocol_rejects_jsonrpc_envelope_id_and_exclusivity_violations(self):
        def mutate_modern(fn):
            modern = valid_modern_replies()
            fn(modern)
            return modern, valid_legacy_replies()

        def mutate_legacy(fn):
            legacy = valid_legacy_replies()
            fn(legacy)
            return valid_modern_replies(), legacy

        mutations = [
            ("modern error missing jsonrpc", mutate_modern(lambda m: m[1].pop("jsonrpc"))),
            ("modern error wrong jsonrpc", mutate_modern(lambda m: m[1].__setitem__("jsonrpc", "1.0"))),
            ("parse error missing id key", mutate_modern(lambda m: m[0].pop("id"))),
            ("modern error bool id True == 1", mutate_modern(lambda m: m[1].__setitem__("id", True))),
            ("modern error float id 1.0 == 1", mutate_modern(lambda m: m[1].__setitem__("id", 1.0))),
            ("modern error float code", mutate_modern(lambda m: m[1]["error"].__setitem__("code", -32600.0))),
            ("modern error non-string message", mutate_modern(lambda m: m[1]["error"].__setitem__("message", None))),
            ("modern error null error object", mutate_modern(lambda m: m[0].__setitem__("error", None))),
            ("modern error with result too", mutate_modern(lambda m: m[1].__setitem__("result", {}))),
            ("modern negotiation non-dict data", mutate_modern(lambda m: m[5]["error"].__setitem__("data", None))),
            ("modern discover missing jsonrpc", mutate_modern(lambda m: m[6].pop("jsonrpc"))),
            ("modern discover wrong id", mutate_modern(lambda m: m[6].__setitem__("id", 999))),
            ("modern discover with error too", mutate_modern(lambda m: m[6].__setitem__("error", {"code": -32000, "message": "x"}))),
            ("modern discover non-dict result", mutate_modern(lambda m: m[6].__setitem__("result", None))),
            ("modern discover bool ttlMs False == 0", mutate_modern(lambda m: m[6]["result"].__setitem__("ttlMs", False))),
            ("modern discover float ttlMs 0.0 == 0", mutate_modern(lambda m: m[6]["result"].__setitem__("ttlMs", 0.0))),
            ("modern discover missing _meta", mutate_modern(lambda m: m[6]["result"].pop("_meta"))),
            ("modern discover null serverInfo", mutate_modern(lambda m: m[6]["result"]["_meta"].__setitem__("io.modelcontextprotocol/serverInfo", None))),
            ("modern discover null description", mutate_modern(lambda m: m[6]["result"]["_meta"]["io.modelcontextprotocol/serverInfo"].__setitem__("description", None))),
            ("modern tools/list wrong id", mutate_modern(lambda m: m[7].__setitem__("id", 999))),
            ("modern tools/list bool ttlMs False == 0", mutate_modern(lambda m: m[7]["result"].__setitem__("ttlMs", False))),
            ("modern tools/list missing resultType", mutate_modern(lambda m: m[7]["result"].pop("resultType"))),
            ("modern tools/list missing tools", mutate_modern(lambda m: m[7]["result"].pop("tools"))),
            ("modern ping wrong id", mutate_modern(lambda m: m[8].__setitem__("id", 999))),
            ("modern ping with error too", mutate_modern(lambda m: m[8].__setitem__("error", {"code": -32000, "message": "x"}))),
            ("legacy init missing jsonrpc", mutate_legacy(lambda l: l[0].pop("jsonrpc"))),
            ("legacy init wrong id", mutate_legacy(lambda l: l[0].__setitem__("id", 999))),
            ("legacy init bool id True == 1", mutate_legacy(lambda l: l[0].__setitem__("id", True))),
            ("legacy init null serverInfo", mutate_legacy(lambda l: l[0]["result"].__setitem__("serverInfo", None))),
            ("legacy init null description", mutate_legacy(lambda l: l[0]["result"]["serverInfo"].__setitem__("description", None))),
            ("legacy error wrong id", mutate_legacy(lambda l: l[1].__setitem__("id", 999))),
            ("legacy error null error", mutate_legacy(lambda l: l[1].__setitem__("error", None))),
            ("legacy error with result too", mutate_legacy(lambda l: l[1].__setitem__("result", {}))),
            ("legacy ping wrong id", mutate_legacy(lambda l: l[2].__setitem__("id", 999))),
            ("legacy ping null result", mutate_legacy(lambda l: l[2].__setitem__("result", None))),
            ("legacy ping with error too", mutate_legacy(lambda l: l[2].__setitem__("error", {"code": -32602, "message": "x"}))),
            ("legacy tools/list wrong id", mutate_legacy(lambda l: l[3].__setitem__("id", 999))),
            ("legacy tools/list missing tools", mutate_legacy(lambda l: l[3]["result"].pop("tools"))),
        ]

        for label, (modern, legacy) in mutations:
            with self.subTest(case=label):
                with patch.object(bridge_cli, "run_mcp", side_effect=[modern, legacy]):
                    with self.assertRaises(SystemExit):
                        bridge_cli.check_mcp_protocol("fake")

    def test_main_end_to_end_with_stub_helper_and_missing_helper(self):
        with tempfile.TemporaryDirectory() as folder:
            stub = Path(folder) / "satoyama-stub"
            stub.write_text(STUB_HELPER_SOURCE, encoding="utf-8")
            stub.chmod(stub.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

            out = io.StringIO()
            with patch.object(sys, "argv", ["bridge_cli.py", str(stub)]), contextlib.redirect_stdout(out):
                bridge_cli.main()
            self.assertEqual(
                out.getvalue().strip(),
                "bridge_cli OK: help=4 cli_errors=16 mcp_protocol=19 total=39",
            )

            missing = Path(folder) / "does-not-exist"
            with patch.object(sys, "argv", ["bridge_cli.py", str(missing)]):
                with self.assertRaisesRegex(SystemExit, "helper not found"):
                    bridge_cli.main()


if __name__ == "__main__":
    unittest.main()
