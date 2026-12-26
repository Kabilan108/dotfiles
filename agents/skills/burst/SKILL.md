---
name: burst
description: Use for heavy project builds, full test suites, burst project setup, mutation testing when adding or changing tests for risky logic, and stress or repeat runs for concurrency, timing, flaky or randomized tests, fuzzing or data loss risks.
metadata:
  fleet-hosts: sietch
---

# Burst

Use `burst run` for full suites, combined build and test jobs, and clean or release builds. It runs one command locally or in a disposable Modal VM.

## Decide what can leave sietch

Apply these checks before automatic routing, forced cloud runs and image builds.

- Run quick checks, system builds and deploys locally. Stay local for jobs that need the desktop, GPU, local services or `/vault` data.
- Keep all Moberg code local, including worktrees outside `/vault/work/moberg`. Modal is Tony's personal account. Burst has no built-in Moberg block.
- Send no secrets. Review the command, `burst.toml` including `[env]`, and the whole upload. From the Git root, `git ls-files -co --exclude-standard` lists tracked and non-ignored untracked paths. Burst skips missing files and applies `exclude_files` from both `burst config` and the project. The saved image can retain the uploaded source. If unsure, stay local. If a job needs credentials, run it locally and tell Tony that burst lacks 1Password support.
- For project `nix build` jobs on Modal, take only logs and exit status. Never fetch store outputs or use Modal as a Nix remote builder.

## Run a job

Run `burst run -- just test` from the directory where you'd run the recipe. Burst checks available memory, memory and I/O stalls and free local job slots. Use `--local` to guarantee local execution or `--cloud` to require a VM. Check `burst config` for limits and `burst run --help` for sizing options. Size jobs by measured demand.

Each VM starts from the prepared image without Git history. Pass any required revision explicitly. To share build output, group commands in one job, e.g. `burst run -- 'just lint && just test'`. To retrieve reports, put `--out reports/` before `--`. Cloud runs copy reports to the same repo-root path even after a failed command and can overwrite local files.

Check the exit status. A failed copy turns success into exit 1. On 75, read stderr to distinguish a burst error from the command's own exit. Report refusals to Tony. Never raise limits.

## Start extra tests yourself

Skip routine changes. For the risks below, start each run in a separate `burst run --cloud` job while you keep working locally. If the job must stay local, run the tests there.

- After adding or changing tests for risky logic, run mutation tests on that logic.
- Run long stress or repeat tests for concurrency, timing, flaky tests, fuzzing, randomized tests or file operations that could lose data.

Fit each run to the VM timeout by bounding duration, seeds or code under test. Split larger runs across jobs. For recurring runs, give the recipe a limit parameter. Report the results. Add regression tests for failing seeds and for surviving mutants that change behavior.

## Set up a project

1. Extend the project's recipe system or add a justfile if it has none. Keep burst out of recipes so the same command works locally and in a VM. Check changed justfiles with `just --unstable --fmt --check` and `just-lsp analyze justfile`.
2. If the Git root lacks `burst.toml`, run `burst init`. Set `shell` to the flake dev shell, e.g. `".#rune"` for Scout. Burst enters it locally and in the VM. Cloud commands run as `dev` on Debian with Nix, clang and just. Add missing tools to the flake or use `nix shell` for a one-off.
3. Use `prepare` to compile dependencies and test binaries from the Git root without running tests. A failed `prepare` blocks every cloud job, so chain compile steps with `&&` but follow a lint step with `;`. For Rust, start with `prepare = "cargo test --no-run"` and match the recipe's features and profile. Use plain `cargo`. Burst attempts to set up the mbx build cache with the wild linker.
4. List extra preparation inputs such as imported Nix files in `image_inputs` above `[env]`. Burst already keys images on the flake and its lockfile, `Cargo.lock`, Rust toolchain files, `shell`, `prepare` and `[env]`. Branches can share an image.
5. Run `burst run --cloud -- just check` with the project's actual recipe. Once it passes, repeat unchanged. Require exit 0, `burst: using the saved image` with no subsequent rebuild, and a build log showing reuse of prepared dependencies.
