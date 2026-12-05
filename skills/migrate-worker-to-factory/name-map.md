# Name map: worker repo → factory repo

What changes between a repo on `@fob/lib-worker` 0.35.0 and one on
`@assemblyline/lib-factory` 0.52.1. `scripts/apply-renames.sh` does the rows marked
**script**; the rest need a look.

## In the repo

| Where | Worker | Factory | |
|---|---|---|---|
| `package.json` name | `worker-<name>` | `factory-<name>` | script |
| `package.json` dependency | `"@fob/lib-worker": "github:finopsbricks/lib-worker#v0.35.0"` | `"@assemblyline/lib-factory": "github:assemblyline-sh/lib-factory#v0.52.1"` | script |
| Imports | `from '@fob/lib-worker'` | `from '@assemblyline/lib-factory'` | script |
| Entry point | `startWorker({ getHandler, callerUrl })` | `startFactory({ stations, callerUrl })`, with `stations` from `discoverStations(new URL('./stations', import.meta.url))` | script: `apply-renames.sh` renames the call, `migrate-to-stations.js` the rest |
| Env | `WORKER_LOCATION` | `FACTORY_LOCATION` | script (`.env.example`, `src/`, `scripts/`, `tests/`) |
| Steps | `src/steps/<CODE>__<name>/<CODE>_01_<name>.js`, `defineStep({ slug, … })`; station file `steps: [{ slug, config }]` | `src/stations/<CODE>__<name>/station.js`, `defineStation({ code, configSchema, execute })`; station file `config: { … }` | script: `node <lib-factory repo>/scripts/migrate-to-stations.js` ([below](#steps-become-stations)) |
| Conveyor in station files | a `lib-worker:move_files` step 0 (`source_bin`, or a `moves` array) | `"conveyor": { "from": "<source_bin>" }` (a list for `moves`), and the step dropped | script: `apply-renames.sh`, then `node <lib-factory repo>/scripts/migrate-conveyor.js` |
| Definitions | `.orchestrator/lines/*.json`, `.orchestrator/stations/*.json`, committed and pushed with `fob-orc … push` | None in the repo: the orchestrator holds every line and station. `al-orc lines create`/`stations create`/`stations edit`, or `al-orc lines import` of an export file | script: `build-definitions.sh` writes the import files and edit commands; you run them |
| Generated file | `.orchestrator/worker.json` (repo pointer, committed) | `.factory/factory.json`, written by the factory session at start; `.factory/` is gitignored | script removes `worker.json`; `.gitignore` by hand |
| Station field | `watch_enabled` | `auto_drain_enabled`: the session runs the station whenever work waits in its `input/` (a line head: its `config.watch_path`) | script: `build-definitions.sh` |
| Station field | `dependencies` (station ids) | Gone: a station's upstream is only `conveyor.from` | script: dropped by `build-definitions.sh` |
| A definition change | edit the file, push, commit | `al-orc stations edit <CODE> …`; restart the factory session when al-orc warns | |
| Env, unchanged | `ORCHESTRATOR_URL`, `ORCHESTRATOR_API_KEY`, `ORCHESTRATOR_API_SECRET`, `POLL_INTERVAL_MS` | same | |
| Runtime folder | `temp/stations/<ST>/<bin>/`, `temp/work_records/` | `.factory/stations/<ST>/<bin>/`, `.factory/work_records/`; `pointer.json`, `log.jsonl` and the bins inside are the same. Station code reaches its own files through `bin(<ST>)`, not `'temp', 'stations'` | |
| Station libraries, unchanged | `@fob/lib-worker-ai`, `@fob/lib-worker-email`, `@fob/lib-worker-google`, `@fob/stm` | same: none of them imports lib-worker | |
| CLIs | `fob-worker`, `fob-orc` | `fob-orc` → `al-orc`: the same `run`, `list`, `show` and work-record commands; no `push` or `pull` (al-orc 0.11), `create`, `edit`, `export` and `import` instead. `fob-worker steps run <slug>` → `npx factory stations run <CODE>` (ships with lib-factory); `fob-worker lines/stations/workpieces/procs …` → `al-control … -f .` | docs: by hand |
| CLI config | `~/.fob/fob-orc/config.yml` | `~/.al/al-orc/config.yml` | |

## Removed from the runtime

`scan-worker.sh` counts each; `apply-renames.sh` lists the lines it leaves for you, except
`defineStep` and the other step names, which `migrate-to-stations.js` rewrites. Neither
script changes them.

| Gone | Instead |
|---|---|
| `findItemByExternalId`, `createItem`, `findOrCreateItem` | Nothing: the item API no longer exists. Drop the call, or keep the data in the workpiece. |
| `runProcess()` | `al-orc stations run <id>`, or `POST /api/v1/stations/:id/run` |
| `work_record.item_snapshot` | Neither orchestrator sends it any more. Stations that read it were already broken; leave them out of the plan, or cast to keep the typecheck green: `/** @type {any} */ (work_record).item_snapshot` |
| `validateEnv(options)` | Nothing: `startFactory()` validates the env. Drop the call. |
| `renderTemplate(name, data)` and `src/templates/` | `renderLocal(import.meta.url, './name.md', data)`, with the template moved next to the `station.js` that uses it |
| `{{env.X}}` in a station's step config | Read `process.env.X` in the station's code, and drop the field from the config and the schema |
| `{{step_slug.field}}` in a station's step config | Gone with steps. Pass the data through a file in the workpiece folder, or merge the two steps into one handler. Plan it with the user. |
| `clearTemp(work_record_id)` | Nothing: the lib never deletes `.factory/work_records/`. Drop the call. |
| `.orchestrator/scenarios/` and `steps run --scenario <name>` | `npx factory stations run <CODE> --set key=value` (repeatable). Each scenario usually flips one or two keys (`dry_run`, `batch_size`): note the `--set` line in the line's doc, then delete the folder. |
| `al-orc stations run <id> --key=value`, station scenarios (`.orchestrator/scenarios/stations/`) | `al-orc stations run <id> --set key=value` |
| `moveFilesStep` registered in `src/index.js` | Nothing: drop the import and the `[moveFilesStep.slug]` line. The station file's `conveyor.from` does the move. |
| `defineStep`, `createHandler`, `discoverSteps`, `createGetHandler`, `getHandler`, `step_outputs`, `context.step` | `defineStation`, `createStationHandler` (for tests), `discoverStations`. A station reads only its own config; data from earlier work comes through the workpiece folder. `migrate-to-stations.js` rewrites the common cases. |
| `attachDocument(id, title, content, step.slug)`, `attachFile(…, step.slug)` | `ctx.attachDocument(title, content)` and `ctx.attachFile(title, filepath)`, bound to the run (`migrate-to-stations.js` drops the slug; the rest is by hand, [below](#station-code-on-lib-factory-052)) |
| `resolveConfig`, `getStepHandler`, `isStepDefinition`, `moveWorkpieces`, `isWorkpieceDir`, `workRecordDir`, `cleanupOrphanedDoing`, `startIntakeWatcher`, `runStepLocally`, `isLocalRun` | No longer exported. `startBinWatcher()` starts the intake watcher; `workRecordFile()` replaces `workRecordDir()`. |

## Steps become stations

A worker station runs a list of steps, each a `defineStep()` handler, sharing `step_outputs`
in one work record. A factory station has one handler and one config, and its run's work
record keeps `config_snapshot` and `output`. `migrate-to-stations.js`, run from the factory
root (`--dry-run` first, on a clean git tree), does the move for a station with exactly one
step:

- `git mv src/steps/<CODE>__<name>/<step file>` to `src/stations/<CODE>__<name>/station.js`;
  `defineStep({ slug, name, description, inputSchema, outputSchema, execute })` becomes
  `defineStation({ code, configSchema, execute })`.
- A step two stations share (one per line) moves to `src/shared/<folder>/handler.js`, and each
  station's `station.js` wraps it.
- The station file's `steps` becomes `config`; `src/index.js` discovers stations; a `step`
  npm script becomes `station`; relative imports and the slug argument of the attach calls are
  rewritten.

It refuses a station with more than one step. Merge them into one handler first (steps that
handed data on through `step_outputs` now call each other as functions, or pass it through
the workpiece folder), or split the station into several on the line. Either changes the
line: plan it with the user. A station must be safe to rerun: a retry or a redo runs its
handler again from the start.

The script's header lists what it rewrites; anything else it prints at the end, to fix by
hand. `build-definitions.sh` refuses a station file that still has `steps`.

## Station code on lib-factory 0.52

`migrate-to-stations.js` leaves station code in the 0.43 shape; the migration lands on 0.52.1,
where that shape no longer runs. A station reaches its run through `ctx`, the second argument
of `execute` (from 0.46.0). Rewrite by hand:

| As the script leaves it (0.43) | From 0.46.0 |
|---|---|
| `import { attachReport, … }`, then `attachReport(work_record.id, content)`; the same for `attachDocument`, `attachFile` | `ctx.attachReport(content)`, `ctx.attachDocument(title, content)`, `ctx.attachFile(title, filepath)`: not imported, bound to the run |
| A loop over `listWorkpieces(bin(CODE, 'input'))` calling `processWorkpiece({ station, workpiece_id, work_record_id, body })`, then `attachWorkpieces` | `const { results, counts } = await ctx.eachWorkpiece(async (wp) => { … })`, with `batch_size` and `concurrency` in the `configSchema`. It reports the workpieces itself. |
| Renaming a finished workpiece from `output/` into an outcome folder | `fn` returns `{ sub_bin: '<outcome>' }`: it lands in `output/<outcome>/` |

From 0.47.0 a line-head creates its workpieces with `ctx.seed`, and the lib keeps its registry
(0.48.0 removes `ctx.attachWorkpieces`):

| Before 0.47.0 | From 0.47.0 |
|---|---|
| Read `intake-registry.jsonl`, skip ids seen, write the folder and `pointer.json` in `output/`, append to the registry, `logEvent(…, 'workpiece_created')`, `ctx.attachWorkpieces({ <id>: 'done' })` | `await ctx.seed({ dedup_key, workpiece_prefix \| workpiece_id, pointer }, async (wp) => { …write files… })`; return `{ skip: '<reason>' }` for a unit it won't take |
| A watermark file (`watermark.json`) | `ctx.cursor.get()` / `ctx.cursor.set(value)`, in `cursor.json` |
| Registry lines with the source's key and copies of the pointer | `{ workpiece_id, dedup_key, seeded_at }` (plus `reason` on a skip) |

Rewrite the copied registry before the line head's first run here, building `dedup_key` exactly
as the new code does, or it takes everything in again. `<old key field>` is the field the old
registry deduplicated on (a message id, a sha256); if its timestamp field isn't `seeded_at`
(`captured_at`, `created_at`), put that name in place of `.seeded_at`:

```bash
cd .factory/stations/<HEAD> && mv intake-registry.jsonl intake-registry.jsonl.bak
jq -c '{workpiece_id: (.workpiece_id // null), dedup_key: (.<old key field> | tostring),
  seeded_at: .seeded_at}
  + (if .workpiece_id == null then {reason: (.reason // "skipped")} else {} end)' \
  intake-registry.jsonl.bak > intake-registry.jsonl
```

The full contract (`wp`, failures, `StopError`, `ctx.seed`) is in lib-factory's README,
"Working through workpieces" and "Creating workpieces".

## Words in docs and comments

The running process is a **factory session**, the repo is a **factory**, a **station** was
once a *process*, and a station's handler was once a *step*. "Worker" names nothing in Assembly Line (on assemblyline.sh a worker is a
person). Rewrite README, CLAUDE.md and comments by hand. Leave decision records and finished
WIP history as they are, apart from commands someone might copy.

## Older lib-worker versions

Check `@fob/lib-worker` in the worker's `package.json`. Below 0.35.0, these also apply (from
the lib-worker changelog):

- **Below 0.35.0:** nothing breaking. 0.35.0 added the intake watch (`watch_path` on a
  line-head's step 0; on a factory station, `config.watch_path`).
- **Below 0.34.0:** bins move workpieces only: a workpiece is a folder holding a
  `pointer.json`, and loose files are left alone. `move_files` lost its files mode: `mode:
  "files"`, `pattern` and `recursive` now fail the step. `splitBundlesStep`
  (`lib-worker:split_bundles`) is gone: drop its import and registration in `src/index.js`.
  `moveFiles()` is gone: the conveyor moves workpieces. A line that
  still moves loose files has to move to workpiece folders first. That's a change to the
  line, so plan it with the user before the migration.
- **Below 0.33.0:** stations carry `location`, and the repo has no `.orchestrator/lines/`.
  On Assembly Line a line owns the location and every station is on a line.
  `build-definitions.sh` needs both: in the copy, write one `.orchestrator/lines/<CODE>.json`
  per line (`{ "code", "name", "location" }`, from `fob-orc lines list`) and add `line` to
  each station file.
