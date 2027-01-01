#!/usr/bin/env python3
"""Local stdio protocol fixture. No account or network access required."""
import json
import sys
from pathlib import Path


def send(message):
    print(json.dumps(message), flush=True)


def expect(method):
    message = json.loads(sys.stdin.readline())
    assert message["method"] == method, message
    return message


def reply(msg, result):
    send({"id": msg["id"], "result": result})


hello = expect("initialize")
assert hello["params"]["capabilities"]["experimentalApi"]
reply(hello, {"userAgent": "fixture"})
expect("initialized")
first = json.loads(sys.stdin.readline())
record = {
    "name": "safe",
    "tools": {
        name: {
            "name": name, "annotations": {"readOnlyHint": safe},
            "inputSchema": {"type": "object"},
        }
        for name, safe in (("read", True), ("write", False), ("fake", 1))
    },
}

record["tools"]["unsafe"] = {
    "name": "unsafe", "annotations": {"readOnlyHint": True, "destructiveHint": True},
    "inputSchema": {"type": "object"},
}

if first["method"] == "account/read":
    reply(first, {"account": {"type": "chatgpt"}})
    reply(expect("model/list"), {"data": [{"model": "test"}]})
    reply(expect("account/rateLimits/read"), {"rateLimits": {"primary": {"usedPercent": 0}}})
    reply(expect("mcpServerStatus/list"), {"data": [record]})
    sys.exit(0)

assert first["method"] == "thread/start"
params = first["params"]
assert params["approvalPolicy"] == "never"
assert params["sandbox"] == "read-only" and params["ephemeral"]
reply(first, {"thread": {"id": "t-01"}})
if "dynamicTools" not in params:
    reply(expect("mcpServerStatus/list"), {"data": [record]})
    call = expect("mcpServer/tool/call")
    assert call["params"]["tool"] == "read"
    reply(call, {"content": [{"type": "text", "text": "fixture only"}]})
    sys.exit(0)

assert params["isolatedDynamicTools"] and params["environments"] == []
if not params["dynamicTools"]:
    start = expect("turn/start")
    text, jpeg = start["params"]["input"]
    assert text == {"type":"text","text":"Inspect."}
    local = Path(jpeg["path"])
    assert jpeg["type"] == "localImage" and local.parent == Path(params["cwd"])
    assert local.name == "Frame-1.jpg" and local.read_bytes() == bytes([255,216,255,4,255,217])
    reply(start, {})
    send({"method":"item/completed","params":{"item":{"type":"agentMessage","text":str(local)}}})
    send({"method":"turn/completed","params":{"turn":{"status":"completed"}}})
    sys.exit(0)
assert params["dynamicTools"][0]["name"] == "stage_production_request"
reply(expect("turn/start"), {})
send({"method": "item/commandExecution/requestApproval", "id": 705, "params": {}})
assert "error" in json.loads(sys.stdin.readline())
for i, (tag, name, shot, ok) in enumerate(
    [("a", "ElevenLabs", 1, True), ("a", "ElevenLabs", 1, True),
     ("b", "Fish Audio", 1, False), ("c", "ElevenLabs", 500, False)]
):
    args = {"task": "Narrate", "provider": name, "prompt": "Test narration", "shot": shot}
    send({
        "method": "item/tool/call", "id": 300+i,
        "params": {"callId": tag, "tool": "stage_production_request", "arguments": args},
    })
    answer = json.loads(sys.stdin.readline())
    assert answer["result"]["success"] == ok

send({
    "method": "item/completed",
    "params": {"item": {"type": "agentMessage", "text": "Review the pending request."}},
})
send({"method": "turn/completed", "params": {"turn": {"status": "completed"}}})
