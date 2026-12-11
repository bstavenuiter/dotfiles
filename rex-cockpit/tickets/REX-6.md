# REX-6: Ticket key stays in renamed session labels

Status: done

## Desired output

Claude can still rename its Rex session. When the session belongs to a ticket (a Jira key such as DOOZER-1264 or a REX key), its label always starts with that key, for example "DOOZER-1264 fix-login-redirect". ⌘K, ticket_start and resume then find the session after a rename. Sessions without a ticket keep the name Claude gives them.

## Description

The Rex SessionStart hook tells Claude to run rex session rename <label>, which drops the key that ticket_start put in the label. Take the key from the old label, the worktree or folder name (as the REX-4 hook rex-claude-session does). Prefer a fix in this repo (for example a rex.on handler in the watcher that puts the key back after a rename) over changes to files that this repo does not manage. Also check how session labels flow into ⌘K, ticket_start and ⌘J.
