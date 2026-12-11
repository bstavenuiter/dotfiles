# REX-20: Open actions: Jira ticket, last link, app in browser

Status: done

## Desired output

Three palette actions under the category Open in browser: Open Jira Ticket opens the ticket of the focused session (the key at the start of its label, or in its folder name) in Jira; Open Last Link opens the newest link the focused session's Claude printed (reuse the sidebar's links reading); Open App in Browser opens the Laravel Valet site of the folder the focused terminal is in (a linked site from valet links, or a folder of a parked path; https when Valet secured it), for example https://main.sherlock.test. Each says why when there is nothing to open. They open with the macOS open command. FEATURES.md says so.

## Description

Port of the same commands in ~/code/Argus/FEATURES.md (Command palette). Put them in one new module. Valet keeps its config in ~/.config/valet/config.json (paths, tld) and links in ~/.config/valet/Sites; secured sites have a cert in ~/.config/valet/Certificates.
