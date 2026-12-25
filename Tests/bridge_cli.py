"""Headless CLI argument and MCP stdio protocol checks for the satoyama helper."""
import json
from pathlib import Path
import subprocess
import sys

EXPECTED_TOOLS = {
    "observe", "water_result", "water", "food",
    "weather", "time", "follow", "sculpt", "demolish", "meteor",
}
MODERN_META = {
    "io.modelcontextprotocol/protocolVersion": "2026-07-28",
    "io.modelcontextprotocol/clientCapabilities": {},
}


def _is_exact_int(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _same_json_id(actual, expected):
    if expected is None:
        return actual is None
    if _is_exact_int(expected):
        return _is_exact_int(actual) and actual == expected
    if isinstance(expected, str):
        return isinstance(actual, str) and actual == expected
    return type(actual) is type(expected) and actual == expected


def _split_lf_lines(text):
    if not text:
        return []
    if text.endswith("\n"):
        text = text[:-1]
    return text.split("\n")


def _require_error_reply(reply, label, req_id, code):
    if (not isinstance(reply, dict)
            or reply.get("jsonrpc") != "2.0"
            or "id" not in reply
            or not _same_json_id(reply["id"], req_id)
            or "result" in reply):
        raise SystemExit(
            f"{label}: expected jsonrpc 2.0 error id={req_id!r} code={code}, got {reply!r}"
        )
    error = reply.get("error")
    if (not isinstance(error, dict)
            or not _is_exact_int(error.get("code"))
            or error["code"] != code
            or not isinstance(error.get("message"), str)):
        raise SystemExit(
            f"{label}: expected jsonrpc 2.0 error id={req_id!r} code={code}, got {reply!r}"
        )
    return error


def _require_result_reply(reply, label, req_id):
    if (not isinstance(reply, dict)
            or reply.get("jsonrpc") != "2.0"
            or "id" not in reply
            or not _same_json_id(reply["id"], req_id)
            or "error" in reply
            or not isinstance(reply.get("result"), dict)):
        raise SystemExit(
            f"{label}: expected jsonrpc 2.0 result object id={req_id!r}, got {reply!r}"
        )
    return reply["result"]


def run_cli(exe, *args):
    return subprocess.run([str(exe), *args], capture_output=True, text=True, timeout=15)


def run_mcp(exe, lines):
    payload = "".join(
        (line if isinstance(line, str) else json.dumps(line)) + "\n"
        for line in lines
    )
    proc = subprocess.run(
        [str(exe), "--study", "mcp"],
        input=payload,
        capture_output=True,
        text=True,
        timeout=15,
    )
    if proc.returncode != 0:
        raise SystemExit(f"mcp exited with {proc.returncode}: {proc.stderr}")
    replies = []
    for idx, row in enumerate(_split_lf_lines(proc.stdout)):
        try:
            decoded = json.loads(row)
        except json.JSONDecodeError as exc:
            raise SystemExit(f"mcp reply[{idx}]: invalid JSON: {row!r}") from exc
        if not isinstance(decoded, dict):
            raise SystemExit(f"mcp reply[{idx}]: expected JSON object, got {decoded!r}")
        replies.append(decoded)
    return replies


def has_expected_tools(entries):
    if not isinstance(entries, list):
        return False
    names = []
    for entry in entries:
        if not isinstance(entry, dict):
            return False
        name = entry.get("name")
        if not isinstance(name, str):
            return False
        names.append(name)
    return len(names) == len(EXPECTED_TOOLS) and set(names) == EXPECTED_TOOLS


def check_feedback(text):
    if (not isinstance(text, str)
            or "https://kan.2-38.com/feedback" not in text
            or "kandotrun/satoyama" not in text):
        raise SystemExit(f"missing project or feedback destination: {text!r}")


def check_help(exe):
    checks = 0
    for args in [(), ("--help",), ("-h",), ("--study", "--help")]:
        proc = run_cli(exe, *args)
        if proc.returncode != 0:
            raise SystemExit(f"help {args}: expected exit 0, got {proc.returncode}")
        lines = _split_lf_lines(proc.stdout)
        if len(lines) != 2 or not lines[0].startswith("satoyama observe | satoyama mcp"):
            raise SystemExit(f"help {args}: unexpected output {proc.stdout!r}")
        check_feedback(lines[0])
        try:
            tools = json.loads(lines[1])
        except json.JSONDecodeError as exc:
            raise SystemExit(f"help {args}: invalid tools JSON {lines[1]!r}") from exc
        if not has_expected_tools(tools):
            raise SystemExit(f"help {args}: unexpected tools {tools}")
        checks += 1
    return checks


def check_cli_errors(exe):
    cases = [
        (("water", "{bad"), "JSON object"),
        (("water",), "JSON arguments"),
        (("water", "[]"), "JSON object"),
        (("water", "123"), "JSON object"),
        (("water", '"str"'), "JSON object"),
        (("water", "true"), "JSON object"),
        (("water", "null"), "JSON object"),
        (("water", "{}", "extra"), "JSON arguments"),
        (("observe", "{}", "extra"), "JSON arguments"),
        (("mcp", "extra"), "unexpected arguments"),
        (("--study", "nonexistent", "{}"), "unknown tool"),
        (("--unknown",), "unknown tool"),
        (("--study",), "missing command"),
        (("--study", "--study", "mcp"), "unknown tool"),
        (("--study", "observe", '{"op":"meteor"}'), "reserved argument: op"),
        (("--study", "water", '{"op":"food"}'), "reserved argument: op"),
    ]
    for args, fragment in cases:
        proc = run_cli(exe, *args)
        if proc.returncode != 2:
            raise SystemExit(f"{args}: expected exit 2, got {proc.returncode}, out={proc.stdout!r}")
        try:
            reply = json.loads(proc.stdout)
        except json.JSONDecodeError as exc:
            raise SystemExit(f"{args}: invalid error JSON {proc.stdout!r}") from exc
        if (not isinstance(reply, dict)
                or reply.get("ok") is not False
                or not isinstance(reply.get("error"), str)
                or fragment not in reply["error"]):
            raise SystemExit(f"{args}: unexpected error payload {reply!r}")
    return len(cases)


def check_mcp_protocol(exe):
    checks = 0
    # 1. JSON-RPC errors, notifications, non-object params/_meta, version negotiation, modern session
    replies = run_mcp(exe, [
        "{bad json",
        {"jsonrpc": "1.0", "id": 1, "method": "ping"},
        {"jsonrpc": "2.0", "method": "notifications/initialized"},
        {"jsonrpc": "2.0", "id": 2, "method": "initialize", "params": "bad"},
        {"jsonrpc": "2.0", "id": 3, "method": "server/discover", "params": {"_meta": "bad"}},
        {"jsonrpc": "2.0", "id": 4, "method": "server/discover",
         "params": {"_meta": {"io.modelcontextprotocol/protocolVersion": 123}}},
        {"jsonrpc": "2.0", "id": 5, "method": "server/discover",
         "params": {"_meta": {**MODERN_META, "io.modelcontextprotocol/protocolVersion": "2100-01-01"}}},
        {"jsonrpc": "2.0", "id": 6, "method": "server/discover", "params": {"_meta": MODERN_META}},
        {"jsonrpc": "2.0", "id": 7, "method": "tools/list", "params": {"_meta": MODERN_META}},
        {"jsonrpc": "2.0", "id": 8, "method": "ping", "params": {"_meta": MODERN_META}},
        {"jsonrpc": "2.0", "id": 9, "method": "no/such/method", "params": {"_meta": MODERN_META}},
        {"jsonrpc": "2.0", "id": 10, "method": "tools/call",
         "params": {"_meta": MODERN_META, "name": "nonexistent", "arguments": {}}},
        {"jsonrpc": "2.0", "id": 11, "method": "tools/call",
         "params": {"_meta": MODERN_META, "name": "water", "arguments": []}},
        {"jsonrpc": "2.0", "id": 12, "method": "tools/call",
         "params": {"_meta": MODERN_META, "name": "observe", "arguments": {"op": "meteor"}}},
    ])
    if len(replies) != 13:
        raise SystemExit(f"expected 13 MCP replies (notification silent), got {len(replies)}: {replies}")
    checks += 1

    expected_errors = [
        (0, None, -32700),
        (1, 1, -32600),
        (2, 2, -32602),
        (3, 3, -32602),
        (4, 4, -32602),
        (5, 5, -32022),
        (9, 9, -32601),
        (10, 10, -32602),
        (11, 11, -32602),
        (12, 12, -32602),
    ]
    errors = {}
    for idx, req_id, code in expected_errors:
        errors[idx] = _require_error_reply(replies[idx], f"reply[{idx}]", req_id, code)
        checks += 1

    neg = errors[5].get("data")
    if (not isinstance(neg, dict)
            or neg.get("supported") != ["2026-07-28"]
            or neg.get("requested") != "2100-01-01"):
        raise SystemExit(f"unexpected version negotiation data: {neg!r}")
    checks += 1

    discover = _require_result_reply(replies[6], "reply[6]", 6)
    meta = discover.get("_meta")
    server = meta.get("io.modelcontextprotocol/serverInfo") if isinstance(meta, dict) else None
    if not isinstance(server, dict):
        raise SystemExit(f"unexpected server/discover serverInfo: {discover!r}")
    check_feedback(server.get("description"))
    if (discover.get("supportedVersions") != ["2026-07-28"]
            or discover.get("cacheScope") != "private"
            or not _is_exact_int(discover.get("ttlMs"))
            or discover["ttlMs"] != 0
            or discover.get("resultType") != "complete"):
        raise SystemExit(f"unexpected server/discover result: {discover}")
    checks += 1

    listing = _require_result_reply(replies[7], "reply[7]", 7)
    if (not has_expected_tools(listing.get("tools"))
            or listing.get("cacheScope") != "private"
            or not _is_exact_int(listing.get("ttlMs"))
            or listing["ttlMs"] != 0
            or listing.get("resultType") != "complete"):
        raise SystemExit(f"unexpected modern tools/list result: {listing}")
    checks += 1

    ping = _require_result_reply(replies[8], "reply[8]", 8)
    if ping.get("resultType") != "complete":
        raise SystemExit(f"unexpected modern ping result: {replies[8]}")
    checks += 1

    # 2. Legacy initialize session, null params accepted, non-object params rejected
    legacy = run_mcp(exe, [
        {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-11-25"}},
        {"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": [1, 2]},
        {"jsonrpc": "2.0", "id": 3, "method": "ping", "params": None},
        {"jsonrpc": "2.0", "id": 4, "method": "tools/list"},
    ])
    if len(legacy) != 4:
        raise SystemExit(f"expected 4 legacy replies, got {len(legacy)}")
    init_result = _require_result_reply(legacy[0], "legacy[0]", 1)
    if init_result.get("protocolVersion") != "2025-11-25":
        raise SystemExit(f"unexpected legacy initialize: {legacy[0]}")
    server_info = init_result.get("serverInfo")
    if not isinstance(server_info, dict):
        raise SystemExit(f"unexpected legacy serverInfo: {legacy[0]}")
    check_feedback(server_info.get("description"))
    _require_error_reply(legacy[1], "legacy[1]", 2, -32602)
    _require_result_reply(legacy[2], "legacy[2]", 3)
    legacy_listing = _require_result_reply(legacy[3], "legacy[3]", 4)
    if not has_expected_tools(legacy_listing.get("tools")):
        raise SystemExit(f"unexpected legacy tools/list: {legacy[3]}")
    checks += 4
    return checks


def main():
    exe = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else (
        Path(__file__).resolve().parents[1] / "Satoyama.app" / "Contents" / "Helpers" / "satoyama"
    )
    if not exe.is_file():
        raise SystemExit(f"helper not found: {exe} (run ./build.sh first)")
    n_help = check_help(exe)
    n_cli = check_cli_errors(exe)
    n_mcp = check_mcp_protocol(exe)
    print(f"bridge_cli OK: help={n_help} cli_errors={n_cli} mcp_protocol={n_mcp} total={n_help + n_cli + n_mcp}")


if __name__ == "__main__":
    main()
