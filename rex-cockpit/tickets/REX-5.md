# REX-5: ⌘J next waiting session

Status: done

## Desired output

⌘J goes to the next session whose program_status is blocked or done, after the current one in session order, and wraps around. With none, it does nothing.

## Description

Phase 2 of rex-cockpit/PLAN.md. Use the session list from the Rex API, not a slow process. Check that ⌘J is free with rex keymap first.
