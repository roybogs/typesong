import json, sys, os
root = sys.argv[1]
def req(body=None, *, line="POST /event HTTP/1.1", host="127.0.0.1:47321",
        ctype="application/json", length="auto", extra=()):
    h = [line]
    if host is not None: h.append(f"Host: {host}")
    h += list(extra)
    if ctype is not None: h.append(f"Content-Type: {ctype}")
    b = body or ""
    if length == "auto": length = str(len(b.encode()))
    if length is not None: h.append(f"Content-Length: {length}")
    return "\r\n".join(h) + "\r\n\r\n" + b

one = '{"type":"tool","tool":"Read","session":"ci"}'
four = ('[{"type":"prompt","session":"ci"},{"type":"text","text":"Hello there.","session":"ci"},'
        '{"type":"tool","tool":"Bash","session":"ci"},{"type":"stop","session":"ci"}]')
R = []
def add(name, request, status, events=None):
    c = {"name": name, "request": request, "status": status}
    if events is not None: c["events"] = events
    R.append(c)
add("one event is accepted", req(one), "204", [{"type":"tool","tool":"Read","session":"ci"}])
add("a list of events is accepted in order", req(four), "204", [
    {"type":"prompt","session":"ci"},{"type":"text","text":"Hello there.","session":"ci"},
    {"type":"tool","tool":"Bash","session":"ci"},{"type":"stop","session":"ci"}])
add("a web page (Origin header) is refused", req(one, extra=["Origin: https://example.com"]), "403")
add("Origin is refused before a bad length", req(one, length="-5", extra=["Origin: null"]), "403")
add("plain text is refused", req(one, ctype="text/plain"), "415")
add("no Content-Type is refused", req(one, ctype=None), "415")
add("JSON with a charset is accepted", req(one, ctype="application/json; charset=utf-8"), "204",
    [{"type":"tool","tool":"Read","session":"ci"}])
add("header names and values ignore case", req(one, ctype="Application/JSON").replace("Content-Type","content-type").replace("Host:","HOST:"),
    "204", [{"type":"tool","tool":"Read","session":"ci"}])
add("a negative length is refused", req(None, length="-5"), "413")
add("a length that is not a number is refused", req(None, length="ten"), "413")
add("a body over 1 MB is refused", req(None, length="1000001"), "413")
add("a body of exactly 1 MB is waited for", req(None, length="1000000"), "incomplete")
add("another path is not found", req(one, line="POST /other HTTP/1.1"), "404")
add("GET is not found", req(None, line="GET / HTTP/1.1", ctype=None, length=None), "404")
add("the path check comes before the Origin check", req(one, line="GET /event HTTP/1.1", extra=["Origin: https://example.com"]), "404")
add("a foreign Host is refused (DNS rebinding)", req(one, host="evil.example"), "403")
add("loopback on another port is refused", req(one, host="127.0.0.1:9999"), "403")
add("localhost with the port is accepted", req(one, host="localhost:47321"), "204",
    [{"type":"tool","tool":"Read","session":"ci"}])
add("plain localhost is accepted", req(one, host="localhost"), "204",
    [{"type":"tool","tool":"Read","session":"ci"}])
add("no Host header is accepted", req(one, host=None), "204",
    [{"type":"tool","tool":"Read","session":"ci"}])
add("headers still arriving wait", "POST /event HTTP/1.1\r\nHost: 127.0.0.1\r\n", "incomplete")
add("a body still arriving waits", req(one, length=str(len(one)+10)), "incomplete")
add("bytes past the length are ignored", req('{"type":"stop"}', length="15") + "garbage", "204", [{"type":"stop"}])
add("no Content-Length means an empty body", req(None, length=None), "204", [])
add("a body that is not JSON is accepted and plays nothing", req("{not json"), "204", [])
add("headers over 16 KB with no end are refused",
    ["POST /event HTTP/1.1\r\nX-Pad: ", {"$repeat": "a", "times": 17000}], "431")
add("headers just under 16 KB with no end wait",
    ["POST /event HTTP/1.1\r\nX-Pad: ", {"$repeat": "a", "times": 16000}], "incomplete")

B = []
def body(name, value, events=None, count=None):
    c = {"name": name, "body": value}
    if events is not None: c["events"] = events
    if count is not None: c["count"] = count
    B.append(c)
body("fields the page does not use are dropped",
     {"type":"tool","tool":"Read","session":"s","extra":1,"path":"/etc/passwd"},
     [{"type":"tool","tool":"Read","session":"s"}])
body("an event with no type is dropped", [{"tool":"Read"},{"type":"stop"}], [{"type":"stop"}])
body("an empty type is dropped", [{"type":""},{"type":"stop"}], [{"type":"stop"}])
body("a type that is not a string is dropped", [{"type":5},{"type":True},{"type":"stop"}], [{"type":"stop"}])
body("empty strings are left out", {"type":"text","text":"","session":"","tool":""}, [{"type":"text"}])
body("values that are not strings are left out", {"type":"prompt","session":5,"text":["a"],"tool":None}, [{"type":"prompt"}])
body("items that are not objects are skipped", [1,"x",None,[{"type":"tool"}],{"type":"stop"}], [{"type":"stop"}])
body("a bare string plays nothing", "hello", [])
body("a bare number plays nothing", 5, [])
body("an empty list plays nothing", [], [])
body("type is cut to 32 characters", {"type":{"$repeat":"a","times":40}}, [{"type":{"$repeat":"a","times":32}}])
body("session is cut to 200 characters", {"type":"x","session":{"$repeat":"s","times":250}},
     [{"type":"x","session":{"$repeat":"s","times":200}}])
body("tool is cut to 100 characters", {"type":"tool","tool":{"$repeat":"t","times":150}},
     [{"type":"tool","tool":{"$repeat":"t","times":100}}])
