---
name: carryall
description: Use the `carry` CLI to transfer a file between machines on the fleet or retrieve a file the user shared through Carryall.
---

# Carryall

- **Transfer a file.** Run `carry put <file>` on one machine, then pass the `/f/...` link it prints to `carry get` on the other.
- **Retrieve a shared file.** Pass the user's link to `carry get`. If they only described the file, run `carry find <words>` and use the link from the result.

Items are deleted after 14 days. Use `--keep` when the user asks, or when you judge the file will be needed for longer. It keeps every version of the item.

Delete only what you added or the user asked you to remove. Deletion is permanent.

## Aliases

Most transfers don't need an alias. Set one with `--as <alias>` for a file you will update, so that `/<alias>/latest` always opens the newest version.

Every device and agent shares one set of aliases. If `koma` is taken, `carry put app.apk --as koma` adds your file as the newest version of that item without warning, even if the files are unrelated. Check `carry ls --json` first, and reuse an alias only to update that item.

If you add a version to the wrong item, remove it with `carry rm koma --version N`, using the `version` from `put --json`. First check that its `createdAt` is from your upload: when the contents match the newest version, `put` adds nothing and returns the existing one. `carry rm koma` without `--version` deletes every version.
