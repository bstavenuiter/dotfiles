# REX-7: ⌘J folder jump

Status: done

## Desired output

⌘J shows a picker over every folder under ~/code and under ~/code/gcp-tf-managed. Picking a folder goes to the session that is open in that folder, or makes a new session there when there is none. ⌘J no longer runs Next Waiting Session; that action stays in the palette with no key. The per-folder Open Session actions of integrations/projects.lua are replaced by the picker. FEATURES.md names the key.

## Description

This works like cmd+j in my old tmux setup. Match a session to a folder by the folder of its blocks, not only by its label. Read the folder list fast, never from a slow process. A folder that has a session can show that in the list.
