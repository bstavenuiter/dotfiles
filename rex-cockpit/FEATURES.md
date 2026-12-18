# Rex cockpit features

What the Rex setup does today, by area. Add a line with every feature; change or remove it when the feature changes.

## Inbox

- **⌘I** (palette: Inbox) switches to the Inbox session and back. It lists merge requests to review, your Jira
  tickets by sprint and project, and your other merge requests. It is cached in `~/.local/state/rex-inbox/inbox.json`.
- In the Inbox, Enter on a Jira ticket row runs Start Ticket: it goes to the ticket's session, or starts one and switches
  to it. Enter on a merge request row opens it in the browser, and `o` opens any row in the browser. `c` on a ticket
  row, or on a merge request row whose title names a ticket, goes to a plain shell session for that key or makes one.
  Enter and `c` work through key bindings that read the selected row from `~/.local/state/rex-inbox/selected.json`
  and switch with `rex.client.perform`. Rex.app refuses that switch unless Remote Control is on (Settings, General).

## Tickets

- **⌘K** (palette: Tickets…) lists the Jira tickets from the inbox cache and the open REX tickets; a full key that is
  not listed is accepted too. Picking one goes to the session whose label starts with the key, or runs Start Ticket.
- **Start Ticket…** (palette; `rex do ticket_start key=<KEY> [project=<id>]`) goes to the session whose label starts
  with the key. If there is none, it finds the ticket's project in `~/.config/durable/projects/*.yaml`. When several
  project files claim the Jira project (SHR: sherlock and oldsherlock), it takes the one whose worktree exists, else asks
  which one, unless `project=<id>` names it. For a repo project without the worktree yet, it makes the worktree from the
  project file (bare layout: `{ticket:lower}.sherlock` beside `main`, else `.worktrees/<KEY>`) on branch
  `feature/<KEY>-<slug>` (slug from the ticket title in the inbox cache, or the key alone) from origin's main branch,
  without upstream. It runs the git commands in the new session's shell, so Rex does not wait on `git fetch`. It opens
  a session labelled with the key and starts Claude in auto mode (`--permission-mode auto`) with "Pick up KEY: read the
  ticket and restate its goal."
- A Claude SessionStart hook (`rex-claude-session`, registered in `~/.claude/settings.json`) records the ticket key
  of the folder name (`REX-4`, `DOOZER-1171.scooter`) or of the Rex session label to the Claude session id in
  `~/.local/state/rex-cockpit/claude-sessions.json`. Start Ticket runs `claude --resume <id>` for a recorded key,
  and a new Claude when there is none or the resume fails.
- `rex-claude-hooks` adds the Claude hooks the cockpit needs, listed in `rex-cockpit/claude-hooks.json`, to
  `~/.claude/settings.json`. It adds only the hooks that are missing and keeps all other hooks and settings.
  `--check` lists the missing hooks and exits 1, without a change.

## Rex tickets

- **⌃⌘T** (palette: New Rex Ticket…) asks what should change, the desired output and an optional description. It creates
  the beads issue `REX-<n>` (`bd create`, local only, not in git), makes the worktree `.worktrees/REX-<n>` on branch
  `rex/REX-<n>` and opens a session `REX-<n> <title>` with Claude working on the ticket.
- **⌃⌘⇧T** (palette: Rex Tickets…) lists the tickets, open ones first, then newest first. Picking one goes to its
  session, or opens one in its worktree (made again if it was removed) and resumes Claude with `claude --continue`.
- Agents and scripts make and open tickets without prompts: `rex do rex_ticket_new title=… output=… [description=…]`
  and `rex do rex_tickets key=REX-<n>`; these leave the app on the session it shows.
- **`rex-land`**, run in a ticket's worktree once its work is committed, rebases it onto the main checkout's branch,
  checks the config, fast-forwards the main checkout, runs `stow rex` and reloads Rex.

## Sessions

- A watcher (`watcher/watch.lua`, run with `rex do --all` and restarted at each config load) keeps the ticket key
  at the start of a renamed session label: a rename to `fix-login-redirect` becomes `DOOZER-1264 fix-login-redirect`.
  The key comes from the new label, the old label, or the folder name of a terminal in the session (the folder
  its program runs in, when the terminal reports none). Sessions without
  a ticket keep their name.
- **Next Waiting Session** (palette, no key) goes to the next session after the current one, in session order, whose
  program status is blocked or done. It wraps around, and does nothing when no other session waits.

## Panes

- **⌘G** opens lazygit in a floating pane in the focused pane's folder.
- The quick terminal drops down from the top of the tab and keeps its shell while hidden.
- **⌃H/J/K/L** move between panes, and pass through to nvim when it has a split in that direction.

## Sidebar

