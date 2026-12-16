# Rex cockpit: Argus in Rex

The goal: the Argus features I use, built as Rex config (Lua) in this repo. Argus keeps running beside it.
The feature list to match is `~/code/Argus/FEATURES.md`.

## What Rex already gives

| Argus | Rex |
|---|---|
| Session daemon, restore, `claude --resume` | Rex server, session restore, resume rules |
| Agent state (working / blocked / done) | Claude Code reports OSC 7501 to Rex; shown in the session picker and tab headers |
| `argus-session new/split/send/title` | the `rex` CLI and the Rex skill |
| Splits, ⌃H/⌃L, lazygit popup, themes | built in, or already in `init.lua` and `integrations/` |
| ⌘⇧P / ⌘P palette | Rex palette; every action gets a `category` |
| Inbox (⌘I) | `~/code/rex-addons/inbox` (moves here in phase 0) |
| Open MR | `integrations/gitlab.lua` |
| ⌘⇧R reload | `rex config reload`: no build, sessions untouched |

## Layout in this repo

```
rex/                         stow package -> ~
  .config/rex/
    init.lua                 one require line per module
    integrations/            gitlab, projects, quick_terminal, lazygit (as now)
    inbox/                   moved from ~/code/rex-addons
    tickets/                 ⌘K, start/resume a ticket, folder picker, ⌘J
    sidebar/                 links, MRs, tickets, notes for one ticket tab
    actions/                 ⌘⇧A action list
    meta/                    New Rex ticket
    watcher/                 background `rex do` script: caches, notifications
    reports/                 session log reader, Today, Statistics
  .local/bin/rex-land        land a REX ticket worktree and reload
rex-cockpit/                 not a stow package
  PLAN.md, FEATURES.md, CLAUDE.md
.beads/                      REX tickets as beads issues, local only (in .git/info/exclude)
.worktrees/REX-<n>           one worktree per REX ticket (gitignored)
```

`~/.config/rex` links to the main checkout, so a ticket's worktree has no effect until it lands.
`rex-config` (beads) goes.

## Rules

- Never block an action on I/O: Jira and GitLab go through `rex.exec.start` or the watcher, into JSON caches
  in `~/.local/state/rex-cockpit/`.
- `rex.on` works only in scripts, so event handling lives in the watcher, which runs in a hidden tab of the
  Inbox session.
- Every feature gets its line in `rex-cockpit/FEATURES.md` in the same commit.
- Commit only the files of the change: the main checkout often has other uncommitted work.

## Phases

### 0. Foundation

- Move `~/code/rex-addons/inbox` to `rex/.config/rex/inbox`; drop the `package.path` line and the `rex-config` setup.
- Add `rex-cockpit/CLAUDE.md` (how to reload, how to check, the rules) and `FEATURES.md`.
- Give every action a category. Add `.worktrees/` to `.gitignore`.
- Check: `rex config check` reports no errors; ⌘I opens the inbox.

### 1. Improve the setup from inside it

- **New Rex ticket** (palette): asks "what" and "desired output" with `rex.ui.input`, creates
  the beads issue `REX-<n>` (`bd create`), makes `.worktrees/REX-<n>` on `rex/REX-<n>`,
  and opens a session labelled `REX-<n> <title>` with Claude on it.
- **Rex tickets** (palette): open ones first; Enter goes to the session or resumes it.
- **`rex-land`**: rebase the ticket branch onto `main`, fast-forward the main checkout, `rex config reload`.
- In a worktree, Claude checks its change with `REX_CONFIG=<worktree>/rex/.config/rex/init.lua rex config check`.
- Check: make REX-1 from the palette, land it, see it live; other sessions keep running.

### 2. Tickets and sessions

- **⌘K**: `rex.ui.pick` over the cached Jira tickets and the open REX tickets; `allow_other` accepts a full key
  that is not listed.
- **Start a ticket**: `inbox/tickets.lua` and `~/.config/durable/projects/*.yaml` find the folder or worktree;
  Claude starts with "Pick up KEY: read the ticket and restate its goal." A session whose label starts with
  the key is selected instead.
- **Resume**: a SessionStart hook records key → Claude session id; reopening runs `claude --resume <id>`.
- **⌘J**: the next session whose `program_status` is blocked or done.
- **⌘N / ⌘⇧N**: one folder picker over `~/code`, the `doozer` ticket folders and `gcp-tf-managed`; replaces the
  per-folder actions of `projects.lua`.
- Inbox rows start the ticket's session.
- Check: a DOOZER ticket (folder, no worktree) and a repo ticket (worktree) start, close, reopen and resume.

### 3. Sidebar

- A right split (about 30%) per ticket tab, toggled by a key. A `rex do` list like the inbox (j/k, Enter):
  - **For you**: the ticket's MRs (`glab`) and the tickets made from it (`jira`)
  - **Links**: URLs from the session's Claude transcript
  - **Agent notes**, **Runbooks**: markdown in the session's folder, newest first
- Enter on an MR or ticket: `rex open`. Enter on a note: markdown to HTML with a GitHub stylesheet, shown in a
  terminal-browser pane under the list; it reloads when the file changes.
- Port the Argus filters: other tickets' folders, closed MRs, links already listed.
- Check: in a ticket session the sidebar lists its MR, Claude's links and its notes; a note renders.

### 4. Attention

- **⌘⇧A**: port the Stop hook in which Haiku lists what Claude needs from me. `rex.ui.pick` with `multiple`
  ticks steps off; `rex.ui.input` takes an answer; `rex send --submit` sends the answers.
- Open steps show in the session label: `DOOZER-1264 · 2 steps`.
- The watcher sends a macOS notification when a session I am not on becomes blocked.

### 5. Extras

- Create worktree, Open Valet site, Open Jira ticket, Open last link.
- The Claude hooks record opened and finished sessions in `opened.tsv` and `finished.tsv`.
- Today and Statistics are terminal views (`rex do`, like the inbox) that read these files.
- Patterns is left out for now.

## Limits

- No custom widgets: no cards, icons, drag to reorder or badges. Labels and Rex's indicators carry the state.
- Prompts ask one field at a time; no image paste into a form.
- The sidebar is a terminal list: fast, less polished than Argus's panel.
