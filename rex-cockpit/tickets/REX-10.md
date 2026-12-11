# REX-10: Sidebar: MRs and tickets

Status: open

## Desired output

The sidebar (⌘B) has a For you section above Agent notes: the merge requests of the tab's ticket key (glab: mine whose title names the key, in any repo; closed ones left out) and the Jira tickets made from it (jira: mine that name the key or are linked to it). Open merge requests and unresolved tickets first, newest first within each, each row with its state. They are fetched in the background, never blocking the list, and cached in ~/.local/state/rex-cockpit/. Enter on a row opens it in the browser. FEATURES.md says so.

## Description

Second of four sidebar tickets (rex-cockpit/PLAN.md phase 3). Add it as a section in rex/.config/rex/sidebar/sections.lua. The inbox's sources.lua already calls glab and jira; reuse what fits. The Rex server's PATH has no Homebrew. Port the For you rules from ~/code/Argus/FEATURES.md (Documents).
