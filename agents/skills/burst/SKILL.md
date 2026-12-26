---
name: burst
description: Use for heavy builds and tests, mutation testing when changing tests for risky logic, stress or repeat runs for concurrency, flaky tests, fuzzing or data loss risks, and project setup for burst.
metadata:
  fleet-hosts: sietch
---

# Burst

Use burst for build-and-test jobs, full suites and clean or release builds.

## Before sending work to Modal

- Keep quick checks and jobs needing the desktop, GPU, local services or `/vault` data local. System builds and deploys always stay local.
- Modal is Tony's personal account. Keep `/vault/work/moberg` and all Moberg worktrees local regardless of `exclude_projects`.
- Send no secrets. Check the whole worktree. Burst sends tracked files plus untracked files Git doesn't ignore, minus `exclude_files`. If a job needs credentials, run locally and tell Tony that burst lacks 1Password support.
- For project `nix build` jobs, return only logs and exit status. Never copy store outputs back or register Modal as a Nix remote builder. Nix trusts builder results without checking signatures, and sietch deploys from that store.

## Run a job

Run `burst run -- just test` in the worktree. Parallel builds stall sietch on memory and disk even with cores free. Burst chooses local or cloud by available memory, memory and I/O stalls, and free local job slots. Override with `--local` or `--cloud`.

Each cloud job gets its own VM without Git history. Pass any required revision explicitly. Group commands to share build output, e.g. `burst run -- 'just lint && just test'`. Only the image persists. Put `--out reports/` before `--` to retrieve files by repo-root path.

Use the credits for heavy jobs. Size by measured demand (builds so far peaked below 10 GiB). See `burst run --help` for options and `burst config` for Tony's VM, spend and time limits. Burst passes through command exits, so check stderr on 75. Report refusals to Tony without raising limits. A failed `--out` can turn success into exit 1.

## When to run extra tests

Start these without waiting for a request. Skip routine changes.

- After adding or changing tests for risky logic, run mutation tests on that logic.
- Run long stress or repeat tests for concurrency, timing, flaky tests, fuzzing, randomized tests or file operations that could lose data.

Launch each run as a separate `burst run --cloud` job while you keep working locally. To fit the job timeout, cap the duration or seed count, or target only changed code. Split larger runs across jobs. For runs you'll repeat, add a recipe that takes the limit as a parameter.

Report what you found. Turn failing seeds and surviving mutants that change behavior into regression tests.

## Set up a project

1. Extend the existing Makefile or other recipe system. Otherwise add a justfile. Keep burst out of recipes so `just check` and `burst run -- just check` do the same work. Run `just --fmt --check` and `just-lsp analyze` on changed justfiles.
2. Create `burst.toml` with `burst init` if missing. Set `shell` to the flake dev shell, e.g. `".#scout-rune"`. Jobs run as non-root `dev` on Debian with Nix, clang and just. Add tools to the flake or use `nix shell` for a one-off.
3. Compile dependencies and test binaries in `prepare` without running tests. For Rust, start with `prepare = "cargo test --no-run"` and match the recipe's features and profile. Use plain `cargo` throughout. The VM supplies mbx, Tony's Rust build cache, with the wild linker.
4. Burst rebuilds on changes to `flake.nix`, `flake.lock`, `Cargo.lock`, Rust toolchain files, the image recipe or files matching `image_inputs`. Add extra inputs like imported Nix files to `image_inputs`. Other branches retain their images.
5. Run `burst run --cloud -- just check` with the project's recipe. After it passes, repeat unchanged. Verify the second run passes, skips image preparation and reuses compiled dependencies.
