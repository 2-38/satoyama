"""Headless CLI argument and MCP stdio protocol checks for the satoyama helper."""
import json
from pathlib import Path
import subprocess
import sys

EXPECTED_TOOLS = {
    "observe", "water_result", "water", "food",
    "weather", "time", "follow", "demolish", "meteor",
}
MODERN_META = {
    "io.modelcontextprotocol/protocolVersion": "2026-07-28",
    "io.modelcontextprotocol/clientCapabilities": {},
}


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
    return [json.loads(row) for row in proc.stdout.splitlines()]


def has_expected_tools(entries):
    names = [entry["name"] for entry in entries]
    return len(names) == len(EXPECTED_TOOLS) and set(names) == EXPECTED_TOOLS


def check_feedback(text):
    if "https://kan.2-38.com/feedback" not in text or "kandotrun/satoyama" not in text:
        raise SystemExit(f"missing project or feedback destination: {text!r}")


def check_help(exe):
    checks = 0
    for args in [(), ("--help",), ("-h",), ("--study", "--help")]:
        proc = run_cli(exe, *args)
        if proc.returncode != 0:
            raise SystemExit(f"help {args}: expected exit 0, got {proc.returncode}")
        lines = proc.stdout.splitlines()
        if len(lines) != 2 or not lines[0].startswith("satoyama observe | satoyama mcp"):
            raise SystemExit(f"help {args}: unexpected output {proc.stdout!r}")
        check_feedback(lines[0])
        tools = json.loads(lines[1])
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
        reply = json.loads(proc.stdout)
        if reply.get("ok") is not False or fragment not in reply.get("error", ""):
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
    for idx, req_id, code in expected_errors:
        r = replies[idx]
        if r.get("id") != req_id or r.get("error", {}).get("code") != code:
            raise SystemExit(f"reply[{idx}]: expected id={req_id} code={code}, got {r}")
        checks += 1

    neg = replies[5]["error"]["data"]
    if neg.get("supported") != ["2026-07-28"] or neg.get("requested") != "2100-01-01":
        raise SystemExit(f"unexpected version negotiation data: {neg}")
    checks += 1

    discover = replies[6]["result"]
    server = discover["_meta"]["io.modelcontextprotocol/serverInfo"]
    check_feedback(server.get("description", ""))
    if (discover.get("supportedVersions") != ["2026-07-28"]
            or discover.get("cacheScope") != "private"
            or discover.get("ttlMs") != 0
            or discover.get("resultType") != "complete"):
        raise SystemExit(f"unexpected server/discover result: {discover}")
    checks += 1

    listing = replies[7]["result"]
    if (not has_expected_tools(listing["tools"])
            or listing.get("cacheScope") != "private"
            or listing.get("ttlMs") != 0):
        raise SystemExit(f"unexpected modern tools/list result: {listing}")
    checks += 1

    if replies[8]["result"].get("resultType") != "complete":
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
    if legacy[0]["result"].get("protocolVersion") != "2025-11-25":
        raise SystemExit(f"unexpected legacy initialize: {legacy[0]}")
    check_feedback(legacy[0]["result"]["serverInfo"].get("description", ""))
    if legacy[1].get("error", {}).get("code") != -32602:
        raise SystemExit(f"expected -32602 for list params in legacy session, got {legacy[1]}")
    if "result" not in legacy[2]:
        raise SystemExit(f"expected ok ping with null params, got {legacy[2]}")
    if not has_expected_tools(legacy[3]["result"]["tools"]):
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
