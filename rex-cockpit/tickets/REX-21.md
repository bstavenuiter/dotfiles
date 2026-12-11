# REX-21: Create worktree

Status: open

## Desired output

Palette action Create Worktree… (category Git): for the repo the focused terminal is in (its folder or a parent), it asks the name, the Valet name after the dot (default: the main folder's name; empty leaves the dot out) and the branch to start from (default: origin's default branch). It makes the worktree as a child of the repo's main folder, the one holding .bare or .git, for example ~/code/sam-server/TICKET-1232.sam-server, on branch feature/<name> (or the name as is when it has a /), without upstream; a branch that exists here or on origin is checked out as is. Then it opens a new tab with a shell in the worktree. FEATURES.md says so.

## Description

Port of Create worktree in ~/code/Argus/FEATURES.md (Command palette). Ask the three questions with rex.ui.input. Accept them as arguments too, so it runs without prompts. Test it on a scratch repo, not on a real project.