body("text is cut to 20000 characters", {"type":"text","text":{"$repeat":"w","times":20005}},
     [{"type":"text","text":{"$repeat":"w","times":20000}}])
body("cutting counts characters, not bytes", {"type":"text","text":{"$repeat":"\u00e9","times":20005}},
     [{"type":"text","text":{"$repeat":"\u00e9","times":20000}}])
body("at most 100 events per request", {"$list":{"type":"tool","tool":"Read"},"times":105}, count=100)
body("the 100 are the first 100, so skipped items still count",
     [{"type":""}] + [{"type":"tool"}]*99 + [{"type":"stop"}], count=99)

door = {
  "about": ("Agent door contract (127.0.0.1:47321). Both hosts run these cases: "
            "Sources/Typesong/AgentServer.swift and desktop/src-tauri/src/agent_server.rs. "
            "See Tests/contract/README.md for the format."),
  "requests": R, "bodies": B}

C = {"about": ("Codex session-file contract. Both hosts run these cases: "
               "Sources/Typesong/CodexWatcher.swift and desktop/src-tauri/src/codex.rs. "
               "See Tests/contract/README.md for the format.")}
L = []
def line(name, row, events):
    L.append({"name": name, "row": row, "events": events})
line("a turn starting is a prompt", {"type":"event_msg","payload":{"type":"task_started"}}, [{"type":"prompt"}])
line("a turn ending is a stop", {"type":"event_msg","payload":{"type":"task_complete"}}, [{"type":"stop"}])
line("an aborted turn is a stop", {"type":"event_msg","payload":{"type":"turn_aborted"}}, [{"type":"stop"}])
line("a function call is a tool", {"type":"response_item","payload":{"type":"function_call","name":"exec_command"}},
     [{"type":"tool","tool":"Bash"}])
line("a custom tool call is a tool", {"type":"response_item","payload":{"type":"custom_tool_call","name":"apply_patch"}},
     [{"type":"tool","tool":"Edit"}])
line("a tool call with no name is 'tool'", {"type":"response_item","payload":{"type":"function_call"}},
     [{"type":"tool","tool":"tool"}])
line("an MCP tool keeps its server name", {"type":"response_item","payload":{"type":"function_call","name":"search_issues","namespace":"mcp__github"}},
     [{"type":"tool","tool":"github.search_issues"}])
line("assistant reply text plays, other content does not",
     {"type":"response_item","payload":{"type":"message","role":"assistant","content":[
        {"type":"output_text","text":"First."},{"type":"input_text","text":"not ours"},
        {"type":"output_text","text":""},{"type":"output_text","text":"Second."}]}},
     [{"type":"text","text":"First."},{"type":"text","text":"Second."}])
line("the user's message is silent",
     {"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"output_text","text":"hi"}]}}, [])
line("reasoning summaries play as thinking",
     {"type":"response_item","payload":{"type":"reasoning","summary":[{"type":"summary_text","text":"Plan it."},{"text":""}]}},
     [{"type":"thinking","text":"Plan it."}])
line("reply text is cut to 4000 characters",
     {"type":"response_item","payload":{"type":"message","role":"assistant","content":[
        {"type":"output_text","text":{"$repeat":"r","times":4010}}]}},
     [{"type":"text","text":{"$repeat":"r","times":4000}}])
line("tool output is silent", {"type":"response_item","payload":{"type":"function_call_output","output":"lots"}}, [])
line("a row with no payload is silent", {"type":"session_meta"}, [])
line("an unknown event is silent", {"type":"event_msg","payload":{"type":"token_count"}}, [])
C["lines"] = L
T = []
for n, ns, want in [("exec",None,"Bash"),("exec_command",None,"Bash"),("shell",None,"Bash"),("local_shell",None,"Bash"),
                    ("apply_patch",None,"Edit"),("view_image",None,"Read"),("read_file",None,"Read"),
                    ("web_search",None,"WebSearch"),("search",None,"WebSearch"),("update_plan",None,"update_plan"),
                    ("update_plan","functions","update_plan"),("update_plan","","update_plan"),
                    ("query","mcp__linear","linear.query"),("query","tools","tools.query"),
                    ("exec","mcp__x","Bash")]:
    T.append({"name": n, "namespace": ns, "want": want})
C["tool_names"] = T
P = lambda t: {"type":"text","text":t}
C["newest_text"] = [
  {"name":"tool and turn events always play, only the newest text does","keep":2,
   "events":[{"type":"prompt"},P("1"),{"type":"tool","tool":"Bash"},P("2"),{"type":"thinking","text":"3"},P("4"),{"type":"stop"}],
   "want":[{"type":"prompt"},{"type":"tool","tool":"Bash"},{"type":"thinking","text":"3"},P("4"),{"type":"stop"}]},
  {"name":"fewer text blocks than the limit all play","keep":6,"events":[P("1"),P("2")],"want":[P("1"),P("2")]},
  {"name":"a limit of 0 keeps no text","keep":0,"events":[P("1"),{"type":"stop"}],"want":[{"type":"stop"}]},
]
C["session_ids"] = [
  {"path":"/home/u/.codex/sessions/2026/09/27/rollout-2026-09-27T14-44-17-01a0e4d3-71a7-7a73-a7e9-8acad82783f4.jsonl",
   "want":"01a0e4d3-71a7-7a73-a7e9-8acad82783f4"},
  {"path":"/tmp/short.jsonl","want":"short"},
]
os.makedirs(root, exist_ok=True)
for name, data in [("agent-door.json", door), ("codex.json", C)]:
    with open(os.path.join(root, name), "w") as f:
        json.dump(data, f, indent=1, ensure_ascii=False); f.write("\n")
print("ok", len(R), len(B), len(L), len(T))
