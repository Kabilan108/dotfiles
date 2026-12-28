# Set up a project for Burst

1. Extend the project's recipe system or add a justfile if it has none. Keep Burst outside recipes so the same command works locally and in a VM. Check changed justfiles with `just --unstable --fmt --check` and `just-lsp analyze justfile`.
2. If the Git root lacks `burst.toml`, run `burst init` there. Set `shell` to the flake dev shell, e.g. `".#rune"` for Scout. Burst enters it locally and in the VM. Add missing tools to the flake or use `nix shell` for a one-off.
3. In `prepare`, compile dependencies and test binaries from the Git root without running tests. Match the recipe's features and profile. For Rust, start with `prepare = "cargo test --no-run"`. Use plain `cargo` so Burst can set up the mbx build cache and wild linker.
4. A failed `prepare` blocks every cloud job. Chain required compile steps with `&&`. If warming a lint cache, put lint first and follow it with `;` so lint findings cannot block compilation. Enforce lint in the actual recipe.
5. Branches can share a saved image. List extra preparation inputs such as imported Nix files in `image_inputs` above `[env]`. Burst already tracks the flake and its lockfile, `Cargo.lock`, Rust toolchain files, `shell`, `prepare` and `[env]`.

## Verify reuse

Apply the [upload checks](SKILL.md#can-this-job-leave-sietch) to the configured project. If it must stay local, verify the recipe locally and report cloud reuse as unverified.

Run `burst run --cloud -- just check` with the project's actual recipe. Once it passes, repeat unchanged. Require exit 0, `burst: using the saved image` with no subsequent rebuild, and a build log showing reuse of prepared dependencies.

If the image rebuilds, compare the preparation inputs between runs. If the image loads but dependencies recompile, compare the recipe's shell, features and profile with those used in `prepare`.
