# float-ai

[![tests](https://img.shields.io/github/actions/workflow/status/FloatBatti/float-ai/tests.yml?branch=main&label=tests&logo=github)](https://github.com/FloatBatti/float-ai/actions/workflows/tests.yml)
[![license](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![PowerShell](https://img.shields.io/badge/PowerShell-7.5%2B-blue?logo=powershell&logoColor=white)](https://learn.microsoft.com/powershell/scripting/install/installing-powershell)

[Leer en castellano](README.es.md)

**A Claude Code setup you can carry around.** float-ai keeps everything that makes Claude Code work the way you like (instructions, workflow, subagents, skills, plugins, mods, MCP servers, settings) in one git repository, and puts it on any machine with one command.

It is plain files and one PowerShell script, for Claude Code only. With Gentle Shell installed it also runs Gentle AI's own installer, which Gentle Shell's package carries, and takes Gentle AI's Claude Code edition from it (see [Gentle Shell](#gentle-shell-and-gentle-ai)). Inspired by [gentle-ai](https://github.com/Gentleman-Programming/gentle-ai), with which it is not affiliated; see [NOTICE](NOTICE) for the material it reuses.

## What you get

- **A workflow in `CLAUDE.md`.** Gentle AI's rules, as its installer writes them for Claude Code (with Gentle Shell installed), then float-ai's own. With them, ODD sizes each task, tracks large ones in a feature document, works test first and ends every change with a Risk line. When a change touches something risky (data, security, contracts others use, concurrency, delivery), Gentle AI's receipt-driven review checks it before you ship. The long parts (how to run that review, delegate and track large work) stay in files Claude reads only when they apply, so a session starts with about 9,500 tokens of rules instead of 22,000.
- **Subagents with the model you choose.** Gentle Shell's explorer, worker and verifier for ODD, Gentle AI's review lenses and refuter, and the Judgment Day judges and fixer. Pick a preset (balanced, performance, economy) or a model and effort per agent from the menu.
- **Your skills, plugins and mods, reproducible.** Skills written here are kept in the repository. Third-party skills install from their own repositories at a pinned commit, so they only change when you update them. Plugins and marketplaces are listed in a manifest.
- **`/inventory`**, a mod that lists every mod, plugin and skill you have, explains any of them with Haiku, shows versions, and checks for and applies skill updates.
- **prompt-polish**, a mod with a **✦ Refine prompt** button above the prompt box (and `/refine`) that rewrites a rough draft into a clear, structured prompt before you send it, with Undo.
- **delegate**, a mod with a **⇢ Delegate…** button above the prompt box (and `/delegate`) that writes the order for another agent (Codex, Copilot or any other) with what the conversation already knows. You correct it and copy it; it runs nothing.
- These three mods speak Spanish or English: the language chosen in Claude Code (`language` in its settings) when there is one, else the one of float-ai's menus. The mods other people make keep their own.
- **`/watch-video`**, a plugin that lets Claude watch a video (a file, a link or a Jira attachment) and answer about it. It needs ffmpeg, which `doctor` checks, and Python 3.10 or later with `faster-whisper` (plus `yt-dlp` for links), which the plugin itself asks for.
- **Backups and a dry run.** Nothing is overwritten without a copy first, and every change can be previewed. float-ai keeps its 10 newest backups and the first one, from its first run: the files that run changed, as they were before.

## How the workflow works: ODD and RDD

Both ideas come from [gentle-ai](https://github.com/Gentleman-Programming/gentle-ai), created by Alan Buscaglia ([Gentleman Programming](https://github.com/Gentleman-Programming)). float-ai takes his workflow from Gentle AI's installer, the rules it writes into `CLAUDE.md` for Claude Code, and adds its own after them; it copies his agents from Gentle Shell. Without the installer, `CLAUDE.md` gets only float-ai's rules.

### ODD: Organic Driven Development

ODD is how the agent handles every request, without you asking for a workflow or a plan. It replaced gentle-ai's earlier Spec Driven Development (SDD), which ran the same planning phases for a one-line fix as for a new feature. With ODD the effort matches the request:

1. **Authorize.** Decide whether the request asks for a change. Questions, explanations, reviews and plans stay read-only.
2. **Explore.** Read the code and requirements the decision needs, and no more.
3. **Resolve uncertainty.** Ask one question only for a real product decision, then wait for the answer.
4. **Size.** A task is small when it is understood, touches nothing risky, and could be finished from the request and `git diff` alone. Otherwise it is large. Counts of files, tests or commands never decide it.
5. **Track, for large tasks only.** Before the first change, write `odd/tasks/<feature>.md`: your exact words as numbered specs, one line per task, and a log of decisions. A copy goes to Engram memory, so the work can resume in another session.
6. **Implement.** Test first when a test fits: one failing test per rule you asked for, one test per existing command the change touches, and the output of those commands compared before and after the change. Large tasks are committed in units of about 400 changed lines on a feature branch.
7. **Close.** Report what was verified, every check that failed or was skipped, the next step, and a Risk line that names what could go wrong.

### RDD: Receipt-Driven Development

RDD is gentle-ai's review of a finished change. It freezes the exact change before anyone reads it, chooses how deep to look from the change's risk, allows one bounded correction, and never commits, pushes or opens a pull request for you. Gentle AI's own program, `gentle-ai`, runs it, and with Gentle Shell installed float-ai gives Claude Code its rules, agents and hooks (see [Gentle Shell](#gentle-shell-and-gentle-ai)):

- **When:** Gentle AI's rules have the agent assess each finished change (`gentle-ai review assess`); a high-risk one is reviewed once you agree. `/rdd disable` turns the review off, `/rdd enable` turns it back on and `/rdd` says whether it is on (`gentle-ai review mode`).
- **How:** `gentle-ai` freezes the change, runs a fresh Claude Code reviewer without tools for each lens it picks (risk, resilience, readability, reliability), a refuter for severe findings and a validator for the one correction, and keeps its receipts in the repository's `.git/gentle-ai`. Its hooks check the review when a session starts and when a turn ends.
- **Result:** approved, correction required or escalated. It is information, not permission: commit, push and merge stay your decision.

The **Judgment Day** skill stays for a review you ask for by name: two blind judges read the same change, and only severe problems are fixed, after asking you. Its judges and its fixer go with it: uninstall the skill in **Mods, plugins and skills** and they leave too, while the automatic review stays as it is.

## Gentle Shell and Gentle AI

Gentle Shell is the `gentle-pi` npm package (`npm install -g gentle-pi`). `install` finds it where npm keeps global packages (`npm root -g`; `FLOAT_NPM_ROOT` names that folder instead of asking npm), or takes the folder `FLOAT_GENTLE_PACKAGE` names. `FLOAT_GENTLE_DIR`, optional, names Gentle Shell's agent folder. With the package:

- Gentle AI's installer, `gentle-ai` (the one `FLOAT_GENTLE_AI` names, else the newest the package carries under `.gentle-ai/v<version>/`, else a `gentle-ai` on your PATH), runs for its Claude Code edition (`install --agent claude-code --components persona,skills`) in a staging folder with a HOME of its own, never in your Claude Code folder, with its telemetry (`DO_NOT_TRACK=1`) and self-update off, and stopped if it has not finished after 120 seconds (`FLOAT_GENTLE_AI_TIMEOUT` sets other seconds). float-ai takes from it Gentle AI's part of `CLAUDE.md`, inside float-ai's section and above float-ai's own rules (the sections `installer.onDemand` lists in `manifest/gentle.json` go to `~/.claude/float-ai/rules/` instead, and `CLAUDE.md` says when Claude must read each file, with a permission to read that folder without asking; `install` and `doctor` name a listed section Gentle AI no longer writes, and a renamed one stays in `CLAUDE.md`); the skills and agents it writes (`installer` in `manifest/gentle.json`: judgment-day, the review lenses and refuter, skill-registry and more), as it wrote them, with the model you chose; and its hooks, but the telemetry ones, each calling by its quoted full path a copy of the `gentle-ai` that ran, which install keeps at `~/.claude/float-ai/bin/gentle-ai` with the installer's extension when it is only letters and digits (`.exe`, `.cmd` and so on), written whole through a temporary file and again only when the installer changes (until a first copy can be written, the hooks call the installer itself, and install says so; a `gentle-ai` found on your PATH is never copied: the hooks call it where it is), so the hooks keep working when Gentle Shell replaces its `.gentle-ai/v<version>/` folder; `doctor` says when a Gentle AI hook's program is not there, or when the hooks call the installer because the copy is not there, and `export` leaves out the hooks that name the copy or the installer by its path on this machine, while a hook of yours that calls `gentle-ai` by name stays (install leaves it out only when it runs what one of Gentle AI's own hooks already runs for the same event, so it does not run twice). `settings.json` also gets `DO_NOT_TRACK=1` and `GENTLE_AI_NO_SELF_UPDATE=1` in `env`, so what Claude Code runs of it sends no telemetry and does not update itself either. Your permission mode, output style, MCP servers and the rest of `settings.json` stay float-ai's. Gentle AI's rules and `/rdd` call `gentle-ai` by name, so install also adds it as a command next to `float-ai`, unless you already have a `gentle-ai` of your own on the PATH; `doctor` says when it cannot be found. When an earlier Gentle AI or Gentle Shell left its record in `~/.gentle-ai/state.json`, install writes the installed version in it, after a backup, as Gentle AI's review does not start with an older one. A run is kept while the scope, the workflow choice, the persona and the installer stay the same; changing one in the menu runs it again. When the package has none, it fails, it is stopped or it writes what float-ai cannot read, `install` and `doctor` say so, `CLAUDE.md` gets only float-ai's rules, and the package gives what it has. Only for the whole machine, not a project.
- Gentle Shell's own version of branch-pr, chained-pr, cognitive-doc-design, comment-writer, issue-creation, judgment-day, skill-creator, skill-improver and work-unit-commits (those the installer does not write), the doc they link, its workflow agents (gentle-ai-explore, gentle-ai-verify, gentle-ai-worker) and its Judgment Day agents (when the installer does not write them) go to Claude Code. The agents get Claude Code's tool names, in their frontmatter and in their text, the CodeGraph and Engram tools of the MCP servers float-ai installs, and the model and effort you chose; one whose text still names a tool Claude Code lacks gets a warning. The verifier runs two helpers of the package, which install names in `settings.json` (`env`: `GENTLE_PI_VERIFIER_PREPARER`, `GENTLE_PI_VERIFIER_PROBE_RUNNER`; in a project, `settings.local.json`), as Gentle Shell does for it; `doctor` checks that they name files that are there, even when run from a terminal. The workflow agents replace float-ai's older odd-explorer, odd-verify and odd-worker: `install` deletes those after a backup, and a model you chose for one moves to its replacement. The list is `manifest/gentle.json`. A file you add inside one of those skill folders stays: `install` names it and deletes it only with `-Prune`, after a backup.
- With `FLOAT_GENTLE_DIR`, the catalog skills and the MCP servers go to Gentle Shell too, except engram, which Gentle Shell brings itself; a server it already lists stays as it is. Updating a catalog skill updates Gentle Shell's copy too.

Without Gentle Shell nothing is copied: what an earlier install copied stays, and `install` and `doctor` name what is missing. When Gentle AI's installer is not found either, they say in one line how to get both (`npm install -g gentle-pi`); the rest of the install runs as usual.

## Get started

You need [Claude Code](https://code.claude.com/docs/en/setup). The installer checks for git and PowerShell 7.5 or later and offers to install them on Windows.

**Windows**: run this in PowerShell, or download [`install.cmd`](install.cmd) and double-click it:

```powershell
irm https://raw.githubusercontent.com/FloatBatti/float-ai/main/install.ps1 | iex
```

**macOS and Linux:**

```bash
curl -fsSL https://raw.githubusercontent.com/FloatBatti/float-ai/main/install.sh | bash
```

The installer clones float-ai into `~/float-ai` (set `FLOAT_AI_HOME` to choose another folder), adds a `float-ai` command to your PATH and opens the menu. Run it again at any time to update. To do it by hand instead:

```powershell
git clone https://github.com/FloatBatti/float-ai
cd float-ai
./float.ps1
```

Every install adds the `float-ai` command to your PATH when it is missing, however you got float-ai.

A setup made while the kit was called poly or batrix keeps working: install reads its choices from `poly.local.json`, next to `float.ps1`, until it saves `float.local.json` (after a new clone, copy the old file there first), takes over the `CLAUDE.md` section it marked `<!-- poly:` (writing it back as `<!-- float:`), counts its `poly-<time>` backups and its skills' `.poly-source.json` markers as float-ai's, and removes a `poly` or `batrix` command whose script is gone.

`float-ai` opens the menu from any folder. The menus are in English or Spanish: the first time, you pick one, and **Language / Idioma** in the menu changes it. The console draws in true color; set `NO_COLOR=1` for plain text. **Set up** walks you through nine steps with the arrow keys, space and enter:

1. **Where:** globally, for every project on this machine (`~/.claude`), or for the project in the current folder only (its `.claude` folder and `.mcp.json`, which you can commit so your team gets the same setup).
2. **Persona:** Gentleman (warm mentor, Rioplatense Spanish), Neutral (same mentor, neutral voice) or none.
3. **Responses:** concise (no preamble, no recaps), normal or detailed.
4. **Components:** the workflow, the themes, the skills for GitHub Copilot (off until you choose it: `install` then copies your chosen skills to `~/.copilot/skills`, except the ones in `manifest/copilot.json`, which need Claude Code, and leaves any of yours with the same name alone), and each MCP server (Engram memory, CodeGraph, Context7...).
5. **Permissions:** ask before running tools (the default), or run them without asking.
6. **Plugins and mods** to install.
7. **Skills** to install.
8. **Subagent models:** a preset (balanced, performance, economy) or a model and effort per agent. Each screen explains what the agent does, so you know where a strong model pays off.
9. **Summary:** install now, preview what would change, or save the choices only.

Your choices are saved in `float.local.json` (for a project, in its `.claude/float.local.json`). Without that file, `install` installs everything in the repository. Restart Claude Code after installing.

**Your own rules in `CLAUDE.md` are safe.** float-ai keeps its rules between `<!-- float:start -->` and `<!-- float:end -->` and only ever replaces that section; write your own rules outside it. If you already had a `CLAUDE.md`, the first install puts float-ai's section on top and leaves your text below it (a copy of the file goes to the backups too). `doctor` and `export` look only at float-ai's section, so your rules never reach the repository.

**What you turned off in Claude Code stays off.** `install` and updates turn on only the plugins and mods they install: one that is already here and that you turned off keeps its place, and install says so (`claude plugin enable <name>` turns it on again). To turn a mod, a plugin or a skill off without uninstalling it, open **Mods, plugins and skills** in the menu and choose **Turn on or off**: what is off stays installed and uses no context. A skill that is off is one entry in Claude Code's own `skillOverrides` setting (in a project, in its `.claude/settings.local.json`, so it is only for you). **Uninstall several**, on the same page, takes out all the ones you mark, after a last question. That page also lists the subagents and what uses each one: one of your own can be uninstalled there, and float-ai's stay while something here uses them.

**Two things that come from the mods and from Gentle AI.** `skins` and `next-steps` both use the key `0`: `/skin compact off` removes the button of `skins` that has it. And Gentle AI keeps an index of your skills in an `.atl/` folder in each project: a line `.atl/` in `~/.config/git/ignore` keeps git from showing it in any of them.

A project setup leaves out what Claude Code reads only from your user folder (themes and plugin options) and personal preferences such as your default model. Its `.claude/settings.json` is meant to be committed, so it holds only what is safe to share (permissions without the permission mode, hooks, and plugins from GitHub or git marketplaces). Your output style, permission mode and plugins from local-folder marketplaces go to `.claude/settings.local.json`, which Claude Code keeps out of git (float-ai also adds it and `.claude/float.local.json` to the repository's `.git/info/exclude` when they are not ignored yet; your `.gitignore` is never edited). In `settings.local.json` float-ai only owns `permissions.defaultMode`: your own allow/deny entries stay. Your home folder is never treated as a project: open float-ai inside a project folder to set one up.

This repository is also my own setup: fork it to change the defaults, the catalog of plugins and skills, or the workflow itself.

## The console

The menu shows its options and, beside them, what the focused one does, in windows at least 88 columns wide; narrower ones keep one column. **Check**, **List everything** and **Show backups** open as sections to move through, starting at the first with something to look at (`PgUp` and `PgDn` read on in a long one). Updates and removals stay on one screen, which ends with what each one went to or why it failed; their full listing is in `~/.claude/float-ai-update.log`.

## Commands

| Command | What it does |
| --- | --- |
| `float-ai` or `./float.ps1` | Opens the menu: set up, change models, update float-ai, its tools or its skills, check, list, see, update or uninstall every mod, plugin and skill, see the backups and optimize your `CLAUDE.md`, switch between global and this project. Its header shows float-ai's branch and commit, the scope, and whether float-ai is up to date; a ★ marks float-ai, the tools or the skills when something newer exists, from a check the menu runs in the background (`check-updates`). |
| `float-ai help` | Lists every command in a line each. `float-ai help replace`, or `float-ai replace --help`, explains one with its options and examples. A command or an option that does not exist runs nothing and names the closest one. `-DryRun` is refused where there is no preview (`setup`, `models`, `export`, `check-updates`), and a name after a command that takes none (`install archify`), instead of being ignored. Also in the menu as **float-ai's commands**. |
| `float-ai setup` | Goes straight to the nine setup steps. |
| `float-ai upgrade` | Updates float-ai (`git pull`) and Gentle Shell (`npm install -g gentle-pi@latest`, when it is installed and npm has a newer one), and reinstalls both with your choices. `-Offline`, `-Project` or `FLOAT_GENTLE_PACKAGE` leave Gentle Shell as it is. Also in the menu as **Update float-ai**. |
| `./float.ps1 models` | Changes the subagents' models: a preset, or a model and effort per agent. |
| `./float.ps1 install` | Makes this machine match your choices, without the menu. Backs up every file it replaces under `~/.claude/backups/`, keeping the 10 newest float-ai backups there and the first one. It points out the plugins, MCP servers and skills it installed that the repository no longer lists (`doctor` counts them as differences). `-DryRun` previews it, `-Prune` also deletes managed files the repository no longer has and removes those plugins, servers and skills, after a backup, `-SkipPlugins` leaves plugins alone. In a terminal, install draws one live screen (a bar with the percentage, each section with its state, the last lines of what it did) and ends with a box that counts what changed, lists every warning and says where the backups and the full log are (`~/.claude/float-ai-install.log`, readable only by you; MCP secrets are masked there and on screen); when its output goes to a file or another program it prints the plain listing instead, and `FLOAT_PLAIN=1` always does. Skill folders float-ai did not install, such as your own, are never pruned: `float-ai extras` lists the ones that hold a `SKILL.md`, and leaves folders without one alone. If a skill or plugin that `-Prune` removes cannot be removed, install says why, goes on with the rest and exits 1. |
| `float-ai backups` | Lists float-ai's backup folders, newest first, with the full path of every `.md` file each holds (`CLAUDE.md`, output styles, agents, skills), and marks the first one, which is always kept. Also in the menu under **CLAUDE.md and backups**. |
| `float-ai optimize` | Asks Claude (`claude -p`) to say your own part of `CLAUDE.md` in fewer words and to name the rules in it that contradict float-ai's. **It uses your Claude account's usage**, and says so before it calls Claude. It shows the changes in order and replaces your part only if you answer `y`, after a backup; float-ai's section is never changed. Claude runs with no tools and no MCP servers, so it can only answer. `-DryRun` calls nothing. Also in the menu under **CLAUDE.md and backups**. |
| `./float.ps1 doctor` | Reports what differs between your choices and this machine: files, settings, MCP servers, subagent models, plugins, missing tools. On Windows it also points out a stray quote in your PATH, which hides the folders after it from some programs. Changes nothing. |
| `./float.ps1 export` | Brings this machine's changes back into the repository; your personal choices (persona, response length, permissions mode, models, deselected items) stay out of it. Review with `git diff` and commit. |
| `./float.ps1 list` | Lists everything float-ai manages and whether it is installed here. |
| `float-ai tools` | Shows the version of each program the setup uses (Claude Code, CodeGraph, Engram, git, Node.js, ffmpeg) and whether a newer one exists. `float-ai tools codegraph` updates it. Also in the menu as **Update tools**, where you mark which ones to update. Engram is updated by Gentle AI's `gentle-ai upgrade engram`; on Windows that closes it in every program that has it open, so it starts unmarked while one does. |
| `float-ai skills` | Shows each selected third-party skill: the commit installed and whether its repository has a newer one. `float-ai skills archify` installs the newest commit for this machine only: it is kept in `float.local.json`, so `manifest/skills.json` and your float-ai folder stay clean, until float-ai pins another commit. Also in the menu as **Update skills**. |
| `float-ai commands` | Lists what you can type in Claude Code after a slash on this machine: the mods' commands (such as `/inventory`), the `/rdd` command, your skills and your plugins' skills, with what each one does. In the menu, **Claude's commands**. A mod registers its commands as it runs, so those come from `manifest/commands.json`. |
| `float-ai replace` | Leaves float-ai in place of what else Claude Code has on this machine, for example one where Gentle AI's own installer was used. Without names it lists what is not float-ai's: Gentle AI's rules in `CLAUDE.md` (float-ai brings them too, so Claude would read them twice), its hooks, skills and agents, and what is yours. `float-ai replace gentle` takes out what Gentle AI's installer left, `float-ai replace all` takes out everything, your own rules, hooks, permissions, plugins, MCP servers and skills included (your model, environment variables and other preferences stay), and names from the list take out only those. Each goes to the backups first (a plugin is uninstalled, keeping its data), and then float-ai is installed with your choices. `-DryRun` shows it and changes nothing. The menu has it as **Replace what is here**. Afterwards, update with `float-ai upgrade`: `gentle-ai install` and `gentle-ai sync` for Claude Code would bring Gentle AI's own files back. |
| `float-ai extras` | Lists the plugins, MCP servers and skills (folders with a `SKILL.md`) on this machine that float-ai does not manage (they still use context in every session). `float-ai extras higgsfield skill:my-skill` removes those: plugins are uninstalled keeping their data, MCP servers removed after a backup of their file, skill folders moved to the backups. A removed one is also dropped from float-ai's record of what it installed, so a folder you later make with that name is yours and never pruned. A name in two kinds needs its kind (`mcp:`, `plugin:`, `skill:`), counting what float-ai manages; names that differ only in case need the exact one, and when float-ai manages that name (in the kind typed, or in any kind if none is), the extra goes only by its own exact name. Folders in `float.json`'s `exclude` list and the app's synced skills are never listed. `doctor` shows them too, without counting them as differences. The menu's **Mods, plugins and skills** page goes further: it lists everything installed, float-ai's too, with what each one is, whose it is and its version, and updates or uninstalls it. Uninstalling one of float-ai's also deselects it, so the next install does not bring it back. A plugin is updated from its marketplace and a catalog skill from its repository; an MCP server, or a skill made by hand, cannot be updated there, and the page says so. |
| `./float.ps1 update` | For float-ai maintainers: moves the pinned commits in `manifest/skills.json` to each repository's newest one and installs them. Review with `git diff` and commit. |
| `float-ai check-updates` | Saves which of float-ai, its tools and the selected skills have something newer, in `float.cache.json`. The menu runs it in the background when the saved answer is older than 6 hours, so you rarely need it by hand. `-Offline` asks only the skills' repositories and leaves the rest as the last check saved it; `FLOAT_NO_UPDATE_CHECK=1` keeps the menu from running it. |
| `float-ai api state` / `float-ai api save` | For programs that drive float-ai, such as a desktop app. `api state` prints the current choices, every option (personas, verbosity, permissions, components, plugins, skills, model presets, models, efforts) and the saved update check as JSON. Each skill says its `kind` (`repository`, it comes with float-ai; `catalog`, an extra) and where it is `installed`: `claude` and `gentle`, each `ok`, `outdated`, `untracked` (a folder float-ai did not install), `missing`, `builtin` (it comes with Gentle Shell) or `null` where float-ai does not put it (Gentle Shell not found, a project scope). `api save <file>`, or JSON on stdin, validates the choices, merges them over the current ones and saves them to `float.local.json`; it prints `{"saved":true,"path":…}`, or `{"error":…}` with exit 1 when a value is unknown. With `FLOAT_EVENTS=json`, `install`, `doctor` and the other actions print one JSON event per line, `{"type":…,"text":…}`, with types `section`, `step`, `ok`, `warn`, `drift`, `note`, `say`, `output`, `update`, `done` and `error`, instead of colored text. |
| `./float.ps1 link` | Adds the `float-ai` command to your PATH. Every install already does it when the command is missing. Exits with 3 when the command was written but its folder is not on your PATH, and prints the line to add. |
| `-Project <folder>` | Makes `setup`, `models`, `install`, `doctor`, `list`, `skills` and `extras` work on one project instead of the whole machine, for example `float-ai install -Project .` |
| `/inventory` | Inside Claude Code: browse your mods, plugins and skills, see their versions, ask Haiku what one does, and check for and apply skill updates. Keys: `m` `p` `s` switch tabs, `c` checks for updates, `u` updates, `e` explains, `b` goes back. |
| `/refine <draft>` | Inside Claude Code: rewrites a rough draft into a clear, structured prompt and puts it in the prompt box for you to review. The **✦ Refine prompt** button above the box does the same with what you typed; **Undo** puts your draft back. |

## How it is laid out

| Path | Holds |
| --- | --- |
| `claude/` | Files copied into `~/.claude`: float-ai's own rules for `CLAUDE.md`, output styles, themes, the `/rdd` command and the skills maintained here (the subagents come from Gentle Shell and Gentle AI's installer). Of `commands`, float-ai manages only `rdd.md`: your own commands there are never named, pruned or exported. `export` takes back only float-ai's own rules from `CLAUDE.md`, never Gentle AI's part, and leaves alone the repository's files under `claude/` that no `claudeFiles` entry covers (such as other `commands`) |
| `manifest/copilot.json` | The skills left out of GitHub Copilot's folder, each with why |
| `manifest/settings.json` | Permissions, hooks, output style, plugins, marketplaces and plugin options. `export` never brings Gentle AI's hooks here (they come from its installer on every install, with this machine's path) |
| `manifest/models.json` | Model presets for the subagents, and what each subagent does |
| `manifest/mcp.json` | MCP servers. Secrets are never stored: `env` and `headers` values are kept as `{{SECRET}}` |
| `manifest/skills.json` | Third-party skills: repository, folder and pinned commit |
| `manifest/clones.json` | Marketplaces kept as local git clones |
| `manifest/tools.json` | Programs the setup expects: how to read their version, where the newest one is published and how to update them |
| `install.ps1`, `install.sh`, `install.cmd` | The one-step installers |
| `mods/` | A plugin marketplace with the mods made here: `inventory`, `prompt-polish` and `delegate` |
| `lib/` | The parts of `float.ps1`, which loads them all before it does anything |
| `locales/` | Menu translations: `es.json` maps each English text to Spanish |
| `tests/` | The Pester tests for `float.ps1`, `run.ps1`, which runs them side by side, and `Compare-Output.ps1` |
| `float.json` | Which files and settings float-ai manages, and the descriptions the menu shows |
| `float.cache.json` | The last update check (`check-updates`). Any update from the menu or the command line clears it, even one that fails partway, since something may have changed; only an upgrade whose pull cannot run keeps it. The menu then checks again. Not committed |
| `float.local.json` | Your choices from the menu, and the plugins, MCP servers and skills float-ai installed (`installed`; the first record also counts the ones the repository asks for that were already here). Not committed |

Settings are merged, not replaced: float-ai only touches the keys listed in `float.json`, and keeps the plugins, marketplaces, permissions and hooks you have beyond its own. `install` puts back a permission or a hook of its own that is missing, and takes out one it no longer wants. A preference you changed or removed in Claude Code (output style, permission mode, `tui`, the update channel, push notifications) stays as you left it, and `install` says so; choosing the persona or the permissions again in Set up applies them. Paths are stored as `{{HOME}}` and `{{WORKSPACE}}`, so the repository works under any user name and folder.

float-ai does not manage credentials, logins, session history, or the contents of a project's `settings.local.json` beyond what is described above.

## Tests

The tests run `float.ps1` in a sandbox: a copy of the repository, a fake Claude Code home and a stand-in for the `claude` command, with a local git repository as the source of a catalog skill. They never use the network or touch your own setup. They need [Pester](https://pester.dev) 5.5 or newer:

```powershell
Install-Module Pester -Scope CurrentUser -MinimumVersion 5.5.0
```

```powershell
./tests/run.ps1
```

That runs them in groups side by side, one per processor and 8 at most (`-Workers` sets how many), and fails when one fails or did not run. `Invoke-Pester tests` runs them one after another.

GitHub Actions runs them on every push to `main` and on every pull request, on Windows, Ubuntu and macOS (`.github/workflows/tests.yml`).

To check that a change leaves the existing commands as they were, `tests/Compare-Output.ps1` runs them at a base commit and in your working tree, each in its own sandbox, and prints what differs. It exits 1 when something does:

```powershell
./tests/Compare-Output.ps1 -Base main
```

## License

float-ai is released under the [MIT License](LICENSE). It includes third-party material under its own licenses, listed in [NOTICE](NOTICE).
