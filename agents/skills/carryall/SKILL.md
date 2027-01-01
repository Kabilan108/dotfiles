---
name: carryall
description: Use the `carry` CLI to transfer a file between machines on the fleet or retrieve a file the user shared through Carryall.
---

# Carryall

- **Transfer a file.** Run `carry put <file>` on one machine, then pass the `/f/...` link it prints to `carry get` on the other.
- **Retrieve a shared file.** Pass the user's link to `carry get`. If they only described the file, run `carry find <words>` and use the link from the result.

Items are deleted after 14 days. Use `--keep` when the user asks, or when you judge the file will be needed for longer. It keeps every version of the item.

Delete only what you added or the user asked you to remove. Deletion is permanent.

## Names

Most transfers don't need a name. Use `--as <name>` to name something new. Use `--update <name>` when you'll keep replacing the same file, like a build. `/<name>/latest` always opens the newest version.
