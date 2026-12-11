# REX-16: Sidebar takes the focus when it opens

Status: open

## Desired output

⌘B opens the sidebar with the keyboard focus in the sidebar list, so j/k work at once. Closing it (⌘B or q) puts the focus back on the pane that had it before. FEATURES.md says so instead of 'focus stays in your terminal'.

## Description

User request on 2026-12-11. REX-9 kept the focus in the terminal on purpose; change that. REX-15 is changing the sidebar's sections at the same time, so keep the change to sidebar/init.lua and the focus line in FEATURES.md.
