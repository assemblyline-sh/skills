# Assembly Line skills

Skills for Claude Code that work on [Assembly Line](https://assemblyline.sh) factories: the
lines and stations that run your repeatable work.

## Install

```
/plugin marketplace add assemblyline-sh/skills
/plugin install assemblyline@assemblyline
```

Update with `/plugin marketplace update assemblyline`. To use one skill without the plugin, copy
its folder from [`skills/`](skills/) into `~/.claude/skills/` (every project) or
`.claude/skills/` (one project).

## Example

Ask for the job in plain words ("migrate worker-acme to a factory"), or call the skill by name:

```
/assemblyline:migrate-worker-to-factory ~/code/worker-acme
```

It surveys the repo first and writes a run plan before changing anything:

```
== Lines (location) and the stations in this repo that belong to each
IN  location=acme-office-pc  stations here=3
RC  location=acme-office-pc  stations here=2

Station triggers:
  IN0        line=IN       cron "0 * * * *" UTC
  IN1        line=IN       bin watch  [lib-worker slug]
  IN2        line=IN       bin watch  [lib-worker slug]
  RC0        line=RC       manual
  RC1        line=RC       manual  [lib-worker slug]
```

## Skills

| Skill | What it does |
|---|---|
| [`migrate-worker-to-factory`](skills/migrate-worker-to-factory/SKILL.md) | Converts a FinOpsBricks `worker-*` repo to an Assembly Line `factory-*` repo, then moves its lines live one at a time without running any line on two engines |

## Docs

- [assemblyline.sh/docs](https://assemblyline.sh/docs): the method, the quickstart and the guides
- [Use with AI agents](https://assemblyline.sh/docs/ai-agents)
- For agents: [assemblyline.sh/llms.txt](https://assemblyline.sh/llms.txt)
- Writing a skill: [CONTRIBUTING.md](CONTRIBUTING.md)

## License

[MIT](LICENSE)
