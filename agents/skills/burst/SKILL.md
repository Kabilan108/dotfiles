---
name: burst
description: Offload compute-intensive jobs from sietch to Modal. Use for multi-minute builds or test suites, mutation testing, extended stress runs, and configuring burst.toml.
metadata:
  fleet-hosts: sietch
---

# Burst

## Can this job leave sietch?

Keep quick checks, system builds and deploys local. Before automatic routing, a forced cloud run or an image build, check all three:

- **Project.** Keep all Moberg code local, wherever the worktree lives. Burst uses Tony's personal Modal account and has no built-in Moberg block.
- **Requirements.** Stay local if the job needs the desktop, GPU, local services, `/vault` data or credentials. For credentialed jobs, tell Tony that Burst lacks 1Password support.
- **Secrets.** Check the command, `burst.toml` (including `[env]`) and the files going up. Saved images can retain source. From the Git root, `git ls-files -co --exclude-standard` lists candidates, including non-ignored untracked files. Account for missing files and `exclude_files` in both `burst config` and the project.

If unsure, run locally with the project command or `burst run --local`.

## Run and verify

Run `burst run -- just test` with the project's actual recipe from its usual directory. Burst chooses between sietch and a disposable Modal VM. For project setup or unexpected rebuilds, see [SETUP.md](SETUP.md).

- Each VM starts without Git history. Pass required revisions explicitly. Group commands that share build output in one job, e.g. `burst run -- 'just lint && just test'`.
- For project `nix build` jobs, take only logs and exit status. Never fetch store outputs or use Modal as a Nix remote builder.
- To retrieve reports, put `--out reports/` before `--`. Choose a repo-root-relative path safe to overwrite. Cloud runs copy back even after command failure.

Check the exit status and any requested reports. A failed copy turns success into exit 1. On 75, read stderr to distinguish a Burst error from the command's own exit. Report refusals to Tony and leave limits unchanged.

## When to test further

Start extra runs yourself when a specific risk remains after the usual checks.

- **Mutation testing.** Would the tests catch a plausible logic error, such as reversing a boundary check? Mutate the affected code and inspect surviving changes for observable differences.
- **Stress testing.** Could a rare ordering or input cause a failure, such as data loss during concurrent moves? Repeat the relevant operation under contention or across seeds. Record enough to reproduce failures.

For eligible jobs, use a separate `burst run --cloud` per run while you work locally. Otherwise run locally. Bound time, seeds or scope to fit the timeout in `burst config`. Size jobs by measured demand with `burst run --help`. Give recurring runs a recipe with a limit parameter.

Collect each result before finishing. Add regression tests for failing seeds and behavior-changing survivors. Report what you tested, the bounds and any unresolved failures.
