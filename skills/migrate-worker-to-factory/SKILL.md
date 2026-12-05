---
name: migrate-worker-to-factory
description: Migrate a FinOpsBricks worker repo (worker-<name>, built on @fob/lib-worker) to an Assembly Line factory repo (factory-<name>, built on @assemblyline/lib-factory), then move its lines live one at a time from the FinOpsBricks orchestrator to the Assembly Line orchestrator. Use when someone asks to migrate, port or convert a worker, worker repo or lib-worker code to a factory or to Assembly Line.
argument-hint: "[path to the worker repo]"
---

# Migrate a worker to a factory

Turns `worker-<name>` into `factory-<name>` and moves its lines to the Assembly Line
orchestrator without running any line on two engines at once. The worker repo is copied, not
renamed: it keeps running on FinOpsBricks until each of its lines has moved.

The migration has two halves, and they're done at different speeds:

1. **Convert the code** (phases 1–4): a copy of the repo with the renames applied, tested,
   and its lines and stations defined in the Assembly Line orchestrator with every trigger
   off. Nothing runs yet. This can be done in one sitting.
2. **Move the lines** (phases 5–7): one line at a time, switch it off on FinOpsBricks, carry
   its state across, switch it on here, watch it run. Spread over hours or days.

A worker commits its definitions as `.orchestrator/lines/` and `.orchestrator/stations/` files
and pushes them with `fob-orc`. A factory has none: the Assembly Line orchestrator holds the
only copy of every line and station, changed with `al-orc` or its UI, and the factory session
reads its location's at start (lib-factory 0.50+). The worker's files are the migration's input,
never part of the factory.

## Ground rules

- **One engine per line.** Before a line's triggers go on here, they are off on FinOpsBricks
  and its in-flight work has finished.
- **Ask before anything outside the new repo:** creating the GitHub repo, creating or
  changing lines and stations in the orchestrator, switching FinOpsBricks schedules off,
  stopping or starting processes on a machine.
  Show what you will change and wait for a yes.
- **Never print secrets.** Read `.env` files by key name only (`grep -E '^[A-Z_]+=' .env |
  cut -d= -f1`). Copy them whole with `cp`, edit with `sed` on the line you mean, and never
  `cat` or `grep` a value.
- **Keep state out of this skill.** The run plan and progress for this migration live in the
  new repo, in `docs/wip/migrate-from-worker-<name>.md`. Create it in phase 1, update it at
  the end of every phase, and read it first if you're picking up a migration halfway.
- **Fictional examples** in anything you write that could be shared (`acme`, `globex`).

## Before you start

Check these and stop if one fails; the fix is in [troubleshooting.md](troubleshooting.md).

- `al-orc` 0.11 or later is installed (`al-orc --version`). `al-orc status` shows the right
  org on the Assembly Line orchestrator. If the org was imported from FinOpsBricks, the
  worker's existing API key works there ([cutover.md](cutover.md#cli-profiles)).
- Note whether `al-orc lines list` already shows the worker's lines. An org imported from
  FinOpsBricks brings its lines and stations, with schedules off; phase 4 then updates them.
  Otherwise phase 4 creates them.
- You know which machine runs the worker today and how (usually pm2), and you can reach it.

## Phase 1: Survey

Run `scripts/scan-worker.sh <worker-dir>` and read the whole output. It lists the git state,
the lib-worker version, the imports and calls to rename, each line with its location and the stations that
belong to it, each station's triggers, the intake registries in `temp/`, and the env key
names.

From it, write the run plan into the new WIP file: one row per line with its location,
trigger, what it reads, what it writes outside its own bins, what happens if it runs twice,
and the order you'll move it in. Read-only and manual lines go first; lines that write to
outside systems on a schedule go last. The table format and how to judge each column are in
[run-plan.md](run-plan.md).

Watch for:
- **Uncommitted or unpushed changes**, here or in the checkout on the machine that runs the
  worker (`git status --short` and `git rev-parse HEAD` there). The running worker may be
  ahead of the repo. Settle it first, with the user's yes: commit and push in the worker,
  then pull on the machine, so both checkouts and the copy start from the same commit.
