# REX-18: Claude hooks for Rex come from dotfiles

Status: open

## Desired output

rex/.local/bin/rex-claude-hooks adds every Claude Code hook the Rex cockpit needs (rex-claude-session on SessionStart; rex-claude-actions on Stop, UserPromptSubmit, Notification and PostToolUse; Rex's own rex __internal session-start) to ~/.claude/settings.json with jq. The hook list is a file in the repo. Running it twice changes nothing, other hooks and settings stay as they are, and --check lists what is missing (exit 1) without writing. The dotfiles README names it as a setup step after stow. Checked: --check passes on this Mac; on a copy of settings.json without the Rex hooks, it adds them.

## Description

REX-4 and REX-17 added their hooks to ~/.claude/settings.json by hand. That file is not in any repo and holds other tools' hooks (cw, herdr, tableplus), so do not stow it. Write to a temp file and move it into place.
