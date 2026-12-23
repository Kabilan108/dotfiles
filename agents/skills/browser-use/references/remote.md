# Browse from Sietch

Both profiles run on Jacurutu. Use Jacurutu's tailnet view of the network. For a Sietch dev server use `http://sietch:<port>`. Upload paths resolve on Jacurutu, so pass Sietch files inline.

If `curl -fsS http://127.0.0.1:19988/version` fails on Sietch, ask Tony to run `browse-relay-tunnel sietch` on Jacurutu. The agent SSH key can't forward ports. If the relay answers, check the requested profile in `browse status`.