- Line files for lines whose stations live in another repo. A line belongs to the repo that
  holds its station files; leave the others out of the plan.
- A lib-worker older than 0.35.0: it brings extra breaking changes
  ([name-map.md](name-map.md#older-lib-worker-versions)).
- A line whose location is a machine the worker doesn't run on. Ask where it should run.

## Phase 2: Copy the repo

Ask the user where the factory repo lives (GitHub org, name `factory-<name>`, visibility).
Then copy it with its history:

```bash
git clone --no-hardlinks <worker-dir> <factories-dir>/factory-<name>
cd <factories-dir>/factory-<name>
git remote rename origin finopsbricks
git remote add origin git@github.com:<org>/factory-<name>.git
```

Create the empty GitHub repo (`gh repo create <org>/factory-<name> --private`) only after the
user says yes, then push. First commit: one line in CLAUDE.md saying this is the Assembly
Line fork of the worker, and that the `finopsbricks` remote is never pushed to.

## Phase 3: Convert the code

From the new repo's root, run `scripts/apply-renames.sh factory-<name>` (it installs
lib-factory `v0.52.1`; a second argument picks another tag), then go through
[name-map.md](name-map.md) for what the script can't decide: docs and comments that say
"worker", `item_snapshot` reads, removed APIs, and older-version changes. The script also
removes `.orchestrator/worker.json`: the factory session writes `.factory/factory.json`
itself. The `@fob/*` station libraries (`lib-worker-ai`, `-email`, `-google`, `@fob/stm`)
stay: they don't import lib-worker.

Then move the steps to stations. A worker station runs a list of steps; a factory station
has one handler, `src/stations/<CODE>__<name>/station.js`, and one `config`. lib-factory's
repo (github.com/assemblyline-sh/lib-factory, not the npm package) has two scripts for this;
run each from the factory root, `--dry-run` first, on a clean git tree:

1. `node <lib-factory repo>/scripts/migrate-conveyor.js`: a `lib-factory:move_files` step 0
   becomes `"conveyor": { "from": … }`.
2. `node <lib-factory repo>/scripts/migrate-to-stations.js`: `src/steps/` becomes
   `src/stations/`, `defineStep` becomes `defineStation`, each station file's `steps` becomes
   its `config`, and `src/index.js` discovers stations. A step two stations share moves to
   `src/shared/`. It lists what it couldn't rewrite; fix those by hand.

The second script needs every station to have exactly one step. A station with several is
merged into one handler first (or split into stations on the line): that changes the line,
so plan it with the user ([name-map.md](name-map.md#steps-become-stations)).

The scripts write station code for lib-factory 0.43; the factory runs 0.52. Rewrite each
station to reach its run through `ctx` and a line head to create workpieces with `ctx.seed`
([name-map.md](name-map.md#station-code-on-lib-factory-052)).

## Phase 4: Verify, then define the lines in the orchestrator

- `npm install`, then `npm test` and `npm run typecheck`. Run both in the worker repo first
  and compare: tests that already failed there may fail here, and the typecheck may have
  fewer errors (lib-factory fixed some JSDoc types), but nothing new may appear.
- `npx factory stations list` loads every station.
- Run `scripts/build-definitions.sh`. From the converted station files it writes, per line in
  the plan, into `temp/al-orc-definitions/`: `<LINE>.json` (an `al-orc lines export` file),
  `<LINE>.edit.sh` (`al-orc stations edit` commands) and `<LINE>.on.sh` (the worker's
  triggers). Every station is written with schedule and auto-drain off; `dependencies` and
  `watch_enabled` are dropped (a station's upstream is only `conveyor.from`;
  `watch_enabled` is now `auto_drain_enabled`, kept for the cutover in `<LINE>.on.sh`). Copy
  the `.on.sh` commands into the run plan.
- Show the user the files, then for each line in the plan: if the orchestrator doesn't have
  it, `al-orc lines import temp/al-orc-definitions/<LINE>.json`; if it does (imported org),
  `bash temp/al-orc-definitions/<LINE>.edit.sh`, with `create` for any station it lacks.
  Lines left out of the plan aren't touched.
- Confirm with `al-orc stations list` that every station of the plan exists with schedule
  and auto-drain off. Run one read-only station locally if there is one
  (`npx factory stations run <CODE>`: it takes its config from the orchestrator).
- Take the definitions out of the repo: `git rm -r -q .orchestrator`, add `.factory/` to
  `.gitignore` (the runtime's folder: the session writes `.factory/factory.json`, the bins
  and the work records there; it isn't committed or synced), and drop
  `scenarios` folders and docs that tell anyone to edit or push a station file.
- Commit and push the repo.

## Phase 5: Start an idle factory session

On the machine the worker runs on, ask first, then: clone the factory repo, `npm install`,
copy the worker's `.env` and change only `ORCHESTRATOR_URL` and `WORKER_LOCATION` →
`FACTORY_LOCATION`, and start it the way the worker runs (`pm2 start src/index.js --name
factory-<name>`). The log must show `Session established` and the right location, and the
bin watcher's warning should list every station as untriggered. The session reads its
location's lines and stations from the orchestrator and writes `.factory/factory.json`.
Details:
[cutover.md](cutover.md#start-the-factory-session).

## Phase 6: Move the lines, one at a time

When every line in the plan moves to this one factory session and the user is fine with a
short pause, there's a simpler path: stop the worker, copy all of its `temp/stations/` into the
factory's `.factory/stations/` at once and
switch every line on together ([cutover.md](cutover.md#move-every-line-at-once)). Otherwise,
for each line in plan order, follow [cutover.md](cutover.md#move-one-line). In short:

1. Switch its triggers off on FinOpsBricks (schedule flags in the worker's station files,
   pushed with `fob-orc stations push`, committed in the worker repo). Do it before the
   next cron slot.
2. Wait until it is idle: no running work records for its stations, nothing in its `doing/`
   or `input/` bins.
3. Copy its `temp/stations/<STATION>/` folders from the worker checkout into the factory
   checkout's `.factory/stations/`, intake registries included. Without them the line-head treats everything it
   has ever seen as new.
4. Switch its triggers on here: the line's `<LINE>.on.sh` commands from the run plan
   (`al-orc stations edit <ST> --schedule-enabled true`, `--auto-drain-enabled true`). A
   schedule takes effect at once; auto-drain after the factory session restarts, which
   al-orc's warning asks for. A schedule switched on after a missed slot runs that slot at
   once, so switch on just after a slot and expect one immediate run.
5. Watch the next scheduled run and start one by hand with `al-orc stations run <HEAD>`. The
   report should count already-captured items as `seen`, not seeded again (`skipped` is an
   item the station turned down with `{ skip: reason }`).

Update the WIP after every line.

## Phase 7: Stop the worker

When every line in the plan has moved, check that nothing else of the worker is active on
FinOpsBricks, then (after a yes) `pm2 stop worker-<name> && pm2 save`. Copy the worker's
local run logs too, so the factory holds its full history: `rsync -a --ignore-existing
<worker>/temp/work_records/ <factory>/.factory/work_records/`. Keep the worker stopped, not
deleted, for a week. Record in the WIP what moved, what stayed and why, and anything that
broke. Suggest rotating the API key if it was ever displayed.

After the week, offer to retire the worker so it doesn't linger: check that nothing outside
git is left behind, keep a backup, archive the GitHub repo, delete the checkout on every
machine and the pm2 entry ([cutover.md](cutover.md#retire-the-worker)). Ask before each
of these; deleting and archiving are the user's call.

## Related

- [name-map.md](name-map.md): every rename, and the breaking changes by lib-worker version
- [run-plan.md](run-plan.md): how to judge each line and order the moves
- [cutover.md](cutover.md): CLI profiles, starting the session, moving lines, rollback,
  retiring the worker
- [troubleshooting.md](troubleshooting.md): what went wrong in earlier migrations
