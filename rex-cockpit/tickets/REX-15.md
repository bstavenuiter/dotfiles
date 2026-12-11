# REX-15: Sidebar rows say what they are

Status: open

## Desired output

Every row under For you and Links in the sidebar (⌘B) starts with a short coloured tag for its kind: MR (GitLab merge request), Jira (ticket), CI (GitLab pipeline or job), or Link (anything else). GitLab and Jira rows show a short reference, not the raw URL: tf-gcp-landingzone!126, ci-templates!81, abby pipeline #182111, DOOZER-1312 with its title when known; Link rows show the host and path. The tags line up in one column. FEATURES.md says so.

## Description

The user cannot tell GitLab links from Jira links in the sidebar (screenshot of DOOZER-1312 on 2026-12-11: For you shows abby!218 with only 'merged'; Links shows raw gitlab.leadsio.dev URLs). Use plain text tags, not Nerd Font icons, unless the terminal font is known to have them. Sections are in sidebar/sections.lua, for_you.lua and the links section.
