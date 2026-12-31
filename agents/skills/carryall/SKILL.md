---
name: carryall
description: Move files between Tony's machines and hand files over with the `carry` CLI. Use when delivering a build, APK, report, screenshot, recording or log as a file or link, fetching a file Tony put in Carryall, or finding one by its name or contents.
---

# Using `carry` from an agent

`carry` puts files on Carryall, the private file drop for the user's own machines. Use it to hand over a build, report, screenshot or log, to fetch a file the user mentions, or to move a file between machines. Links open only inside the user's tailnet. For anyone outside it, use PageBin.

`carry` already knows the server. Uploads from agent sessions are labelled "Agent" automatically; set `CARRYALL_AGENT=1` if yours isn't.

```sh
carry put report.pdf                     # prints name, size and link
carry put app-release.apk --as koma      # new version of the item "koma"
carry put dist/                          # packs dist.tar.zst
carry put https://example.com/spec       # saves a web link
git diff | carry put - --name fix.patch  # stdin
carry find invoice march                 # names and text inside files
carry get koma --to /tmp/                # ID, alias or any Carryall link
carry get koma --version 2 --to old.apk
carry ls --from jacurutu
```

- Items are deleted after 14 days. Add `--keep` only when the user asks to keep something.
- Use `--as` for something you will send again. In the JSON, `latest` always opens the item's newest version and `link` always opens this exact one.
- If `put` of a file is interrupted, run the same command again and it continues, as long as the file is unchanged. Folders and stdin start over.
- `get` checks the contents and never replaces a file unless you pass `--force`.
- `rm` can't be undone. Delete only what you added or were asked to delete.

Add `--json` to any command. `put` prints one object, `find` and `ls` print an array of them:

```json
{
  "addedBy": "agent",
  "alias": "koma",
  "createdAt": 1798700000000,
  "expiresAt": 1799909600000,
  "from": "sietch",
  "id": "…",
  "kept": false,
  "kind": "file",
  "latest": "https://…/koma/latest",
  "link": "https://…/f/0123456789abcdef/app-release.apk",
  "name": "app-release.apk",
  "sha256": "…",
  "size": 48211034,
  "url": null,
  "version": 3
}
```

Each `find` result also has `"matches":[{"page":3,"source":"pdf","text":"…"}]`, where `source` is `name`, `text`, `pdf` or `image`. `get` adds `path`.

Failures exit non-zero and, with `--json`, print one object on stderr: `{"error":{"code":"NotFound","message":"Couldn't find koma."}}`.
