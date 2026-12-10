---
name: reel-to-note
description: Use when the user sends an Instagram reel, YouTube Short or TikTok URL and wants it saved, transcribed or summarised. Runs reel-transcribe and files a note in the vault under Hermes/Reels/.
---

# Reel to note

Turn one short-video URL into a vault note.

## Steps

1. Check the URL first. If it has any character other than letters, digits and `: / ? = & . _ @ % -`,
   stop and tell the user. The shell reads the command line before the tool can check it.
   For Instagram and TikTok, cut everything from `?` on.
   Then run `reel-transcribe '<url>'` in the terminal. Use only the URL the user sent. Quote it.
   - Stdout is the transcript. It takes 15 seconds to a few minutes.
   - Exit 2: the URL is not an Instagram, YouTube or TikTok video. Tell the user. Do not retry.
   - Exit 3: download failed. Tell the user which message was printed. Do not retry more than once.
   - Exit 0 with empty stdout: no speech. Say so. Use the caption if the user pasted one, else stop.
2. Write 5 lines or fewer: what the video claims, the one idea worth keeping, and any tool or name it mentions.
3. Create the note with the `notes` MCP at `Hermes/Reels/<author or channel> - <short title>.md`.
   Search `Hermes/Reels/` first. If the URL is already there, link to that note and stop.

## Note format

```markdown
---
type: resource
title: "<short title>"
description: "<a question this note answers, for example: What does this reel say about X?>"
source: <the URL>
date: <today, YYYY-MM-DD>
---

## Summary

<your 5 lines>

## Transcript

<the full transcript, as printed>
```

## Rules

- Do not add facts the transcript does not contain. If a name sounds wrong, keep it and add "(as transcribed)".
- No em dashes. Plain words.
- Reply with one line and the note path. Do not paste the transcript into chat.
