# REX-13: Sidebar: links from Claude

Status: open

## Desired output

The sidebar (⌘B) has a Links section between For you and Agent notes: every URL the session's Claude printed, newest first, found in the transcript of the Claude conversation of the tab's ticket key (claude-sessions.json from REX-4, else the newest transcript for the folder). Links to merge requests or tickets already under For you are left out, and so is a create-merge-request link for a branch that has a merge request now. Enter opens the link in the browser. The one-time resize in sidebar/view.lua is removed, because auto balance is off and the split opens at the right width. FEATURES.md says so.

## Description

Third of four sidebar tickets (rex-cockpit/PLAN.md phase 3). Add it as a section in sidebar/sections.lua. Port the Links rules from ~/code/Argus/FEATURES.md (Documents). Never block the list: read the transcript in the background.
