# REX-23: Today view

Status: open

## Desired output

Palette action Today (category Reports) opens a terminal view (rex do, built like the inbox view, no browser) in a new tab of the current session: what I did today, newest first in each group, each row with a kind tag like the sidebar (MR, Jira, REX, Claude): my merge requests merged or opened today in any repo (glab), Jira tickets assigned to me that went to done today (jira), REX tickets landed as done today (git log of the dotfiles main checkout), and Claude sessions that finished a turn today with their topic (reports log from REX-22). Local rows show at once; GitLab and Jira fill in when they answer, in the background. j/k move, Enter opens the row (GitLab or Jira in the browser, a session goes to it), [ and ] go a day back and forward, q closes. A command rex-cockpit-worked-on [offset] prints the same day as JSON (0 today, -1 yesterday) like argus worked-on, so the nvim WorkedOn command can switch to it. FEATURES.md says so.

## Description

Second of three phase 5 tickets. Port Today and argus worked-on from ~/code/Argus/FEATURES.md. Terminal only: no terminal-browser. Read how the nvim WorkedOn command calls argus worked-on (nvim/.config/nvim) and match the JSON it expects; do not change nvim in this ticket.
