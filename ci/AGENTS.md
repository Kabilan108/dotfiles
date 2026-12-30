# ci notes

- Evaluate hosts through `UNGRAFTED_TOPLEVEL` in `cache-targets.py`, never the plain toplevel. Hosts apply system.replaceDependencies, which rewrites built outputs and not derivations, so the ungrafted closure holds the same package builds; evaluating the grafted toplevel needs import-from-derivation (IFD) of the whole system closure and would build every package inside the plan step.
- Keep allow-import-from-derivation off in `closure`. With it on, any IFD in a host closure builds inside the plan step without failing.
- Keep an explicit User-Agent on the narinfo request in `cached`. Cachix refuses urllib's default one.
