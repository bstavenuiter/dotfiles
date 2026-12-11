# REX-22: Record opened and finished sessions

Status: open

## Desired output

The Claude hooks append one tab-separated line per event to ~/.local/state/rex-cockpit/opened.tsv (SessionStart of a new conversation: time, Rex session id, ticket key or empty, folder, Claude session id) and finished.tsv (Stop: time, Rex session id, ticket key or empty, folder, Claude session id, topic = the Rex session label without the key and steps suffix). A small Lua module (for example reports/log.lua) reads them back filtered by a time range. The hooks stay fast (no network, no Haiku). rex-claude-hooks still installs every hook needed. rex-cockpit/PLAN.md phase 5 says: Today and Statistics are terminal views (rex do, like the inbox), Patterns is left out for now. FEATURES.md says so.

## Description

First of three phase 5 tickets; Today and Statistics come after it and read these files. Argus did the same with ~/.local/state/argus/finished.tsv and opened.tsv (see Command palette in ~/code/Argus/FEATURES.md). Extend the existing hook scripts rex-claude-session and rex-claude-actions rather than adding new hooks where that fits.
