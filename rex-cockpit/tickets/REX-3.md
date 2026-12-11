# REX-3: Start a ticket

Status: done

## Desired output

An action ticket_start (palette, args key) finds the folder or worktree of a ticket from inbox/tickets.lua and ~/.config/durable/projects/*.yaml, opens a session labelled with the key there, and starts Claude with "Pick up KEY: read the ticket and restate its goal." A session whose label starts with the key is selected instead.

## Description

Phase 2 of rex-cockpit/PLAN.md. Put the code in rex/.config/rex/tickets/. A parallel ticket (⌘K ticket picker) calls ticket_start key=<KEY>, and another (Resume by ticket key) will change how Claude starts, so keep the Claude command in one small function. Check with a DOOZER ticket (folder, no worktree) and a repo ticket (worktree).
