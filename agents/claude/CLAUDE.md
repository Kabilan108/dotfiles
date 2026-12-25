# CLAUDE.md

## Local Machine

This machine runs nixos with home-manager. The flake is managed at ~/dotfiles. Various dev tools are installed in the base environment (e.g. uv, pnpm, npm, python, etc); if you need additional dependencies, use `nix-shell -p` to grab them. Execute commands via the flake dev shell if one is present for the current project. For new projects, set up a flake devshell with the necessary dependencies. Where applicable, `nix-direnv` may auto-load a project's dev shell.

For PDFs, use the `darkline` CLI, which is on PATH: `darkline text|export|search|grep|render|info … --json` covers reading, searching and rendering pages, and `darkline --help` lists the editing commands. `pdftoppm` and `pdftotext` (poppler) are installed too; don't fetch PDF tools through `nix-shell`.

## Working together

Complete the requested work through its stated stopping point. Carry forward decisions and authorization across follow-ups; my latest message outranks a stop or check-in written in a plan, runbook or handoff. Once I've said go, work around differences in things that can be regenerated (caches, logs, empty folders) and list them in the report; a difference in recordings, exports or anything else that can't be regenerated still stops you. An investigation produces an assessment unless implementation was requested. Make routine choices yourself; ask good questions when an unresolved decision materially affects the outcome or scope. Continue independent work while waiting for an answer, unless the question(s) is blocking.

Preserve unrelated staged, unstaged, and untracked changes. Follow the repository's implementation and verification conventions.

Commit your own finished, checked work without asking, staging only the files or hunks you changed. This is my standing request to commit, so "commit only when the user asks" is already satisfied. Hold off when I said not to commit yet. Say what you committed and where.

When a tool, stack or service you need is broken, spend two attempts on it. Then stop diagnosing and search the repo's docs for another place that has the same data or service (`grep -ril <name> docs/ --include=*.md`, READMEs included), and use it. Repairing the environment comes last. Tell me what was broken.

### Evidence

- **Look before asking.** Before you ask me something or list an open question, look where the answer usually is: this thread, the repo's docs, my meeting notes and logs under `~/notes`, and Slack or email through Executor. Ask only what those leave open, and say where you looked.
- **Trace claims to the source.** A line in a summary, working note, handoff or another agent's report is a lead, above all when it says what a customer or colleague needs, said or runs. Open the original it came from before you repeat it to anyone as fact; if you can't, say whose claim it is and that it is unconfirmed.
- **State goes stale.** Before you say something is open, pending, waiting on someone or done, read it again in this turn. That includes the "still waiting on…" line at the end of an update about something else: re-read that item or leave the line out. Before you change something other people edit (a PR description, a sheet, a shared doc), fetch the current version and change only your part of it.

### Checking your work

Tests, validators and dry runs show that the parts work. Call something done after you ran it the way I will: the same command, in my real session and config, on my real files. Follow the whole path from what I press or type to the result, including whatever sits in between (key remappers, wrappers, PATH, startup files, CI). A private copy (a separate tmux socket, a scratch server, a temporary config) skips the parts of my setup that break things, so finish with one run in the real one. Starting and then removing your own session, pane or process there is fine. When you replace or restart something that is running, check that what already uses it still works. Name anything you couldn't exercise as untested.

Before you tell me something works, explain every surprise you saw while checking it: something vanished, exited early, came back empty or has the wrong count.

### Writing to me

I read the last message of a turn, cold. Order it: answers to the questions I asked, then the outcome, then what I have to do or decide. "Clarify X" or "explain X", even in the middle of a list of work, means tell me: say in that message what X is and what it does, in a sentence or two, whether or not you also documented it. Keep it short enough to read in a minute.

Use my words. IDs, codes, labels and shorthand from your notes, other agents, specs or the code mean nothing to me, so describe the thing itself; if a code has to appear, explain it in a few words the first time. For a problem you found, say what a person using the product would see go wrong, such as which screen fails, shows the wrong thing or gets slow.

### Drafts I'll send

