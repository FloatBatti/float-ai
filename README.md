# float-ai

**A Claude Code setup you can carry around.** float-ai keeps everything that makes Claude Code work the way you like (instructions, workflow, subagents, skills, plugins, mods, MCP servers, settings) in one git repository, and puts it on any machine with one command.

It is plain files and one PowerShell script, for Claude Code only: no binary to install and no background hooks. Inspired by [gentle-ai](https://github.com/Gentleman-Programming/gentle-ai), with which it is not affiliated; see [NOTICE](NOTICE) for the material it reuses.

## What you get

- **A workflow in `CLAUDE.md`.** ODD sizes each task, tracks large ones in a feature document, works test first and ends every change with a Risk line. When a change touches something risky (data, security, contracts others use, concurrency, delivery), a blind two-judge review checks it before you ship.
- **Subagents with the model you choose.** An explorer, a worker and a verifier for ODD, and two judges and a fixer for the review. Pick a preset (balanced, performance, economy) or a model and effort per agent from the menu.
- **Your skills, plugins and mods, reproducible.** Skills written here are kept in the repository. Third-party skills install from their own repositories at a pinned commit, so they only change when you update them. Plugins and marketplaces are listed in a manifest.
- **`/inventory`**, a mod that lists every mod, plugin and skill you have, explains any of them with Haiku, shows versions, and checks for and applies skill updates.
- **Backups and a dry run.** Nothing is overwritten without a copy first, and every change can be previewed.

## Get started

You need [Claude Code](https://code.claude.com/docs/en/setup), git and PowerShell 7.5 or later (`winget install Microsoft.PowerShell`, also available on macOS and Linux).

```powershell
git clone https://github.com/FloatBatti/float-ai
cd float-ai
./float.ps1
```

`./float.ps1` opens a menu. **Set up this machine** walks you through eight steps with the arrow keys, space and enter:

1. **Persona:** Gentleman (warm mentor, Rioplatense Spanish), Neutral (same mentor, neutral voice) or none.
2. **Responses:** concise (no preamble, no recaps), normal or detailed.
3. **Components:** the workflow, the themes, and each MCP server (Engram memory, CodeGraph, Context7...).
4. **Permissions:** ask before running tools, or run them without asking.
5. **Plugins and mods** to install.
6. **Skills** to install.
7. **Subagent models:** a preset (balanced, performance, economy) or a model and effort per agent.
8. **Summary:** install now, preview what would change, or save the choices only.

Your choices are saved in `float.local.json`, on your machine only. Without that file, `install` installs everything in the repository. Restart Claude Code after installing.

This repository is also my own setup: fork it to change the defaults, the catalog of plugins and skills, or the workflow itself.

## Commands

| Command | What it does |
| --- | --- |
| `./float.ps1` | Opens the menu: set up, change models, check, export, list. |
| `./float.ps1 setup` | Goes straight to the eight setup steps. |
| `./float.ps1 models` | Changes the subagents' models: a preset, or a model and effort per agent. |
| `./float.ps1 install` | Makes this machine match your choices, without the menu. Backs up every file it replaces under `~/.claude/backups/`. `-DryRun` previews it, `-Prune` also deletes managed files the repository no longer has, `-SkipPlugins` leaves plugins alone. |
| `./float.ps1 doctor` | Reports what differs between your choices and this machine: files, settings, MCP servers, subagent models, plugins, missing tools. Changes nothing. |
| `./float.ps1 export` | Brings this machine's changes back into the repository; your personal choices (persona, response length, permissions mode, models, deselected items) stay out of it. Review with `git diff` and commit. |
| `./float.ps1 list` | Lists everything float-ai manages and whether it is installed here. |
| `/inventory` | Inside Claude Code: browse your mods, plugins and skills, see their versions, ask Haiku what one does, and check for and apply skill updates. Keys: `m` `p` `s` switch tabs, `c` checks for updates, `u` updates, `e` explains, `b` goes back. |

## How it is laid out

| Path | Holds |
| --- | --- |
| `claude/` | Files copied into `~/.claude`: `CLAUDE.md`, output styles, themes, subagents and the skills maintained here |
| `manifest/settings.json` | Permissions, hooks, output style, plugins, marketplaces and plugin options |
| `manifest/models.json` | Model presets for the subagents; the repository's agent files use the default one |
| `manifest/mcp.json` | MCP servers. Secrets are never stored: `env` and `headers` values are kept as `{{SECRET}}` |
| `manifest/skills.json` | Third-party skills: repository, folder and pinned commit |
| `manifest/clones.json` | Marketplaces kept as local git clones |
| `manifest/tools.json` | Programs the setup expects, which `doctor` checks |
| `mods/` | A plugin marketplace with the mods made here, such as `inventory` |
| `float.json` | Which files and settings float-ai manages, and the descriptions the menu shows |
| `float.local.json` | Your choices from the menu. Not committed |

Settings are merged, not replaced: float-ai only touches the keys listed in `float.json`, and keeps plugins and marketplaces the machine has beyond the repository's. Paths are stored as `{{HOME}}` and `{{WORKSPACE}}`, so the repository works under any user name and folder.

float-ai does not manage credentials, logins, `settings.local.json`, project-level settings or session history.

## License

float-ai is released under the [MIT License](LICENSE). It includes third-party material under its own licenses, listed in [NOTICE](NOTICE).
