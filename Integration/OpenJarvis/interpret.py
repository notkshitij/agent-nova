"""Local-only, single-request adapter. No WhatsApp login, tools or chat history."""
import json
import os
import sys

os.environ["NO_PROXY"] = "127.0.0.1,localhost"
os.environ["no_proxy"] = os.environ["NO_PROXY"]

from openjarvis.core.types import Message, Role
from openjarvis.engine.ollama import OllamaEngine

def interpret(request):
    system, user = request["messages"]
    if system["role"] != "system" or user["role"] != "user" or len(user["content"]) > 240:
        raise ValueError("Invalid command")
    choices = request["format"]["properties"]["intent"]["enum"]
    instruction = system["content"] + (
        '\nOutput only a JSON object with two string keys: "intent" and "recipient". '
        'Choose intent from ' + json.dumps(choices) + '. Use an empty string for no recipient.'
    )
    engine = OllamaEngine(host="http://127.0.0.1:11434", timeout=16)
    result = engine.generate(
        [Message(role=Role.SYSTEM, content=instruction), Message(role=Role.USER,content=user["content"])],
        model="gpt-oss:20b", temperature=0, max_tokens=450, think="low",
        response_format={"type":"json_object"}, num_ctx=4096,
    )
    fields = json.loads(result["content"])
    if (not isinstance(fields,dict) or set(fields) != {"intent","recipient"}
        or fields["intent"] not in choices or not isinstance(fields["recipient"],str) or len(fields["recipient"]) > 240):
        raise ValueError("Invalid model response")
    return fields

if __name__ == "__main__":
    try:
        print(json.dumps(interpret(json.loads(sys.stdin.buffer.read(16384)))))
    except Exception as error:
        print(type(error).__name__, file=sys.stderr)
        sys.exit(1)
