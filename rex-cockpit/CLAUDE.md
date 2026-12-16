# Rex cockpit

The Argus features, built as Rex config in Lua. The plan is `rex-cockpit/PLAN.md`, the feature list is
`rex-cockpit/FEATURES.md`, and the Argus list to match is `~/code/Argus/FEATURES.md`.

## Layout

- `rex/.config/rex/` is the stow package Rex loads: `init.lua` has one `require` line per module.
- `rex/.local/bin/` holds scripts, such as `rex-land`.
- The tickets are local beads issues (`bd`, in `.beads/`, not in git): `bd show REX-<n>`. Each one is worked in
  `.worktrees/REX-<n>` on branch `rex/REX-<n>`.
- `~/.config/rex` links to the main checkout, so a worktree has no effect until it lands.

## Working on a REX ticket

1. Read the Lua API before you guess: `rex __internal skill`, `https://www.superlogical.com/rex/docs/reference/lua.md`,
   `rex api describe <method>`.
2. Check the worktree's config: `rex config check "$PWD/rex/.config/rex/init.lua"`. It exits 1 on errors.
3. Commit only your own files. Message: `rex: REX-<n> <what and why>`. When the desired output is met, run
   `bd close REX-<n>`.
4. Run `rex-land`. It rebases onto the main checkout's branch, checks the config, fast-forwards, runs `stow rex` and
   `rex config reload`. If it says the branch moved, run it again.

## Rules

- Speed first: never block an action on Jira, GitLab or another slow process. Use `rex.exec.start` or the watcher,
  and cache results as JSON in `~/.local/state/rex-cockpit/`.
- `rex.ui.*` only works inside an action's `run`. `rex.on` only works in scripts run with `rex do`.
- The Rex server's PATH has no Homebrew: pass `env = { PATH = "/opt/homebrew/bin:..." }` for `glab`, `jira` and others.
- No feature beyond what the ticket asks. Every feature gets its line in `FEATURES.md` in the same commit.
- Give every action a `category`.
- The main checkout often has other uncommitted work. Never stage, stash or reset files that are not yours.
