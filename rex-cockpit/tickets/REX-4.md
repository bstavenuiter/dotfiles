# REX-4: Resume by ticket key

Status: open

## Desired output

A Claude SessionStart hook records ticket key to Claude session id in ~/.local/state/rex-cockpit/. Starting a ticket that has a recorded id runs claude --resume <id> instead of a new Claude.

## Description

Phase 2 of rex-cockpit/PLAN.md. The key comes from the Rex session label or the worktree folder name. A parallel ticket (Start a ticket) builds the action ticket_start in rex/.config/rex/tickets/; hook into its Claude command function after it lands, and rebase with rex-land if it moved. Keep the hook fast.
