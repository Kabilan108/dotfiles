# Resources

The bar shows local CPU and memory use. Clicking opens the Performance panel,
which refreshes the local machine every three seconds while open and requests
one fresh PC sample. Each machine's refresh button requests that machine again.

The tooltip has a laptop row and a PC row, identified by Lucide SVG icons. Hover
requests a PC sample if the cached one is older than 30 seconds. Requests are
shared across outputs, with at most one request per machine in flight. The PC
row shows CPU and memory only; failed requests preserve the last good sample and
mark it unavailable. Sample age appears in the panel, where PC samples older
than 30 seconds are marked stale.

The PC target comes from `~/.config/fleet/fleet.json`: the first accessible
machine with the `agent-worker` role. The desktop does not query the laptop.
The collector is streamed to `<host>-agent` over SSH, so no remote installation
or persistent service is needed. Both machines use their existing Home Manager
Python installation. Local Python is resolved through
`/etc/profiles/per-user/$USER/bin/python3`; SSH uses the NixOS system profile.

The panel shows each machine on its own Duet plate. When the panel opens, the
busier machine takes the first plate, judged by its latest CPU use, load per core
and GPU use; an unreachable PC never leads. The order then stays fixed until the
panel opens again, so refreshes never move the plates. On the PC itself, or when
no PC is configured, the panel has one plate.

Each plate has a header with the machine, its sample state and a refresh button,
then one gauge row per metric: CPU (percent of time busy), Load (one-minute load
average, with the core count), Memory (percent used), and on the PC, GPU and
VRAM for each card. A row is a name with its detail, a mini graph and the current
value. Every graph is drawn on the same 0–100 scale in a calm accent tone, and
a row turns warm only while its current reading is above 85%. Load is graphed
per core, so a fully loaded machine reaches the top. A graph draws one bar per
reading the service actually received, newest on the right, and leaves the rest
empty; it never fills gaps or pads a short history. Laptop GPU telemetry is
hidden.

The service keeps the last 38 readings for each metric. Laptop CPU and memory
readings come from the bar's existing three-second sampling, so their graphs are
already full when the panel opens. Load readings come from collector samples,
and every PC metric comes from PC samples, which are taken only when the panel
opens, a refresh is requested, or the tooltip asks for one. Those graphs can
therefore be short and span uneven intervals. Readings are not polled for the
graphs.

The header reads Live for the local machine, and Just now or the sample age for
the PC. A PC sample older than 30 seconds dims its plate and reads Updated … ago.
A failed request keeps the last good sample, dims it and reads Unreachable · …
old, with the reason underneath. With no sample at all, the PC plate shrinks to
its header and the reason. Failure dots use the danger color, so warm stays
reserved for high readings. The stalled row underneath shows pressure values that
brighten from 1% and turn warm from 10%.
Missing optional metrics remain unavailable. CPU utilization uses a half-second
sample. The collector also supplies 5- and 15-minute load, swap, disk, network,
and GPU power data, which the compact panel does not display.

Pressure is the percentage of time during which at least one task waited for CPU, memory,
or I/O over the last ten seconds, using the kernel's `some avg10` fields.

Metric definitions follow the kernel's [proc documentation](https://docs.kernel.org/filesystems/proc.html),
[I/O statistics](https://docs.kernel.org/admin-guide/iostats.html),
[pressure documentation](https://docs.kernel.org/accounting/psi.html), and
NVIDIA's [nvidia-smi documentation](https://docs.nvidia.com/deploy/nvidia-smi/).

Run the resource regressions through the dotfiles dev shell:

```sh
direnv exec "$PWD" bash packages/stillsuit-shell/src/tests/power-resources/run-fixtures.sh
direnv exec "$PWD" bash packages/stillsuit-shell/src/tests/d4-widgets/run-fixtures.sh
direnv exec "$PWD" bash packages/stillsuit-shell/src/tests/resources-panel/run.sh
```

Set `RESOURCES_FIXTURE_RENDER_DIR` to keep PNG renders of the panel's states.
