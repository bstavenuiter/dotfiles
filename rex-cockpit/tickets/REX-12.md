# REX-12: Inbox lists the tickets of other Jira projects

Status: open

## Desired output

The Inbox Work section lists my open tickets in projects other than the jira CLI's board project (APT, SHR, …) again. Checked: the Inbox shows at least one SHR or other non-board ticket that jira lists for me.

## Description

Found in REX-10: jira issue list -q always puts project="<default>" AND in front of the query, so the Inbox's other-projects query (… AND project != <board>) never matches anything. REX-10 got around it in sidebar/for_you.lua by starting the query with created is EMPTY OR (…). Fix it in inbox/sources.lua; reuse the same way if it fits.
