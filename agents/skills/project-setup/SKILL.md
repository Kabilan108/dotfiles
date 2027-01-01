---
name: project-setup
description: Use when starting a project, configuring a development shell or direnv, or wiring project credentials through 1Password.
---

# Project setup

## Development shell

1. For a new project, run `nix flake init -t ~/dotfiles#devshell` in the project root. In an existing project, preserve the flake and merge missing ignore rules from the template.
2. Put development tools and native libraries in the shell's `packages`. Manage application dependencies with the project's package manager and lockfile.
3. Track `.envrc` with `use flake` as its only directive. Keep dotenv loading and secret lookups out of shell hooks. Every child process inherits exported secrets, including dependency installers.
4. In Git, track `flake.nix` before running `nix flake lock` so Nix sees it. Include `flake.lock`, `.envrc` and the ignore rules in the project changes.
5. For a trusted shell you just created, run `direnv allow`. Verify `nix flake check` and `direnv exec "$PWD" true` pass.

## Run a command with credentials

- By default, map only the variables the command needs to `op://` references in `.env.op`. Track the file when the repository can disclose those reference names. Run `agent-op run --env-file=.env.op -- <command>`.
- For an established 1Password Environment, run `agent-op run --environment <id> -- <command>` with the development Environment for that workload.

Keep plaintext values out of Git. If a tool requires a file, create it privately for that invocation and remove it on exit. Document required names and safe defaults in `.env.example` when useful.

## Verification

Verify a fresh checkout can enter the shell, build and run ordinary tests without credentials. Check credentialed commands separately before retiring existing local files.
