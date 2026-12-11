# REX-11: Start Ticket makes the worktree and asks the project

Status: open

## Desired output

Start Ticket for a key of a Jira project that several project files claim (SHR: sherlock and oldsherlock) asks which project with rex.ui.pick, or takes project=<id> as an argument. For a repo project it makes the worktree from the project file (bare layout: {ticket:lower}.sherlock beside main, else .worktrees/<KEY>) on branch feature/<KEY>-<slug> from origin's main branch without upstream, when it does not exist yet, and starts Claude there with --permission-mode auto. Tested: SHR-4080 starts in ~/code/sherlock-laravel/shr-4080.sherlock in auto mode. FEATURES.md says so.

## Description

Found by a test on 2026-12-11: SHR-4086 and SHR-4080 both opened in ~/code/sherlock/main (oldsherlock.yaml sorts first), with no worktree, and Claude was not in auto mode there. Argus did this right: see Tickets in ~/code/Argus/FEATURES.md. The slug can come from the ticket title in the inbox cache, or the key alone. inbox/tickets.lua has directory(). Close the SHR-4080 session first if it is still in ~/code/sherlock/main.
