#!/usr/bin/env bash
# Apply the mechanical worker → factory renames in a copied repo. Run from the factory repo's
# root, after the copy and before any hand edits. Docs, comments and removed APIs are left
# for you; the script lists what it couldn't decide.
#
# The station and line files in .orchestrator/ are left in place: lib-factory's migration
# scripts convert them, and build-definitions.sh turns them into al-orc commands. The factory
# never reads them; they leave the repo in phase 4.
#
#   apply-renames.sh <factory-name> [lib-factory tag, default v0.52.1]
set -euo pipefail

name="${1:?usage: apply-renames.sh <factory-name> [tag]}"
tag="${2:-v0.52.1}"

[[ -f package.json ]] || { echo "Run from the repo root" >&2; exit 1; }
[[ "$name" == factory-* ]] || { echo "The name should start with factory-" >&2; exit 1; }

code_files=$(grep -rlE "@fob/lib-worker'|startWorker|WORKER_LOCATION" src scripts tests test .env.example 2>/dev/null || true)
station_files=$(grep -l '"lib-worker:' .orchestrator/stations/*.json 2>/dev/null || true)

# package.json: name and the runtime dependency
node -e '
  const fs = require("fs");
  const [name, tag] = process.argv.slice(1);
  const p = JSON.parse(fs.readFileSync("package.json", "utf8"));
  p.name = name;
  if (p.dependencies && p.dependencies["@fob/lib-worker"]) {
    const deps = {};
    for (const [k, v] of Object.entries(p.dependencies)) {
      if (k === "@fob/lib-worker") deps["@assemblyline/lib-factory"] = `github:assemblyline-sh/lib-factory#${tag}`;
      else deps[k] = v;
    }
    p.dependencies = Object.fromEntries(Object.entries(deps).sort(([a], [b]) => a.localeCompare(b)));
  }
  fs.writeFileSync("package.json", JSON.stringify(p, null, 2) + "\n");
' "$name" "$tag"
echo "package.json: name $name, @assemblyline/lib-factory#$tag"

# Code: imports, entry point, env name
for f in $code_files; do
  perl -pi -e "s#from '\@fob/lib-worker'#from '\@assemblyline/lib-factory'#g; s/\bstartWorker\b/startFactory/g; s/\bWORKER_LOCATION\b/FACTORY_LOCATION/g" "$f"
  echo "code: $f"
done

# Station files: the conveyor slug
for f in $station_files; do
  perl -pi -e 's/"lib-worker:/"lib-factory:/g' "$f"
  echo "station: $f"
done

# Repo pointer: gone. .factory/factory.json is now written by the factory session at start
# (generated, gitignored); the org comes from the API key in .env.
if [[ -f .orchestrator/worker.json ]]; then
  git rm -q .orchestrator/worker.json 2>/dev/null || rm .orchestrator/worker.json
  echo ".orchestrator/worker.json removed"
fi

echo
echo "Left for you (see name-map.md):"
grep -rnE "findItemByExternalId|createItem|findOrCreateItem|runProcess|item_snapshot|splitBundlesStep|moveFiles\(|validateEnv\([^)]+\)|processWorkpiece|attachWorkpieces|\battach(Report|Document|File)\(|renderTemplate|initTemplates|clearTemp|moveFilesStep|--scenario|@fob/lib-worker['\"]" src scripts tests test 2>/dev/null | sed 's/^/  /' || true
grep -HnE "\{\{" .orchestrator/stations/*.json 2>/dev/null | sed 's/^/  /' || true
if [[ -d .orchestrator/scenarios ]]; then echo "  .orchestrator/scenarios/: replace with --set (name-map.md), then delete"; fi
echo "  docs and comments that say worker: $(grep -rliE '\bworker\b' --include='*.md' . 2>/dev/null | grep -v node_modules | wc -l | tr -d ' ') markdown files"
echo
echo "Next: lib-factory's scripts/migrate-conveyor.js and scripts/migrate-to-stations.js, the ctx rewrite"
echo "(name-map.md), then build-definitions.sh (SKILL.md, phases 3 and 4)"
