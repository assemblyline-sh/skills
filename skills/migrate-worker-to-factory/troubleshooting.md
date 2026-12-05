# Troubleshooting

Problems met in earlier migrations, and what fixed them.

| Symptom | Cause | Fix |
|---|---|---|
| `al-orc status` fails with the copied key | The org hasn't been imported into the Assembly Line orchestrator, or the key's org was marked for deletion | Ask the Assembly Line team to import the org, or create a new key in Settings → API keys |
| `API key lacks stations:read permission` | A key created before scopes were renamed (`processes` → `stations`) | Re-import the org, or create a new key |
| The session starts but the bin watcher lists every station as untriggered | Expected during the conversion: every trigger is off | Switch a line's flags on when it moves (cutover step 4) |
| An auto-drain station never fires after `auto_drain_enabled` went on | The session read its definitions before the change | Restart the factory session (al-orc prints this warning) |
| A scheduled station didn't run at the slot | `schedule_enabled` is still off in the orchestrator, or the job runner is down | `al-orc stations show <ST>`; `al-orc stations edit <ST> --schedule-enabled true` |
| `npx factory stations run <CODE>` says it is not defined in the orchestrator | The definitions weren't created yet | `build-definitions.sh`, then import or edit (phase 4); or `--empty` |
| `al-orc lines import` fails because the line exists | The org was imported from FinOpsBricks with its lines | Run `<LINE>.edit.sh` instead, with `create` for a station the orchestrator lacks |
| `al-orc stations push` or `pull`: unknown command | Removed in al-orc 0.11: the orchestrator holds the only copy | `al-orc stations create` / `edit`, `al-orc lines import` |
| `.factory/` shows in `git status` | `.factory/` isn't gitignored | Add `.factory/` to `.gitignore`: the runtime's folder (definitions, bins, work records) is never committed |
| The first run here seeded everything again | The intake registry wasn't copied, or was copied but not rewritten to `dedup_key` lines | Stop the line, delete what it seeded, copy `intake-registry.jsonl` from the worker and rewrite it ([name-map.md](name-map.md#station-code-on-lib-factory-052)), run again |
| A station has lost its tags | `lines import` and `build-definitions.sh` don't carry tags | `al-orc stations edit <ST> --add-tag <tag>`, or accept it. Tags only label stations |
| `build-definitions.sh`: `Still have steps` | A station file still has `steps` (and maybe the old `move_files` conveyor step) | Run lib-factory's `scripts/migrate-conveyor.js`, then `scripts/migrate-to-stations.js`, from the factory root |
| A station takes only part of its `input/` per run | Each station caps its own batch (`batch_size` in its config), by design | The session starts it again while `input/` has work; `al-orc stations edit <ST> --set batch_size=<n>` to take more |
| `build-definitions.sh` skips a line: `no line file` | Repo from before lib-worker 0.33.0 | Write the line file and add `line` to each station file ([name-map.md](name-map.md#older-lib-worker-versions)) |
| The session logs an auto-drain station with neither a conveyor nor a `watch_path` and skips it | A line-head switched to auto-drain with no inbox to watch | `al-orc stations edit <ST> --set watch_path=<dir>`, or schedule it instead |
| `npm install` fails on `github:assemblyline-sh/lib-factory` | No access to the repo, or the tag doesn't exist | Check `git ls-remote git@github.com:assemblyline-sh/lib-factory.git` and the tag in `package.json` |
| A station ran the moment its schedule went on, not at the next slot | A slot was missed since `last_run_at`, and the scheduler catches it up | Expected. Switch schedules on just after a slot, and use that run as the first check |
| `Poll error: fetch failed` a few times in the factory log, then normal | A short network drop between the machine and the orchestrator; the session polls again | Nothing to do if it stops on its own. If it repeats, check the machine's network and `ORCHESTRATOR_URL` |
| The factory copy is missing code the worker runs | The worker's checkout had uncommitted or unpushed changes when it was copied | Commit and push them in the worker, then pull them into the factory repo (`git pull finopsbricks main`) and redo the renames on the new files |
| Jest aborts with a Watchman `dyld` or socket error | A broken Watchman install, unrelated to the migration | `npm test -- --no-watchman` |
| Tests fail after the conversion | Compare with the worker repo first: suites that import moved files may already fail there | Only new failures count |
| The worker folder can't be deleted: the factory lacks `.factory/work_records/` | The run logs weren't carried at the stop | `rsync -a --ignore-existing <worker>/temp/work_records/ <factory>/.factory/work_records/`, then retire as in cutover.md |
| A secret appeared in the output | A command printed `.env` values | Tell the user, and rotate that key once the migration is done |
