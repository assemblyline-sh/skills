# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the plugin version follows
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- `migrate-worker-to-factory`: a line head's report counts items it already captured as
  `seen` (`skipped` is an item the station turned down). `scan-worker.sh` also counts the
  removed APIs (`renderTemplate`, `initTemplates`, `clearTemp`, `moveFilesStep`,
  `defineStep`, `{{ }}` templating, scenarios) and lists every `*-registry.jsonl` and
  `watermark.json`; `apply-renames.sh` lists the ones it leaves for you. The registry
  rewrite names the old key field as a placeholder; troubleshooting adds a registry copied
  but not rewritten.
- `migrate-worker-to-factory` follows simplify stage 9: a factory's runtime folder is
  `.factory/` (lib-factory 0.52). The worker's `temp/stations/` and `temp/work_records/` are
  copied into the factory's `.factory/stations/` and `.factory/work_records/`; the factory
  gitignores `.factory/`; station code reaches its own files through `bin()`. The migration
  lands on `v0.52.1`.
- `migrate-worker-to-factory` follows simplify stage 7: the orchestrator holds the only copy
  of every line and station (lib-factory 0.50+, al-orc 0.11, no `push`/`pull`).
  - The `ctx` and `ctx.seed` rewrite is part of
    the conversion, not a later step.
  - New `scripts/build-definitions.sh`: from the converted station files, per line, an
    `al-orc lines import` file, `al-orc stations edit` commands (for an imported org) and the
    worker's triggers as `al-orc stations edit` commands for the cutover. Triggers off,
    `dependencies` dropped, `watch_enabled` becomes `auto_drain_enabled`.
  - `apply-renames.sh` no longer writes `.orchestrator/factory.json` (the session generates
    it) and drops its `<org>` argument; the factory repo ends with `.orchestrator/` gitignored.
  - The cutover switches lines on with `al-orc stations edit` and a session restart, not
    station files.
- `migrate-worker-to-factory`, from the first three migrations:
  - The survey checks the worker's git state (uncommitted, untracked, unpushed) and asks to
    compare it with the checkout on the machine that runs the worker.
  - A second cutover path: stop the worker and move every line at once, when all lines go to
    one factory session.
  - Switching a schedule on runs a missed slot at once; the cutover steps say so.
  - Stopping the worker also carries `temp/work_records/`, and a new retire step checks
    nothing is left behind, backs up, archives the repo and deletes every copy.
  - Troubleshooting: missed-slot runs, transient `Poll error: fetch failed`, code missing
    from the copy, leftover run logs.

## [0.1.0] - 2026-10-19

### Added
- `migrate-worker-to-factory`: converts a FinOpsBricks `worker-*` repo to an Assembly Line
  `factory-*` repo and moves its lines live one at a time. Scripts `scan-worker.sh` (survey)
  and `apply-renames.sh` (mechanical renames).
- Claude Code plugin and marketplace manifests (`assemblyline@assemblyline`).
