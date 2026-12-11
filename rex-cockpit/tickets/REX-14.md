# REX-14: Sidebar: read a note

Status: open

## Desired output

Enter on an Agent notes or Runbooks row of the sidebar (⌘B) converts the markdown file with pandoc into HTML styled like GitHub (16px text, rules under headings, code blocks, bordered tables) and shows it in a terminal-browser pane under the sidebar list. A second note replaces the first in the same pane. The page reloads when the file changes. Links in the note: a markdown file opens in the same pane, anything else in the browser. FEATURES.md says so.

## Description

Last of four sidebar tickets (rex-cockpit/PLAN.md phase 3). pandoc is /opt/homebrew/bin/pandoc; the Rex server's PATH has no Homebrew. Read the terminal-browser skill (~/.claude/skills/terminal-browser/SKILL.md). Write the HTML under ~/.local/state/rex-cockpit/, not in the session's folder.
