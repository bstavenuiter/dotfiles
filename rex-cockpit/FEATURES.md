# Rex cockpit features

What the Rex setup does today, by area. Add a line with every feature; change or remove it when the feature changes.

## Inbox

- **⌘I** (palette: Inbox) switches to the Inbox session and back. It lists merge requests to review, your Jira
  tickets by sprint and project, and your other merge requests. It is cached in `~/.local/state/rex-inbox/inbox.json`.

## Rex tickets

- **⌃⌘T** (palette: New Rex Ticket…) asks what should change, the desired output and an optional description. It writes
  `rex-cockpit/tickets/REX-<n>.md`, commits only that file, makes the worktree `.worktrees/REX-<n>` on branch
  `rex/REX-<n>` and opens a session `REX-<n> <title>` with Claude working on the ticket.
- **⌃⌘⇧T** (palette: Rex Tickets…) lists the tickets, open ones first, then newest first. Picking one goes to its
  session, or opens one in its worktree (made again if it was removed) and resumes Claude with `claude --continue`.
- Agents and scripts make and open tickets without prompts: `rex do rex_ticket_new title=… output=… [description=…]`
  and `rex do rex_tickets key=REX-<n>`; these leave the app on the session it shows.
- **`rex-land`**, run in a ticket's worktree once its work is committed, rebases it onto the main checkout's branch,
  checks the config, fast-forwards the main checkout, runs `stow rex` and reloads Rex.

## Panes

- **⌘G** opens lazygit in a floating pane in the focused pane's folder.
- The quick terminal drops down from the top of the tab and keeps its shell while hidden.
- **⌃H/J/K/L** move between panes, and pass through to nvim when it has a split in that direction.

## GitLab

- **Open Merge Request for Current Branch** (palette) opens the branch's merge request, or GitLab's page to make one.

## Projects

- **Open Session: <folder>** (palette) for each folder in `~/code` and `~/code/gcp-tf-managed` goes to its session,
  or makes one there.
