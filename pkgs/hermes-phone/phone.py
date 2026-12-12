"""Route script for the `phone` and `phone-quick` Hermes webhook routes (iOS Shortcuts).

Hermes passes the webhook body as JSON on stdin. Quick actions write to the vault
here and print a confirmation that the route delivers to Telegram with no LLM.
Agent actions print the prompt for an agent run. A nonzero exit drops the request.
"""

import json
import os
import sys
from datetime import datetime
from pathlib import Path

# Hermes's writable folder in the vault. HERMES_PHONE_DIR is for the flake check.
DIR = Path(os.environ.get("HERMES_PHONE_DIR", "@scratch@"))
MAX_TEXT = 4000


def fail(msg):
    print(msg, file=sys.stderr)
    sys.exit(1)


def url_of(p):
    u = str(p.get("url", "")).strip()
    if not u.startswith(("https://", "http://")) or len(u) > 2000 or any(c.isspace() for c in u):
        fail("url must be one http(s) URL")
    return u


def text_of(p, required=True):
    t = str(p.get("text", "")).strip()
    if required and not t:
        fail("text is empty")
    return t[:MAX_TEXT]


def one_line(s):
    return " ".join(s.split())


def append(rel, title, desc, line):
    f = DIR / rel
    f.parent.mkdir(parents=True, exist_ok=True)
    new = not f.exists()
    with f.open("a", encoding="utf-8") as fh:
        if new:
            fh.write(f'---\ntype: note\ntitle: "{title}"\ndescription: "{desc}"\n---\n\n# {title}\n\n')
        fh.write(line + "\n")


def save_memo(text, now):
    # Continuation lines are indented so a dictated "---" or "#" stays inside the list item.
    body = "\n  ".join(text.splitlines())
    append("Inbox/Voice Memos.md", "Voice Memos", "What did Diego dictate on his phone, and when?",
           f"- {now:%Y-%m-%d %H:%M}: {body}")


def read_later(p, now):
    url = url_of(p)
    title = one_line(str(p.get("title", "")))[:200].replace("[", "(").replace("]", ")") or url
    note = one_line(text_of(p, required=False))
    line = f"- [ ] [{title}](<{url}>) {now:%Y-%m-%d}" + (f": {note}" if note else "")
    append("Reading List.md", "Reading List", "Which links did Diego save to read later?", line)
    return {"confirmation": f"Saved to the reading list: {title}"}


def memo(p, now):
    save_memo(text_of(p), now)
    return {"confirmation": "Voice memo saved."}


def memo_smart(p, now):
    text = text_of(p)
    save_memo(text, now)  # saved first, so a failed agent run loses nothing
    return {"prompt": (
        "Diego dictated the voice memo below on his phone. It is already saved in "
        "Hermes/Inbox/Voice Memos.md. Decide what it is and act on it: a task goes to "
        "Hermes/Inbox/Tasks.md as a `- [ ]` line, a code job becomes a Kanban card "
        "(`hermes-kanban create`), anything else stays where it is. "
        f"Today is {now:%Y-%m-%d}. Reply in one line with what you did.\n\nMemo:\n{text}"
    )}


def reel(p, now):
    return {"prompt": (
        "File this short video into the vault with the reel-to-note skill. "
        f"Today is {now:%Y-%m-%d}.\n\nURL: {url_of(p)}"
    )}


def summarize(p, now):
    note = text_of(p, required=False)
    return {"prompt": (
        "Read this page and write a note under Hermes/Clippings/ with its title, a short "
        "summary, the key points and the URL. "
        f"Today is {now:%Y-%m-%d}. Reply with the note's path and a two-line summary.\n\n"
        f"URL: {url_of(p)}" + (f"\nDiego's comment: {note}" if note else "")
    )}


def ask(p, now):
    return {"prompt": f"Diego asked this from his phone. Answer briefly, the reply goes to Telegram.\n\n{text_of(p)}"}


# Keep in step with phoneActions in parts/nixos/optional/ai/hermes-agent.nix (checked by hermes-phone).
ACTIONS = {
    "read-later": read_later,
    "memo": memo,
    "memo-smart": memo_smart,
    "reel": reel,
    "summarize": summarize,
    "ask": ask,
}

if __name__ == "__main__":
    try:
        payload = json.load(sys.stdin)
    except json.JSONDecodeError:
        fail("body is not JSON")
    if not isinstance(payload, dict):
        fail("body is not a JSON object")
    handler = ACTIONS.get(payload.get("action"))
    if handler is None:
        fail(f"unknown action: {payload.get('action')!r}")
    print(json.dumps(handler(payload, datetime.now())))
