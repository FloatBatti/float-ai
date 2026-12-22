#Requires -Version 7.5
<#
.SYNOPSIS
  Install, export and check the float-ai Claude Code workspace.

.DESCRIPTION
  (none)   Opens the interactive menu: set up this machine, change subagent models,
           check, export or list.
  help     Lists every command with what it does. help <command> (or <command> --help) explains
           one, with its options and examples. A command that does not exist runs nothing, and
           names the closest one; so does an option that does not exist. -DryRun is refused
           where there is no preview: setup, models, export and check-updates; so is a name
           after a command that takes none (install archify). The texts are in lib/help.ps1.
  setup    Chooses what to install (persona, components, permissions, plugins, skills,
           models), saves the choices to float.local.json and installs them.
  models   Chooses the subagents' models: a preset, or a model and effort per agent.
  install  Makes this machine match the repository: copies the files under claude/
           into ~/.claude, merges manifest/settings.json into ~/.claude/settings.json,
           adds the MCP servers in manifest/mcp.json, clones the local marketplaces in
           manifest/clones.json, and installs every enabled plugin. Everything it is about
           to overwrite is backed up first under ~/.claude/backups/float-<time>/; the 10
           newest of those folders and the first one (float-ai's first run) are kept. Only what float.local.json
           selects is installed; without it, everything. It records the plugins, MCP
           servers and skills it installs (float.local.json, installed) and points out the
           ones the repository no longer lists; -Prune removes them. Skill folders it did
           not install (your own) are left to extras. In CLAUDE.md it only replaces
           float-ai's section, from <!-- float:start --> to <!-- float:end -->: your own
           text around it stays as it is. In a terminal it draws one live screen (a bar,
           each section, the last lines) and ends with a summary box; the whole listing
           goes to ~/.claude/float-ai-install.log (only you can read it; MCP secrets are
           masked there and on screen). Output that is not a terminal keeps the plain
           listing. FLOAT_PLAIN=1 always keeps it. Updates and removals chosen in the
           menu use the same screen; their listing goes to ~/.claude/float-ai-update.log.
  export   Copies this machine's state back into the repository (the reverse of install);
           from CLAUDE.md, only float-ai's section.
  doctor   Reports what differs between the repository and this machine. Changes nothing.
           On Windows it also points out a stray quote in the PATH.
  list     Lists everything float-ai can install: plugins and mods, skills (with their pinned
           commit and whether a newer one exists), subagent models, MCP servers, tools.
  tools    Shows the version of each program the setup uses (claude, codegraph, engram, git,
           node) and whether a newer one exists. With names, updates those: tools codegraph.
  skills   Shows each selected skill from another repository: the commit installed and
           whether a newer one exists. With names, installs those at their newest commit
           for this machine only (kept in float.local.json): skills archify.
  extras   Lists the plugins, MCP servers and skills (folders with a SKILL.md) here that
           float-ai does not manage. With names, removes those, with backups: extras
           higgsfield skill:my-skill. A removed one is dropped from float-ai's install record,
           so a later one of that name is yours and never pruned.
  replace  Leaves float-ai in place of what else Claude Code has here: Gentle AI set up by its
           own installer (its rules in CLAUDE.md, hooks, skills, agents), or what is yours.
           Without names it lists it. replace gentle takes out what Gentle AI's installer left,
           replace all everything (your own rules, hooks, permissions, plugins, MCP servers and
           skills too), and names of the list only those: replace skill:my-skill. Each goes to
           the backups (a plugin is uninstalled, its data kept), and then float-ai is installed.
           Your model, environment variables and other preferences stay.
           -DryRun shows it and changes nothing. Whole machine only.
  commands Lists what can be typed in Claude Code after a slash here: the mods' commands
           (manifest/commands.json), the skills and the plugins' skills. Changes nothing.
  optimize Asks Claude (claude -p, which uses your Claude account's usage) to say your own part of
           CLAUDE.md in fewer words and to name the rules in it that contradict float-ai's. Shows the
           changes and writes them only if you answer y, after a backup. Claude runs with no
           tools and no MCP servers, so it can only answer.
  backups  Lists float-ai's backup folders, newest first, with the full path of every .md file
           each holds (CLAUDE.md, output styles, agents, skills). The first one is always kept.
  update   For float-ai maintainers: moves catalog skills (manifest/skills.json) to their
           repository's latest commit and installs them. Review the new refs with git diff.
  upgrade  Pulls the latest float-ai (git pull --ff-only), updates Gentle Shell (gentle-pi) when npm
           has a newer one, and installs both with your choices. It leaves Gentle Shell alone with
           -Offline, -Project or FLOAT_GENTLE_PACKAGE.
  check-updates
           Saves which of float-ai, its tools and the selected skills have something newer
           (float.cache.json, not committed). The menu runs it in the background when the
           saved answer is older than 6 hours, and stars what has an update. -Offline asks
           only the skills' repositories, and leaves the rest as the last check saved it.
           FLOAT_NO_UPDATE_CHECK=1 keeps the menu from running it.
  api      For programs that drive float-ai, such as a desktop app. api state prints the
           current choices, every option and the saved update check as JSON. api save
           <file> (or JSON on stdin) validates and saves choices to float.local.json, and
           prints {"saved":true} or {"error":...} (exit 1). With FLOAT_EVENTS=json, install,
           doctor and the other actions print one JSON event per line ({"type","text"})
           instead of colored text. FLOAT_STATE_DIR=<folder> keeps float.local.json and
           float.cache.json there instead of in float-ai's own folder (until it has its own
           float.local.json, the one in float-ai's folder is read, never written).
           FLOAT_BUNDLED=1 marks a copy that ships with an app: it updates with the app,
           so upgrade and the update check leave its folder alone.
  link     Adds a float-ai command to your PATH, so the menu opens from any folder.

  Gentle Shell, the gentle-pi npm package, brings its own version of some skills and of
  the workflow and Judgment Day agents. Install finds it where npm keeps packages installed
  with -g (npm root -g, or FLOAT_NPM_ROOT=<that folder> instead of asking npm), or takes the
  folder FLOAT_GENTLE_PACKAGE=<gentle-pi package folder> names, and copies Gentle Shell's
  version of the skills and agents in manifest/gentle.json into the Claude Code folder
  (an agent's tools take Claude Code's names, its model and effort are this machine's),
  with the docs they link. A file of yours inside one of those skill folders
  stays; -Prune deletes it, after a backup. With FLOAT_GENTLE_DIR=<Gentle Shell's agent
  folder>, install also puts the catalog skills in its skills folder and adds the MCP
  servers to its mcp.json (not engram, which Gentle Shell brings), leaving a server it
  already lists as it is (whole machine only, not -Project); skills <name> updates that
  copy too. It records what it puts there, and -Prune removes what the repository no
  longer lists, after a backup; a skill or server you set up there yourself stays.
  Without the package, install and doctor name what is missing; when Gentle AI's
  installer is not found either, they say how to get both: npm install -g gentle-pi.
  Gentle AI's installer, gentle-ai (the file FLOAT_GENTLE_AI names, else the newest one the
  package carries under .gentle-ai/v<version>/, else a gentle-ai on PATH), runs for its
  Claude Code edition in a staging folder with a HOME of its own and no telemetry: its
  part of CLAUDE.md goes above float-ai's rules, its skills and agents (manifest/gentle.json
  installer) and its hooks but the telemetry ones are installed too (whole machine only,
  not -Project). Those hooks call that gentle-ai by
  its full path, and settings.json's env gets DO_NOT_TRACK=1 and GENTLE_AI_NO_SELF_UPDATE=1.
  A record of an earlier version in ~/.gentle-ai/state.json gets this one's, after a backup, as
  Gentle AI's review does not start with it.
  The installer is stopped after 120 seconds; FLOAT_GENTLE_AI_TIMEOUT=<seconds> sets another
  limit.

  -Project <folder> works on one project instead of the whole machine: files go to
  <folder>/.claude, MCP servers to <folder>/.mcp.json, plugins are enabled for the
  project only, and the choices are kept in <folder>/.claude/float.local.json.

  Skills in manifest/skills.json are not stored here: install fetches each from its
  repository at the pinned commit (ref) into ~/.claude/skills/<name>.

.EXAMPLE
  ./float.ps1
  ./float.ps1 help
  ./float.ps1 doctor
  ./float.ps1 install -DryRun
  ./float.ps1 install
  ./float.ps1 export
  ./float.ps1 setup -Project .
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0)]
  # Completed with Tab. What is not one of these ends in help (Get-HelpRequest).
  [ArgumentCompletions('help', 'setup', 'models', 'install', 'export', 'doctor', 'list', 'update', 'upgrade', 'link', 'tools', 'skills', 'extras', 'replace', 'commands', 'backups', 'optimize', 'check-updates', 'api')]
  [string] $Command = '',
  # Show what install would change, and change nothing.
  [switch] $DryRun,
  # On install, also delete files under the managed folders that the repository does not have,
  # and remove the plugins, MCP servers and skills float-ai installed that it no longer lists (backed up first).
  [switch] $Prune,
  # On install, skip marketplaces and plugins.
  [switch] $SkipPlugins,
  # For doctor and list: do not ask the skills' repositories for newer commits.
  [switch] $Offline,
  # Work on a project instead of the whole machine: its .claude folder and .mcp.json.
  # '.' is the current folder.
  [string] $Project,
  # For extras: what to remove. For replace: gentle, all, or names of its list. For update and skills: the catalog skills to update (update: default all of them). For tools: the tools to update.
  [Parameter(Position = 1, ValueFromRemainingArguments)]
  [string[]] $Names
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$Root = $PSScriptRoot
# Where this machine's choices (float.local.json) and the update check (float.cache.json)
# live: FLOAT_STATE_DIR when a program runs a copy of float-ai it must not write to, else $Root.
$StateDir = if ($env:FLOAT_STATE_DIR) { $env:FLOAT_STATE_DIR } else { $Root }
if (-not (Test-Path -LiteralPath $StateDir)) { New-Item -ItemType Directory -Path $StateDir -Force | Out-Null }
# A copy that ships with an app updates with it: never pull or fetch its folder.
$Bundled = $env:FLOAT_BUNDLED -eq '1'
$HomeDir = [Environment]::GetFolderPath('UserProfile')
$ClaudeDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HomeDir '.claude' }
$ClaudeJson = if ($env:CLAUDE_CONFIG_DIR) { Join-Path $env:CLAUDE_CONFIG_DIR '.claude.json' } else { Join-Path $HomeDir '.claude.json' }
$RepoClaude = Join-Path $Root 'claude'
$Secret = '{{SECRET}}'
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$BackupDir = Join-Path $ClaudeDir "backups/float-$Stamp"
# A folder with this run's name made by an earlier run in the same second is not this run's backup.
$BackupDirBefore = Test-Path -LiteralPath $BackupDir
# Plugins and local marketplaces always live in the user's folder, whatever the scope.
$GlobalClaudeDir = $ClaudeDir
$PluginsDir = Join-Path $ClaudeDir 'plugins'
# Project scope: install into <project>/.claude and <project>/.mcp.json instead. Set-Scope switches.
$script:ProjectDir = $null
$script:Drift = 0