- **⌘B** (palette: Toggle Sidebar) opens and closes a right split of 30% beside the tab's terminals. It lists the
  markdown files in the focused terminal's folder (its git root, if it has one; the folder its program runs in, when
  the terminal reports none), newest first, under **Agent notes**
  and **Runbooks** (files with "runbook" in the name). A folder named for another ticket than the session's (from
  the folder name, else the session label) is left out, and so are `.git`, `node_modules` and `vendor`. j/k move, r
  refreshes (it also refreshes every 10 seconds), q closes. The sidebar takes the focus when it opens, so j/k work at
  once; closing it (⌘B or q) puts the focus back on the pane that had it before. ⌘B, because ⌘D is Rex's Split Pane Right. The split
  opens at its width and is not resized after, because auto balance is off.
- The sidebar's **For you** section, above Agent notes, lists the merge requests and Jira tickets of the tab's ticket
  key: your merge requests whose title names the key, in any repo (closed ones left out), and the tickets you made that
  name the key or are linked to it. Open merge requests and unresolved tickets come first, newest first within each;
  each row shows its state and age. `glab` and `jira` run in the background when the sidebar opens, once a minute and
  on r, and the result is cached in `~/.local/state/rex-cockpit/for-you-<KEY>.json`. Enter opens a row in the browser.
  When a fetch fails (`glab` or `jira` exits with an error), the For you header says why in red, with what to do,
  such as "GitLab: 401 Unauthorized. Renew the token: glab auth login". The old rows stay below it. The message goes
  once a fetch works again. "No result found" from `jira` is not an error.
- The sidebar's **Links** section, between For you and Agent notes, lists every URL the session's Claude printed,
  newest first. It reads the transcript of the Claude conversation of the tab's ticket key (from `claude-sessions.json`),
  else the newest transcript for the folder. A link to a merge request or ticket under For you is left out, and so is
  a create-merge-request link for a branch that has a merge request now. `jq` reads the transcript in the background
  at the same times as For you; the result is cached in `~/.local/state/rex-cockpit/links-<KEY>.json`. Enter opens a
  link in the browser.
- Every row under For you and Links starts with a coloured tag for its kind, in one column: **MR** (GitLab merge
  request), **Jira** (ticket), **CI** (GitLab pipeline or job) or **Link** (anything else). GitLab and Jira links show a
  short reference instead of the URL, such as `ci-templates!81`, `abby pipeline #182111` or `DOOZER-1312` (with its
  title under For you). Other links show the host and path.
- Enter on an **Agent notes** or **Runbooks** row converts the file with `pandoc` (GitHub flavor) into HTML with a
  GitHub style in `~/.local/state/rex-cockpit/notes/`, and shows it in a terminal-browser pane under the list. Another
  note replaces it in the same pane, and the page reloads when the file changes. In the note, a link to a markdown file
  opens in the same pane and other links open in the browser. q and ⌘B close the note pane with the sidebar.

## Action list

- When a Claude in Rex finishes a turn, its Stop hook (`rex-claude-actions`, registered in `~/.claude/settings.json`
  for Stop, UserPromptSubmit, Notification and PostToolUse) starts Haiku in the background. Haiku reads Claude's last
  message and writes the questions, decisions, reviews and steps only you can take to
  `~/.local/state/rex-cockpit/actions/<rex session id>.md`. A permission prompt is a step until Claude works again.
  A new prompt to Claude empties the list.
- A session with open steps has ` · N steps` at the end of its label, after the ticket key and name. The watcher
  updates it every 2 seconds and keeps it when the session is renamed.
- **⌘⇧A** (palette: Action List…) opens the focused session's list in nvim, in a floating pane
  (`rex-action-list`). Tick off steps with `[x]` and write answers after the `Answer:` line under each step, on as
  many lines as you like. `:wq` saves the ticks and sends all answers to that session's Claude as one message, only while
  Claude is at its prompt; otherwise it shows the answers and does not send them. `:cq` closes without changes.
  Haiku keeps each step under 60 characters.

## Reports

- The Claude hooks record sessions in `~/.local/state/rex-cockpit/`, one tab-separated line per event, for Claude
  in Rex only. `rex-claude-session` appends to `opened.tsv` when a new conversation starts (SessionStart `startup` or
  `clear`): time, Rex session id, ticket key or empty, folder, Claude session id. `rex-claude-actions` appends to
  `finished.tsv` at each Stop: the same fields and the topic, which is the Rex session label without the ticket key
  and the steps suffix. The time is in seconds since 1970. The hooks make no network calls.
- `reports/log.lua` reads the files back: `opened(from, to)` and `finished(from, to)` return the rows with
  `from <= time < to`.
