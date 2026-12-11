# REX-25: Week report

Status: open

## Desired output

The palette action Week (category Reports) opens a terminal tab in the current session, built like Today and Statistics (rex do). It shows the counts for one calendar week, Monday to Sunday, starting with the current week. The counts are the same as in Statistics: MRs opened and merged, sessions opened and done, Jira tickets reported and done, and REX tickets created and done. Each count has a total for the week and a number per day (Mon … Sun). Local counts show at once, and GitLab and Jira fill in later in the background. [ and ] go a week back and forward, r counts again, and q closes the tab. FEATURES.md says so.

## Description

Reuse the counting code of Statistics (reports/) and do not copy it. This report is for counts only, with no list of items: Today already lists them.
