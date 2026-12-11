# REX-17: Action list: what Claude needs from me

Status: open

## Desired output

When a Claude in Rex finishes a turn (Stop hook), Haiku reads its last message in the background and writes the questions, decisions, reviews and steps only I can take to ~/.local/state/rex-cockpit/actions/<rex session id>.md; a permission prompt is a step until Claude works again, and a new prompt to Claude empties the list. A session with open steps has ' · N steps' at the end of its label (the ticket key stays first). Cmd+Shift+A (palette: Action List…) shows the focused session's steps with rex.ui.pick multiple to tick them off; then it asks an answer for each unticked step it should answer (rex.ui.input, empty skips) and sends all answers to that session's Claude as one message, only while Claude is at its prompt. FEATURES.md says so.

## Description

Port of the Argus action list: see 'Action list' in ~/code/Argus/FEATURES.md and the Haiku prompt in ~/code/Argus/cockpit/session/src/main.rs (from line 767, derive-actions at 884: claude -p --model haiku --no-session-persistence --tools '' --strict-mcp-config --disable-slash-commands). Never block the Stop hook: start Haiku detached. The watcher (watcher/watch.lua) already rewrites labels; keep the key and the steps suffix working together. Check cmd+shift+a is free with rex keymap.