# The rest of the script, by part, in lib/. All of it is read before anything runs, so an upgrade
# that replaces these files does not change the run it started from. The order matters: a part may
# use, as it loads, what an earlier one defines.
foreach ($part in 'console', 'config', 'choices', 'settings', 'models', 'install', 'skills', 'gentle', 'extras', 'copilot', 'dropped', 'tools', 'doctor', 'menus', 'setup', 'commands', 'pieces', 'replace', 'upgrade', 'help') {
  . (Join-Path $PSScriptRoot "lib/$part.ps1")
}

# ------------------------------------------------------------------ main

# Help, or a command that does not exist: explained below, and nothing runs.
$HelpRequest = Get-HelpRequest $Command $Names $DryRun
try { if ($Project -and -not $HelpRequest) { Set-Scope $Project } }
catch { if ($script:Events) { Write-Event 'error' $_.Exception.Message } else { Write-Host $_.Exception.Message -ForegroundColor Red }; exit 1 }

# Output draws with box, bullet and check characters; the console is put back as it was on exit.
# A process without a console cannot change it; output then goes out as it is.
$OutputEncodingWas = $null
try {
  $OutputEncodingWas = [Console]::OutputEncoding
  [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
} catch { }
# The menus hide the cursor while a menu is on screen (Show-Frame); it is shown again on exit.
$Interactive = $Command -in @('', 'setup', 'models') -and -not $script:Scripted -and -not [Console]::IsOutputRedirected

try {
  if ($HelpRequest) { exit (Show-Help $HelpRequest) }
  switch ($Command) {
    '' {
      if ([Console]::IsInputRedirected -and -not $script:Scripted) { Say 'The menu needs a terminal. Run float-ai install, doctor, export or list instead.'; exit 2 }
      Clear-Screen
      Confirm-Language
      Invoke-Menu
    }
    'setup' { Clear-Screen; Confirm-Language; Invoke-Setup }
    'models' { Clear-Screen; Confirm-Language; Invoke-ModelsMenu }
    'install' { Invoke-Install; if ($script:PruneFailed -gt 0) { exit 1 } }
    'export' { Export-All }
    'doctor' { Test-All; exit ([int]($script:Drift -gt 0)) }
    'list' { Show-List }
    'commands' { Show-Commands }
    'backups' { Show-Backups }
    'optimize' { exit (Invoke-Optimize) }
    'check-updates' { try { Save-UpdateCheck } catch { exit 1 } }
    'api' { exit (Invoke-Api) }
    'update' { if (-not $DryRun) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)) }; Update-Skills }
    'upgrade' { exit (Invoke-Upgrade) }
    'link' { exit (Install-Link) }
    'tools' { if ($Names) { exit ([int] ((Update-Tools $Names) -gt 0)) } else { Show-Tools } }
    'extras' { if ($Names) { exit ([int] ((Remove-Extras $Names) -gt 0)) } else { Show-Extras } }
    'replace' { exit (Invoke-Replace $Names) }
    'skills' {
      if (-not $Names) { Show-Skills }
      else { exit ([int] ((Update-LocalSkills $Names) -gt 0)) }
    }
  }
}
finally {
  # What an update changed makes the saved check old: forget it, so no star stays behind.
  # upgrade, tools and skills clear it themselves, from the command line and the menu alike.
  if ($Command -eq 'update' -and -not $HelpRequest) { Clear-UpdateCache }
  try { if (-not $HelpRequest) { Limit-Backups } } catch { Warn (T 'could not tidy the old backups: {0}' @($_.Exception.Message)) }
  if ($Interactive) { [Console]::Out.Write("$Esc[?25h") }
  if ($OutputEncodingWas) { try { [Console]::OutputEncoding = $OutputEncodingWas } catch { } }
  foreach ($dir in $script:Checkouts.Values) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
  Remove-GentleAiStage
}