- **Report** (palette, category Reports) opens a tab in the current session with a terminal view
  (`reports/view.lua`, run with `rex do`) with five modes: d Day, w Week, m Month, y Year and t Trend. It opens in Day mode.
  [ and ] go back and forward (a day, week, month, year, or 4 weeks in Trend), r loads or counts again, q closes
  the tab.
  - **Day** (`today/day.lua`) is what was done that day, newest first in each group: your merge requests merged or
    opened that day in any repo (`glab`), Jira tickets assigned to you that went to done (`jira`), REX tickets closed
    that day (`bd list`) and Claude sessions that finished a turn, with their topic (`finished.tsv`). Each row has a
    kind tag like the sidebar: **MR**, **Jira**, **REX** or **Claude**. Local rows show at once; GitLab and Jira run in
    the background and fill in when they answer. j/k move, Enter opens a merge request or Jira ticket in the browser,
    goes to a Claude session (if it is still open) or goes to a REX ticket's session. Enter works through a key
    binding, like the Inbox, with the selected row in `~/.local/state/rex-cockpit/today-selected.json`, which only
    exists in Day mode.
  - **Week**, **Month** and **Year** (`reports/periods.lua`) show the same counts as Statistics, from the same code
    (`reports/counts.lua`), with no list of items: Week has a column per day, Monday to Sunday; Month has a column per
    Monday-to-Sunday week that touches the month (only its days in the month); Year has a column per month. Each count
    has a total. In a narrow tab the columns get narrower. Local counts show at once; GitLab and Jira fill in in the
    background. Jira runs one query per calendar month, because `jira` returns at most 100 tickets per query and
    ignores the start of a page.
  - **Trend** (`reports/trend.lua`) shows whether the amount of work changes over time: a line chart in Braille
    characters for MRs merged, MRs opened, Jira done and Claude sessions done, one point per full week over 26 weeks
    (the current week is left out, because it is not over), each scaled to its own busiest week, with its maximum and
    average per week and the months under the last chart. The charts fill the width and height of the tab.
- **`rex-cockpit-worked-on [offset]`** prints, as JSON, what the cockpit saw you work on that day (0 today, -1
  yesterday), in the format of `argus worked-on`: REX tickets landed as done (kind `argus-ticket`, which the nvim
  `WorkedOn` command reads) and Claude sessions that finished a turn, each with its ticket key and Jira link.
- **Statistics** (palette, category Reports) opens a tab in the current session with a terminal view
  (`reports/statistics_view.lua`, run with `rex do`, with the counts in `reports/counts.lua`) of the last 30 days.
  Each count has its own colour, a bar per day in block characters (scaled to its busiest day, `·` for none), and its
  totals for the last 7 days and today: your
  merge requests opened and merged (`glab`, any repo), sessions opened and done (from `reports/log.lua`; a Claude
  session counts done once a day), Jira tickets you reported and tickets assigned to you that went to done (`jira`),
  and REX tickets created and done (`bd list`: when the issue was created and closed). Local counts show at once; GitLab and Jira fill in in the background, or show why
  they failed in red. r counts again, q closes the tab.
- Patterns is left out for now.

## Git

- **Create Worktree…** (palette; `rex do create_worktree name=… [valet=…] [base=…] [dir=…]`) makes a worktree of the
  repo the focused terminal is in, as a child of the repo's main folder (the one holding `.bare` or `.git`), such as
  `~/code/sam-server/TICKET-1232.sam-server`. It asks the name, the Valet name after the dot (empty leaves the dot out) and the branch to start from (origin's default branch). The branch is
  `feature/<name>`, or the name as is when it has a `/`, without upstream. A branch that exists here or on origin is
  checked out as is. A new tab fetches origin, makes the worktree and leaves a shell in it. The Valet name defaults to
  the main folder's name only when Valet serves the app: the main folder is a parked path, or a link in
  `~/.config/valet/Sites` ends in `.<main folder>`. Otherwise it defaults to empty.

## GitLab

- **Open Merge Request for Current Branch** (palette) opens the branch's merge request, or GitLab's page to make one.

## Open in browser

- **Open Jira Ticket** (palette) opens the Jira ticket of the focused tab: the key at the start of the tab label, else
  in the terminal's folder name or its git root, else at the start of the session label. A terminal that reports no
  folder uses the folder its program runs in.
- **Open Last Link** (palette) opens the newest link the focused session's Claude printed, read as the sidebar's Links.
- **Open App in Browser** (palette) opens the Laravel Valet site of the folder the focused terminal is in, for example
  `https://main.sherlock.test`: a linked site (`valet link`) or a folder of a parked path, https when Valet secured it.
- Each one says why when there is nothing to open. They open with the macOS `open` command.

## Projects

- **⌘J** (palette: Folders…) lists every folder in `~/code` and `~/code/gcp-tf-managed`, read with `find` when it
  opens. A folder shows the label of its session. Picking one goes to that session, or makes a new session there.
  A session matches a folder when a terminal in it is in that folder; a terminal in the folder itself wins over the
  label equal to the folder name, which wins over a terminal in a subfolder.
