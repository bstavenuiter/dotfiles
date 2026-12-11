# REX-9: Sidebar pane with agent notes

Status: done

## Desired output

A key opens and closes a right split of about 30% beside the tab's terminal (check rex keymap for a free key; Argus used cmd+d). The split runs a rex do list for the tab's ticket, built like the inbox view: an Agent notes section and a Runbooks section (markdown files with runbook in the name), the markdown files in the session's folder, newest first, with folders named for other tickets left out. j/k move; Enter does nothing yet. FEATURES.md names the key.

## Description

Phase 3 of rex-cockpit/PLAN.md, the first of four sidebar tickets: later ones add For you (MRs and tickets), Links from the Claude transcript, and Enter to read a note in terminal-browser. Make the list easy to extend with sections. Port the folder rules from ~/code/Argus/FEATURES.md (Documents).