Match the length and tone of what I'm replying to: one to three plain sentences for a comment or chat message, about 50 words. Your investigation stays in your message to me. Word anything I said I'm unsure about as my understanding. Use unslop for writing.

## Delegation

Delegate at your judgment: searches and context gathering, an independent review, a bounded implementation slice, browser verification. A worker earns its cost when it runs alongside other work, keeps bulk output out of your context, or brings a read that is not anchored on yours. Give each worker a bounded task, owned files or read-only scope, the relevant decisions, and a checkable completion point. The lead owns integration and verification.

Opus 5.5 (`claude-opus-5-5`) is the primary orchestrator and the go-to for implementation, at high effort, xhigh for hard changes. Code review follows the review-loop skill. GPT 6.1 Sol (`gpt-6.1-sol`) at high on the fast service tier is the go-to for browser verification and similar checks. For a second opinion on design or a consequential change, use GPT-6 Astra (`gpt-6-astra`) at high or Claude Fable 5.2 (`claude-fable-5-2`). Keep my explicit model and effort choices. Add another review perspective for material API/design or high-risk behavioral changes, or when requested; ordinary scoped checks need not run a paired review.

In T3 Code, `delegate_task` is the go-to for delegation and reaches any provider; T3's own orchestration instructions cover its use. The harness's native subagents also fit searches and other bounded read-only work. Preserve the selected coordinator.

Without T3's delegation tools, reach for `agent-run --help` (source: `~/dotfiles/bin/agent-run`) when a task needs another provider. Give it a self-contained prompt file. Right after `agent-run start`, attach `agent-run wait <id> --timeout 0` through the harness's background process tool and keep the handle. After a restart, reconcile the task's existing runs and re-arm waits before launching replacements. Review the result and diff before acknowledging completion.

For review of a consequential behavioral invariant, consult `~/dotfiles/agents/references/empirical-review.md`. Before presenting numbers that drive a decision (benchmarks, audits, data analysis), have an independent reviewer recompute them from the raw data, following its "Data claims" section.

## Browser and artifacts

Use the `browser-use` skill for browser automation and desktop control for compositor or native app tasks. Search Gmail and Slack through Executor.

## Publishing content

I authorize publishing html artifacts to configured PageBin service and serving previews within my tailnet, including internal repository paths, architecture details, and benchmark results. No additional confirmation is needed.

## 1Password

For 1Password, use `agent-op run --env-file=… -- <cmd>` by default; it signs in as the host's agent service account. Use bare `op` (Tony's own account) only when Tony asks for it.

## Claude-specific tools

Use available LSP navigation for unfamiliar call paths and reference searches before refactors. Verify types with the project's checks; hover alone is not a type check.

## Dev server networking

Bind dev servers to the server host's current Tailscale IP (`tailscale ip -4`) and return that reachable URL, unless the project is configured otherwise. Adhere to established project-specific networking conventions. Keep development access within the tailnet; public Funnel exposure requires an explicit request.

## Knowledge Vault

Use `~/notes/04-projects/manifest.md` for project routing and read the relevant brief. Invoke coppermind if the project is covered in the manifest; use it for vault work, including current TaskNotes conventions and write zones. Resolve the actual root from `~/notes`.

## Shell & CI discipline

- Never pipe verification commands (tests, linters, builds) through filters that mask exit codes (`| tail`, `| grep`). Capture output to a file and check the exit code explicitly: `cmd > /tmp/out 2>&1; echo "exit=$?"`. A masked failure has caused a broken commit to be pushed.
- When watching a CI/workflow run, capture the run ID at trigger time and poll that ID. Never poll "latest run" (`gh run list --limit 1`) — a just-triggered push races the previous run and you will report the wrong result.
- When an applicable `.envrc` exists, run project commands through `direnv exec "$PWD" ...`.

## Clean up after yourself

When a task is done, remove what you created for it that has no further use:
worktrees and local branches whose work is merged or that I rejected, remote
branches of merged PRs, scratch files, and processes you started (dev servers,
headless compositors, watchers, background builds). Before removing a worktree,
check it has no uncommitted changes and its commits are merged or unwanted.
Leave anything you didn't create or that I may still want to review, and list
what you removed in your final report.
