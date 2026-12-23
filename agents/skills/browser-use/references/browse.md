# Browse

Use the profile Tony names. Otherwise choose Work for Moberg and Personal for personal accounts and applications. Ask if the account is ambiguous.

1. Resolve the name to exactly one connected browser ID in `status`. If missing or ambiguous, stop. Leave the shared preference alone.
2. Open `tabs` with `action: "new"`, that `browser` ID and a unique lowercase task ID such as `work-invoices-7f3a`. Start blank. Check the returned browser and reject an existing ID before navigating. Browse reuses IDs across agents and machines.
3. Pass the chosen ID as `tab` throughout. Close only tabs you opened. Use an existing tab only when Tony lends or identifies it and its profile matches.

Limit top-level navigation with `allowedOrigins` when practical. Use `readOnly` for inspection. Page scripts can still change state. Confirm intent before submitting, sending, buying or changing an account.

Use `handoff` for Tony to sign in. For an authorized agent-vault login, run `browse fill` under `agent-op run` with the verified selector and `--value="$SITE_PASSWORD"` expanded inside the child shell. Keep credentials out of MCP arguments, transcripts and errors.
