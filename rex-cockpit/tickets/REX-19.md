# REX-19: Sidebar says when For you cannot fetch

Status: open

## Desired output

When the For you fetch fails (glab or jira exits with an error, for example GitLab answers 401), the For you header in the sidebar (⌘B) says so in red with the reason and what to do, such as 'GitLab: 401 Unauthorized. Renew the token: glab auth login'. The old rows stay below it. The message goes once a fetch works again. 'No result found' from jira is not an error. FEATURES.md says so.

## Description

Argus shows the same message on its Inbox card (see Inbox in ~/code/Argus/FEATURES.md). The fetch is in sidebar/for_you.lua: collect() keeps the old rows and drops the error. Test it with a failing command, for example a bad GLAB token in the env.
