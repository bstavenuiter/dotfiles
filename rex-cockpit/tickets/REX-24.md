# REX-24: Statistics view

Status: done

## Desired output

Palette action Statistics (category Reports) opens a terminal view (rex do, no browser) in a new tab of the current session with the last 30 days: merge requests opened and merged (glab), sessions opened and done (reports log from REX-22, a session counts done once a day), Jira tickets I created and that went to done (jira), and REX tickets created and done (git log of the dotfiles main checkout). Each count has its own colour, a bar per day drawn with block characters, and its totals for the week and today. Local counts show at once; GitLab and Jira fill in in the background. r counts again, q closes. FEATURES.md says so.

## Description

Third of three phase 5 tickets. Port Statistics from ~/code/Argus/FEATURES.md. Terminal only: no terminal-browser. The Today view (other ticket, running at the same time) reads the same sources; put shared fetch code in reports/ only if it lands first, else keep it local.
