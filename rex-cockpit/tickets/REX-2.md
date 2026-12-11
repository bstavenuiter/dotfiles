# REX-2: ⌘K ticket picker

Status: open

## Desired output

⌘K lists the cached Jira tickets and the open REX tickets. A full key that is not listed is accepted too. Picking one goes to the session whose label starts with that key; if there is none, it runs the action ticket_start with key=<KEY> when that action exists.

## Description

Phase 2 of rex-cockpit/PLAN.md. Use rex.ui.pick with allow_other. Read the Jira tickets from the inbox cache, never from Jira itself. Put the code in rex/.config/rex/tickets/. The action ticket_start comes from a parallel ticket (Start a ticket); do not build it here.
