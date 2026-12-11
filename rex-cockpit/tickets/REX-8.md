# REX-8: Inbox rows start or jump to a ticket session

Status: open

## Desired output

Enter on a Jira ticket row in the Inbox goes to the session of that ticket when one is open, and otherwise starts one with ticket_start. FEATURES.md says so.

## Description

ticket_start (REX-3) already selects an open session whose label starts with the key, and resumes Claude (REX-4). The labels keep the key after a rename (REX-6). Reuse ticket_start; do not copy its logic. Leave the merge request rows as they are.
