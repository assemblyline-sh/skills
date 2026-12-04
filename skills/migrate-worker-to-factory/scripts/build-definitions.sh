#!/usr/bin/env bash
# Turn the converted station and line files of a copied worker into what creates them in the
# Assembly Line Orchestrator, which holds every definition. Run from the factory repo's root,
# after lib-factory's migrate-conveyor.js and migrate-to-stations.js. Reads
# .orchestrator/{lines,stations}/*.json and writes, per line, into <out-dir>:
#
#   <LINE>.json       an `al-orc lines export` file: `al-orc lines import <LINE>.json`
#                     creates the line and its stations, when the Orchestrator doesn't have it
#   <LINE>.edit.sh    `al-orc stations edit` commands, when the org was imported and the
#                     line's stations already exist there
#   <LINE>.on.sh      the worker's triggers, switched back on at cutover (not before)
#
# Every station is written with its triggers off. Nothing here calls the Orchestrator; read the
# files, then run them. They hold no secrets, but stay out of git (temp/ is ignored).
#
#   build-definitions.sh [out-dir, default temp/al-orc-definitions]
set -euo pipefail

out="${1:-temp/al-orc-definitions}"
[[ -d .orchestrator/stations ]] || { echo "No .orchestrator/stations here: run from the factory repo's root" >&2; exit 1; }
mkdir -p "$out"

node -e '
  const fs = require("fs"), path = require("path");
  const out = process.argv[1];
  const read = (d) => fs.existsSync(d) ? fs.readdirSync(d).filter((f) => f.endsWith(".json")).sort().map((f) => ({ f, j: JSON.parse(fs.readFileSync(path.join(d, f), "utf8")) })) : [];
  const lines = read(".orchestrator/lines"), stations = read(".orchestrator/stations");
  const q = (s) => "\x27" + String(s).replace(/\x27/g, "\x27\\\x27\x27") + "\x27";
  const codeOf = ({ f, j }) => j.short_code || f.split("__")[0].replace(/\.json$/, "");

  const bad = stations.filter(({ j }) => j.steps);
  if (bad.length) {
    console.error("Still have steps (run migrate-conveyor.js and migrate-to-stations.js first): " + bad.map(codeOf).join(", "));
    process.exit(1);
  }

  const by_line = {};
  for (const s of stations) (by_line[s.j.line || "(no line)"] ||= []).push(s);
  const dropped = [];

  for (const [line_code, own] of Object.entries(by_line)) {
    const line = lines.find(({ j }) => j.code === line_code)?.j;
    if (!line) { console.log(`skip ${line_code}: no line file (${own.map(codeOf).join(", ")})`); continue; }

    const exp = { line: { code: line.code, name: line.name || line.code, description: line.description ?? null, location: line.location }, stations: [] };
    const edit = [`# ${line.code}: the line exists in the Orchestrator (check: al-orc lines show ${line.code}).`, `# A station it lacks: change "stations edit <CODE>" to "stations create <CODE>".`];
    const on = [`# ${line.code}: the worker\x27s triggers. Run at cutover, after the line is off on FinOpsBricks.`];

    for (const s of own.sort((a, b) => codeOf(a).localeCompare(codeOf(b)))) {
      const j = s.j, code = codeOf(s);
      const from = j.conveyor?.from;
      const st = {
        short_code: code,
        name: j.name || code,
        description: j.description ?? null,
        config: j.config ?? {},
        ...(from ? { conveyor: { from } } : {}),
        is_enabled: j.is_enabled !== false,
        schedule_cron: j.schedule_cron ?? null,
        schedule_timezone: j.schedule_timezone || "UTC",
        schedule_enabled: false,
        auto_drain_enabled: false,
      };
      exp.stations.push(st);

      const froms = from ? (Array.isArray(from) ? from : [from]) : [""];
      edit.push([
        `al-orc stations edit ${code} --line ${q(line.code)} --name ${q(st.name)}`,
        st.description ? `--description ${q(st.description)}` : null,
        `--config ${q(JSON.stringify(st.config))}`,
        froms.map((b) => `--from ${q(b)}`).join(" "),
        st.schedule_cron ? `--schedule ${q(st.schedule_cron)} --timezone ${q(st.schedule_timezone)}` : null,
        `--enabled ${st.is_enabled} --schedule-enabled false --auto-drain-enabled false`,
      ].filter(Boolean).join(" \\\n    "));

      const auto_drain = j.auto_drain_enabled ?? j.watch_enabled;
      const flags = [j.schedule_enabled ? "--schedule-enabled true" : null, auto_drain ? "--auto-drain-enabled true" : null].filter(Boolean);
      if (flags.length) on.push(`al-orc stations edit ${code} ${flags.join(" ")}`);

      const gone = ["dependencies", "watch_enabled", "tags", "id", "process_id"].filter((k) => j[k] != null && j[k] !== false && !(Array.isArray(j[k]) && j[k].length === 0));
      if (gone.length) dropped.push(`${code}: ${gone.join(", ")}`);
    }

    fs.writeFileSync(path.join(out, `${line.code}.json`), JSON.stringify(exp, null, 2) + "\n");
    fs.writeFileSync(path.join(out, `${line.code}.edit.sh`), edit.join("\n") + "\n");
    fs.writeFileSync(path.join(out, `${line.code}.on.sh`), on.join("\n") + (on.length > 1 ? "\n" : "\n# (manual: nothing to switch on)\n"));
    console.log(`${line.code}  location=${line.location}  stations=${own.length}  -> ${out}/${line.code}.{json,edit.sh,on.sh}`);
  }

  if (dropped.length) {
    console.log("\nNot carried (dependencies: the upstream is conveyor.from only; watch_enabled: now auto_drain_enabled, in <LINE>.on.sh; tags: add with al-orc stations edit <CODE> --add-tag):");
    for (const d of dropped) console.log("  " + d);
  }
' "$out"

echo
echo "Next: read the files, then per line either 'al-orc lines import $out/<LINE>.json'"
echo "or 'bash $out/<LINE>.edit.sh' (SKILL.md, phase 4). Keep <LINE>.on.sh for the cutover."
