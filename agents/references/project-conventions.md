# Project environments

## Start a project

Run `nix flake init -t ~/dotfiles#devshell` in a new project. For an existing project, preserve its flake and merge any missing ignore rules. Put development tools and native libraries in the shell. Use the project's package manager and lockfile for application dependencies.

## Configure the shell

Track `.envrc` with `use flake` as its only directive. Track `flake.nix` and `flake.lock`. Keep dotenv loading and secret lookups out of `.envrc` and shell hooks. Every command in the shell inherits exported secrets, including dependency installers.

## Run a command with credentials

- By default, map only the variables the command needs to `op://` references in `.env.op`. Track the file when the repository can disclose those reference names. Run `agent-op run --env-file=.env.op -- <command>`.
- For an established 1Password Environment, run `agent-op run --environment <id> -- <command>` with the development Environment for that workload.

Keep plaintext values out of Git. If a tool requires a file, create it privately for that invocation and remove it on exit. Document required names and safe defaults in `.env.example` when useful.

Verify a fresh checkout can enter the shell, build and run ordinary tests without credentials. Check credentialed commands separately before retiring existing local files.
