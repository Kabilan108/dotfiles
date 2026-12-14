# Fleet credentials and integration provisioning

## Renew a machine token

Run `harkctl auth login --client-name "Jacurutu agents"` on jacurutu. On
sietch, run `harkctl auth login --client-name "Sietch agents" --no-open`
in a private terminal. Open the displayed URL and approve the code for
that host. Keep the code out of chat and logs.

Check the login with `harkctl auth status | jq '{authenticated, expiresAt: .token.expiresAt}'`.
The CLI saves each login in `~/.config/hark/config.json`. Renew it on the
same machine when it expires. No rebuild is needed. Each login covers every
project and can be revoked independently. Agenix manages the integration
webhooks.

## Provision a service integration

A Hark service is appropriate when a non-agent script or external integration
needs independent ownership, revocation, or sender defaults. CI and another
application may qualify. Agent work, including a scheduled agent running as the
user, uses the machine connection and `--project` instead.

1. Run `harkctl services list` and reuse an integration that already owns this
   operational purpose. Creation is not idempotent. If an earlier attempt
   partly succeeded, recover or rotate it through the dashboard rather than
   creating a duplicate.
2. Before creation, run `umask 077` and create a private directory with
   `hark_provision_dir=$(mktemp -d)`. Capture
   `harkctl services create --title <name>` directly into a file there. The JSON
   contains the secret webhook URL, so keep it out of tool output.
3. Parse `.webhookUrl` with a JSON parser. Verify the HTTPS origin is
   `https://hark.sole-pierce.ts.net` and the path begins with `/hooks/`. Write a
   private curl config containing `url = "<webhookUrl>"`.
4. Encrypt that curl config only for the hosts that run the integration. Add
   `secrets/hark/<integration>.curl.age` to `~/dotfiles/secrets.nix`, then add a
   matching `age.secrets` declaration with mode `0600`. Give it a runtime path
   under `~/.config/hark/integrations/`. Do not name it after a project merely
   to sort inbox items.
5. Evaluate every affected NixOS configuration and verify decryption where an
   authorized identity is available, without displaying plaintext. Remove the
   temporary directory after encryption and verification.
6. Leave rebuilds to the user. Report which hosts are prepared and which are
   active. A checkout change does not reach another host until the change is
   transferred and that host is rebuilt.

An integration can still set a project in its request payload. The webhook
selects the sender and authentication; the project controls inbox grouping.
