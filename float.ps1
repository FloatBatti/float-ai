#Requires -Version 7.5
<#
.SYNOPSIS
  Install, export and check the float-ai Claude Code workspace.

.DESCRIPTION
  (none)   Opens the interactive menu: set up this machine, change subagent models,
           check, export or list.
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
           only the skills' repositories. FLOAT_NO_UPDATE_CHECK=1 keeps the menu from
           running it.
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
  The installer is stopped after 120 seconds; FLOAT_GENTLE_AI_TIMEOUT=<seconds> sets another
  limit.

  -Project <folder> works on one project instead of the whole machine: files go to
  <folder>/.claude, MCP servers to <folder>/.mcp.json, plugins are enabled for the
  project only, and the choices are kept in <folder>/.claude/float.local.json.

  Skills in manifest/skills.json are not stored here: install fetches each from its
  repository at the pinned commit (ref) into ~/.claude/skills/<name>.

.EXAMPLE
  ./float.ps1
  ./float.ps1 doctor
  ./float.ps1 install -DryRun
  ./float.ps1 install
  ./float.ps1 export
  ./float.ps1 setup -Project .
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0)]
  [ValidateSet('', 'setup', 'models', 'install', 'export', 'doctor', 'list', 'update', 'upgrade', 'link', 'tools', 'skills', 'extras', 'commands', 'backups', 'optimize', 'check-updates', 'api')]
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
  # For extras: what to remove. For update and skills: the catalog skills to update (update: default all of them). For tools: the tools to update.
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

# ------------------------------------------------------------------ look
# True-color text when the console shows it. NO_COLOR turns color off; FLOAT_COLOR=1
# forces it on (for previews of redirected output).

$Esc = [char] 27
$script:Color = ($env:FLOAT_COLOR -eq '1') -or (-not [Console]::IsOutputRedirected -and -not $env:NO_COLOR)
# Marks every font draws one column wide: the warning sign and the heavy check come out as
# wide emoji in some terminals, over the letter after them.
$WarnMark = [string] [char] 0x25B2
$OkMark = [string] [char] 0x2713
$Palette = @{
  accent = @(192, 132, 252)   # violet
  accent2 = @(56, 214, 238)   # cyan
  text = @(232, 232, 240)
  muted = @(150, 150, 172)
  faint = @(92, 92, 112)
  ok = @(94, 226, 140)
  warn = @(250, 204, 21)
  bad = @(248, 113, 113)
  selection = @(48, 38, 72)
}

function Paint([string] $Name, [string] $Text, [switch] $Bold, [string] $Back) {
  if (-not $script:Color -or -not $Text) { return $Text }
  $rgb = $Palette[$Name]
  $code = "$Esc[38;2;$($rgb[0]);$($rgb[1]);$($rgb[2])m"
  if ($Bold) { $code += "$Esc[1m" }
  if ($Back) { $bg = $Palette[$Back]; $code += "$Esc[48;2;$($bg[0]);$($bg[1]);$($bg[2])m" }
  return "$code$Text$Esc[0m"
}

# $Text with each character's color moving from accent to accent2.
function Paint-Gradient([string] $Text) {
  if (-not $script:Color) { return $Text }
  $from = $Palette.accent; $to = $Palette.accent2
  $last = [Math]::Max(1, $Text.Length - 1)
  $out = [System.Text.StringBuilder]::new()
  for ($i = 0; $i -lt $Text.Length; $i++) {
    $t = $i / $last
    $r = [int] ($from[0] + ($to[0] - $from[0]) * $t)
    $g = [int] ($from[1] + ($to[1] - $from[1]) * $t)
    $b = [int] ($from[2] + ($to[2] - $from[2]) * $t)
    [void] $out.Append("$Esc[38;2;$r;$g;${b}m$($Text[$i])")
  }
  return "$($out.ToString())$Esc[0m"
}

function Get-VisibleLength([string] $Text) { return ($Text -replace "$Esc\[[0-9;]*m", '').Length }

# The window's size: FLOAT_COLUMNS and FLOAT_LINES (for tests) win, then the real size.
# 100 columns and 40 rows only when the size is unknown.
function Get-ScreenWidth {
  $width = 0
  if (-not [int]::TryParse([string] $env:FLOAT_COLUMNS, [ref] $width)) { try { $width = [Console]::WindowWidth } catch { $width = 0 } }
  if ($width -le 0) { $width = 100 }
  return [Math]::Min([Math]::Max($width, 20) - 2, 108)
}

function Get-ScreenHeight {
  $height = 0
  if (-not [int]::TryParse([string] $env:FLOAT_LINES, [ref] $height)) { try { $height = [Console]::WindowHeight } catch { $height = 0 } }
  if ($height -le 0) { $height = 40 }
  return [Math]::Max($height, 10)
}

# $Text cut to $Width visible characters, ending in an ellipsis when cut.
function Limit-Text([string] $Text, [int] $Width) {
  if ($Text.Length -le $Width) { return $Text }
  return $Text.Substring(0, [Math]::Max(0, $Width - 1)) + [char] 0x2026
}

# $Text, colors and all, as lines at most $Width wide. It breaks at spaces (a longer word is
# cut), and the lines after the first start with $Hang spaces.
function Format-Painted([string] $Text, [int] $Width, [int] $Hang = 0) {
  $plain = $Text -replace "$Esc\[[0-9;]*m", ''
  if ($plain.Length -le $Width) { return , [string[]] @($Text) }
  $Hang = [Math]::Min($Hang, [Math]::Max(0, $Width - 10))
  # The runs of one color: where each starts in $plain, its color code and its text.
  $runs = [System.Collections.Generic.List[object]]::new()
  $code = ''; $at = 0
  foreach ($piece in [regex]::Split($Text, "($Esc\[[0-9;]*m)")) {
    if (-not $piece) { continue }
    if ($piece[0] -eq $Esc) { $code = if ($piece -eq "$Esc[0m") { '' } else { $code + $piece }; continue }
    $runs.Add([pscustomobject]@{ At = $at; Code = $code; Text = $piece })
    $at += $piece.Length
  }
  $lines = [System.Collections.Generic.List[string]]::new()
  $from = 0
  while ($from -lt $plain.Length) {
    $room = $Width - $(if ($lines.Count) { $Hang } else { 0 })
    $to = $plain.Length
    if ($to - $from -gt $room) {
      $first = $from
      while ($first -lt $plain.Length -and $plain[$first] -eq ' ') { $first++ }
      $to = $plain.LastIndexOf(' ', $from + $room, $room + 1)
      if ($to -le $first) { $to = $from + $room }
    }
    $line = if ($lines.Count) { ' ' * $Hang } else { '' }
    foreach ($run in $runs) {
      $a = [Math]::Max($from, $run.At); $b = [Math]::Min($to, $run.At + $run.Text.Length)
      if ($a -ge $b) { continue }
      $part = $run.Text.Substring($a - $run.At, $b - $a)
      $line += if ($run.Code) { "$($run.Code)$part$Esc[0m" } else { $part }
    }
    $lines.Add($line)
    $from = $to
    while ($from -lt $plain.Length -and $plain[$from] -eq ' ') { $from++ }
  }
  return , $lines.ToArray()
}

# $Text cut to $Width visible characters; one that has to be cut loses its colors.
function Limit-Painted([string] $Text, [int] $Width) {
  if ((Get-VisibleLength $Text) -le $Width) { return $Text }
  return Paint muted (Limit-Text ($Text -replace "$Esc\[[0-9;]*m", '') $Width)
}

# ------------------------------------------------------------------ output

# True while a page's lines are kept for the results screen (Invoke-Page), which wraps them itself.
$script:Collecting = $false

# One line of a listing. In a terminal a long one wraps under its own text, $Hang columns in;
# in a file or a pipe it stays whole.
function Write-Row([string] $Line, [int] $Hang) {
  if ($script:Collecting -or [Console]::IsOutputRedirected) { Write-Host $Line; return }
  foreach ($part in (Format-Painted $Line (Get-ScreenWidth) $Hang)) { Write-Host $part }
}

# The secret values Resolve-Mcp filled in this run, raw and as JSON writes them: whatever
# shows or logs install's output masks them first. Export marks every env and header value as a
# secret, flags and ports included; a value shorter than 8 characters is no key or token, and
# masking it would hide every "1" or "true" in the output.
$script:Secrets = [System.Collections.Generic.List[string]]::new()
function Add-Secret([string] $Value) {
  if ($Value.Length -lt 8) { return }
  foreach ($form in @($Value, (ConvertTo-Json -InputObject $Value -Compress).Trim('"'))) { if ($form -and -not $script:Secrets.Contains($form)) { $script:Secrets.Add($form) } }
}
function Hide-Secrets([string] $Text) {
  if (-not $Text -or $script:Secrets.Count -eq 0) { return $Text }
  # Longest first, so a secret that holds another is masked whole.
  foreach ($value in @($script:Secrets | Sort-Object Length -Descending)) { $Text = $Text.Replace($value, '***') }
  return $Text
}

# FLOAT_EVENTS=json: every line of output is one JSON object, {"type": ..., "text": ...}, for
# programs that run float-ai. Types: section, step, ok, warn, drift, note, say,
# output (a program's own line) and done. A line that is not JSON comes from a program float-ai
# runs without capturing it.
$script:Events = $env:FLOAT_EVENTS -eq 'json'
function Write-Event([string] $Type, [string] $Text) {
  [Console]::Out.WriteLine((ConvertTo-Json -InputObject ([ordered]@{ type = $Type; text = $Text }) -Compress))
}

# While install draws its live screen ($script:Live), these feed it instead of printing.
function Say([string] $Text) { $Text = Hide-Secrets (T $Text); if ($script:Events) { if ($Text) { Write-Event 'say' $Text }; return }; if ($script:Live) { Add-LiveLog (Paint muted $Text) $Text; return }; if ($Text) { Write-Row "  $Text" 4 } else { Write-Host '' } }
function Section([string] $Text) { $Text = T $Text; if ($script:Events) { Write-Event 'section' $Text; return }; if ($script:Live) { Enter-LiveSection $Text; return }; Write-Host ''; Write-Host ('  ' + (Paint accent ([string] [char] 0x25C6)) + ' ' + (Paint text $Text -Bold)) }
function Step([string] $Text) {
  $text = Hide-Secrets $(if ($DryRun) { T 'would {0}' @(T $Text) } else { T $Text })
  if ($script:Events) { Write-Event 'step' $text; return }
  if ($script:Live) { Add-LiveLog ((Paint accent2 ([string] [char] 0x2192)) + ' ' + (Paint text $text)) "-> $text" -Step; return }
  Write-Row ('    ' + (Paint accent2 ([string] [char] 0x2192)) + ' ' + (Paint text $text)) 6
}
function Warn([string] $Text) { $Text = Hide-Secrets (T $Text); if ($script:Events) { Write-Event 'warn' $Text; return }; if ($script:Live) { Add-LiveLog (Paint warn "$WarnMark $Text") "! $Text" -Warning $Text; return }; Write-Row ('    ' + (Paint warn "$WarnMark $Text")) 6 }
function Drift-Note([string] $Text) { $Text = T $Text; $script:Drift++; if ($script:Events) { Write-Event 'drift' $Text; return }; Write-Row ('    ' + (Paint warn '~') + ' ' + (Paint text $Text)) 6 }
function Ok([string] $Text) { $Text = Hide-Secrets (T $Text); if ($script:Events) { Write-Event 'ok' $Text; return }; if ($script:Live) { Add-LiveLog ((Paint ok $OkMark) + ' ' + (Paint muted $Text)) "ok $Text" -Result $Text; return }; Write-Row ('    ' + (Paint ok $OkMark) + ' ' + (Paint muted $Text)) 6 }
function Done([string] $Text) { $Text = T $Text; if ($script:Events) { Write-Event 'done' $Text; return }; if ($script:Live) { Stop-Live $Text; return }; Write-Host ''; Write-Row ('  ' + (Paint ok "$OkMark $Text" -Bold)) 4 }
# Something newer is out (doctor): a star, the line, and the command that updates it.
function Update-Note([string] $Text, [string] $Command) {
  if ($script:Events) { Write-Event 'update' "$Text ($Command)"; return }
  Write-Row ('    ' + (Paint warn ([string] [char] 0x2605)) + ' ' + (Paint text $Text) + ' ' + (Paint muted "($Command)")) 6
}
# Something the person has to do or know after the run: a plain line, or a line of the live summary box.
function Note([string] $Text) { $Text = Hide-Secrets (T $Text); if ($script:Events) { Write-Event 'note' $Text; return }; if ($script:Live) { $script:Live.Notes.Add($Text); Add-LiveLog (Paint muted $Text) "   $Text"; return }; Say $Text }

# ------------------------------------------------------------------ live install
# In a terminal, install draws one screen that it keeps redrawing: a bar, each section with
# its state, and the last lines of what it did; at the end, a box with what changed, every
# warning, the backups and what to do next. Output that is not a terminal (a file, another
# program, the tests) keeps the plain listing. FLOAT_LIVE=1 forces the screen, FLOAT_PLAIN=1
# turns it off. The whole listing is also written to a log file.
# The menu's updates and removals draw the same screen (-Task): there each item shows its
# result, such as the version it went to, instead of how many changes it took.

$script:Live = $null
$Spinner = [char[]] @(0x280B, 0x2819, 0x2839, 0x2838, 0x283C, 0x2834, 0x2826, 0x2827, 0x2807, 0x280F)

function Test-LiveWanted {
  if ($script:Events -or $env:FLOAT_PLAIN -eq '1') { return $false }
  if ($env:FLOAT_LIVE -eq '1') { return $true }
  return -not $script:Scripted -and -not [Console]::IsOutputRedirected
}

# Starts the live screen with the sections install expects; others join as they start.
function Start-Live([string] $Title, [string[]] $Sections, [switch] $Task) {
  $items = [System.Collections.Generic.List[object]]::new()
  foreach ($name in $Sections) { $items.Add([pscustomobject]@{ Label = (T $name); Status = 'pending'; Steps = 0; Warned = $false; Result = '' }) }
  $script:Live = [pscustomobject]@{
    Title = $Title; Items = $items; Current = $null; Spin = 0; Task = [bool] $Task
    Lines = [System.Collections.Generic.List[string]]::new()
    Plain = [System.Collections.Generic.List[string]]::new()
    Warnings = [System.Collections.Generic.List[string]]::new()
    Notes = [System.Collections.Generic.List[string]]::new()
    # Redrawn on every line only on a real terminal; elsewhere once per section.
    Terminal = -not [Console]::IsOutputRedirected
    # In the user's own Claude folder, readable only by them: never a shared temp folder.
    LogPath = Join-Path $GlobalClaudeDir $(if ($Task) { 'float-ai-update.log' } else { 'float-ai-install.log' })
  }
  Clear-Screen
  Show-Live
}

# The next item of a -Task screen; nothing in a plain listing, which names it on its own lines.
function Enter-LiveItem([string] $Name) { if ($script:Live) { Enter-LiveSection $Name } }

# Runs a program: under the live screen when there is one, else straight on the console.
# Returns its exit code.
function Invoke-Program([string[]] $Command) {
  $rest = [string[]] @($Command | Select-Object -Skip 1)
  if ($script:Live) { return Invoke-LiveNative $Command[0] $rest }
  & $Command[0] @rest | Out-Host
  return $LASTEXITCODE
}

function Enter-LiveSection([string] $Text) {
  $live = $script:Live
  if ($live.Current) { $live.Current.Status = if ($live.Current.Warned) { 'warned' } else { 'done' } }
  $item = $live.Items | Where-Object { $_.Label -eq $Text -and $_.Status -eq 'pending' } | Select-Object -First 1
  if (-not $item) { $item = [pscustomobject]@{ Label = $Text; Status = 'pending'; Steps = 0; Warned = $false; Result = '' }; $live.Items.Add($item) }
  $item.Status = 'running'
  $live.Current = $item
  $live.Plain.Add('')
  $live.Plain.Add("== $Text")
  Show-Live
}

# One line of what install did: $Line for the screen, $Plain for the log file. -Step counts
# a change in the current section; -Warning keeps the text for the summary, -Result what the
# current item ended as.
function Add-LiveLog([string] $Line, [string] $Plain, [switch] $Step, [string] $Warning = '', [string] $Result = '') {
  $live = $script:Live
  # $Line is already painted, from text its caller masked: masking it again could cut a color code.
  $Plain = Hide-Secrets $Plain; $Warning = Hide-Secrets $Warning
  $live.Lines.Add($Line)
  $live.Plain.Add($Plain)
  if ($Step -and $live.Current) { $live.Current.Steps++ }
  if ($Result -and $live.Current) { $live.Current.Result = $Result }
  if ($Warning) { $live.Warnings.Add($Warning); if ($live.Current) { $live.Current.Warned = $true } }
  if ($live.Terminal) { Show-Live }
}

# The screen as it is now. -Final, with the summary's lines in $Box, is the last one: the log
# gives its place to the box, and the list goes too when the window is too short for both.
function Show-Live([switch] $Final, [string[]] $Box = @()) {
  $live = $script:Live
  $width = Get-ScreenWidth
  $live.Spin++
  $total = [Math]::Max(1, $live.Items.Count)
  $finished = @($live.Items | Where-Object { $_.Status -in @('done', 'warned', 'skipped') }).Count
  $percent = if ($Final) { 100 } else { [int] [Math]::Floor(100 * $finished / $total) }
  Add-Line ''
  Add-Line ('  ' + (Join-Row ((Paint accent ([string] [char] 0x25C6)) + ' ' + (Paint text 'float-ai' -Bold) + (Paint faint "  $([char] 0x203A)  ") + (Paint muted $live.Title)) (Get-ScopeBadge 30) ($width - 2)))
  Add-Line ('  ' + (Paint faint ([string] [char] 0x2500 * ($width - 2))))
  $bar = [Math]::Max(10, [Math]::Min(44, $width - 12))
  $filled = [int] [Math]::Round($bar * $percent / 100)
  $current = if (-not $Final -and $live.Current) { T 'Current: {0}' @($live.Current.Label) } else { '' }
  $gauge = (Paint ok ([string] [char] 0x2501 * $filled)) + (Paint faint ([string] [char] 0x2501 * ($bar - $filled))) + '  ' + (Paint warn "$percent%" -Bold)
  Add-Line ('  ' + (Join-Row $gauge (Paint muted (Limit-Text $current ([Math]::Max(1, $width - $bar - 12)))) ($width - 2)))
  Add-Line ''
  $labelWidth = [Math]::Min(36, [Math]::Max(12, ($live.Items | ForEach-Object { $_.Label.Length } | Measure-Object -Maximum).Maximum + 2))
  $items = @(foreach ($item in $live.Items) {
      $status = if ($Final -and $item.Status -eq 'running') { 'done' } else { $item.Status }
      $icon, $label = switch ($status) {
        'done' { (Paint ok $OkMark), (Paint text $item.Label) }
        'warned' { (Paint warn $WarnMark), (Paint text $item.Label) }
        'running' { (Paint warn ([string] $Spinner[$live.Spin % $Spinner.Count])), (Paint text $item.Label -Bold) }
        'skipped' { (Paint faint '-'), (Paint faint $item.Label) }
        default { (Paint faint ([string] [char] 0x00B7)), (Paint muted $item.Label) }
      }
      $note = if ($live.Task -or $item.Steps -eq 0) { '' } elseif ($item.Steps -eq 1) { T '1 change' } else { T '{0} changes' @($item.Steps) }
      "$icon $label$(' ' * [Math]::Max(1, $labelWidth - $item.Label.Length))$(Paint faint $note)"
    })
  # The lines left below the header (5 lines), keeping one free so the frame never scrolls.
  $room = (Get-ScreenHeight) - 1 - 5
  if ($Final) {
    # Below the last frame come the page's last lines and the way back to the menu.
    if ($items.Count + 1 + $Box.Count -le $room - 4) { foreach ($line in $items) { Add-Line "  $(Limit-Painted $line ($width - 2))" }; Add-Line '' }
    foreach ($line in $Box) { Add-Line "  $line" }
    Show-Frame
    return
  }
  # Two columns when they fit: the list, and the last lines of what is being done.
  $leftWidth = [Math]::Max(34, $labelWidth + 14)
  $twoColumns = $width -ge $ColumnsFrom
  $logWidth = if ($twoColumns) { $width - 2 - $leftWidth - 3 } else { $width - 4 }
  $height = if ($twoColumns) { [Math]::Min($room, [Math]::Max($items.Count, 14)) } else { [Math]::Min(8, $room - $items.Count - 2) }
  $log = @($live.Lines | Select-Object -Last ([Math]::Max(0, $height)) | ForEach-Object { Limit-Painted $_ $logWidth })
  if ($twoColumns) {
    Add-Columns $items $log $leftWidth $height
    Show-Frame
    return
  }
  foreach ($line in $items) { Add-Line "  $(Limit-Painted $line ($width - 2))" }
  if ($log.Count -gt 0) {
    Add-Line ''
    Add-Line ('  ' + (Paint accent2 (T 'LOG')) + ' ' + (Paint faint ([string] [char] 0x2500 * [Math]::Max(1, [Math]::Min(40, $width - 6)))))
    foreach ($line in $log) { Add-Line "  $line" }
  }
  Show-Frame
}

# A program's output and exit code, run while the live screen spins: its lines go to the
# log instead of over the screen. Falls back to a plain run when thread jobs are missing.
function Invoke-LiveNative([string] $File, [string[]] $Arguments, [string] $Stdin = $null, [string] $Folder = '') {
  $run = {
    param($File, $Arguments, $Stdin, $Folder)
    if ($Folder) { Set-Location -LiteralPath $Folder }
    if ($null -ne $Stdin) { $Stdin | & $File @Arguments 2>&1 } else { & $File @Arguments 2>&1 }
    "float-exit:$LASTEXITCODE"
  }
  $where = if ($Folder) { $Folder } else { (Get-Location).Path }
  $lines = if (Get-Command Start-ThreadJob -ErrorAction SilentlyContinue) {
    $job = Start-ThreadJob -ScriptBlock $run -ArgumentList $File, $Arguments, $Stdin, $where
    while ($job.State -in @('NotStarted', 'Running')) {
      [void] ($job | Wait-Job -Timeout 0)
      if ($script:Live -and $script:Live.Terminal) { Show-Live }
      Start-Sleep -Milliseconds 120
    }
    @($job | Receive-Job -ErrorAction SilentlyContinue)
    $job | Remove-Job -Force
  } else { @(& $run $File $Arguments $Stdin $where) }
  $code = 1
  foreach ($line in $lines) {
    $text = Hide-Secrets "$line"
    if ($text -match '^float-exit:(-?\d+)$') { $code = [int] $Matches[1]; continue }
    if (-not $text.Trim()) { continue }
    if ($script:Events) { Write-Event 'output' $text } else { Add-LiveLog (Paint faint $text) "   $text" }
  }
  return $code
}

# The end of the live screen: the last frame at 100%, with the summary box. $Text is the
# closing line ("Done. Restart Claude Code..."): its first sentence heads the box, the rest
# is what to do next. -Failed heads it as a warning.
function Stop-Live([string] $Text, [switch] $Failed) {
  $live = $script:Live
  # Where the screen is drawn once per section, the last section's lines are still to show.
  if (-not $live.Terminal) { Show-Live }
  foreach ($item in $live.Items) { if ($item.Status -eq 'pending') { $item.Status = 'skipped' } elseif ($item.Status -eq 'running') { $item.Status = if ($item.Warned) { 'warned' } else { 'done' } } }
  $width = [Math]::Min((Get-ScreenWidth) - 4, 84)
  $inner = $width - 4
  $head, $next = $Text -split '(?<=\.)\s+', 2
  $rows = [System.Collections.Generic.List[string]]::new()
  if ($Failed) { $rows.Add((Paint warn "$WarnMark $head" -Bold)) } else { $rows.Add((Paint ok "$OkMark $head" -Bold)) }
  # A task's box says what each item ended as; an install's, how much each section changed.
  if ($live.Task) { foreach ($item in $live.Items) { if ($item.Result) { foreach ($part in (Format-Painted ((Paint ok $OkMark) + ' ' + (Paint text $item.Result)) $inner 2)) { $rows.Add($part) } } } }
  $counts = @(if (-not $live.Task) { $live.Items | Where-Object { $_.Steps -gt 0 } | ForEach-Object { "$($_.Label) $($_.Steps)" } })
  $warnings = $live.Warnings.Count
  # A task names each warning below: counting them adds nothing.
  $tally = @($counts) + @(if ($warnings -gt 0 -and -not $live.Task) { if ($warnings -eq 1) { T '1 warning' } else { T '{0} warnings' @($warnings) } })
  if ($tally.Count -eq 0 -and -not $live.Task) { $tally = @(T 'nothing to change') }
  # The tallies wrap whole: "Files 26", "1 warning" never break across lines.
  $line = ''
  foreach ($part in $tally) {
    if ($line -and $line.Length + 5 + $part.Length -gt $inner) { $rows.Add((Paint text $line)); $line = $part }
    else { $line = if ($line) { "$line  $([char] 0x00B7)  $part" } else { $part } }
  }
  if ($line) { $rows.Add((Paint text $line)) }
  # A path longer than the box breaks across lines instead of losing its end.
  foreach ($warning in $live.Warnings) {
    foreach ($part in (Format-Painted (Paint warn "$WarnMark $warning") $inner 2)) { $rows.Add($part) }
  }
  foreach ($note in $live.Notes) {
    foreach ($part in (Format-Wrap $note $inner -Break)) { $rows.Add((Paint text $part)) }
  }
  # A path keeps its end (the folder's date, the file's name) when it has to be cut.
  $addPath = {
    param($Label, $Path, $Color)
    $line = T $Label @($Path)
    if ($line.Length -le $inner) { $rows.Add((Paint $Color $line)); return }
    $rows.Add((Paint $Color (T $Label @('')).TrimEnd()))
    $rows.Add((Paint $Color "  $(if ($Path.Length -gt $inner - 2) { [string] [char] 0x2026 + $Path.Substring($Path.Length - ($inner - 3)) } else { $Path })"))
  }
  if (-not $DryRun -and (Test-Path -LiteralPath $BackupDir)) { & $addPath 'Backups: {0}' (Format-Home $BackupDir) 'muted' }
  if ($next) { foreach ($part in (Format-Wrap $next $inner)) { $rows.Add((Paint muted $part)) } }
  & $addPath 'Full log: {0}' (Format-Home $live.LogPath) 'faint'
  $box = Format-BoxLines $rows.ToArray() $width $(if ($Failed -or $warnings -gt 0) { 'warn' } else { 'ok' })
  # In the frame when it fits; a longer one (many warnings) prints below, where it can scroll.
  $fits = $box.Count -le (Get-ScreenHeight) - 1 - 5 - 4
  if ($fits) { Show-Live -Final -Box $box } else { Show-Live -Final }
  Exit-Live
  if ($fits) { return }
  Write-Host ''
  foreach ($line in $box) { Write-Host "  $line" }
}

# Writes $Lines to $Path, created readable and writable by its owner only on Linux and macOS.
function Write-PrivateLog([string] $Path, [string[]] $Lines) {
  New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force | Out-Null
  $options = [IO.FileStreamOptions]::new()
  $options.Mode = [IO.FileMode]::Create
  $options.Access = [IO.FileAccess]::Write
  $private = [IO.UnixFileMode] 'UserRead, UserWrite'
  if (-not $IsWindows) { $options.UnixCreateMode = $private }
  $writer = [IO.StreamWriter]::new($Path, [Text.UTF8Encoding]::new($false), $options)
  try { foreach ($line in $Lines) { $writer.WriteLine($line) } } finally { $writer.Dispose() }
  # A file an older run left keeps its mode on create: set it again.
  if (-not $IsWindows) { [IO.File]::SetUnixFileMode($Path, $private) }
}

# Leaves the live screen: writes the log file and gives the terminal back.
function Exit-Live {
  $live = $script:Live
  if (-not $live) { return }
  $script:Live = $null
  try { Write-PrivateLog $live.LogPath $live.Plain } catch { }
  Show-Cursor
}

# ------------------------------------------------------------------ json

function Read-Json([string] $Path) {
  if (-not (Test-Path -LiteralPath $Path)) { return [ordered]@{} }
  $text = Get-Content -LiteralPath $Path -Raw
  if ([string]::IsNullOrWhiteSpace($text)) { return [ordered]@{} }
  # DateKind String keeps date-like text as written instead of turning it into a DateTime.
  return ConvertFrom-Json -InputObject $text -AsHashtable -DateKind String -Depth 100
}

function ConvertTo-JsonText($Value, [switch] $Compress) {
  return ConvertTo-Json -InputObject $Value -Depth 100 -Compress:$Compress
}

function Write-Json([string] $Path, $Value) {
  $dir = Split-Path -Parent $Path
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  $tmp = "$Path.tmp"
  # LF on every platform, so the files read the same in git wherever they were written.
  [IO.File]::WriteAllText($tmp, ((ConvertTo-JsonText $Value) -replace "`r`n", "`n") + "`n", [Text.UTF8Encoding]::new($false))
  # A file it replaces keeps its permissions on Linux and macOS: one that holds a secret may be private.
  if (-not $IsWindows -and (Test-Path -LiteralPath $Path -PathType Leaf)) { [IO.File]::SetUnixFileMode($tmp, [IO.File]::GetUnixFileMode($Path)) }
  Move-Item -LiteralPath $tmp -Destination $Path -Force
}

# Key order does not matter: Claude Code rewrites its files in its own order.
function Sort-Keys($Node) {
  if ($Node -is [System.Collections.IDictionary]) {
    $out = [ordered]@{}
    foreach ($key in @($Node.Keys | Sort-Object)) { $out[$key] = Sort-Keys $Node[$key] }
    return $out
  }
  if ($Node -is [System.Collections.IList] -and $Node -isnot [string]) {
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($item in $Node) { $list.Add((Sort-Keys $item)) }
    return , $list.ToArray()
  }
  return $Node
}

# Writes $Value only when it differs from what $Path holds, so a no-op export leaves no diff.
function Write-JsonIfChanged([string] $Path, $Value) {
  if ((Test-Path -LiteralPath $Path) -and (Same (Read-Json $Path) $Value)) { return $false }
  Write-Json $Path $Value
  return $true
}

function Same($A, $B) { return (ConvertTo-JsonText (Sort-Keys $A) -Compress) -ceq (ConvertTo-JsonText (Sort-Keys $B) -Compress) }

function Copy-Dict($Dict) {
  $out = [ordered]@{}
  if ($null -ne $Dict) { foreach ($key in @($Dict.Keys)) { $out[$key] = $Dict[$key] } }
  return $out
}

# ------------------------------------------------------------------ path tokens
# Paths are stored as {{HOME}}/... or {{WORKSPACE}}/... so the repository works under any user name.

function Get-PathBases {
  return @(
    [pscustomobject]@{ Token = '{{WORKSPACE}}'; Path = $Root.TrimEnd('\', '/') }
    [pscustomobject]@{ Token = '{{HOME}}'; Path = $HomeDir.TrimEnd('\', '/') }
  )
}

function ConvertTo-TokenPath([string] $Text) {
  foreach ($base in Get-PathBases) {
    foreach ($form in @($base.Path, $base.Path.Replace('\', '/'))) {
      if (-not $Text.StartsWith($form, [StringComparison]::OrdinalIgnoreCase)) { continue }
      $rest = $Text.Substring($form.Length)
      if ($rest -ne '' -and $rest[0] -ne '\' -and $rest[0] -ne '/') { continue }
      return $base.Token + $rest.Replace('\', '/')
    }
  }
  return $Text
}

function ConvertFrom-TokenPath([string] $Text) {
  foreach ($base in Get-PathBases) {
    if (-not $Text.StartsWith($base.Token, [StringComparison]::Ordinal)) { continue }
    return $base.Path + $Text.Substring($base.Token.Length).Replace('/', [IO.Path]::DirectorySeparatorChar)
  }
  return $Text
}

# Applies $Map to every string inside a JSON value.
function Convert-Strings($Node, [scriptblock] $Map) {
  if ($Node -is [string]) { return & $Map $Node }
  if ($Node -is [System.Collections.IDictionary]) {
    $out = [ordered]@{}
    foreach ($key in @($Node.Keys)) { $out[$key] = Convert-Strings $Node[$key] $Map }
    return $out
  }
  if ($Node -is [System.Collections.IList]) {
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($item in $Node) { $list.Add((Convert-Strings $item $Map)) }
    return , $list.ToArray()
  }
  return $Node
}

function Expand-Tokens($Node) { return Convert-Strings $Node { param($s) ConvertFrom-TokenPath $s } }
function Compress-Tokens($Node) { return Convert-Strings $Node { param($s) ConvertTo-TokenPath $s } }

# ------------------------------------------------------------------ config

$Config = Read-Json (Join-Path $Root 'float.json')

$Catalog = @((Read-Json (Join-Path $Root 'manifest/skills.json'))['skills'])
$SourceMarker = '.float-source.json'
# The marker's name while the kit was called poly: skills installed then still count as float-ai's.
$FormerSourceMarker = '.poly-source.json'

# The source marker in a skill's folder $Dir, under its current or its former name; empty without one.
function Read-SourceMarker([string] $Dir) {
  foreach ($name in @($SourceMarker, $FormerSourceMarker)) {
    $path = Join-Path $Dir $name
    if (Test-Path -LiteralPath $path -PathType Leaf) { return Read-Json $path }
  }
  return Read-Json (Join-Path $Dir $SourceMarker)
}

# Gentle Shell: what install takes from it (manifest/gentle.json), the gentle-pi package it
# takes it from (Get-GentlePackage) and Gentle Shell's agent folder (FLOAT_GENTLE_DIR,
# optional), which gets the catalog skills and the MCP servers too.
$GentleManifest = Read-Json (Join-Path $Root 'manifest/gentle.json')
$GentleSkills = @(if ($GentleManifest.Contains('skills')) { $GentleManifest['skills'] })
$GentleAgents = @(if ($GentleManifest.Contains('agents')) { $GentleManifest['agents'] })
$GentleDocs = @(if ($GentleManifest.Contains('docs')) { $GentleManifest['docs'] })
$GentleTools = if ($GentleManifest.Contains('tools')) { $GentleManifest['tools'] } else { [ordered]@{} }
$GentleAgentText = if ($GentleManifest.Contains('agentText')) { $GentleManifest['agentText'] } else { [ordered]@{} }
$GentleClaudeTools = if ($GentleManifest.Contains('claudeTools')) { $GentleManifest['claudeTools'] } else { [ordered]@{} }
$GentleEnv = if ($GentleManifest.Contains('env')) { $GentleManifest['env'] } else { [ordered]@{} }
$GentleReplaces = if ($GentleManifest.Contains('replaces')) { $GentleManifest['replaces'] } else { [ordered]@{} }
$GentleMcpSkip = @(if ($GentleManifest.Contains('mcpSkip')) { $GentleManifest['mcpSkip'] })
# Gentle AI's installer (gentle-ai) writes its own Claude Code edition; installer names the
# components install asks it for and the skills and agents that come from it rather than from
# the package. Those join the lists above, so they are managed as Gentle Shell's.
$GentleInstaller = if ($GentleManifest.Contains('installer')) { $GentleManifest['installer'] } else { [ordered]@{} }
$GentleInstallerSkills = @(if ($GentleInstaller.Contains('skills')) { $GentleInstaller['skills'] })
$GentleInstallerAgents = @(if ($GentleInstaller.Contains('agents')) { $GentleInstaller['agents'] })
$GentleOnDemand = @(if ($GentleInstaller.Contains('onDemand')) { $GentleInstaller['onDemand'] })
$GentleSkills = @(@($GentleSkills) + @($GentleInstallerSkills | Where-Object { $GentleSkills -notcontains $_ }))
$GentleAgents = @(@($GentleAgents) + @($GentleInstallerAgents | Where-Object { $GentleAgents -notcontains $_ }))

# npm's folder for packages installed with -g: FLOAT_NPM_ROOT, else what npm root -g says;
# $null without npm or an answer.
function Get-NpmRoot {
  if ($env:FLOAT_NPM_ROOT) { return $env:FLOAT_NPM_ROOT }
  $npm = Get-Command 'npm' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $npm) { return $null }
  try { $root = "$(& $npm.Source root -g 2>$null)".Trim() } catch { return $null }
  if ($LASTEXITCODE -ne 0 -or -not $root) { return $null }
  return $root
}

# The gentle-pi package npm installed for the whole machine: <npm root -g>/gentle-pi, when its
# package.json names gentle-pi; $null otherwise.
function Find-GlobalGentlePackage {
  $root = Get-NpmRoot
  if (-not $root) { return $null }
  $package = Join-Path $root 'gentle-pi'
  $manifest = Join-Path $package 'package.json'
  if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) { return $null }
  $name = try { [string] (Read-Json $manifest)['name'] } catch { '' }
  if ($name -cne 'gentle-pi') { return $null }
  return [IO.Path]::GetFullPath($package)
}

# The gentle-pi package install takes Gentle Shell's part from: FLOAT_GENTLE_PACKAGE when set
# (even a folder that is not there, which install and doctor then name), else the one npm
# installed (Find-GlobalGentlePackage), looked up once per run; $null without one.
$script:GentlePackageLookup = $null
function Get-GentlePackage {
  if ($env:FLOAT_GENTLE_PACKAGE) { return $env:FLOAT_GENTLE_PACKAGE }
  if ($null -eq $script:GentlePackageLookup) { $script:GentlePackageLookup = [pscustomobject]@{ Path = Find-GlobalGentlePackage } }
  return $script:GentlePackageLookup.Path
}
$GentleDir = if ($env:FLOAT_GENTLE_DIR) { $env:FLOAT_GENTLE_DIR } else { $null }

# ------------------------------------------------------------------ language
# The menus speak English or Spanish. The language is this machine's, kept in the
# repository's float.local.json whatever the scope; FLOAT_LANG overrides it.

$GlobalLocalPath = Join-Path $StateDir 'float.local.json'
# With FLOAT_STATE_DIR set, the choices kept in $Root before are where it starts from.
$SeedLocalPath = Join-Path $Root 'float.local.json'

# This machine's choices at $Path. The global ones come from $Root's float.local.json while
# the state folder has none yet; that file is only read, the next save goes to the state folder.
# While the kit was called poly the choices were kept in poly.local.json next to it: read, never
# written. The kit was float-ai before poly too, so a float.local.json older than it holds the
# choices from before that: the newer of the two counts.
function Read-Local([string] $Path) {
  $files = @($Path)
  if ($Path -eq $GlobalLocalPath -and $GlobalLocalPath -ne $SeedLocalPath) { $files += $SeedLocalPath }
  foreach ($file in $files) {
    $former = Join-Path (Split-Path -Parent $file) 'poly.local.json'
    $here = Test-Path -LiteralPath $file -PathType Leaf
    if ((Test-Path -LiteralPath $former -PathType Leaf) -and (-not $here -or [IO.File]::GetLastWriteTimeUtc($former) -gt [IO.File]::GetLastWriteTimeUtc($file))) { return Rename-ReplacedModels (Read-Json $former) }
    if ($here) { return Rename-ReplacedModels (Read-Json $file) }
  }
  return Rename-ReplacedModels (Read-Json $Path)
}

# $Local with a model chosen for one of float-ai's old agents (manifest/gentle.json replaces)
# kept as the choice for Gentle Shell's agent that replaces it, unless that one has its own.
function Rename-ReplacedModels($Local) {
  if (-not $Local.Contains('models') -or $Local['models'] -isnot [System.Collections.IDictionary]) { return $Local }
  $own = $Local['models']
  $models = [ordered]@{}
  foreach ($name in @($own.Keys)) { if (-not $GentleReplaces.Contains($name)) { $models[$name] = $own[$name] } }
  foreach ($name in @($own.Keys)) { if ($GentleReplaces.Contains($name) -and -not $models.Contains($GentleReplaces[$name])) { $models[$GentleReplaces[$name]] = $own[$name] } }
  $Local['models'] = $models
  return $Local
}

function Get-SavedLanguage {
  $saved = Read-Local $GlobalLocalPath
  if ($saved.Contains('language')) { return [string] $saved['language'] }
  return $null
}

function Get-DefaultLanguage { if ((Get-Culture).TwoLetterISOLanguageName -eq 'es') { return 'es' } else { return 'en' } }

function Set-Language([string] $Language) {
  $script:Language = $Language
  $script:Strings = @{}
  $script:SkillText = @{}
  $file = Join-Path $Root "locales/$Language.json"
  if ($Language -eq 'en' -or -not (Test-Path -LiteralPath $file)) { return }
  $locale = Read-Json $file
  if ($locale.Contains('strings')) { $script:Strings = $locale['strings'] }
  if ($locale.Contains('skills')) { $script:SkillText = $locale['skills'] }
}

function Save-Language([string] $Language) {
  $saved = Read-Local $GlobalLocalPath
  $saved['language'] = $Language
  Write-Json $GlobalLocalPath $saved
  if ($GlobalLocalPath -eq $LocalPath) { $script:Local = Read-Local $LocalPath }
  Set-Language $Language
}

# $Text in the menu language, with {0}, {1}... filled from $Values. English is the key.
function T([string] $Text, [object[]] $Values) {
  $out = if ($script:Strings.Contains($Text)) { [string] $script:Strings[$Text] } else { $Text }
  if ($PSBoundParameters.ContainsKey('Values')) { return $out -f $Values }
  return $out
}

Set-Language $(if ($env:FLOAT_LANG) { $env:FLOAT_LANG } elseif (Get-SavedLanguage) { Get-SavedLanguage } else { Get-DefaultLanguage })

# ------------------------------------------------------------------ selection
# float.local.json holds this machine's choices, written by setup and never committed.
# Without it everything in the repository is selected. Unselected items are left
# unmanaged: install does not touch them and doctor does not report them.

$LocalPath = $GlobalLocalPath
$script:Local = Read-Local $LocalPath

# Global scope installs into ~/.claude for every project. Project scope installs into
# <project>/.claude and <project>/.mcp.json, with its own choices next to them.
# The home folder (or any folder whose .claude is the global one) is never a project:
# a project setup there would overwrite the global setup.
function Test-HomeFolder([string] $Dir) {
  $full = [IO.Path]::GetFullPath($Dir).TrimEnd('\', '/')
  if ($full -eq [IO.Path]::GetFullPath($HomeDir).TrimEnd('\', '/')) { return $true }
  $claude = [IO.Path]::GetFullPath((Join-Path $full '.claude')).TrimEnd('\', '/')
  return $claude -eq [IO.Path]::GetFullPath($GlobalClaudeDir).TrimEnd('\', '/')
}

function Set-Scope([string] $Dir) {
  if ($Dir) {
    $resolved = (Resolve-Path -LiteralPath $Dir).Path
    if (Test-HomeFolder $resolved) { throw "$(Format-Home $resolved) is your home folder, not a project. Open float-ai inside a project folder, or use the global setup." }
    $script:ProjectDir = $resolved.TrimEnd('\', '/')
    $script:ClaudeDir = Join-Path $script:ProjectDir '.claude'
    $script:LocalPath = Join-Path $script:ClaudeDir 'float.local.json'
  } else {
    $script:ProjectDir = $null
    $script:ClaudeDir = $GlobalClaudeDir
    $script:LocalPath = $GlobalLocalPath
  }
  $script:Local = Read-Local $script:LocalPath
}

function Get-ScopeLabel {
  if ($script:ProjectDir) { return T 'project {0}' @(Format-Home $script:ProjectDir) }
  return T 'global (every project)'
}

function Get-Choice([string] $Key, $Default) {
  if ($script:Local.Contains($Key)) { return $script:Local[$Key] }
  return $Default
}

# Whether $Name in $Group (components, mcp, plugins, skills) is selected. Items the
# choices do not mention, such as ones added to the repository later, use $Default.
function Test-Chosen([string] $Group, [string] $Name, [bool] $Default = $true) {
  if (-not $script:Local.Contains($Group)) { return $Default }
  $map = $script:Local[$Group]
  if (-not $map.Contains($Name)) { return $Default }
  return [bool] $map[$Name]
}

# The components of this scope besides the MCP servers. Themes and Copilot's skills belong to
# the whole machine; Copilot's folder is another program's, so it is only used when asked.
function Get-ComponentNames { return @('workflow') + @(if (-not $script:ProjectDir) { 'themes', 'copilot' }) }
function Get-ComponentLabel([string] $Name) { switch ($Name) { 'workflow' { return T 'Workflow' } 'themes' { return T 'Themes' } 'copilot' { return T 'Skills for Copilot' } default { return $Name } } }

function Get-RepoMcp { return (Read-Json (Join-Path $Root 'manifest/mcp.json'))['mcpServers'] }

function Get-Persona {
  $default = switch ((Get-RepoSettings)['outputStyle']) { 'Gentleman' { 'gentleman' } 'Neutral' { 'neutral' } default { 'none' } }
  return Get-Choice 'persona' $default
}

function Get-PermissionMode {
  $permissions = (Get-RepoSettings)['permissions']
  $default = if ($null -ne $permissions -and $permissions['defaultMode'] -eq 'bypassPermissions') { 'bypass' } else { 'ask' }
  return Get-Choice 'permissions' $default
}

function Get-Verbosity {
  $verbosity = $Config.verbosity
  $choice = Get-Choice 'verbosity' $verbosity.default
  if (-not $verbosity.variants.Contains($choice)) { return $verbosity.default }
  return $choice
}

$VerbosityPattern = '(?s)<!-- float:verbosity -->\r?\n.*?<!-- /float:verbosity -->'

# $Text with the response-length block of CLAUDE.md set to $Name's variant.
function Set-VerbosityBlock([string] $Text, [string] $Name) {
  $body = ($Config.verbosity.variants[$Name].text -join "`n")
  $block = "<!-- float:verbosity -->`n$body`n<!-- /float:verbosity -->"
  return [regex]::Replace($Text, $VerbosityPattern, { param($m) $block })
}

# float-ai owns only the part of CLAUDE.md between these marks; the user's own text around
# them is never changed. claude/CLAUDE.md holds the section's content, without the marks.
$SectionStart = '<!-- float:start -->'
$SectionEnd = '<!-- float:end -->'
$SectionNote = '<!-- float-ai manages this section and replaces it on install. Write your own rules outside it. -->'
$BrokenSection = "CLAUDE.md: float-ai's section marks are broken (it needs one $SectionStart line, then one $SectionEnd line): fix them by hand, then run install again"

# $Text with the marks an install wrote while the kit was called poly, which said poly:, as
# float-ai's: they are float-ai's, and install rewrites them.
function Convert-FormerMarks([string] $Text) {
  return $Text.Replace('<!-- poly:', '<!-- float:').Replace('<!-- /poly:', '<!-- /float:')
}

# How a CLAUDE.md's text holds float-ai's section. Kind is 'section' (one start mark before one
# end mark: Inner is between them, Before and After are the user's text around them), 'old'
# (no marks but the response-length block, as an older float-ai wrote the whole file: all of it
# is float-ai's), 'own' (the user's own file) or 'broken' (marks that do not pair up).
function Split-ClaudeMd([string] $Text) {
  $Text = Convert-FormerMarks $Text
  $starts = [regex]::Matches($Text, [regex]::Escape($SectionStart)).Count
  $ends = [regex]::Matches($Text, [regex]::Escape($SectionEnd)).Count
  if ($starts -eq 0 -and $ends -eq 0) {
    if ($Text -match [regex]::Escape('<!-- float:verbosity -->')) { return @{ Kind = 'old' } }
    return @{ Kind = 'own' }
  }
  $start = $Text.IndexOf($SectionStart, [StringComparison]::Ordinal)
  $end = $Text.IndexOf($SectionEnd, [StringComparison]::Ordinal)
  if ($starts -ne 1 -or $ends -ne 1 -or $end -lt $start) { return @{ Kind = 'broken' } }
  return @{
    Kind = 'section'
    Before = $Text.Substring(0, $start)
    Inner = $Text.Substring($start + $SectionStart.Length, $end - $start - $SectionStart.Length)
    After = $Text.Substring($end + $SectionEnd.Length)
  }
}

# float-ai's section as this machine should have it, marks included: Gentle AI's rules, as its
# installer writes them (Get-GentleAiClaudeMd), then float-ai's own (claude/CLAUDE.md).
function Get-FloatSection {
  $body = (Set-VerbosityBlock (Read-Text (Join-Path $RepoClaude 'CLAUDE.md')) (Get-Verbosity)).TrimEnd()
  $gentle = Get-GentleAiClaudeMd
  if ($gentle) { $body = "$gentle`n`n$body" }
  return "$SectionStart`n$SectionNote`n$body`n$SectionEnd"
}

# The CLAUDE.md this machine should have: float-ai's section, with the user's text kept as it is.
# A file with broken marks is left as it is.
function Get-WantedClaudeMd {
  $target = Join-Path $ClaudeDir 'CLAUDE.md'
  $section = Get-FloatSection
  if (-not (Test-Path -LiteralPath $target)) { return "$section`n" }
  $text = Read-Text $target
  $parts = Split-ClaudeMd $text
  switch ($parts.Kind) {
    'section' { return $parts.Before + $section + $parts.After }
    'old' { return "$section`n" }
    'broken' { return $text }
  }
  if ($text.Trim() -eq '') { return "$section`n" }
  # The user's own CLAUDE.md, from before float-ai: it stays below the section.
  return "$section`n`n$text"
}

# optimize: asks Claude to say the user's own part of CLAUDE.md in fewer words and to name the
# rules in it that contradict float-ai's. It shows the changes and writes them only when the
# user says yes, after a backup. float-ai's section is never sent back changed.
$OptimizePrompt = @'
You tidy the personal rules a developer keeps in Claude Code's CLAUDE.md file.

1. Rewrite the text in <your_rules> so it says the same in fewer words: merge rules that repeat, drop filler, keep the meaning of every rule, keep its language and its Markdown. Add no rule. Copy nothing from <float_ai_rules>.
2. List each rule in <your_rules> that contradicts a rule in <float_ai_rules>, as "<your rule> vs <float-ai rule>: <why, in one sentence>".

Answer with one JSON object and nothing else: {"text": "<the rewritten rules>", "conflicts": ["..."]}

<your_rules>
{0}
</your_rules>

<float_ai_rules>
{1}
</float_ai_rules>
'@

# The lines of $Old and $New in order, each tagged ' ' (in both), '-' (only in $Old) or '+' (only in
# $New), from their longest common sequence of lines.
function Get-LineDiff([string[]] $Old, [string[]] $New) {
  $n = $Old.Count; $m = $New.Count
  $len = New-Object 'int[,]' ($n + 1), ($m + 1)
  for ($i = $n - 1; $i -ge 0; $i--) {
    for ($j = $m - 1; $j -ge 0; $j--) {
      $len[$i, $j] = if ($Old[$i] -ceq $New[$j]) { $len[($i + 1), ($j + 1)] + 1 } else { [Math]::Max($len[($i + 1), $j], $len[$i, ($j + 1)]) }
    }
  }
  $out = [System.Collections.Generic.List[object]]::new()
  $i = 0; $j = 0
  while ($i -lt $n -or $j -lt $m) {
    if ($i -lt $n -and $j -lt $m -and $Old[$i] -ceq $New[$j]) { $out.Add([pscustomobject]@{ Kind = ' '; Text = $Old[$i] }); $i++; $j++ }
    elseif ($j -lt $m -and ($i -ge $n -or $len[$i, ($j + 1)] -ge $len[($i + 1), $j])) { $out.Add([pscustomobject]@{ Kind = '+'; Text = $New[$j] }); $j++ }
    else { $out.Add([pscustomobject]@{ Kind = '-'; Text = $Old[$i] }); $i++ }
  }
  return , $out.ToArray()
}

# A yes/no question on the line below what was printed, so nothing on screen is redrawn. Only y
# (or s, for si) says yes.
function Read-YesNo([string] $Question) {
  [Console]::Out.Write("  $Question [y/N] ")
  # The menus hide the cursor; the answer is typed, so it shows.
  Show-Cursor
  $answer = if ($script:Scripted) { if ($script:KeyQueue.Count -gt 0) { $script:KeyQueue.Dequeue() } else { '' } } else { [Console]::ReadLine() }
  if ($script:Scripted) { [Console]::Out.WriteLine($answer) }
  return "$answer".Trim() -in @('y', 'yes', 's', 'si', 'sí')
}

function Invoke-Optimize {
  $target = Join-Path $ClaudeDir 'CLAUDE.md'
  Section (T 'Optimize your CLAUDE.md')
  if (-not (Test-Path -LiteralPath $target)) { Ok (T 'no CLAUDE.md here: nothing of yours to optimize'); return 0 }
  $text = Read-Text $target
  $parts = Split-ClaudeMd $text
  if ($parts.Kind -eq 'broken') { Warn $BrokenSection; return 1 }
  if ($parts.Kind -eq 'old') { Ok (T 'an older float-ai wrote this CLAUDE.md whole: run install first, then write your own rules outside its section'); return 0 }
  $own = switch ($parts.Kind) { 'section' { ($parts.Before.Trim() + "`n" + $parts.After.Trim()).Trim() } 'own' { $text.Trim() } default { '' } }
  if ($own -eq '') { Ok (T "nothing of yours to optimize: CLAUDE.md holds only float-ai's section"); return 0 }
  Warn (T "This asks Claude (claude -p) to rewrite your part of CLAUDE.md: it uses your Claude account's usage.")
  Step 'claude -p --model sonnet (no tools, no MCP servers)'
  if ($DryRun) { return 0 }
  if (-not (Test-Tool 'claude')) { Warn (T 'Claude Code (claude) is not installed: nothing was changed'); return 1 }
  $floatRules = Get-SectionContent (Get-FloatSection)
  # One pass, so a {0} or {1} inside the user's text stays as it is.
  $fill = @{ '{0}' = $own; '{1}' = $floatRules }
  $prompt = [regex]::Replace($OptimizePrompt, '\{[01]\}', { param($m) $fill[$m.Value] })
  # Only stdout holds the answer; claude's messages on stderr still reach the screen. Without
  # tools or MCP servers Claude can only answer: it cannot edit a file, whatever the permission mode.
  $answer = @($prompt | & claude -p --model sonnet --tools '' --strict-mcp-config --no-session-persistence | ForEach-Object { "$_" }) -join "`n"
  if ($LASTEXITCODE -ne 0) { Warn (T 'claude -p failed (exit {0}): nothing was changed' @($LASTEXITCODE)); return 1 }
  $proposal = $null
  $open = $answer.IndexOf('{'); $close = $answer.LastIndexOf('}')
  if ($open -ge 0 -and $close -gt $open) {
    try { $proposal = $answer.Substring($open, $close - $open + 1) | ConvertFrom-Json -AsHashtable } catch { $proposal = $null }
  }
  if ($proposal -isnot [System.Collections.IDictionary] -or $proposal['text'] -isnot [string] -or $proposal['text'].Trim() -eq '') {
    Warn (T "Claude's reply was not the answer float-ai asked for: nothing was changed"); return 1
  }
  $new = $proposal['text'].Trim()
  # float-ai's marks in your part would break its section, or make the file look float-ai's own.
  if ($new -match '<!-- /?(float|poly):') {
    Warn (T "Claude's reply was not the answer float-ai asked for: nothing was changed"); return 1
  }
  $conflicts = @($proposal['conflicts'] | Where-Object { $_ -is [string] -and $_.Trim() })
  if ($conflicts.Count -gt 0) {
    Section (T "Your rules that contradict float-ai's")
    foreach ($conflict in $conflicts) { Warn $conflict }
  }
  Section (T 'Proposed changes to your part')
  $diff = Get-LineDiff @($own -split '\r?\n') @($new -split '\r?\n')
  if (@($diff | Where-Object { $_.Kind -ne ' ' }).Count -eq 0) { Ok (T 'Claude suggests no changes'); return 0 }
  if ($parts.Kind -eq 'section' -and $parts.Before.Trim() -ne '') { Say (Paint muted (T "Your text above float-ai's section moves below it, where install puts your rules.")) }
  foreach ($line in $diff) {
    switch ($line.Kind) {
      '-' { Say (Paint muted "  - $($line.Text)") }
      '+' { Say "  + $($line.Text)" }
      default { Say (Paint muted "    $($line.Text)") }
    }
  }
  if ([Console]::IsInputRedirected -and -not $script:Scripted) { Say (T 'Run float-ai optimize in a terminal to apply it.'); return 0 }
  # A plain question below the proposal: a menu would draw over it.
  if (-not (Read-YesNo (T 'Replace your part of CLAUDE.md with this version?'))) { Say (T 'Nothing was changed.'); return 0 }
  Say (T 'Backups go to {0}' @(Format-Home $BackupDir))
  Backup $target
  # Your part goes below float-ai's section, where install puts it.
  $out = if ($parts.Kind -eq 'section') { $SectionStart + $parts.Inner + $SectionEnd + "`n`n$new`n" } else { "$new`n" }
  Write-Text $target $out
  Ok (T 'your part of CLAUDE.md was replaced')
  return 0
}

function Test-ClaudeMdBroken {
  $target = Join-Path $ClaudeDir 'CLAUDE.md'
  return (Test-Path -LiteralPath $target) -and (Split-ClaudeMd (Read-Text $target)).Kind -eq 'broken'
}

# $Content (float-ai's section) without Gentle AI's part, which install puts above float-ai's own
# rules: everything before the "# float-ai" heading ("# Polymate" or "# batrix-ai" as earlier
# names wrote it, in any case), or, without that heading, its marked sections (<!-- gentle-ai:name --> to
# <!-- /gentle-ai:name -->).
function Remove-GentleAiRules([string] $Content) {
  $heading = [regex]::Match($Content, '(?mi)^# (float-ai|polymate|batrix-ai)[ \t]*\r?$')
  if ($heading.Success) { return $Content.Substring($heading.Index) }
  return ([regex]::Replace($Content, '(?s)<!-- gentle-ai:([\w-]+) -->.*?<!-- /gentle-ai:\1 -->\s*', '')).TrimStart()
}

# The content of float-ai's section in $Text, as claude/CLAUDE.md holds it; $null without one.
function Get-SectionContent([string] $Text) {
  $parts = Split-ClaudeMd $Text
  if ($parts.Kind -eq 'old') { return Convert-FormerMarks $Text }
  if ($parts.Kind -ne 'section') { return $null }
  $inner = $parts.Inner -replace '^\r?\n', ''
  # The note an install under an earlier name wrote names poly or batrix instead.
  foreach ($note in @($SectionNote, $SectionNote.Replace('float-ai manages', 'poly manages'), $SectionNote.Replace('float-ai manages', 'batrix manages'))) {
    $inner = $inner -replace ('^' + [regex]::Escape($note) + '\r?\n'), ''
  }
  return $inner.TrimEnd() + "`n"
}

# The skills that come with float-ai rather than from a catalog repository: its own under
# claude/skills, and the ones it takes from Gentle Shell (manifest/gentle.json). The
# repository ships no claude/skills folder of its own: a missing one means none.
function Get-RepoSkillNames {
  $dir = Join-Path $RepoClaude 'skills'
  $own = @(if (Test-Path -LiteralPath $dir -PathType Container) {
      Get-ChildItem -LiteralPath $dir -Directory | Where-Object { $_.Name -ne '_shared' } | ForEach-Object Name
    })
  return @($own + @($GentleSkills | Where-Object { $own -notcontains $_ }))
}

function Test-SkillWanted($Skill) { return (Test-Chosen 'skills' $Skill.name ([bool] $Skill.install)) }

# A catalog skill as this machine installs it. "Update skills" keeps the commit it chose in
# float.local.json (skillRefs: name -> ref, and base: the commit the repository pinned then).
# That choice holds while the repository still pins base; once float-ai pins another
# commit, the repository's wins.
function Resolve-Skill($Skill) {
  $pins = Get-Choice 'skillRefs' $null
  if ($pins -isnot [System.Collections.IDictionary] -or -not $pins.Contains($Skill.name)) { return $Skill }
  $pin = $pins[$Skill.name]
  if ($pin -isnot [System.Collections.IDictionary] -or $pin['base'] -ne $Skill.ref -or $pin['ref'] -isnot [string] -or $pin['ref'] -notmatch '^[0-9a-f]{40}$') { return $Skill }
  $out = Copy-Dict $Skill
  $out['ref'] = [string] $pin['ref']
  return $out
}

# Whether a file under claude/ (relative, with '/') belongs to what this machine selected.
function Test-Selected([string] $Relative) {
  $parts = $Relative.Split('/')
  switch ($parts[0]) {
    'CLAUDE.md' { return (Test-Chosen 'components' 'workflow') }
    'agents' { return (Test-Chosen 'components' 'workflow') }
    'commands' { return (-not $script:ProjectDir -and (Test-Chosen 'components' 'workflow')) }
    # Claude Code reads themes from the user's folder only.
    'themes' { return (-not $script:ProjectDir -and (Test-Chosen 'components' 'themes')) }
    'output-styles' {
      $persona = Get-Persona
      return ($persona -ne 'none' -and $parts.Count -gt 1 -and $parts[1] -eq "$persona.md")
    }
    'skills' {
      if ($parts.Count -lt 3 -or $parts[1] -eq '_shared') { return $true }
      return (Test-Chosen 'skills' $parts[1])
    }
  }
  return $true
}

# A hook that runs a deselected MCP server's program (the codegraph prompt hook) goes with it.
function Test-HookDropped([string] $Command) {
  foreach ($name in @((Get-RepoMcp).Keys)) {
    if (-not (Test-Chosen 'mcp' $name) -and $Command -match "\b$([regex]::Escape($name))\b") { return $true }
  }
  return $false
}

# The repository's settings, narrowed and adjusted to this machine's choices, paths expanded.
function Get-WantedSettings {
  $settings = Copy-Dict (Expand-Tokens (Get-RepoSettings))
  switch (Get-Persona) {
    'gentleman' { $settings['outputStyle'] = 'Gentleman' }
    'neutral' { $settings['outputStyle'] = 'Neutral' }
    default { $settings.Remove('outputStyle') }
  }
  if ($settings.Contains('permissions')) {
    $permissions = Copy-Dict $settings['permissions']
    if ((Get-PermissionMode) -eq 'bypass') { $permissions['defaultMode'] = 'bypassPermissions' } else { $permissions.Remove('defaultMode') }
    if ((Get-GentleRuleFiles).Count -gt 0) { $permissions['allow'] = @(@($permissions['allow'] | Where-Object { $_ }) + (Get-GentleRulesPermission)) }
    $settings['permissions'] = $permissions
  }
  if ($settings.Contains('hooks')) {
    $hooks = [ordered]@{}
    foreach ($event in @($settings['hooks'].Keys)) {
      $groups = [System.Collections.Generic.List[object]]::new()
      foreach ($group in $settings['hooks'][$event]) {
        $kept = @($group['hooks'] | Where-Object { -not (Test-HookDropped ([string] $_['command'])) })
        if ($kept.Count -eq 0) { continue }
        $copy = Copy-Dict $group
        $copy['hooks'] = $kept
        $groups.Add($copy)
      }
      if ($groups.Count -gt 0) { $hooks[$event] = $groups.ToArray() }
    }
    $settings['hooks'] = $hooks
  }
  $gentleHooks = Get-GentleAiHooks
  if ($gentleHooks.Count -gt 0) { $settings['hooks'] = Join-Hooks $(if ($settings.Contains('hooks')) { Remove-GentleAiDuplicates $settings['hooks'] $gentleHooks } else { [ordered]@{} }) $gentleHooks }
  $plugins = [ordered]@{}
  if ($settings.Contains('enabledPlugins')) {
    foreach ($id in @($settings['enabledPlugins'].Keys)) {
      if (Test-Chosen 'plugins' $id ([bool] $settings['enabledPlugins'][$id])) { $plugins[$id] = $settings['enabledPlugins'][$id] }
    }
  }
  $settings['enabledPlugins'] = $plugins
  $needed = @($plugins.Keys | ForEach-Object { $_.Split('@')[-1] })
  if ($settings.Contains('extraKnownMarketplaces')) {
    $markets = [ordered]@{}
    foreach ($name in @($settings['extraKnownMarketplaces'].Keys)) {
      if ($needed -contains $name) { $markets[$name] = $settings['extraKnownMarketplaces'][$name] }
    }
    $settings['extraKnownMarketplaces'] = $markets
  }
  if ($settings.Contains('pluginConfigs')) {
    $configs = [ordered]@{}
    foreach ($id in @($settings['pluginConfigs'].Keys)) { if ($plugins.Contains($id)) { $configs[$id] = $settings['pluginConfigs'][$id] } }
    $settings['pluginConfigs'] = $configs
  }
  # A project gets only what belongs to the project. Personal preferences (model, updates,
  # notifications) stay in the user's settings, and Claude Code reads plugin options only there.
  if ($script:ProjectDir) {
    $project = [ordered]@{}
    foreach ($key in @('permissions', 'hooks', 'outputStyle', 'enabledPlugins', 'extraKnownMarketplaces')) {
      if ($settings.Contains($key)) { $project[$key] = $settings[$key] }
    }
    return $project
  }
  return $settings
}

# The settings files this scope writes, each with the values it should hold. Global scope
# is one file. A project splits in two: settings.json is committed and shared, so it gets
# no personal or machine-specific value; settings.local.json (kept out of git by Claude
# Code) gets the output style, the permission mode and marketplaces that point at a local folder.
# OwnsMode: float-ai sets the permission mode there. OnlyMode: and no other permission.
function Test-DirectoryMarket($Market) {
  return ($Market -is [System.Collections.IDictionary] -and $Market.Contains('source') -and $Market['source'].source -eq 'directory')
}

function Get-SettingsTargets {
  $wanted = Get-WantedSettings
  # Paths on this machine: in a project, they go to settings.local.json.
  $gentleEnv = Get-ProfileEnv
  if (-not $script:ProjectDir) { return , @(Set-PluginsLeftOff ([ordered]@{ File = 'settings.json'; Wanted = $wanted; OwnsMode = $true; OnlyMode = $false; Env = (Add-ModsLanguage $gentleEnv) })) }
  $shared = [ordered]@{}
  $local = [ordered]@{}
  if ($wanted.Contains('outputStyle')) { $local['outputStyle'] = $wanted['outputStyle'] }
  if ($wanted.Contains('permissions')) {
    $permissions = Copy-Dict $wanted['permissions']
    if ($permissions.Contains('defaultMode')) {
      $local['permissions'] = [ordered]@{ defaultMode = $permissions['defaultMode'] }
      $permissions.Remove('defaultMode')
    }
    $shared['permissions'] = $permissions
  }
  if ($wanted.Contains('hooks')) { $shared['hooks'] = $wanted['hooks'] }
  $localMarkets = [ordered]@{}
  $sharedMarkets = [ordered]@{}
  if ($wanted.Contains('extraKnownMarketplaces')) {
    foreach ($name in @($wanted['extraKnownMarketplaces'].Keys)) {
      $market = $wanted['extraKnownMarketplaces'][$name]
      if (Test-DirectoryMarket $market) { $localMarkets[$name] = $market } else { $sharedMarkets[$name] = $market }
    }
  }
  $localPlugins = [ordered]@{}
  $sharedPlugins = [ordered]@{}
  if ($wanted.Contains('enabledPlugins')) {
    foreach ($id in @($wanted['enabledPlugins'].Keys)) {
      if ($localMarkets.Contains($id.Split('@')[-1])) { $localPlugins[$id] = $wanted['enabledPlugins'][$id] } else { $sharedPlugins[$id] = $wanted['enabledPlugins'][$id] }
    }
  }
  $shared['enabledPlugins'] = $sharedPlugins
  $shared['extraKnownMarketplaces'] = $sharedMarkets
  if ($localPlugins.Count -gt 0) { $local['enabledPlugins'] = $localPlugins }
  if ($localMarkets.Count -gt 0) { $local['extraKnownMarketplaces'] = $localMarkets }
  return , @(
    (Set-PluginsLeftOff ([ordered]@{ File = 'settings.json'; Wanted = $shared; OwnsMode = $false; OnlyMode = $false }))
    (Set-PluginsLeftOff ([ordered]@{ File = 'settings.local.json'; Wanted = $local; OwnsMode = $true; OnlyMode = $true; Env = $gentleEnv }))
  )
}

# $Target with each plugin that is installed, and that the person turned off in this same
# settings file, wanted off: an install turns on only what it installs. LeftOff names them.
function Set-PluginsLeftOff($Target) {
  $Target['LeftOff'] = @()
  $on = (Read-Json (Join-Path $ClaudeDir $Target.File))['enabledPlugins']
  if (-not $Target.Wanted.Contains('enabledPlugins') -or $on -isnot [System.Collections.IDictionary]) { return $Target }
  $plugins = Copy-Dict $Target.Wanted['enabledPlugins']
  $Target['LeftOff'] = @($plugins.Keys | Where-Object { $plugins[$_] -and $on.Contains($_) -and $on[$_] -is [bool] -and -not $on[$_] -and (Test-PluginInstalled $_) })
  if ($Target.LeftOff.Count -eq 0) { return $Target }
  foreach ($id in $Target.LeftOff) { $plugins[$id] = $false }
  $Target['Wanted'] = Copy-Dict $Target.Wanted
  $Target.Wanted['enabledPlugins'] = $plugins
  return $Target
}

# The variables Gentle Shell's agents need (manifest/gentle.json env), each set to its file
# in the package, or $null to take it out (the workflow not chosen, or the package without
# that file). $null when no package is found: what an earlier install set stays.
function Get-GentleEnv {
  if (-not (Test-GentlePackage)) { return $null }
  $out = [ordered]@{}
  $wanted = Test-Chosen 'components' 'workflow'
  foreach ($name in @($GentleEnv.Keys)) {
    $path = Join-Path (Get-GentlePackage) $GentleEnv[$name]
    $out[$name] = if ($wanted -and (Test-Path -LiteralPath $path -PathType Leaf)) { [IO.Path]::GetFullPath($path) } else { $null }
  }
  return $out
}

# What Claude Code runs of Gentle AI (its hooks, its review, /rdd) sends no telemetry and does
# not update itself, as the installer's own run (Get-GentleAiOutput).
$GentleAiEnv = [ordered]@{ DO_NOT_TRACK = '1'; GENTLE_AI_NO_SELF_UPDATE = '1' }

# The variables install manages in the profile's env: Gentle Shell's (Get-GentleEnv), and
# $GentleAiEnv once Gentle AI's installer ran. $null when there are none to manage.
function Get-ProfileEnv {
  $out = Get-GentleEnv
  if (-not (Get-GentleAiOutput)) { return $out }
  if ($null -eq $out) { $out = [ordered]@{} }
  foreach ($name in @($GentleAiEnv.Keys)) { $out[$name] = $GentleAiEnv[$name] }
  return $out
}

# The language of these menus, for float-ai's own mods, which speak it unless Claude Code's own
# `language` says otherwise. Nothing is added while the person has chosen none.
function Add-ModsLanguage($Env) {
  $language = Get-SavedLanguage
  if (-not $language) { return $Env }
  $out = if ($null -eq $Env) { [ordered]@{} } else { Copy-Dict $Env }
  $out['FLOAT_MODS_LANG'] = $language
  return $out
}

# A language changed in the menu reaches the mods without an install, once an install told them one.
function Sync-ModsLanguage {
  if ($DryRun) { return }
  $path = Join-Path $GlobalClaudeDir 'settings.json'
  $settings = Read-Json $path
  $vars = $settings['env']
  if ($vars -isnot [System.Collections.IDictionary] -or -not $vars.Contains('FLOAT_MODS_LANG') -or $vars['FLOAT_MODS_LANG'] -eq (Get-SavedLanguage)) { return }
  Backup $path
  Write-Json $path (Set-GentleEnv $settings ([ordered]@{ FLOAT_MODS_LANG = Get-SavedLanguage }))
}

# $Settings with the variables of $Env set or taken out of its env; the rest of env is yours.
function Set-GentleEnv($Settings, $Env) {
  if ($null -eq $Env) { return $Settings }
  $out = Copy-Dict $Settings
  $vars = if ($out.Contains('env') -and $out['env'] -is [System.Collections.IDictionary]) { Copy-Dict $out['env'] } else { [ordered]@{} }
  foreach ($name in @($Env.Keys)) { if ($null -eq $Env[$name]) { $vars.Remove($name) } else { $vars[$name] = $Env[$name] } }
  if ($vars.Count -gt 0) { $out['env'] = $vars } else { $out.Remove('env') }
  return $out
}

function Get-WantedMcp {
  $out = [ordered]@{}
  $repo = Get-RepoMcp
  foreach ($name in @($repo.Keys)) { if (Test-Chosen 'mcp' $name) { $out[$name] = $repo[$name] } }
  return $out
}

function Test-Excluded([string] $Relative) {
  # Catalog skills come from their own repositories, not from claude/.
  foreach ($skill in $Catalog) {
    if ($Relative.StartsWith("skills/$($skill.name)/")) { return $true }
  }
  # Gentle Shell's skills and agents come from its package (Install-FromGentle), and the
  # skills' shared files from Gentle AI's installer.
  if ($Relative.StartsWith('skills/_shared/')) { return $true }
  foreach ($name in $GentleSkills) {
    if ($Relative.StartsWith("skills/$name/")) { return $true }
  }
  foreach ($name in @($GentleAgents) + @($GentleReplaces.Keys)) {
    if ($Relative -eq "agents/$name.md") { return $true }
  }
  foreach ($prefix in $Config.exclude) {
    if ($Relative -eq $prefix -or $Relative.StartsWith("$prefix/")) { return $true }
  }
  foreach ($segment in $Relative.Split('/')) {
    if ($Config.excludeSegments -contains $segment) { return $true }
  }
  return $false
}

# Whether $Relative (with '/') is a claudeFiles entry or lies under one.
function Test-InClaudeFiles([string] $Relative) {
  foreach ($entry in $Config.claudeFiles) {
    if ($Relative -eq $entry -or $Relative.StartsWith("$entry/")) { return $true }
  }
  return $false
}

# Relative paths (with '/') of every managed file under $Base.
function Get-ManagedFiles([string] $Base) {
  $files = [System.Collections.Generic.List[string]]::new()
  foreach ($entry in $Config.claudeFiles) {
    $path = Join-Path $Base $entry
    if (Test-Path -LiteralPath $path -PathType Leaf) { $files.Add($entry); continue }
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { continue }
    foreach ($file in Get-ChildItem -LiteralPath $path -Recurse -File -Force) {
      $files.Add([IO.Path]::GetRelativePath($Base, $file.FullName).Replace('\', '/'))
    }
  }
  $kept = @($files | Where-Object { -not (Test-Excluded $_) -and (Test-Selected $_) } | Sort-Object)
  return , $kept
}

# The managed files on this machine that install may overwrite or delete and doctor checks.
# A folder under skills/ whose name float-ai does not manage (a skill made by hand, or one the
# repository dropped) is left out: extras lists it, and install -Prune removes it only when
# float-ai's record says float-ai installed it. Export still reads every file.
function Get-MachineFiles {
  $managed = (Get-ManagedNames).skill
  $files = Get-ManagedFiles $ClaudeDir
  $kept = @($files | Where-Object {
      $parts = $_.Split('/')
      if ($parts[0] -ne 'skills' -or $parts.Count -lt 3) { return $true }
      # Linux tells folders apart by case, so a Demo folder there is not the managed demo.
      if ($IsLinux) { return $managed -ccontains $parts[1] }
      return $managed -contains $parts[1]
    })
  return , $kept
}

function Get-Hash([string] $Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }

# How many float-<stamp> backup folders to keep, besides the oldest one: float-ai's first run,
# with the files that run changed as they were before it. Only a run that wrote a backup
# removes the others; this run's folder and folders other tools keep under backups/ are never touched.
$KeepBackups = 10

# float-ai's backup folders in $Parent, newest first. Those named poly-<stamp> were written
# while the kit was called poly and count as float-ai's, so the first run's folder stays the oldest.
function Get-BackupFolders([string] $Parent) {
  $stamp = { $_.Name.Substring($_.Name.IndexOf('-') + 1) }
  return @(Get-ChildItem -LiteralPath $Parent -Directory -Force | Where-Object { $_.Name -cmatch '^(float|poly)-\d{8}-\d{6}$' } | Sort-Object -Property @{ Expression = $stamp }, Name -Descending)
}

# Lists float-ai's backup folders, newest first, each with the full path of every .md file it
# holds: the CLAUDE.md, output styles, agents and skills a run replaced.
function Show-Backups {
  $parent = Split-Path -Parent $BackupDir
  Section (T 'Backups of .md files')
  $all = @(if (Test-Path -LiteralPath $parent) {
      Get-BackupFolders $parent
    })
  if ($all.Count -eq 0) { Ok (T 'none yet in {0}' @($parent)); return }
  $first = $all[-1].Name
  foreach ($dir in $all) {
    $stamp = [datetime]::MinValue
    # A folder named like a backup but with an impossible date shows its name instead.
    $when = if ([datetime]::TryParseExact($dir.Name.Substring($dir.Name.IndexOf('-') + 1), 'yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref] $stamp)) { $stamp.ToString('yyyy-MM-dd HH:mm:ss') } else { $dir.Name }
    $note = if ($dir.Name -ceq $first) { '  ' + (T "(float-ai's first run, always kept)") } else { '' }
    $files = @(Get-ChildItem -LiteralPath $dir.FullName -Recurse -File -Force | Where-Object { $_.Extension -eq '.md' } | Sort-Object FullName)
    if ($files.Count -eq 0) { Say ("  {0}{1}  {2}" -f $when, $note, (T 'no .md files')); continue }
    Say "  $when$note"
    foreach ($file in $files) { Say "    $($file.FullName)" }
  }
}

function Limit-Backups {
  if ($DryRun -or $BackupDirBefore -or -not (Test-Path -LiteralPath $BackupDir)) { return }
  $parent = Split-Path -Parent $BackupDir
  $current = Split-Path -Leaf $BackupDir
  $all = @(Get-BackupFolders $parent)
  if ($all.Count -le $KeepBackups + 1) { return }
  $first = $all[-1].Name
  $old = @($all | Select-Object -Skip $KeepBackups | Where-Object { $_.Name -cne $current -and $_.Name -cne $first })
  if ($old.Count -eq 0) { return }
  $removed = 0
  foreach ($dir in $old) {
    try { Remove-Item -LiteralPath $dir.FullName -Recurse -Force; $removed++ }
    catch { Warn (T 'could not remove the old backup {0}: {1}' @($dir.Name, $_.Exception.Message)) }
  }
  if ($removed -gt 0) { Say (T 'Kept the {0} newest float-ai backups and the first one in {1}; removed {2} old backups.' @($KeepBackups, (Format-Home $parent), $removed)) }
}

# Where $Path's backup goes: its path under the home folder, inside this run's backups folder.
function Get-BackupPath([string] $Path) {
  $relative = [IO.Path]::GetRelativePath($HomeDir, $Path)
  # A project outside the home folder (or on another drive) keeps its full path, without the drive's colon.
  if ([IO.Path]::IsPathRooted($relative) -or $relative.StartsWith('..')) {
    $relative = 'outside-home/' + ([IO.Path]::GetFullPath($Path).Replace(':', '').TrimStart('\', '/'))
  }
  return Join-Path $BackupDir $relative
}

# The copies of $First already in the backups and the name for one more, numbered before
# the extension so it still opens as what it is: settings.json, settings-2.json... A
# folder's number goes at the end of its name: mine, mine-2...
function Get-BackupCopies([string] $First, [switch] $Folder) {
  $dir = Split-Path -Parent $First
  $leaf = Split-Path -Leaf $First
  $ext = if ($Folder) { '' } else { [IO.Path]::GetExtension($leaf) }
  $stem = $leaf.Substring(0, $leaf.Length - $ext.Length)
  $last = $null
  $next = $First
  for ($n = 2; Test-Path -LiteralPath $next; $n++) { $last = $next; $next = Join-Path $dir "$stem-$n$ext" }
  return [pscustomobject]@{ Last = $last; Next = $next }
}

# A copy never replaces an earlier one: the first holds the file as it was before anything
# this run did, and a later copy (a second removal, a second install from the menu, another
# run started in the same second) goes beside it with a number. A file that has not changed
# since its last copy is not copied again.
function Backup([string] $Path) {
  if ($DryRun -or -not (Test-Path -LiteralPath $Path)) { return }
  $copies = Get-BackupCopies (Get-BackupPath $Path)
  if ($null -ne $copies.Last -and (Get-Hash $copies.Last) -eq (Get-Hash $Path)) { return }
  New-Item -ItemType Directory -Path (Split-Path -Parent $copies.Next) -Force | Out-Null
  Copy-Item -LiteralPath $Path -Destination $copies.Next
}

function Test-Tool([string] $Name) { return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue) }

# The exit code of the last claude command.
$script:ClaudeCode = 0
function Invoke-Claude([string[]] $Arguments, [string] $Stdin) {
  $script:ClaudeCode = 0
  Step "claude $($Arguments -join ' ')"
  if ($DryRun) { return }
  # Project-scope commands act on the folder they run in.
  if ($script:ProjectDir) { Push-Location -LiteralPath $script:ProjectDir }
  try {
    if ($script:Live -or $script:Events) { $code = Invoke-LiveNative 'claude' $Arguments $(if ($PSBoundParameters.ContainsKey('Stdin')) { $Stdin } else { $null }) $(if ($script:ProjectDir) { $script:ProjectDir } else { '' }) }
    else {
      if ($PSBoundParameters.ContainsKey('Stdin')) { $Stdin | & claude @Arguments | Out-Host } else { & claude @Arguments | Out-Host }
      $code = $LASTEXITCODE
    }
  }
  finally { if ($script:ProjectDir) { Pop-Location } }
  $script:ClaudeCode = $code
  if ($code -ne 0) { Warn (T '{0} failed (exit {1})' @("claude $($Arguments -join ' ')", $code)) }
}

# ------------------------------------------------------------------ settings

function Get-RepoSettings { return Read-Json (Join-Path $Root 'manifest/settings.json') }

# What the last install wrote in the settings file $File for the keys a person may also change
# (float.json: replace, defaults and merge), kept in float.local.json (installed.settings).
# With it an install tells what you changed from what float-ai did; empty without one.
function Get-SettingsRecord([string] $File) {
  $record = Get-Choice 'installed' $null
  if ($record -isnot [System.Collections.IDictionary] -or $record['settings'] -isnot [System.Collections.IDictionary]) { return [ordered]@{} }
  $values = $record['settings'][$File]
  if ($values -isnot [System.Collections.IDictionary]) { return [ordered]@{} }
  return $values
}

function Save-SettingsRecord($Target) {
  if ($DryRun) { return }
  $values = [ordered]@{}
  foreach ($key in @($Config.settings.replace) + @($Config.settings.defaults) + @($Config.settings.merge)) { if ($Target.Wanted.Contains($key)) { $values[$key] = $Target.Wanted[$key] } }
  # The mode is kept even when it is Claude Code's own ($null): a mode found later is yours.
  if ($Target.OwnsMode) { $values['defaultMode'] = Get-WantedMode $Target }
  $record = Get-Choice 'installed' $null
  $files = if ($record -is [System.Collections.IDictionary] -and $record['settings'] -is [System.Collections.IDictionary]) { Copy-Dict $record['settings'] } else { [ordered]@{} }
  $files[$Target.File] = $values
  Write-InstalledValue 'settings' $files
}

function Get-WantedMode($Target) {
  if (-not $Target.Wanted.Contains('permissions')) { return $null }
  return $Target.Wanted['permissions']['defaultMode']
}

# float-ai's value for one setting ($Want), or yours ($Mine, $null when it is not set) when you
# changed it since the last install. $Chosen: you chose $Want in the menu, so a new choice, or
# the first install, applies it. Otherwise it is only a default: a value already here stays.
function Select-Setting($Mine, $Want, $Last, [string] $Key, [bool] $Chosen) {
  if ($null -eq $Mine -or (Same $Mine $Want)) { return $Want }
  if (-not $Last.Contains($Key)) { if ($Chosen) { return $Want } else { return $Mine } }
  if (Same $Mine $Last[$Key]) { return $Want }
  if ($Chosen -and -not (Same $Want $Last[$Key])) { return $Want }
  return $Mine
}

# Your permissions with float-ai's: its rules are added to yours, and the ones it no longer wants
# ($Known holds the repository's and the last install's) go. Any other key is yours.
function Merge-Permissions($Mine, $Wanted, $Known) {
  $out = if ($Mine -is [System.Collections.IDictionary]) { Copy-Dict $Mine } else { [ordered]@{} }
  foreach ($list in 'allow', 'deny', 'ask') {
    $want = @($Wanted[$list] | Where-Object { $null -ne $_ })
    $stale = @($Known | ForEach-Object { if ($_ -is [System.Collections.IDictionary]) { $_[$list] } } | Where-Object { $null -ne $_ -and $want -cnotcontains $_ })
    $kept = @($out[$list] | Where-Object { $null -ne $_ -and $stale -cnotcontains $_ })
    if ($Wanted.Contains($list) -or $out.Contains($list)) { $out[$list] = [object[]] @($kept + @($want | Where-Object { $kept -cnotcontains $_ })) }
  }
  return $out
}

# The hooks of a settings value (event -> groups -> hooks), each under what makes it the same
# hook: its event, its matcher and the command it runs (all of it, when it is not a command).
function Get-HookKey([string] $Event, $Group, $Hook) {
  $what = if ($Hook -is [System.Collections.IDictionary] -and $Hook.Contains('command')) { [string] $Hook['command'] } else { ConvertTo-JsonText (Sort-Keys $Hook) -Compress }
  return "$Event`n$([string] $Group['matcher'])`n$what"
}
function Get-HookMap($Hooks) {
  $out = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
  if ($Hooks -isnot [System.Collections.IDictionary]) { return $out }
  foreach ($event in @($Hooks.Keys)) {
    foreach ($group in @($Hooks[$event])) {
      if ($group -isnot [System.Collections.IDictionary]) { continue }
      foreach ($hook in @($group['hooks'] | Where-Object { $null -ne $_ })) { $out[(Get-HookKey $event $group $hook)] = $hook }
    }
  }
  return $out
}

# Your hooks with float-ai's: each of its hooks is there once, as you left it if you changed it;
# the ones it no longer wants go, Gentle AI's under an older path among them. The rest are yours.
function Merge-Hooks($Mine, $Wanted, $Repo, $Last) {
  $want = Get-HookMap $Wanted
  $repoHooks = Get-HookMap $Repo
  $lastHooks = Get-HookMap $Last
  $have = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  $out = [ordered]@{}
  $gentle = Get-GentleAiHooks
  if ($gentle.Count -gt 0 -and $Mine -is [System.Collections.IDictionary]) { $Mine = Remove-GentleAiDuplicates $Mine $gentle }
  if ($Mine -is [System.Collections.IDictionary]) {
    foreach ($event in @($Mine.Keys)) {
      $groups = [System.Collections.Generic.List[object]]::new()
      foreach ($group in @($Mine[$event])) {
        if ($group -isnot [System.Collections.IDictionary] -or -not $group.Contains('hooks')) { $groups.Add($group); continue }
        $kept = @(foreach ($hook in @($group['hooks'] | Where-Object { $null -ne $_ })) {
            $key = Get-HookKey $event $group $hook
            if ($want.ContainsKey($key)) {
              if (-not $have.Add($key)) { continue }
              if ($lastHooks.ContainsKey($key) -and (Same $hook $lastHooks[$key])) { $want[$key] } else { $hook }
              continue
            }
            if ($repoHooks.ContainsKey($key) -or $lastHooks.ContainsKey($key)) { continue }
            if ($hook -is [System.Collections.IDictionary] -and (Test-GentleAiPathCommand ([string] $hook['command']))) { continue }
            $hook
          })
        if ($kept.Count -eq 0) { continue }
        $copy = Copy-Dict $group
        $copy['hooks'] = [object[]] $kept
        $groups.Add($copy)
      }
      if ($groups.Count -gt 0) { $out[$event] = $groups.ToArray() }
    }
  }
  foreach ($event in @($Wanted.Keys)) {
    foreach ($group in @($Wanted[$event])) {
      $missing = @($group['hooks'] | Where-Object { $have.Add((Get-HookKey $event $group $_)) })
      if ($missing.Count -eq 0) { continue }
      $copy = Copy-Dict $group
      $copy['hooks'] = [object[]] $missing
      $out[$event] = [object[]] @(@($out[$event] | Where-Object { $null -ne $_ }) + $copy)
    }
  }
  return $out
}

# The settings $Machine with what float-ai wants in the file of $Target (Get-SettingsTargets),
# keeping what is yours: what you added to the permissions and the hooks, a preference you
# changed, and every key float-ai does not manage.
function Merge-Settings($Machine, $Target) {
  $out = Copy-Dict $Machine
  $wanted = $Target.Wanted
  $last = Get-SettingsRecord $Target.File
  $repo = Expand-Tokens (Get-RepoSettings)
  foreach ($key in $Config.settings.replace) {
    if ($wanted.Contains($key)) { $out[$key] = Select-Setting $out[$key] $wanted[$key] $last $key ($key -ne 'outputStyle' -or $script:Local.Contains('persona')) }
  }
  foreach ($key in $Config.settings.defaults) {
    if ($wanted.Contains($key)) { $out[$key] = Select-Setting $out[$key] $wanted[$key] $last $key $false }
  }
  if ($wanted.Contains('hooks')) {
    $out['hooks'] = Merge-Hooks $out['hooks'] $wanted['hooks'] $repo['hooks'] $last['hooks']
  }
  if ($wanted.Contains('permissions') -and -not $Target.OnlyMode) {
    $rules = [ordered]@{ allow = @(Get-GentleRulesPermission) }
    $out['permissions'] = Merge-Permissions $out['permissions'] $wanted['permissions'] @($repo['permissions'], $last['permissions'], $rules)
  }
  if ($Target.OwnsMode) {
    $permissions = if ($out['permissions'] -is [System.Collections.IDictionary]) { Copy-Dict $out['permissions'] } else { [ordered]@{} }
    $mode = Select-Setting $permissions['defaultMode'] (Get-WantedMode $Target) $last 'defaultMode' $script:Local.Contains('permissions')
    if ($null -eq $mode) { $permissions.Remove('defaultMode') } else { $permissions['defaultMode'] = $mode }
    if ($permissions.Count -gt 0) { $out['permissions'] = $permissions } else { $out.Remove('permissions') }
  }
  foreach ($key in $Config.settings.union) {
    if (-not $wanted.Contains($key)) { continue }
    $merged = if ($out.Contains($key) -and $out[$key] -is [System.Collections.IDictionary]) { Copy-Dict $out[$key] } else { [ordered]@{} }
    foreach ($entry in @($wanted[$key].Keys)) { $merged[$entry] = $wanted[$key][$entry] }
    $out[$key] = $merged
  }
  return $out
}

# The preferences in $Merged (Merge-Settings) that stay as you set them, not as float-ai would.
function Get-KeptSettings($Merged, $Target) {
  return @(
    foreach ($key in @($Config.settings.replace) + @($Config.settings.defaults)) { if ($Target.Wanted.Contains($key) -and -not (Same $Merged[$key] $Target.Wanted[$key])) { $key } }
    if ($Target.OwnsMode) {
      $mode = if ($Merged['permissions'] -is [System.Collections.IDictionary]) { $Merged['permissions']['defaultMode'] } else { $null }
      if ($mode -ne (Get-WantedMode $Target)) { 'permissions.defaultMode' }
    }
  )
}

# The machine's values for the managed keys. For union keys, entries only the repo has
# (added there and not installed here yet) are kept; delete them from the manifest by hand.
function Export-Settings($Machine, $Repo) {
  $out = [ordered]@{}
  $drop = $Config.settings.dropOnExport
  foreach ($key in @($Config.settings.replace) + @($Config.settings.defaults) + @($Config.settings.merge) + @($Config.settings.union)) {
    $isUnion = $Config.settings.union -contains $key
    if (-not $Machine.Contains($key) -and -not ($isUnion -and $Repo.Contains($key))) { continue }
    $value = if ($Machine.Contains($key)) { $Machine[$key] } else { [ordered]@{} }
    if ($isUnion -and $value -is [System.Collections.IDictionary]) {
      $value = Copy-Dict $value
      if ($Repo.Contains($key)) {
        foreach ($entry in @($Repo[$key].Keys)) { if (-not $value.Contains($entry)) { $value[$entry] = $Repo[$key][$entry] } }
      }
      if ($drop.Contains($key)) { foreach ($entry in $drop[$key]) { $value.Remove($entry) } }
    }
    $out[$key] = $value
  }
  # This machine's personal choices never become the repository's defaults.
  if ($script:Local.Contains('persona')) {
    if ($Repo.Contains('outputStyle')) { $out['outputStyle'] = $Repo['outputStyle'] } else { $out.Remove('outputStyle') }
  }
  if ($script:Local.Contains('permissions') -and $out.Contains('permissions')) {
    $permissions = Copy-Dict $out['permissions']
    $repoMode = if ($Repo.Contains('permissions')) { $Repo['permissions']['defaultMode'] } else { $null }
    if ($repoMode) { $permissions['defaultMode'] = $repoMode } else { $permissions.Remove('defaultMode') }
    $out['permissions'] = $permissions
  }
  if ($out.Contains('permissions') -and $out['permissions'] -is [System.Collections.IDictionary] -and $out['permissions'].Contains('allow')) {
    $permissions = Copy-Dict $out['permissions']
    $permissions['allow'] = @($permissions['allow'] | Where-Object { $_ -cne (Get-GentleRulesPermission) })
    $out['permissions'] = $permissions
  }
  if ($script:Local.Contains('mcp') -and $Repo.Contains('hooks')) { $out['hooks'] = $Repo['hooks'] }
  # Gentle AI's hooks come from its installer on every install, with this machine's path to it.
  if ($out.Contains('hooks')) { $out['hooks'] = Remove-GentleAiHooks $out['hooks'] }
  return Compress-Tokens $out
}

# ------------------------------------------------------------------ mcp

# Secrets never enter the repository: env and headers values are stored as {{SECRET}}.
function Export-Mcp($Servers) {
  $out = [ordered]@{}
  foreach ($name in @($Servers.Keys)) {
    $server = Copy-Dict $Servers[$name]
    foreach ($field in 'env', 'headers') {
      if (-not $server.Contains($field) -or $server[$field] -isnot [System.Collections.IDictionary]) { continue }
      $masked = [ordered]@{}
      foreach ($key in @($server[$field].Keys)) { $masked[$key] = $Secret }
      $server[$field] = $masked
    }
    $out[$name] = $server
  }
  return Compress-Tokens $out
}

# The repository's server, with each {{SECRET}} filled from this machine, or $null when one is missing.
function Resolve-Mcp([string] $Name, $Repo, $Machine) {
  $server = Copy-Dict (Expand-Tokens $Repo)
  foreach ($field in 'env', 'headers') {
    if (-not $server.Contains($field)) { continue }
    $values = Copy-Dict $server[$field]
    foreach ($key in @($values.Keys)) {
      if ($values[$key] -ne $Secret) { continue }
      $known = $null
      if ($null -ne $Machine -and $Machine.Contains($field) -and $Machine[$field].Contains($key)) { $known = $Machine[$field][$key] }
      if ($null -eq $known) { Warn (T "MCP server '{0}' needs {1}: add it by hand with 'claude mcp add-json'" @($Name, "$field.$key")); return $null }
      Add-Secret ([string] $known)
      $values[$key] = $known
    }
    $server[$field] = $values
  }
  return $server
}

# A server with a command and no type is a stdio server; Claude Code writes the type in.
function Complete-McpType($Server) {
  $out = Copy-Dict $Server
  if (-not $out.Contains('type') -and $out.Contains('command')) { $out['type'] = 'stdio' }
  return $out
}

function Get-McpFile { if ($script:ProjectDir) { return Join-Path $script:ProjectDir '.mcp.json' } else { return $ClaudeJson } }

function Get-MachineMcp {
  $json = Read-Json (Get-McpFile)
  if ($json.Contains('mcpServers')) { return $json['mcpServers'] }
  return [ordered]@{}
}

# ------------------------------------------------------------------ models
# manifest/models.json holds model presets for the subagents. The repository's agent
# files carry the default preset; install writes this machine's preset (or its own
# per-agent choice, from setup) into the copies in ~/.claude/agents.

$ModelsPath = Join-Path $Root 'manifest/models.json'
$ValidModels = @('fable', 'opus', 'sonnet', 'haiku')
$ValidEfforts = @('', 'low', 'medium', 'high', 'xhigh', 'max')
$FrontmatterPattern = '\A---\r?\n([\s\S]*?)\r?\n---'

function Get-ModelsManifest { return Read-Json $ModelsPath }

function Get-DefaultModels {
  $manifest = Get-ModelsManifest
  return $manifest['presets'][$manifest['default']]['agents']
}

function Get-ModelPreset { return Get-Choice 'modelPreset' (Get-ModelsManifest)['default'] }

# The model and effort each subagent should run on this machine.
function Get-WantedModels {
  $manifest = Get-ModelsManifest
  $preset = Get-ModelPreset
  if ($preset -eq 'custom') {
    $models = Copy-Dict (Get-DefaultModels)
    $own = Get-Choice 'models' ([ordered]@{})
    foreach ($name in @($own.Keys)) { $models[$name] = $own[$name] }
    return $models
  }
  if (-not $manifest['presets'].Contains($preset)) {
    Warn (T "unknown model preset '{0}' in float.local.json; using '{1}'" @($preset, $manifest['default']))
    $preset = $manifest['default']
  }
  return $manifest['presets'][$preset]['agents']
}

function Get-AgentFrontmatter([string] $Text) {
  $match = [regex]::Match($Text, $FrontmatterPattern)
  if (-not $match.Success) { return $null }
  $out = @{ model = ''; effort = '' }
  foreach ($line in $match.Groups[1].Value -split '\r?\n') {
    if ($line -match '^(model|effort):\s*(\S*)\s*$') { $out[$Matches[1]] = $Matches[2] }
  }
  return $out
}

# $Text with model and effort set in its frontmatter (effort left out when empty).
function Format-AgentFrontmatter([string] $Text, [string] $Model, [string] $Effort) {
  $match = [regex]::Match($Text, $FrontmatterPattern)
  if (-not $match.Success) { return $Text }
  $lines = [System.Collections.Generic.List[string]]::new()
  foreach ($line in $match.Groups[1].Value -split '\r?\n') {
    if ($line -notmatch '^(model|effort):') { $lines.Add($line) }
  }
  $at = $lines.Count
  for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^tools:') { $at = $i; break } }
  $insert = @("model: $Model") + $(if ($Effort) { @("effort: $Effort") } else { @() })
  $lines.InsertRange($at, [string[]] $insert)
  return "---`n" + ($lines -join "`n") + "`n---" + $Text.Substring($match.Length)
}

function Get-Effort($Choice) { if ($Choice.Contains('effort')) { return [string] $Choice.effort } return '' }

function Test-ModelChoice([string] $Name, $Choice) {
  if ($ValidModels -notcontains $Choice.model) { Warn (T "models: '{0}' has unknown model '{1}'" @($Name, $Choice.model)); return $false }
  $effort = Get-Effort $Choice
  if ($ValidEfforts -notcontains $effort) { Warn (T "models: '{0}' has unknown effort '{1}'" @($Name, $effort)); return $false }
  if ($Choice.model -eq 'haiku' -and $effort) { Warn (T "models: '{0}' uses haiku, which takes no effort" @($Name)); return $false }
  return $true
}

function Read-Text([string] $Path) { return [IO.File]::ReadAllText($Path) }
function Write-Text([string] $Path, [string] $Text) {
  New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force | Out-Null
  [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}

# For CLAUDE.md and the agent files, the text this machine should have; $null for any other file
# (those are compared byte for byte).
function Get-WantedText([string] $Relative) {
  if ($Relative -eq 'CLAUDE.md') { return Get-WantedClaudeMd }
  if ($Relative -notmatch '^agents/(.+)\.md$') { return $null }
  $models = Get-WantedModels
  if (-not $models.Contains($Matches[1])) { return $null }
  $choice = $models[$Matches[1]]
  if (-not (Test-ModelChoice $Matches[1] $choice)) { return $null }
  return Format-AgentFrontmatter (Read-Text (Join-Path $RepoClaude $Relative)) $choice.model (Get-Effort $choice)
}

# Whether the machine's copy of $Relative matches what this machine should have.
function Test-FileMatches([string] $Relative) {
  $target = Join-Path $ClaudeDir $Relative
  if (-not (Test-Path -LiteralPath $target)) { return $false }
  $wanted = Get-WantedText $Relative
  if ($null -ne $wanted) { return (Read-Text $target) -ceq $wanted }
  return (Get-Hash (Join-Path $RepoClaude $Relative)) -eq (Get-Hash $target)
}

# The default preset -> the repository's agent files.
function Sync-Models {
  Section 'Models'
  $models = Get-DefaultModels
  foreach ($name in @($models.Keys)) {
    $choice = $models[$name]
    if (-not (Test-ModelChoice $name $choice)) { continue }
    # Gentle Shell's agents get their model when install copies them (Install-FromGentle).
    if ($GentleAgents -contains $name) { continue }
    $path = Join-Path $RepoClaude "agents/$name.md"
    if (-not (Test-Path -LiteralPath $path)) { Warn (T "models.json names '{0}', but claude/agents/{0}.md does not exist" @($name)); continue }
    $text = Read-Text $path
    $updated = Format-AgentFrontmatter $text $choice.model (Get-Effort $choice)
    if ($updated -ceq $text) { continue }
    Step (T 'set claude/agents/{0}.md to {1}' @($name, "$($choice.model) $(Get-Effort $choice)".Trim()))
    if (-not $DryRun) { Write-Text $path $updated }
  }
  $wanted = Get-WantedModels
  foreach ($name in @($wanted.Keys)) { Ok "$name $($wanted[$name].model) $(Get-Effort $wanted[$name])" }
}

# Models edited by hand in ~/.claude/agents become this machine's own choice in float.local.json.
function Export-Models {
  $wanted = Get-WantedModels
  $own = [ordered]@{}
  $changed = $false
  foreach ($name in @($wanted.Keys)) {
    $path = Join-Path $ClaudeDir "agents/$name.md"
    if (-not (Test-Path -LiteralPath $path)) { continue }
    $front = Get-AgentFrontmatter (Read-Text $path)
    if ($null -eq $front -or -not $front.model) { continue }
    $own[$name] = [ordered]@{ model = $front.model; effort = $front.effort }
    if ($front.model -ne $wanted[$name].model -or $front.effort -ne (Get-Effort $wanted[$name])) { $changed = $true }
  }
  if (-not $changed) { Ok 'subagent models match your choice'; return }
  $local = Copy-Dict $script:Local
  $local['modelPreset'] = 'custom'
  $local['models'] = $own
  Write-Json $LocalPath $local
  $script:Local = $local
  Ok 'subagent models edited on this machine saved as your own choice in float.local.json (repository defaults unchanged)'
}

# ------------------------------------------------------------------ install

function Install-Files([string] $Only = '') {
  Section 'Files'
  $all = Get-ManagedFiles $RepoClaude
  $repoFiles = @($all | Where-Object { $_.StartsWith($Only) })
  if ($repoFiles -contains 'CLAUDE.md' -and (Test-ClaudeMdBroken)) { Warn $BrokenSection }
  if ($repoFiles -contains 'CLAUDE.md') { Install-GentleRules }
  $recorded = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  foreach ($relative in $repoFiles) {
    if (Test-FileMatches $relative) { continue }
    $target = Join-Path $ClaudeDir $relative
    Step (T 'copy {0}' @($relative))
    if ($relative -eq 'CLAUDE.md' -and (Test-Path -LiteralPath $target) -and (Split-ClaudeMd (Read-Text $target)).Kind -eq 'old') {
      # The copy Backup keeps: an identical earlier one in this run's backups, or the one it is about to make.
      $copies = Get-BackupCopies (Get-BackupPath $target)
      $copy = if ($null -ne $copies.Last -and (Get-Hash $copies.Last) -eq (Get-Hash $target)) { $copies.Last } else { $copies.Next }
      Warn (T "CLAUDE.md was written whole by an older float-ai: install replaces it with float-ai's section. If you added rules to it, the backup at {0} keeps them; copy them below the section to keep them." @(Format-Home $copy))
    }
    if ($DryRun) { continue }
    Backup $target
    $wanted = Get-WantedText $relative
    if ($null -ne $wanted) { Write-Text $target $wanted }
    else {
      New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
      Copy-Item -LiteralPath (Join-Path $RepoClaude $relative) -Destination $target -Force
    }
    $parts = $relative.Split('/')
    if ($parts[0] -eq 'skills' -and $parts.Count -ge 3 -and $parts[1] -ne '_shared' -and $recorded.Add($parts[1])) { Add-InstalledRecord 'skills' $parts[1] }
  }
  $onMachine = Get-MachineFiles
  foreach ($relative in @($onMachine | Where-Object { $_.StartsWith($Only) })) {
    if ($repoFiles -contains $relative) { continue }
    if (-not $Prune) { Warn (T 'only on this machine: {0} (use -Prune to delete it)' @($relative)); continue }
    Step (T 'delete {0}' @($relative))
    if ($DryRun) { continue }
    Backup (Join-Path $ClaudeDir $relative)
    Remove-Item -LiteralPath (Join-Path $ClaudeDir $relative) -Force
  }
}

# The files CLAUDE.md sends Claude to (Get-GentleRuleFiles), written before the CLAUDE.md that
# names them. One it no longer names is said, and deleted with -Prune.
function Install-GentleRules {
  $files = Get-GentleRuleFiles
  foreach ($relative in @($files.Keys)) {
    $target = Join-Path $ClaudeDir $relative
    if ((Test-Path -LiteralPath $target -PathType Leaf) -and (Read-Text $target) -ceq $files[$relative]) { continue }
    Step (T 'copy {0}' @($relative))
    if ($DryRun) { continue }
    Backup $target
    Write-Text $target $files[$relative]
  }
  foreach ($relative in (Get-StaleRuleFiles $files)) {
    if (-not $Prune) { Warn (T 'only on this machine: {0} (use -Prune to delete it)' @($relative)); continue }
    Step (T 'delete {0}' @($relative))
    if ($DryRun) { continue }
    Backup (Join-Path $ClaudeDir $relative)
    Remove-Item -LiteralPath (Join-Path $ClaudeDir $relative) -Force
  }
  Show-GentleRulesMissing
}

# Only the subagents, after their models changed.
function Install-Agents {
  if (-not $DryRun) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)) }
  Install-Files 'agents/'
  Install-FromGentle -AgentsOnly
  Done 'Done. Restart Claude Code so it reads the new models.'
}

function Install-Settings {
  Section 'Settings'
  # Before the hooks that call it.
  Install-GentleAiCopy
  Install-GentleAiCommand
  foreach ($target in (Get-SettingsTargets)) {
    $path = Join-Path $ClaudeDir $target.File
    $machine = Read-Json $path
    $merged = Merge-Settings $machine $target
    $kept = @(Get-KeptSettings $merged $target)
    if ($target.Contains('Env')) {
      $merged = Set-GentleEnv $merged $target.Env
      if ($null -ne $target.Env -and (Test-Chosen 'components' 'workflow')) { foreach ($name in @($target.Env.Keys)) { if ($null -eq $target.Env[$name]) { Warn (T 'Gentle Shell has no {0} that Claude Code can use' @($GentleEnv[$name])) } } }
    }
    foreach ($id in $target.LeftOff) { Ok (T 'left off, as you have it in Claude Code: {0}' @($id)) }
    if ($kept.Count -gt 0) { Ok (T 'left as you have it in Claude Code: {0}' @($kept -join ', ')) }
    if (Same $machine $merged) { Ok $target.File; Save-SettingsRecord $target; continue }
    Step (T 'update {0}' @($target.File))
    if ($DryRun) { continue }
    Backup $path
    Write-Json $path $merged
    Save-SettingsRecord $target
  }
  Save-GentleAiHookPrograms
}

# The project's local files hold personal choices: make sure git ignores them, through the
# repository's own info/exclude (the project's .gitignore is never edited).
function Protect-LocalFiles {
  if (-not $script:ProjectDir -or -not (Test-Tool 'git')) { return }
  $inside = (& git -C $script:ProjectDir rev-parse --is-inside-work-tree 2>$null)
  if ($LASTEXITCODE -ne 0 -or "$inside".Trim() -ne 'true') { return }
  $exclude = (& git -C $script:ProjectDir rev-parse --git-path info/exclude 2>$null)
  if ($LASTEXITCODE -ne 0 -or -not $exclude) { return }
  $exclude = [IO.Path]::GetFullPath("$exclude".Trim(), $script:ProjectDir)
  # The project may be a subfolder of the repository: patterns in info/exclude start at its root.
  $prefix = "$(& git -C $script:ProjectDir rev-parse --show-prefix 2>$null)".Trim()
  $existing = if (Test-Path -LiteralPath $exclude) { [IO.File]::ReadAllText($exclude) } else { '' }
  $lines = @($existing -split "`r?`n")
  foreach ($relative in @('.claude/settings.local.json', '.claude/float.local.json')) {
    $pattern = "/$prefix$relative"
    # --no-index also answers for files git already tracks.
    & git -C $script:ProjectDir check-ignore -q --no-index $relative 2>$null
    if ($LASTEXITCODE -eq 0 -or $lines -contains $pattern) { continue }
    Step (T 'ignore {0} in .git/info/exclude' @("$prefix$relative"))
    if ($DryRun) { continue }
    New-Item -ItemType Directory -Path (Split-Path -Parent $exclude) -Force | Out-Null
    $newline = if ($existing -and -not $existing.EndsWith("`n")) { "`n" } else { '' }
    [IO.File]::AppendAllText($exclude, "$newline$pattern`n")
    $existing = [IO.File]::ReadAllText($exclude)
    $lines += $pattern
  }
}

function Install-Mcp {
  Section 'MCP servers'
  $repo = Get-WantedMcp
  $machine = Get-MachineMcp
  $file = Get-McpFile
  if (-not $DryRun) { Backup $file }
  $project = if ($script:ProjectDir) { Read-Json $file } else { $null }
  $added = [System.Collections.Generic.List[string]]::new()
  foreach ($name in @($repo.Keys)) {
    $current = if ($machine.Contains($name)) { $machine[$name] } else { $null }
    $wanted = Resolve-Mcp $name $repo[$name] $current
    if ($null -eq $wanted) { continue }
    if ($null -ne $current -and (Same (Complete-McpType $current) (Complete-McpType $wanted))) { Ok $name; continue }
    if ($null -ne $project) {
      # A project's servers are a plain file Claude Code asks about on first use.
      Step (T 'add {0} to .mcp.json' @($name))
      if (-not $project.Contains('mcpServers')) { $project['mcpServers'] = [ordered]@{} }
      $project['mcpServers'][$name] = $wanted
      $added.Add($name)
      continue
    }
    if ($null -ne $current) { Invoke-Claude @('mcp', 'remove', $name, '--scope', 'user') }
    Invoke-Claude @('mcp', 'add-json', $name, (ConvertTo-JsonText $wanted -Compress), '--scope', 'user')
    Add-InstalledRecord 'mcp' $name
  }
  if ($null -ne $project -and -not $DryRun -and -not (Same (Read-Json $file) $project)) { Write-Json $file $project }
  # A project's servers are recorded once .mcp.json holds them.
  foreach ($name in $added) { Add-InstalledRecord 'mcp' $name }
}

function Install-Clones {
  Section 'Local marketplaces'
  $base = Join-Path $GlobalClaudeDir 'local-marketplaces'
  $markets = (Get-WantedSettings)['extraKnownMarketplaces']
  $paths = @(foreach ($name in @($markets.Keys)) {
      $source = $markets[$name]['source']
      if ($source.Contains('path')) { [string] $source['path'] }
    })
  foreach ($clone in (Read-Json (Join-Path $Root 'manifest/clones.json'))['clones']) {
    $dir = Join-Path $base $clone.dir
    # Only the clones a selected plugin's marketplace lives in.
    if (-not ($paths | Where-Object { $_.StartsWith($dir, [StringComparison]::OrdinalIgnoreCase) })) { continue }
    if (-not (Test-Path -LiteralPath $dir)) {
      Step (T 'clone {0}' @($clone.repo))
      if (-not $DryRun) {
        $code = if ($script:Live -or $script:Events) { Invoke-LiveNative 'git' @('clone', '--depth', '1', $clone.repo, $dir) } else { git clone --depth 1 $clone.repo $dir | Out-Host; $LASTEXITCODE }
        if ($code -ne 0) { Warn (T 'could not clone {0}' @($clone.repo)); continue }
      }
    }
    if (-not $clone.Contains('marketplacePatch')) { Ok $clone.dir; continue }
    $file = Join-Path $dir '.claude-plugin/marketplace.json'
    $current = Read-Json $file
    $patched = Copy-Dict $current
    foreach ($key in @($clone.marketplacePatch.Keys)) { $patched[$key] = $clone.marketplacePatch[$key] }
    if (Same $current $patched) { Ok $clone.dir; continue }
    Step (T 'patch {0}' @("$($clone.dir)/.claude-plugin/marketplace.json"))
    if (-not $DryRun) { Write-Json $file $patched }
  }
}

function Install-Plugins {
  Section 'Marketplaces and plugins'
  $settings = Get-WantedSettings
  $known = Read-Json (Join-Path $PluginsDir 'known_marketplaces.json')
  # Project scope records the plugins in the project's settings, which install already wrote.
  # Local-folder marketplaces (and their plugins) are machine-specific: they go to settings.local.json.
  function Get-PluginScope([string] $Market) {
    if (-not $script:ProjectDir) { return @() }
    $entry = if ($settings.extraKnownMarketplaces.Contains($Market)) { $settings.extraKnownMarketplaces[$Market] } else { $null }
    return @('--scope', $(if (Test-DirectoryMarket $entry) { 'local' } else { 'project' }))
  }
  foreach ($name in @($settings.extraKnownMarketplaces.Keys)) {
    if ($known.Contains($name)) { continue }
    $scope = Get-PluginScope $name
    $source = $settings.extraKnownMarketplaces[$name].source
    $where = switch ($source.source) {
      'github' { $source.repo }
      'directory' { $source.path }
      'git' { $source.url }
      'url' { $source.url }
      default { $null }
    }
    if ($null -eq $where) { Warn (T "marketplace '{0}' has a source this script does not know: add it by hand" @($name)); continue }
    # sparsePaths: only those folders of a large repository are downloaded.
    $sparse = @(if ($source.Contains('sparsePaths')) { '--sparse'; $source['sparsePaths'] })
    Invoke-Claude (@('plugin', 'marketplace', 'add', $where) + $scope + $sparse)
  }
  foreach ($id in @($settings.enabledPlugins.Keys)) {
    if ((Test-PluginInstalled $id) -or -not $settings.enabledPlugins[$id]) { continue }
    Invoke-Claude (@('plugin', 'install', $id) + (Get-PluginScope $id.Split('@')[-1]))
    Add-InstalledRecord 'plugins' $id
  }
}

# Installed for every project, or for this project when the scope is one.
function Test-PluginInstalled([string] $Id) {
  $installed = Read-Json (Join-Path $PluginsDir 'installed_plugins.json')
  if (-not $installed.Contains('plugins') -or -not $installed['plugins'].Contains($Id)) { return $false }
  foreach ($entry in @($installed['plugins'][$Id])) {
    if ($entry -isnot [System.Collections.IDictionary]) { return $true }
    $scope = if ($entry.Contains('scope')) { $entry['scope'] } else { 'user' }
    if ($scope -eq 'user') { return $true }
    if ($script:ProjectDir -and $entry.Contains('projectPath') -and
      $entry['projectPath'].TrimEnd('\', '/') -eq $script:ProjectDir) { return $true }
  }
  return $false
}

# ------------------------------------------------------------------ export

function Export-All {
  if ($script:ProjectDir) { Warn 'export reads the global setup only: run it without -Project'; return }
  Section 'Files'
  $machineFiles = Get-ManagedFiles $ClaudeDir
  # Every file under claude/, excluded ones too, so a newly excluded path leaves the repo.
  $repoFiles = @(Get-ChildItem -LiteralPath $RepoClaude -Recurse -File -Force |
      ForEach-Object { [IO.Path]::GetRelativePath($RepoClaude, $_.FullName).Replace('\', '/') })
  if ($machineFiles -contains 'CLAUDE.md' -and (Test-ClaudeMdBroken)) { Warn $BrokenSection }
  foreach ($relative in $machineFiles) {
    $source = Join-Path $ClaudeDir $relative
    $target = Join-Path $RepoClaude $relative
    if ((Test-Path -LiteralPath $target) -and (Test-FileMatches $relative)) { continue }
    if ($relative -eq 'CLAUDE.md') {
      # Only float-ai's section goes back; the user's own text around it stays on this machine.
      $content = Get-SectionContent (Read-Text $source)
      if ($null -eq $content) { Warn "CLAUDE.md here has no float-ai section to take: the repository keeps its copy"; continue }
      # Gentle AI's rules come from its installer on every install: only float-ai's own go back.
      $content = Remove-GentleAiRules $content
      Step (T 'take {0}' @($relative))
      # The machine's response length is a personal choice: the repository keeps the default.
      Write-Text $target (Set-VerbosityBlock $content $Config.verbosity.default)
      continue
    }
    Step (T 'take {0}' @($relative))
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    Copy-Item -LiteralPath $source -Destination $target -Force
  }
  foreach ($relative in $repoFiles) {
    if ($machineFiles -contains $relative) { continue }
    # A file outside every claudeFiles entry is not float-ai's to manage: it stays.
    if (-not (Test-InClaudeFiles $relative)) { continue }
    # A file this machine did not select is not on it by choice: keep it in the repository.
    if (-not (Test-Excluded $relative) -and -not (Test-Selected $relative)) { continue }
    Step (T 'drop {0} (gone from this machine)' @($relative))
    Remove-Item -LiteralPath (Join-Path $RepoClaude $relative) -Force
  }
  Get-ChildItem -LiteralPath $RepoClaude -Recurse -Directory | Sort-Object { $_.FullName.Length } -Descending |
    Where-Object { -not (Get-ChildItem -LiteralPath $_.FullName -Force) } | Remove-Item -Force

  Section 'Models'
  Export-Models
  # Agent files taken from the machine carry its models; the repository keeps the default preset.
  Sync-Models

  Section 'Settings'
  [void] (Write-JsonIfChanged (Join-Path $Root 'manifest/settings.json') (Export-Settings (Read-Json (Join-Path $ClaudeDir 'settings.json')) (Expand-Tokens (Get-RepoSettings))))
  Ok 'manifest/settings.json'

  Section 'MCP servers'
  $servers = Export-Mcp (Get-MachineMcp)
  # Servers this machine did not select keep the repository's entry.
  $repoMcp = Get-RepoMcp
  foreach ($name in @($repoMcp.Keys)) { if (-not (Test-Chosen 'mcp' $name)) { $servers[$name] = $repoMcp[$name] } }
  [void] (Write-JsonIfChanged (Join-Path $Root 'manifest/mcp.json') ([ordered]@{ mcpServers = $servers }))
  Ok 'manifest/mcp.json'
  Done 'Review the change with git diff before you commit it.'
}

# ------------------------------------------------------------------ catalog skills

# $Base: the skills folder it goes to, the Claude Code folder's unless given.
function Get-SkillState($Skill, [string] $Base = (Join-Path $ClaudeDir 'skills')) {
  $dir = Join-Path $Base $Skill.name
  if (-not (Test-Path -LiteralPath $dir)) { return 'missing' }
  $marker = Read-SourceMarker $dir
  if ($marker.Count -eq 0) { return 'untracked' }
  if ($marker['repo'] -ne $Skill.repo -or $marker['path'] -ne $Skill.path -or $marker['ref'] -ne $Skill.ref) { return 'outdated' }
  return 'ok'
}

# A checkout of $Repo at $Ref, cached for this run.
$script:Checkouts = @{}
function Get-Checkout([string] $Repo, [string] $Ref) {
  $key = "$Repo@$Ref"
  if ($script:Checkouts.ContainsKey($key)) { return $script:Checkouts[$key] }
  $dir = Join-Path ([IO.Path]::GetTempPath()) "float-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
  # Under the live screen, git's lines go to its log instead of over the screen.
  $git = { param([string[]] $Arguments) if ($script:Live -or $script:Events) { Invoke-LiveNative 'git' $Arguments } else { git @Arguments | Out-Host; $LASTEXITCODE } }
  if ((& $git -Arguments @('init', '-q', $dir)) -ne 0) { Warn (T 'could not create {0}' @($dir)); return $null }
  if ((& $git -Arguments @('-C', $dir, 'fetch', '-q', '--depth', '1', $Repo, $Ref)) -ne 0) { Warn (T 'could not fetch {0} at {1}' @($Repo, $Ref)); return $null }
  if ((& $git -Arguments @('-C', $dir, '-c', 'advice.detachedHead=false', 'checkout', '-q', 'FETCH_HEAD')) -ne 0) { Warn (T 'could not check out {0} at {1}' @($Repo, $Ref)); return $null }
  $script:Checkouts[$key] = $dir
  return $dir
}

# The marker tells tools (and the inventory mod) where a skill came from and which
# float-ai checkout installed it, so they can run its update.
function Write-Marker([string] $Dir, $Skill) {
  Write-Json (Join-Path $Dir $SourceMarker) ([ordered]@{ repo = $Skill.repo; path = $Skill.path; ref = $Skill.ref; workspace = $Root.Replace('\', '/') })
}

# The newest commit on the default branch of $Repo, or $null when it cannot be reached.
$script:Latest = @{}
function Get-LatestRef([string] $Repo) {
  if ($script:Latest.ContainsKey($Repo)) { return $script:Latest[$Repo] }
  $out = @(git ls-remote $Repo HEAD 2>$null)
  $ref = if ($LASTEXITCODE -eq 0 -and $out.Count -gt 0) { ($out[0] -split '\s+')[0] } else { $null }
  $script:Latest[$Repo] = $ref
  return $ref
}

# Into the skills folder $Base, the Claude Code folder's unless given; only that one is
# recorded as installed (the install record describes the Claude Code folder).
function Install-Skill($Skill, [string] $Base = '') {
  $own = -not $Base
  if ($own) { $Base = Join-Path $ClaudeDir 'skills' }
  $target = Join-Path $Base $Skill.name
  if ($own) { Step (T 'install skill {0} from {1} at {2}' @($Skill.name, $Skill.repo, $Skill.ref.Substring(0, 7))) }
  else { Step (T 'install skill {0} from {1} at {2} into {3}' @($Skill.name, $Skill.repo, $Skill.ref.Substring(0, 7), (Format-Home $Base))) }
  if ($DryRun) { return }
  $checkout = Get-Checkout $Skill.repo $Skill.ref
  if ($null -eq $checkout) { return }
  $source = if ($Skill.path) { Join-Path $checkout $Skill.path } else { $checkout }
  if (-not (Test-Path -LiteralPath (Join-Path $source 'SKILL.md'))) { Warn (T 'no SKILL.md at {0} in {1}' @($Skill.path, $Skill.repo)); return }
  if (Test-Path -LiteralPath $target) {
    # A copy already in the backups (an earlier replacement, or a run in the same second) keeps its place.
    $backup = (Get-BackupCopies (Get-BackupPath $target) -Folder).Next
    New-Item -ItemType Directory -Path (Split-Path -Parent $backup) -Force | Out-Null
    Move-Item -LiteralPath $target -Destination $backup -Force
  }
  New-Item -ItemType Directory -Path $target -Force | Out-Null
  Get-ChildItem -LiteralPath $source -Force | Where-Object { $_.Name -ne '.git' } |
    Copy-Item -Destination $target -Recurse -Force
  Write-Marker $target $Skill
  if ($own) { Add-InstalledRecord 'skills' $Skill.name }
}

function Install-Skills {
  Section 'Skills from their repositories'
  foreach ($entry in $Catalog) {
    $skill = Resolve-Skill $entry
    if (-not (Test-SkillWanted $skill)) { continue }
    if ((Get-SkillState $skill) -eq 'ok') {
      $dir = Join-Path $ClaudeDir "skills/$($skill.name)"
      $marker = Read-SourceMarker $dir
      if ($marker['workspace'] -ne $Root.Replace('\', '/') -and -not $DryRun) { Write-Marker $dir $skill }
      Ok $skill.name
      continue
    }
    Install-Skill $skill
  }
}

# ------------------------------------------------------------------ Gentle Shell
# Gentle Shell's own version of some skills and of the workflow and Judgment Day agents
# (manifest/gentle.json) comes from its gentle-pi package (Get-GentlePackage) into the Claude
# Code folder, so Claude Code runs the same ones; the catalog skills and the MCP servers go to
# Gentle Shell's agent folder (FLOAT_GENTLE_DIR) too, when it is given.

function Test-GentlePackage { return [bool] (Get-GentlePackage) -and (Test-Path -LiteralPath (Join-Path (Get-GentlePackage) 'package.json')) }

# Gentle AI ships its own Claude Code edition: the rules of CLAUDE.md, skills, agents and
# hooks, its receipt-driven review among them. Install runs its installer, gentle-ai, into a
# staging folder with a HOME of its own, never into the Claude Code folder, and takes from
# there Gentle AI's part of CLAUDE.md, the installer's skills and agents, and its hooks but
# the telemetry ones; float-ai's own rules and files go on top. The run sends no telemetry
# (DO_NOT_TRACK) and does not update itself. Only for the whole machine, not a project.

# The gentle-ai installer: FLOAT_GENTLE_AI, else the newest one in the gentle-pi package
# (.gentle-ai/v<version>/), else a gentle-ai on PATH; $null when there is none.
function Find-GentleAi {
  if ($env:FLOAT_GENTLE_AI) { return $(if (Test-Path -LiteralPath $env:FLOAT_GENTLE_AI -PathType Leaf) { $env:FLOAT_GENTLE_AI }) }
  if (Test-GentlePackage) {
    $base = Join-Path (Get-GentlePackage) '.gentle-ai'
    $name = if ($IsWindows) { 'gentle-ai.exe' } else { 'gentle-ai' }
    $found = @(if (Test-Path -LiteralPath $base -PathType Container) {
        Get-ChildItem -LiteralPath $base -Directory | ForEach-Object {
          $number = [regex]::Match($_.Name, '^v(\d+(?:\.\d+){1,3})$').Groups[1].Value
          $path = Join-Path $_.FullName $name
          if ($number -and (Test-Path -LiteralPath $path -PathType Leaf)) { [pscustomobject]@{ Version = [version] $number; Path = $path } }
        } | Sort-Object Version -Descending
      })
    if ($found.Count -gt 0) { return $found[0].Path }
  }
  $onPath = Get-Command 'gentle-ai' -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($onPath) { return $onPath.Source }
  return $null
}

# One line on how to get Gentle Shell, said when neither its package nor Gentle AI's installer
# is found (Test-GentleNone).
$GentleHint = "Gentle Shell (npm package gentle-pi) was not found, so Gentle AI's review, Judgment Day and agents are not installed: get it with npm install -g gentle-pi"
function Test-GentleNone { return -not (Get-GentlePackage) -and -not (Find-GentleAi) }

# The persona Gentle AI's installer gets for this machine's.
function Get-GentleAiPersona { return $(if ((Get-Persona) -eq 'gentleman') { 'gentleman' } else { 'neutral' }) }

# How long the installer may run before it is stopped: FLOAT_GENTLE_AI_TIMEOUT seconds, else 120.
$GentleAiTimeout = if ("$env:FLOAT_GENTLE_AI_TIMEOUT" -match '^\d{1,6}$' -and [int] $env:FLOAT_GENTLE_AI_TIMEOUT -gt 0) { [int] $env:FLOAT_GENTLE_AI_TIMEOUT } else { 120 }

# The Claude Code folder Gentle AI's installer wrote in its staging folder; $null when it is not
# wanted here, not found, failed, did not finish in time, or its staging folder or output
# could not be used (Warning says why). A run stands for what decided it (the scope, the
# workflow choice, the installer and the persona): when one of those changes, as after the
# menu's setup, the old staging folder goes and the installer runs again.
$script:GentleAiRun = $null
function Get-GentleAiOutput {
  $wanted = -not $script:ProjectDir -and (Test-Chosen 'components' 'workflow')
  $bin = if ($wanted) { Find-GentleAi } else { $null }
  $persona = Get-GentleAiPersona
  $key = "$wanted|$($script:ProjectDir)|$bin|$persona"
  if ($null -ne $script:GentleAiRun -and $script:GentleAiRun.Key -ceq $key) { return $script:GentleAiRun.Dir }
  Remove-GentleAiStage
  $script:GentleAiRun = [pscustomobject]@{ Key = $key; Dir = $null; Stage = $null; Hooks = [ordered]@{}; Warning = $null; Bin = $null }
  if (-not $wanted) { return $null }
  if (-not $bin) {
    $script:GentleAiRun.Warning = if (-not (Get-GentlePackage)) { T $GentleHint }
      else { T "Gentle AI's installer (gentle-ai) was not found in Gentle Shell's package or on PATH: CLAUDE.md gets only float-ai's rules, and Gentle AI's review, skills and agents are not installed" }
    return $null
  }
  $bin = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($bin)
  try {
    # A new folder for each run, under a name no one can guess before it is made.
    $stage = Join-Path ([IO.Path]::GetTempPath()) "float-gentle-ai-$(New-Guid)"
    $script:GentleAiRun.Stage = $stage
    New-Item -ItemType Directory -Path $stage | Out-Null
    $vars = [ordered]@{
      HOME = $stage
      USERPROFILE = $stage
      CLAUDE_CONFIG_DIR = Join-Path $stage '.claude'
      GENTLE_AI_HOME = Join-Path $stage 'state'
      GENTLE_AI_PI_CONFIG_DIR = Join-Path $stage 'pi'
      GENTLE_PI_CONFIG_HOME = Join-Path $stage 'pi'
      DO_NOT_TRACK = '1'
      GENTLE_AI_NO_SELF_UPDATE = '1'
    }
    $components = if ($GentleInstaller.Contains('components')) { [string] $GentleInstaller['components'] } else { 'persona,skills' }
    $arguments = @('install', '--agent', 'claude-code', '--components', $components, '--persona', $persona)
    $result = Invoke-GentleAi $bin $arguments $vars
    if ($result.TimedOut) {
      $script:GentleAiRun.Warning = T "Gentle AI's installer {0} did not finish in {1} s and was stopped: CLAUDE.md gets only float-ai's rules, and Gentle AI's review, skills and agents are not installed" @((Format-Home $bin), $GentleAiTimeout)
      return $null
    }
    $dir = Join-Path $stage '.claude'
    if ($result.Code -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $dir 'CLAUDE.md') -PathType Leaf)) {
      $last = @($result.Output | Where-Object { $_.Trim() -ne '' } | Select-Object -Last 1)
      $script:GentleAiRun.Warning = T "Gentle AI's installer {0} failed (exit {1}: {2}): CLAUDE.md gets only float-ai's rules, and Gentle AI's review, skills and agents are not installed" @((Format-Home $bin), $result.Code, "$last".Trim())
      return $null
    }
    $script:GentleAiRun.Hooks = Read-GentleAiHooks $dir (Get-GentleAiHookTarget $bin)
    $script:GentleAiRun.Bin = $bin
    $script:GentleAiRun.Dir = $dir
    return $dir
  }
  catch {
    $script:GentleAiRun.Hooks = [ordered]@{}
    $script:GentleAiRun.Warning = T "Gentle AI's installer {0} could not be used ({1}): CLAUDE.md gets only float-ai's rules, and Gentle AI's review, skills and agents are not installed" @((Format-Home $bin), $_.Exception.Message)
    return $null
  }
}

# Runs Gentle AI's installer $Bin with $Arguments and the variables $Vars on top of this
# process's, its input empty, for at most $GentleAiTimeout seconds (then it is stopped, with
# the programs it started). Code, Output (its lines) and TimedOut. A .ps1 runs under this
# PowerShell. A program that cannot start gives Code -1 and the reason as Output.
function Invoke-GentleAi([string] $Bin, [string[]] $Arguments, $Vars) {
  $info = [Diagnostics.ProcessStartInfo]::new()
  if ($Bin -match '\.ps1$') {
    $info.FileName = [Environment]::ProcessPath
    foreach ($argument in @('-NoProfile', '-NonInteractive', '-File', $Bin)) { $info.ArgumentList.Add($argument) }
  } else { $info.FileName = $Bin }
  foreach ($argument in $Arguments) { $info.ArgumentList.Add($argument) }
  foreach ($key in @($Vars.Keys)) { $info.Environment[$key] = [string] $Vars[$key] }
  $info.UseShellExecute = $false
  $info.CreateNoWindow = $true
  $info.RedirectStandardInput = $true
  $info.RedirectStandardOutput = $true
  $info.RedirectStandardError = $true
  $info.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
  $info.StandardErrorEncoding = [Text.UTF8Encoding]::new($false)
  try { $process = [Diagnostics.Process]::Start($info) }
  catch { return [pscustomobject]@{ Code = -1; Output = @($_.Exception.Message); TimedOut = $false } }
  try {
    $process.StandardInput.Close()
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($GentleAiTimeout * 1000)) {
      try { $process.Kill($true) } catch { }
      return [pscustomobject]@{ Code = -1; Output = @(); TimedOut = $true }
    }
    $process.WaitForExit()
    $text = $stdout.GetAwaiter().GetResult() + "`n" + $stderr.GetAwaiter().GetResult()
    return [pscustomobject]@{ Code = $process.ExitCode; Output = @($text -split '\r?\n'); TimedOut = $false }
  }
  finally { $process.Dispose() }
}

# Removes the staging folder of the last run, if any.
function Remove-GentleAiStage {
  if ($null -ne $script:GentleAiRun -and $script:GentleAiRun.Stage) { Remove-Item -LiteralPath $script:GentleAiRun.Stage -Recurse -Force -ErrorAction SilentlyContinue }
}

# Says why Gentle AI's part was left out, once a run tried its installer.
function Show-GentleAiWarning {
  [void] (Get-GentleAiOutput)
  if ($script:GentleAiRun.Warning) { Warn $script:GentleAiRun.Warning }
}

# Without the package: the one line on how to get Gentle Shell when Gentle AI's installer is
# not found either (it says what Gentle AI's warning would), else that warning.
function Show-GentleMissing {
  if (Test-GentleNone) { Warn (T $GentleHint); return }
  Show-GentleAiWarning
}

# Whether the installer's run has something to say (Show-GentleAiWarning).
function Test-GentleAiWarning {
  [void] (Get-GentleAiOutput)
  return [bool] $script:GentleAiRun.Warning
}

# Where Gentle AI's long rules go, relative to the Claude Code folder: not rules/, which Claude
# Code loads whole in every session.
$GentleRulesDir = 'float-ai/rules'

# Gentle AI's rules, as its installer wrote CLAUDE.md (line endings LF), split so a session loads
# only what it always needs; $null without them. Text is CLAUDE.md's part: every section but the
# ones manifest/gentle.json lists (installer.onDemand), then a table that says when to read each
# file, marked as Gentle AI's parts are so export leaves it out (Remove-GentleAiRules). Files holds those files (relative path -> text), and Missing the listed headings Gentle AI
# no longer writes. A section runs from its heading to the next one, of any level; a line that
# opens or closes one of Gentle AI's marked parts always stays in CLAUDE.md.
function Get-GentleAiRules {
  $dir = Get-GentleAiOutput
  if (-not $dir) { return $null }
  $text = ((Read-Text (Join-Path $dir 'CLAUDE.md')) -replace "\r\n", "`n").Trim()
  $owner = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::Ordinal)
  $parts = @(for ($i = 0; $i -lt $GentleOnDemand.Count; $i++) {
      foreach ($heading in $GentleOnDemand[$i]['sections']) { $owner[$heading] = $i }
      , [System.Collections.Generic.List[string]]::new()
    })
  $kept = [System.Collections.Generic.List[string]]::new()
  $found = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  $into = $kept
  $fence = $null
  foreach ($line in $text.Split("`n")) {
    if ($line -match '^\s*(`{3,}|~{3,})') {
      if ($null -eq $fence) { $fence = $Matches[1] }
      elseif ($line.Trim().StartsWith($fence)) { $fence = $null }
    }
    elseif ($null -eq $fence -and $line -match '^#{1,6} ') {
      $heading = $line.TrimEnd()
      $into = $kept
      if ($owner.ContainsKey($heading)) { [void] $found.Add($heading); $into = $parts[$owner[$heading]] }
    }
    elseif ($null -eq $fence -and $line -match '^<!-- /?gentle-ai:[\w-]+ -->\s*$') { $into = $kept }
    $into.Add($line)
  }
  $files = [ordered]@{}
  $rows = [System.Collections.Generic.List[string]]::new()
  for ($i = 0; $i -lt $parts.Count; $i++) {
    if ($parts[$i].Count -eq 0) { continue }
    $relative = "$GentleRulesDir/$($GentleOnDemand[$i]['file'])"
    $files[$relative] = "<!-- float-ai writes this file on install, from Gentle AI's CLAUDE.md. -->`n`n" + ($parts[$i] -join "`n").Trim() + "`n"
    $path = [IO.Path]::GetFullPath((Join-Path $ClaudeDir $relative)).Replace('\', '/')
    $rows.Add("| $($GentleOnDemand[$i]['when']) | ``$path`` |")
  }
  $body = [regex]::Replace(($kept -join "`n"), '\n{3,}', "`n`n").Trim()
  if ($rows.Count -gt 0) {
    $body += "`n`n<!-- gentle-ai:rules-in-files -->`n## Gentle AI's rules kept in files (MANDATORY)`n`nThese files hold the rest of the rules above, as binding as the ones here. A section named above that is not in this file is in one of them. When a row applies, read its file whole with the Read tool before going on, once per session and again after the conversation is compacted; never work from memory of it.`n`n| When | Read |`n| --- | --- |`n" + ($rows -join "`n") + "`n<!-- /gentle-ai:rules-in-files -->"
  }
  $missing = @($GentleOnDemand | ForEach-Object { $_['sections'] } | Where-Object { -not $found.Contains($_) })
  return [pscustomobject]@{ Text = $body; Files = $files; Missing = $missing }
}

# Gentle AI's part of CLAUDE.md, or $null.
function Get-GentleAiClaudeMd {
  $rules = Get-GentleAiRules
  return $(if ($rules) { $rules.Text })
}

# The files CLAUDE.md sends Claude to, as this machine should have them (relative path -> text):
# only with float-ai's CLAUDE.md, and none while Gentle AI's rules cannot be read.
function Get-GentleRuleFiles {
  if (-not (Test-Selected 'CLAUDE.md')) { return [ordered]@{} }
  $rules = Get-GentleAiRules
  return $(if ($rules) { $rules.Files } else { [ordered]@{} })
}

# The permission that lets Claude read those files, which are outside any project, without asking.
# This machine's, so it is added on install and left out of what export takes. Claude Code reads
# ~/ as the home folder and // as the root of the disk, with C:\ written //c/.
function Get-GentleRulesPermission {
  $dir = [IO.Path]::GetFullPath((Join-Path $ClaudeDir $GentleRulesDir)).Replace('\', '/')
  $base = [IO.Path]::GetFullPath($HomeDir).Replace('\', '/').TrimEnd('/')
  $comparison = if ($IsLinux) { [StringComparison]::Ordinal } else { [StringComparison]::OrdinalIgnoreCase }
  if ($dir.StartsWith("$base/", $comparison)) { return "Read(~$($dir.Substring($base.Length))/**)" }
  $dir = [regex]::Replace($dir, '^([A-Za-z]):', { param($m) '/' + $m.Groups[1].Value.ToLowerInvariant() })
  return "Read(/$dir/**)"
}

# The files in that folder on this machine that no rule names any more: install -Prune
# deletes them. None while Gentle AI's rules cannot be read: CLAUDE.md may still name them.
function Get-StaleRuleFiles($Files) {
  $dir = Join-Path $ClaudeDir $GentleRulesDir
  if ($Files.Count -eq 0 -or -not (Test-Path -LiteralPath $dir -PathType Container)) { return @() }
  return @(Get-ChildItem -LiteralPath $dir -File -Force | ForEach-Object { "$GentleRulesDir/$($_.Name)" } | Where-Object { @($Files.Keys) -notcontains $_ })
}

# Names the sections Gentle AI renamed or dropped: they load in every session again, or are gone.
function Show-GentleRulesMissing {
  if (-not (Test-Selected 'CLAUDE.md')) { return }
  $rules = Get-GentleAiRules
  if ($rules -and $rules.Missing.Count -gt 0) {
    Warn (T "Gentle AI's rules no longer have these sections, which float-ai keeps out of CLAUDE.md: {0}. If they were renamed, they load in every session until float-ai is updated" @(($rules.Missing | ForEach-Object { $_ -replace '^#+ ', '' }) -join ', '))
  }
}

# The hooks Gentle AI's installer wrote (event -> groups), without its telemetry ones; read
# when it ran (Read-GentleAiHooks).
function Get-GentleAiHooks {
  if (-not (Get-GentleAiOutput)) { return [ordered]@{} }
  return $script:GentleAiRun.Hooks
}

# Where install keeps a copy of the gentle-ai that ran $Bin, for Gentle AI's hooks to call:
# <Claude Code folder>/float-ai/bin/gentle-ai, with $Bin's extension, lowercased, when it is only
# letters and digits (.exe, .cmd, .ps1 and so on; Windows runs a program by it), else none (a
# release name such as gentle-ai_1.2.3_linux_amd64). Gentle Shell replaces its
# package's .gentle-ai/v<version>/ folder when it updates, and hooks that named the program
# there would fail until the next install.
function Get-GentleAiCopyPath([string] $Bin) {
  $extension = [IO.Path]::GetExtension($Bin)
  $name = 'gentle-ai' + $(if ($extension -match '^\.[A-Za-z0-9]+$') { $extension.ToLowerInvariant() } else { '' })
  return [IO.Path]::GetFullPath((Join-Path $ClaudeDir 'float-ai' 'bin' $name))
}

# Whether $Bin is a gentle-ai the user installed, found on the PATH (Find-GentleAi's last
# resort). It is called where it is, never copied: it may be a package manager's launcher,
# which finds the real program through the files beside it.
function Test-GentleAiOnPath([string] $Bin) {
  if ($env:FLOAT_GENTLE_AI) { return $false }
  $onPath = Get-Command 'gentle-ai' -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $onPath) { return $false }
  $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
  return [string]::Equals([IO.Path]::GetFullPath($onPath.Source), [IO.Path]::GetFullPath($Bin), $comparison)
}

# The program Gentle AI's hooks call for the installer $Bin: install's copy (Get-GentleAiCopyPath),
# or $Bin itself while there is no copy and the last install recorded that its hooks call $Bin
# (it could not write the copy; Get-GentleAiRecordedPrograms). A copy that went missing after
# install wrote it stays the target: doctor names it, and the next install writes it again.
function Get-GentleAiHookTarget([string] $Bin) {
  if (Test-GentleAiOnPath $Bin) { return $Bin }
  $copy = Get-GentleAiCopyPath $Bin
  if (Test-Path -LiteralPath $copy -PathType Leaf) { return $copy }
  $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
  try { $full = [IO.Path]::GetFullPath($Bin) } catch { return $copy }
  foreach ($program in @(Get-GentleAiRecordedPrograms)) {
    try { if ([string]::Equals([IO.Path]::GetFullPath($program), $full, $comparison)) { return $Bin } } catch { }
  }
  return $copy
}

# Copies the program $Bin to $Copy whole: to a temporary file beside it, then renamed over it,
# so nobody runs half a copy. Executable on Linux and macOS. Throws when it cannot be written.
function Copy-Program([string] $Bin, [string] $Copy) {
  $temp = $null
  try {
    New-Item -ItemType Directory -Path (Split-Path -Parent $copy) -Force | Out-Null
    $temp = Join-Path (Split-Path -Parent $copy) ('.gentle-ai-' + [guid]::NewGuid().ToString('N') + '.tmp')
    Copy-Item -LiteralPath $bin -Destination $temp
    if ($IsWindows) {
      # Read-only (copied from the installer, or set by hand) would block this and every later update.
      [IO.File]::SetAttributes($temp, [IO.File]::GetAttributes($temp) -band -bnot [IO.FileAttributes]::ReadOnly)
      if (Test-Path -LiteralPath $copy -PathType Leaf) { [IO.File]::SetAttributes($copy, [IO.File]::GetAttributes($copy) -band -bnot [IO.FileAttributes]::ReadOnly) }
    }
    if (-not $IsWindows) { [IO.File]::SetUnixFileMode($temp, [IO.File]::GetUnixFileMode($bin) -bor [IO.UnixFileMode] 'UserRead, UserWrite, UserExecute') }
    [IO.File]::Move($temp, $copy, $true)
  }
  finally {
    if ($temp -and (Test-Path -LiteralPath $temp)) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
  }
}

function Test-SameProgram([string] $A, [string] $B) {
  return (Test-Path -LiteralPath $A -PathType Leaf) -and (Get-Item -LiteralPath $A).Length -eq (Get-Item -LiteralPath $B).Length -and (Get-Hash $A) -eq (Get-Hash $B)
}

# The gentle-ai command, next to float-ai's (Get-LinkTarget): Gentle AI's rules and /rdd call it
# by name, so without it on the PATH its review never starts. A gentle-ai of the user's own,
# elsewhere on the PATH or in that folder, is left alone: install writes over only the very
# file it wrote, whose SHA-256 it recorded (installed.gentleAiCommand), and names any other.
function Install-GentleAiCommand {
  if ($script:ProjectDir -or -not (Get-GentleAiOutput)) { return }
  $bin = $script:GentleAiRun.Bin
  if (Test-GentleAiOnPath $bin) { return }
  $file = Join-Path (Get-LinkTarget).Bin (Split-Path -Leaf (Get-GentleAiCopyPath $bin))
  if (Test-SameProgram $file $bin) { return }
  if (Test-Path -LiteralPath $file -PathType Leaf) {
    if (@(Get-InstalledRecord 'gentleAiCommand') -notcontains (Get-Hash $file)) {
      Note (T '{0} is not the one float-ai wrote, so it stays as it is: delete it and install again to have float-ai keep it up to date' @(Format-Home $file))
      return
    }
  }
  elseif (Get-Command 'gentle-ai' -CommandType Application, ExternalScript -ErrorAction SilentlyContinue) { return }
  Step (T 'add the gentle-ai command: {0}' @(Format-Home $file))
  if ($DryRun) { return }
  try {
    Copy-Program $bin $file
    Write-InstalledRecord 'gentleAiCommand' @(Get-Hash $file)
  }
  catch { Warn (T 'could not write the gentle-ai command {0}: {1}' @((Format-Home $file), $_.Exception.Message)) }
}

# Install's copy of the gentle-ai that ran (Get-GentleAiCopyPath), written only when its size
# or SHA-256 differ from the installer's, executable on Linux and macOS, and written whole: to a
# temporary file beside it, then renamed over it, so a hook never runs half a copy. A copy that
# cannot be written (Windows keeps a running program locked) is named: the hooks keep an older
# copy, or, with none there, call the installer itself until a later install writes one. The
# hooks name the copy whenever it is there or written, and on -DryRun, as a real install would.
function Install-GentleAiCopy {
  if (-not (Get-GentleAiOutput)) { return }
  $bin = $script:GentleAiRun.Bin
  if (Test-GentleAiOnPath $bin) { $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $bin; return }
  $copy = Get-GentleAiCopyPath $bin
  if (Test-SameProgram $copy $bin) {
    $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $copy
    return
  }
  Step (T 'copy {0} to {1}' @((Format-Home $bin), (Format-Home $copy)))
  if ($DryRun) { $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $copy; return }
  try {
    Copy-Program $bin $copy
    $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $copy
  }
  catch {
    if (Test-Path -LiteralPath $copy -PathType Leaf) {
      $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $copy
      Warn (T 'could not copy {0} to {1} ({2}): Gentle AI''s hooks keep the copy that is there' @((Format-Home $bin), (Format-Home $copy), $_.Exception.Message))
      return
    }
    # No copy to call: the hooks name the installer that ran.
    $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $bin
    Warn (T 'could not copy {0} to {1} ({2}): Gentle AI''s hooks run {0} until a copy can be written' @((Format-Home $bin), (Format-Home $copy), $_.Exception.Message))
  }
}

# The hooks in the settings.json Gentle AI's installer wrote in $Dir, without its telemetry
# ones, each that runs gentle-ai calling $Bin (install's copy of the installer that ran,
# Get-GentleAiCopyPath, or the installer itself when that copy cannot be written) by its quoted
# full path: a Claude Code session may not have gentle-ai on its PATH. Throws when the file is not what Claude Code
# reads (Get-GentleAiOutput says so).
function Read-GentleAiHooks([string] $Dir, [string] $Bin) {
  $out = [ordered]@{}
  $path = Join-Path $Dir 'settings.json'
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $out }
  try { $settings = Read-Json $path } catch { throw "settings.json is not valid JSON: $($_.Exception.Message)" }
  if ($settings -isnot [System.Collections.IDictionary] -or -not $settings.Contains('hooks')) { return $out }
  if ($settings['hooks'] -isnot [System.Collections.IDictionary]) { throw 'settings.json: hooks is not an object' }
  $quoted = '"' + $Bin + '"'
  foreach ($event in @($settings['hooks'].Keys)) {
    $groups = [System.Collections.Generic.List[object]]::new()
    foreach ($group in @($settings['hooks'][$event])) {
      if ($group -isnot [System.Collections.IDictionary]) { throw "settings.json: a $event hook group is not an object" }
      # A group without hooks runs nothing: it is left out.
      $kept = @(foreach ($hook in @(@($group['hooks']) | Where-Object { $null -ne $_ })) {
          if ($hook -isnot [System.Collections.IDictionary]) { throw "settings.json: a $event hook is not an object" }
          $command = [string] $hook['command']
          if ($command -match '\bgentle-ai(\.exe)?"?\s+telemetry\b') { continue }
          $copy = Copy-Dict $hook
          if ($hook.Contains('command')) { $copy['command'] = [regex]::Replace($command, '^\s*(?:"[^"]*gentle-ai(?:\.exe)?"|[^\s"]*gentle-ai(?:\.exe)?)(?=\s|$)', { param($m) $quoted }) }
          $copy
        })
      if ($kept.Count -eq 0) { continue }
      $copy = Copy-Dict $group
      $copy['hooks'] = $kept
      $groups.Add($copy)
    }
    if ($groups.Count -gt 0) { $out[$event] = $groups.ToArray() }
  }
  return $out
}

# A hook command that runs Gentle AI's program: by a quoted path ending in gentle-ai, with or
# without an extension, in any case (install's copy, Get-GentleAiCopyPath, among them), or as a
# bare gentle-ai.
$GentleAiCommand = '^\s*(?:"(?<path>(?:[^"]*[\\/])?(?i:gentle-ai)(?:\.[A-Za-z0-9]+)?)"|gentle-ai(?:\.exe)?)(?=\s|$)'

# The full path of the program a hook command runs when it is one of Gentle AI's that name this
# machine's path to it: a quoted full path ending in gentle-ai ($GentleAiCommand), or, whatever
# its name (the hooks call the installer while install's copy cannot be written), the quoted
# path of a program the last install recorded (Get-GentleAiRecordedPrograms) or of the installer
# Find-GentleAi names now. $null for any other command, a bare gentle-ai among them (the user's own).
function Get-GentleAiHookProgram([string] $Command) {
  $match = [regex]::Match($Command, $GentleAiCommand)
  if ($match.Success -and $match.Groups['path'].Success -and [IO.Path]::IsPathRooted($match.Groups['path'].Value)) { return $match.Groups['path'].Value }
  $quoted = [regex]::Match($Command, '^\s*"(?<path>[^"]+)"(?=\s|$)')
  if (-not $quoted.Success -or -not [IO.Path]::IsPathRooted($quoted.Groups['path'].Value)) { return $null }
  try { $path = [IO.Path]::GetFullPath($quoted.Groups['path'].Value) } catch { return $null }
  $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
  foreach ($program in @(Get-GentleAiRecordedPrograms)) {
    try { $recorded = [IO.Path]::GetFullPath($program) } catch { continue }
    if ([IO.Path]::IsPathRooted($program) -and [string]::Equals($path, $recorded, $comparison)) { return $quoted.Groups['path'].Value }
  }
  $bin = Find-GentleAi
  if (-not $bin) { return $null }
  try { $bin = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($bin)) }
  catch { return $null }
  if ([string]::Equals($path, $bin, $comparison)) { return $quoted.Groups['path'].Value }
  return $null
}

# The full paths of the programs Gentle AI's hooks call, as the last whole-machine install
# recorded them in this machine's float.local.json (installed.gentleAiPrograms; Save-GentleAiHookPrograms):
# export and doctor know those hooks by them, also when Find-GentleAi names another installer or none.
function Get-GentleAiRecordedPrograms {
  $local = if ($LocalPath -eq $GlobalLocalPath) { $script:Local } else { Read-Local $GlobalLocalPath }
  if (-not $local.Contains('installed') -or $local['installed'] -isnot [System.Collections.IDictionary] -or -not $local['installed'].Contains('gentleAiPrograms')) { return @() }
  return @($local['installed']['gentleAiPrograms'] | Where-Object { $_ -is [string] })
}

# Install's record of the programs Gentle AI's hooks it wrote call (install's copy, or the
# installer itself while no copy can be written), replaced each whole-machine install: one whose
# Gentle AI run gave no hooks clears it.
function Save-GentleAiHookPrograms {
  if ($DryRun -or $script:ProjectDir) { return }
  $programs = @(Get-GentleAiHookPrograms (Get-GentleAiHooks))
  if ($programs.Count -eq 0 -and -not (Test-InstalledRecord 'gentleAiPrograms')) { return }
  Write-InstalledRecord 'gentleAiPrograms' $programs
}

# The hook commands of a settings value's hooks (event -> groups -> hooks), whatever their shape.
function Get-HookCommands($Hooks) {
  if ($Hooks -isnot [System.Collections.IDictionary]) { return @() }
  return @(foreach ($event in @($Hooks.Keys)) {
      foreach ($group in @($Hooks[$event])) {
        if ($group -isnot [System.Collections.IDictionary]) { continue }
        foreach ($hook in @($group['hooks'])) { if ($hook -is [System.Collections.IDictionary] -and $hook.Contains('command')) { [string] $hook['command'] } }
      }
    })
}

# The full paths of the programs Gentle AI's hooks in $Hooks run, each once.
function Get-GentleAiHookPrograms($Hooks) {
  $out = [System.Collections.Generic.List[string]]::new()
  foreach ($command in (Get-HookCommands $Hooks)) {
    $path = Get-GentleAiHookProgram $command
    if ($path -and -not $out.Contains($path)) { $out.Add($path) }
  }
  return , $out.ToArray()
}

# Whether a hook command runs Gentle AI's program by a full path on this machine
# (Get-GentleAiHookProgram), as install writes Gentle AI's hooks.
function Test-GentleAiPathCommand([string] $Command) {
  return [bool] (Get-GentleAiHookProgram $Command)
}

# $Hooks without the hooks that run Gentle AI's program by this machine's full path to it
# (Test-GentleAiPathCommand), and without the groups and events left with none: what the
# repository may keep of this machine's hooks. A hook that calls gentle-ai by name is the
# user's own, and stays.
function Remove-GentleAiHooks($Hooks) {
  if ($Hooks -isnot [System.Collections.IDictionary]) { return $Hooks }
  $out = [ordered]@{}
  foreach ($event in @($Hooks.Keys)) {
    $groups = [System.Collections.Generic.List[object]]::new()
    foreach ($group in @($Hooks[$event])) {
      if ($group -isnot [System.Collections.IDictionary] -or -not $group.Contains('hooks')) { $groups.Add($group); continue }
      $all = @(@($group['hooks']) | Where-Object { $null -ne $_ })
      $kept = @($all | Where-Object { -not ($_ -is [System.Collections.IDictionary] -and (Test-GentleAiPathCommand ([string] $_['command']))) })
      if ($kept.Count -eq $all.Count) { $groups.Add($group); continue }
      if ($kept.Count -eq 0) { continue }
      $copy = Copy-Dict $group
      $copy['hooks'] = $kept
      $groups.Add($copy)
    }
    if ($groups.Count -gt 0) { $out[$event] = $groups.ToArray() }
  }
  return $out
}

# What a hook command runs after its program (quoted or not), trimmed.
function Get-HookArguments([string] $Command) {
  return [regex]::Match($Command, '^\s*(?:"[^"]*"|\S+)(?<rest>.*)$').Groups['rest'].Value.Trim()
}

# $Hooks without the hooks that call gentle-ai by name to run what one of Gentle AI's own hooks
# in $Gentle (by its path) already runs for the same event, and without the groups and events
# left with none: both would run, twice each time.
function Remove-GentleAiDuplicates($Hooks, $Gentle) {
  $out = [ordered]@{}
  foreach ($event in @($Hooks.Keys)) {
    $runs = @(if ($Gentle.Contains($event)) { Get-HookCommands ([ordered]@{ $event = $Gentle[$event] }) | ForEach-Object { Get-HookArguments $_ } })
    if ($runs.Count -eq 0) { $out[$event] = $Hooks[$event]; continue }
    $groups = [System.Collections.Generic.List[object]]::new()
    foreach ($group in @($Hooks[$event])) {
      if ($group -isnot [System.Collections.IDictionary] -or -not $group.Contains('hooks')) { $groups.Add($group); continue }
      $all = @(@($group['hooks']) | Where-Object { $null -ne $_ })
      $kept = @($all | Where-Object { -not ($_ -is [System.Collections.IDictionary] -and [string] $_['command'] -match '^\s*gentle-ai(?:\.exe)?(?=\s|$)' -and $runs -contains (Get-HookArguments ([string] $_['command']))) })
      if ($kept.Count -eq $all.Count) { $groups.Add($group); continue }
      if ($kept.Count -eq 0) { continue }
      $copy = Copy-Dict $group
      $copy['hooks'] = $kept
      $groups.Add($copy)
    }
    if ($groups.Count -gt 0) { $out[$event] = $groups.ToArray() }
  }
  return $out
}

# $Hooks with the groups of $More added, each event's after its own; a group whose commands
# $Hooks already runs for that event is left out.
function Join-Hooks($Hooks, $More) {
  $out = [ordered]@{}
  foreach ($event in @($Hooks.Keys)) { $out[$event] = @($Hooks[$event]) }
  foreach ($event in @($More.Keys)) {
    $groups = [System.Collections.Generic.List[object]]::new()
    if ($out.Contains($event)) { foreach ($group in $out[$event]) { $groups.Add($group) } }
    $have = @($groups | ForEach-Object { @($_['hooks']) } | ForEach-Object { [string] $_['command'] })
    foreach ($group in $More[$event]) {
      if (@($group['hooks'] | Where-Object { $have -notcontains [string] $_['command'] }).Count -eq 0) { continue }
      $groups.Add($group)
    }
    $out[$event] = $groups.ToArray()
  }
  return $out
}

# The folder Gentle AI's installer wrote for skill $Name, or $null.
function Get-GentleAiSkillDir([string] $Name) {
  $dir = Get-GentleAiOutput
  if (-not $dir) { return $null }
  $skill = Join-Path $dir "skills/$Name"
  if ($Name -eq '_shared') { return $(if (Test-Path -LiteralPath $skill -PathType Container) { $skill }) }
  return $(if (Test-Path -LiteralPath (Join-Path $skill 'SKILL.md') -PathType Leaf) { $skill })
}

# The files of a folder (relative path -> bytes), junk left out.
function Get-FolderFiles([string] $Source) {
  $files = [ordered]@{}
  foreach ($file in Get-ChildItem -LiteralPath $Source -Recurse -File -Force | Sort-Object FullName) {
    $relative = [IO.Path]::GetRelativePath($Source, $file.FullName).Replace('\', '/')
    if (Test-JunkPath $relative) { continue }
    $files[$relative] = [IO.File]::ReadAllBytes($file.FullName)
  }
  return $files
}

# Gentle AI's agent $Name as its installer wrote it, with this machine's model, or $null.
function Get-GentleAiAgent([string] $Name) {
  $dir = Get-GentleAiOutput
  if (-not $dir) { return $null }
  $path = Join-Path $dir "agents/$Name.md"
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
  $text = (Read-Text $path) -replace "\r\n", "`n"
  $models = Get-WantedModels
  if ($models.Contains($Name) -and (Test-ModelChoice $Name $models[$Name])) { $text = Format-AgentFrontmatter $text $models[$Name].model (Get-Effort $models[$Name]) }
  return $text
}

# $Text with its frontmatter's name set to $Name: Gentle Shell calls its skills
# gentle-ai-<name>, and in the Claude Code folder each keeps the name of its folder.
function Set-SkillName([string] $Text, [string] $Name) {
  $match = [regex]::Match($Text, $FrontmatterPattern)
  if (-not $match.Success) { return $Text }
  $front = $match.Groups[1]
  $renamed = [regex]::Replace($front.Value, '(?m)^name:[^\r\n]*', "name: $Name")
  return $Text.Substring(0, $front.Index) + $renamed + $Text.Substring($front.Index + $front.Length)
}

# $Text with Gentle Shell's names of the copied skills (gentle-ai-<name>) replaced by the
# names they get in the Claude Code folder, so a skill that sends to another still finds it.
function Set-GentleSkillNames([string] $Text) {
  foreach ($name in $GentleSkills) { $Text = [regex]::Replace($Text, "\bgentle-ai-$([regex]::Escape($name))\b", $name) }
  return $Text
}

# $Text with the replacements of $Map (Gentle Shell's text -> Claude Code's, from
# manifest/gentle.json), the longest first so a sentence goes before the names in it.
function Set-GentleText([string] $Text, $Map) {
  foreach ($from in @($Map.Keys | Sort-Object { $_.Length } -Descending)) { $Text = $Text.Replace($from, [string] $Map[$from]) }
  return $Text
}

# The files Gentle Shell's skill $Name should have in a skills folder (relative path ->
# bytes), or $null when the package has no such skill. Its Markdown files name the copied
# skills as the Claude Code folder does.
function Get-GentleSkillFiles([string] $Name) {
  # Gentle AI's installer writes its skills for Claude Code already: they are taken as they are.
  $installed = Get-GentleAiSkillDir $Name
  if ($installed) { return Get-FolderFiles $installed }
  if ($GentleInstallerSkills -contains $Name -and $GentleManifest['skills'] -notcontains $Name) { return $null }
  if (-not (Test-GentlePackage)) { return $null }
  $source = Join-Path (Get-GentlePackage) "skills/$Name"
  if (-not (Test-Path -LiteralPath (Join-Path $source 'SKILL.md') -PathType Leaf)) { return $null }
  $files = [ordered]@{}
  $utf8 = [Text.UTF8Encoding]::new($false)
  foreach ($file in Get-ChildItem -LiteralPath $source -Recurse -File -Force | Sort-Object FullName) {
    $relative = [IO.Path]::GetRelativePath($source, $file.FullName).Replace('\', '/')
    if (Test-JunkPath $relative) { continue }
    # Assigned inside each branch: an if used as a value would unroll the bytes, and an empty file would become $null.
    if ($relative -eq 'SKILL.md') { $bytes = $utf8.GetBytes((Set-GentleSkillNames (Set-SkillName (Read-Text $file.FullName) $Name))) }
    elseif ($relative.EndsWith('.md')) { $bytes = $utf8.GetBytes((Set-GentleSkillNames (Read-Text $file.FullName))) }
    else { $bytes = [IO.File]::ReadAllBytes($file.FullName) }
    $files[$relative] = $bytes
  }
  return $files
}

# Whether the relative path $Relative is one no skill ships (manifest excludeSegments,
# such as .DS_Store or node_modules).
function Test-JunkPath([string] $Relative) {
  return @($Relative.Split('/') | Where-Object { $Config.excludeSegments -contains $_ }).Count -gt 0
}

# How the folder $Dir differs from $Files (relative path -> bytes): Changed, the files
# missing there or different; Extra, the files only there. Junk (Test-JunkPath) counts in
# neither.
function Get-FolderDiff([string] $Dir, $Files) {
  $changed = [System.Collections.Generic.List[string]]::new()
  $extra = [System.Collections.Generic.List[string]]::new()
  foreach ($relative in @($Files.Keys)) {
    $path = Join-Path $Dir $relative
    if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or -not [Linq.Enumerable]::SequenceEqual([byte[]] [IO.File]::ReadAllBytes($path), [byte[]] $Files[$relative])) { $changed.Add($relative) }
  }
  if (Test-Path -LiteralPath $Dir -PathType Container) {
    foreach ($file in Get-ChildItem -LiteralPath $Dir -Recurse -File -Force | Sort-Object FullName) {
      $relative = [IO.Path]::GetRelativePath($Dir, $file.FullName).Replace('\', '/')
      if (-not (Test-JunkPath $relative) -and -not $Files.Contains($relative)) { $extra.Add($relative) }
    }
  }
  return [pscustomobject]@{ Changed = $changed.ToArray(); Extra = $extra.ToArray() }
}

# Writes the files of $Item (a Gentle Shell skill) that are missing or differ, each after a
# backup. Files only on this machine stay; -Prune deletes them, after a backup.
function Write-GentleSkill($Item) {
  foreach ($relative in $Item.Diff.Changed) {
    $path = Join-Path $Item.Target $relative
    Backup $path
    New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
    [IO.File]::WriteAllBytes($path, [byte[]] $Item.Files[$relative])
  }
}

# Install's part for the files of yours in a copied skill: named, or deleted with -Prune.
function Resolve-GentleExtras($Item) {
  foreach ($relative in $Item.Diff.Extra) {
    $label = "$($Item.Label)/$relative"
    if (-not $Prune) { Warn (T 'only on this machine: {0} (use -Prune to delete it)' @($label)); continue }
    Step (T 'delete {0}' @($label))
    if ($DryRun) { continue }
    $path = Join-Path $Item.Target $relative
    Backup $path
    Remove-Item -LiteralPath $path -Force
  }
}

# Gentle Shell's agent $Name as a Claude Code agent: Text, or $null when the package has
# none or none of its tools has a Claude Code name, and Lacks, the tools it lists that
# Claude Code lacks but its text still names. Its tools take Claude Code's names
# (manifest/gentle.json), in its frontmatter and where its text names one in backticks
# (`read` -> `Read`), after the agentText replacements; a tool with no such name is left
# out, and an agent that lists no tools keeps every tool, as in Gentle Shell; claudeTools
# adds the tools of the MCP servers float-ai installs. It gets the
# model and effort this machine chose for it (manifest/models.json, setup). Line endings
# become LF.
function Get-GentleAgent([string] $Name) {
  $none = [pscustomobject]@{ Text = $null; Lacks = @() }
  # Gentle AI's installer writes its agents for Claude Code already.
  $installed = Get-GentleAiAgent $Name
  if ($null -ne $installed) { return [pscustomobject]@{ Text = $installed; Lacks = @() } }
  $path = Join-Path (Get-GentlePackage) "assets/agents/$Name.md"
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $none }
  $text = (Read-Text $path) -replace "\r\n", "`n"
  $match = [regex]::Match($text, $FrontmatterPattern)
  if (-not $match.Success) { return $none }
  $lines = [System.Collections.Generic.List[string]]::new()
  $tools = [System.Collections.Generic.List[string]]::new()
  $dropped = [System.Collections.Generic.List[string]]::new()
  $add = {
    param([string] $Item)
    $Item = $Item.Trim().Trim('"', "'")
    if ($GentleTools.Contains($Item)) { if ($tools -notcontains $GentleTools[$Item]) { $tools.Add($GentleTools[$Item]) } }
    elseif ($Item -match '^[A-Za-z_][\w-]*$') { $dropped.Add($Item) }
  }
  $inTools = $false
  $listed = $false
  foreach ($line in $match.Groups[1].Value -split '\n') {
    if ($inTools -and $line -match '^\s*-\s*(.*)$') { & $add $Matches[1]; continue }
    $inTools = $false
    if ($line -match '^tools:\s*(.*)$') {
      $listed = $true
      $inline = $Matches[1].Trim()
      if ($inline) { foreach ($item in ($inline.Trim('[', ']') -split ',')) { & $add $item } } else { $inTools = $true }
      continue
    }
    if ($line -match '^(model|effort):') { continue }
    $lines.Add($line)
  }
  if ($listed -and $tools.Count -eq 0) { return $none }
  if ($listed -and $GentleClaudeTools.Contains($Name)) { foreach ($tool in $GentleClaudeTools[$Name]) { if ($tools -notcontains $tool) { $tools.Add($tool) } } }
  if ($listed) { $lines.Add("tools: $($tools -join ', ')") }
  $body = $text.Substring($match.Length)
  $body = Set-GentleText $body $GentleAgentText
  foreach ($tool in @($GentleTools.Keys)) { $body = $body.Replace("``$tool``", "``$($GentleTools[$tool])``") }
  $lacks = @($dropped | Where-Object { $body.Contains("``$_``") })
  $converted = "---`n" + ($lines -join "`n") + "`n---" + $body
  $models = Get-WantedModels
  if ($models.Contains($Name) -and (Test-ModelChoice $Name $models[$Name])) { $converted = Format-AgentFrontmatter $converted $models[$Name].model (Get-Effort $models[$Name]) }
  return [pscustomobject]@{ Text = $converted; Lacks = $lacks }
}

# The warning for an agent whose text names $Tool, which Claude Code lacks.
function Get-LacksWarning([string] $Label, [string] $Tool) { return T '{0} names {1}, a Gentle Shell tool Claude Code lacks: what it says of it does not apply there' @($Label, $Tool) }

# float-ai's own agents that Gentle Shell's replace (manifest/gentle.json replaces) and are
# still in the Claude Code folder, once $Items has their replacement: each one's label and
# the replacement's name.
function Get-ReplacedAgents($Items) {
  $out = [System.Collections.Generic.List[object]]::new()
  if (-not (Test-Chosen 'components' 'workflow')) { return , $out.ToArray() }
  foreach ($old in @($GentleReplaces.Keys)) {
    $new = $GentleReplaces[$old]
    $target = Join-Path $ClaudeDir "agents/$old.md"
    if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { continue }
    if (-not @($Items | Where-Object { $_.Kind -eq 'agent' -and $_.Name -eq $new -and (Test-GentleFound $_) })) { continue }
    $out.Add([pscustomobject]@{ Label = "agents/$old.md"; Target = $target; New = $new })
  }
  return , $out.ToArray()
}

# What Gentle Shell brings to the Claude Code folder: each item's label, its target and
# whether the target already matches; Text, Files or Source is what goes there. $null
# when the package was not given or not found.
function Get-GentleItems([switch] $AgentsOnly) {
  if (-not (Test-GentlePackage)) { return $null }
  $items = [System.Collections.Generic.List[object]]::new()
  if (-not $AgentsOnly) {
    foreach ($name in $GentleSkills) {
      if (-not (Test-Chosen 'skills' $name)) { continue }
      $target = Join-Path $ClaudeDir "skills/$name"
      $files = Get-GentleSkillFiles $name
      # One only Gentle AI's installer brings is not looked for elsewhere: when the installer did
      # not run, Show-GentleAiWarning says why it is missing; when it ran without it, it is named.
      if ($null -eq $files -and (Test-InstallerOnly $name 'skills') -and -not (Get-GentleAiOutput)) { continue }
      $diff = if ($null -ne $files) { Get-FolderDiff $target $files } else { $null }
      $items.Add([pscustomobject]@{ Kind = 'skill'; Name = $name; Label = "skills/$name"; Target = $target; Files = $files; Diff = $diff; Text = $null; Source = $null; Lacks = @(); Ok = $null -ne $diff -and $diff.Changed.Count -eq 0 })
    }
    $shared = Get-GentleAiSkillDir '_shared'
    if ($shared) {
      $target = Join-Path $ClaudeDir 'skills/_shared'
      $files = Get-FolderFiles $shared
      $diff = Get-FolderDiff $target $files
      $items.Add([pscustomobject]@{ Kind = 'skill'; Name = '_shared'; Label = 'skills/_shared'; Target = $target; Files = $files; Diff = $diff; Text = $null; Source = $null; Lacks = @(); Ok = $diff.Changed.Count -eq 0 })
    }
    foreach ($doc in $GentleDocs) {
      $source = Join-Path (Get-GentlePackage) $doc
      $target = Join-Path $ClaudeDir $doc
      $found = Test-Path -LiteralPath $source -PathType Leaf
      $items.Add([pscustomobject]@{ Kind = 'doc'; Name = $doc; Label = $doc; Target = $target; Files = $null; Diff = $null; Text = $null; Source = $(if ($found) { $source }); Lacks = @(); Ok = $found -and (Test-Path -LiteralPath $target -PathType Leaf) -and (Get-Hash $source) -eq (Get-Hash $target) })
    }
  }
  # The agents belong to the workflow, as float-ai's own do.
  if (Test-Chosen 'components' 'workflow') {
    foreach ($name in $GentleAgents) {
      $target = Join-Path $ClaudeDir "agents/$name.md"
      $agent = Get-GentleAgent $name
      $text = $agent.Text
      if ($null -eq $text -and (Test-InstallerOnly $name 'agents') -and -not (Get-GentleAiOutput)) { continue }
      $items.Add([pscustomobject]@{ Kind = 'agent'; Name = $name; Label = "agents/$name.md"; Target = $target; Files = $null; Diff = $null; Text = $text; Source = $null; Lacks = $agent.Lacks; Ok = $null -ne $text -and (Test-Path -LiteralPath $target -PathType Leaf) -and (Read-Text $target) -ceq $text })
    }
  }
  return , $items.ToArray()
}

# Whether $Name (of manifest/gentle.json's $Group, skills or agents) comes only from Gentle AI's installer.
function Test-InstallerOnly([string] $Name, [string] $Group) {
  $listed = @(if ($GentleManifest.Contains($Group)) { $GentleManifest[$Group] })
  $installer = if ($Group -eq 'skills') { $GentleInstallerSkills } else { $GentleInstallerAgents }
  return $installer -contains $Name -and $listed -notcontains $Name
}

# Whether $Item was found in the package.
function Test-GentleFound($Item) { return $null -ne $Item.Files -or $null -ne $Item.Text -or $null -ne $Item.Source }

# What install takes from Gentle Shell and the Claude Code folder lacks: their labels.
function Get-GentleMissing([switch] $AgentsOnly) {
  $labels = [System.Collections.Generic.List[string]]::new()
  if (-not $AgentsOnly) {
    foreach ($name in $GentleSkills) {
      if (Test-InstallerOnly $name 'skills') { continue }
      if ((Test-Chosen 'skills' $name) -and -not (Test-Path -LiteralPath (Join-Path $ClaudeDir "skills/$name/SKILL.md"))) { $labels.Add("skills/$name") }
    }
  }
  if (Test-Chosen 'components' 'workflow') {
    foreach ($name in $GentleAgents) {
      if (Test-InstallerOnly $name 'agents') { continue }
      if (-not (Test-Path -LiteralPath (Join-Path $ClaudeDir "agents/$name.md"))) { $labels.Add("agents/$name.md") }
    }
  }
  return , $labels.ToArray()
}

# Without the gentle-pi package (no Gentle Shell here) there is nothing to copy: what an
# earlier install copied stays, and what is missing is pointed out. Without Gentle AI's
# installer either, one line says how to get both (Show-GentleMissing).
function Install-FromGentle([switch] $AgentsOnly) {
  if (-not (Get-GentlePackage)) {
    $missing = Get-GentleMissing -AgentsOnly:$AgentsOnly
    if ($missing.Count -eq 0 -and -not (Test-GentleAiWarning) -and -not (Test-GentleNone)) { return }
    Section 'From Gentle Shell'
    Show-GentleMissing
    if ($missing.Count -gt 0) { Warn (T 'Gentle Shell was not found, so these were not installed: {0}' @($missing -join ', ')) }
    return
  }
  Section 'From Gentle Shell'
  $items = Get-GentleItems -AgentsOnly:$AgentsOnly
  Show-GentleAiWarning
  if ($null -eq $items) { Warn (T 'Gentle Shell was not found at {0}: its skills ({1}) and agents were not installed' @((Get-GentlePackage), ($GentleSkills -join ', '))); return }
  foreach ($item in $items) {
    if (-not (Test-GentleFound $item)) { Warn (T 'Gentle Shell has no {0} that Claude Code can use' @($item.Label)); continue }
    if ($item.Ok) { Ok $item.Label }
    else {
      Step (T 'copy {0} from Gentle Shell' @($item.Label))
      if (-not $DryRun) {
        switch ($item.Kind) {
          'skill' { Write-GentleSkill $item; if ($item.Name -ne '_shared') { Add-InstalledRecord 'skills' $item.Name } }
          'doc' { Backup $item.Target; New-Item -ItemType Directory -Path (Split-Path -Parent $item.Target) -Force | Out-Null; Copy-Item -LiteralPath $item.Source -Destination $item.Target -Force }
          'agent' { Backup $item.Target; Write-Text $item.Target $item.Text }
        }
      }
    }
    foreach ($tool in $item.Lacks) { Warn (Get-LacksWarning $item.Label $tool) }
    if ($item.Kind -eq 'skill') { Resolve-GentleExtras $item }
  }
  foreach ($old in (Get-ReplacedAgents $items)) {
    Step (T 'delete {0} ({1} replaces it)' @($old.Label, $old.New))
    if ($DryRun) { continue }
    Backup $old.Target
    Remove-Item -LiteralPath $old.Target -Force
  }
}

# A catalog skill just put in the Claude Code folder, into Gentle Shell's too, so both
# engines run the same commit. Only for the whole machine, not a project.
function Install-SkillForGentle($Skill) {
  if ($script:ProjectDir -or -not $GentleDir) { return }
  $base = Join-Path $GentleDir 'skills'
  if ((Get-SkillState $Skill $base) -ne 'ok') { Install-GentleSkill $Skill $base }
}

# A catalog skill into Gentle Shell's skills folder $Base, recorded once it is there.
function Install-GentleSkill($Skill, [string] $Base) {
  Install-Skill $Skill $Base
  if (Test-Path -LiteralPath (Join-Path $Base "$($Skill.name)/SKILL.md")) { Add-InstalledRecord 'gentleSkills' $Skill.name }
}

# The catalog skills and the MCP servers install puts in Gentle Shell's folder.
function Get-GentleWantedSkills { return @($Catalog | ForEach-Object { Resolve-Skill $_ } | Where-Object { Test-SkillWanted $_ } | ForEach-Object name) }
function Get-GentleWantedMcp { return @((Get-WantedMcp).Keys | Where-Object { $GentleMcpSkip -notcontains $_ }) }

# Gentle Shell's MCP servers (none when it has no mcp.json), or $null when its mcp.json is not valid.
function Get-GentleServers {
  $json = Read-GentleMcp (Join-Path $GentleDir 'mcp.json')
  if ($null -eq $json) { return $null }
  if ($json.Contains('mcpServers')) { return $json['mcpServers'] }
  return [ordered]@{}
}

# Whether $Server, in Gentle Shell's mcp.json, runs what the repository's $Wanted runs: the
# same command and arguments, or the same address. One set up by hand otherwise is not float-ai's.
function Test-GentleServerOurs($Server, $Wanted) {
  if ($Server -isnot [System.Collections.IDictionary] -or $Wanted -isnot [System.Collections.IDictionary]) { return $false }
  $Wanted = Expand-Tokens $Wanted
  foreach ($key in 'command', 'args', 'url') {
    $mine = if ($Server.Contains($key)) { $Server[$key] } else { $null }
    $theirs = if ($Wanted.Contains($key)) { $Wanted[$key] } else { $null }
    if ($null -eq $mine -and $null -eq $theirs) { continue }
    if ($null -eq $mine -or $null -eq $theirs -or -not (Same $mine $theirs)) { return $false }
  }
  return $true
}

# What install put in Gentle Shell's folder and the repository no longer asks for, by the
# install record (gentleSkills, gentleMcp), as far as it is still there.
function Get-GentleDropped {
  if ($script:ProjectDir -or -not $GentleDir) { return , @() }
  $base = Join-Path $GentleDir 'skills'
  $wantedSkills = @(Get-GentleWantedSkills)
  $skills = @(Get-InstalledRecord 'gentleSkills' | Where-Object { $wantedSkills -cnotcontains $_ -and (Test-Path -LiteralPath (Join-Path $base $_)) } |
      ForEach-Object { [pscustomobject]@{ Kind = 'skill'; Name = $_ } })
  $servers = Get-GentleServers
  $wantedMcp = @(Get-GentleWantedMcp)
  $mcp = @(Get-InstalledRecord 'gentleMcp' | Where-Object { $wantedMcp -cnotcontains $_ -and $null -ne $servers -and $servers.Contains($_) } |
      ForEach-Object { [pscustomobject]@{ Kind = 'mcp'; Name = $_ } })
  return , @(@($skills) + @($mcp))
}

# Install's part for Gentle Shell's folder: say what the repository dropped there, or remove it
# with -Prune, after a backup: a skill folder moved to the backups, a server taken out of mcp.json.
function Resolve-GentleDropped {
  $dropped = Get-GentleDropped
  if ($dropped.Count -eq 0) { return }
  if (-not $Prune) {
    foreach ($extra in $dropped) { Warn (T 'no longer in the repository: {0} {1} in Gentle Shell (use -Prune to remove it)' @($extra.Kind, $extra.Name)) }
    return
  }
  foreach ($extra in $dropped) {
    if ($extra.Kind -eq 'skill') {
      Step (T 'move skill {0} to the backups' @($extra.Name))
      if ($DryRun) { continue }
      $source = Join-Path $GentleDir "skills/$($extra.Name)"
      $target = (Get-BackupCopies (Get-BackupPath $source) -Folder).Next
      try {
        New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
        Move-Item -LiteralPath $source -Destination $target -Force
      }
      catch { Warn (T 'could not move skill {0} to the backups: {1}' @($extra.Name, $_.Exception.Message)); $script:PruneFailed++; continue }
      Remove-InstalledRecord 'gentleSkills' $extra.Name
    }
    else {
      $file = Join-Path $GentleDir 'mcp.json'
      Step (T 'remove MCP server {0} from {1}' @($extra.Name, (Format-Home $file)))
      if ($DryRun) { continue }
      Backup $file
      $json = Read-GentleMcp $file
      $json['mcpServers'].Remove($extra.Name)
      Write-Json $file $json
      Remove-InstalledRecord 'gentleMcp' $extra.Name
    }
    Ok (T 'removed {0} {1} from Gentle Shell' @($extra.Kind, $extra.Name))
  }
}

# A server as Gentle Shell's mcp.json takes it: Claude Code's own keys left out.
function ConvertTo-GentleMcp($Server) {
  $out = Copy-Dict $Server
  foreach ($key in 'alwaysLoad') { if ($out.Contains($key)) { $out.Remove($key) } }
  return $out
}

# Gentle Shell's mcp.json as a dictionary (empty when there is none), or $null when it is
# not a JSON object whose mcpServers, if any, is one: install and doctor leave it alone.
function Read-GentleMcp([string] $File) {
  try { $json = Read-Json $File } catch { return $null }
  if ($json -isnot [System.Collections.IDictionary]) { return $null }
  if ($json.Contains('mcpServers') -and $json['mcpServers'] -isnot [System.Collections.IDictionary]) { return $null }
  return $json
}

# The catalog skills and the MCP servers, for Gentle Shell: into its agent folder. A server
# Gentle Shell already lists is left as it is. Only for the whole machine, not a project.
function Install-ForGentle {
  if ($script:ProjectDir -or -not $GentleDir) { return }
  Section 'Gentle Shell'
  $base = Join-Path $GentleDir 'skills'
  foreach ($entry in $Catalog) {
    $skill = Resolve-Skill $entry
    if (-not (Test-SkillWanted $skill)) { continue }
    if ((Get-SkillState $skill $base) -eq 'ok') { Ok "skills/$($skill.name)"; continue }
    Install-GentleSkill $skill $base
  }
  $file = Join-Path $GentleDir 'mcp.json'
  $json = Read-GentleMcp $file
  if ($null -eq $json) { Warn (T '{0} is not valid: its MCP servers were left as they are' @(Format-Home $file)); return }
  $servers = if ($json.Contains('mcpServers')) { Copy-Dict $json['mcpServers'] } else { [ordered]@{} }
  $wanted = Get-WantedMcp
  $machine = Get-MachineMcp
  $added = @()
  foreach ($name in @($wanted.Keys)) {
    if ($GentleMcpSkip -contains $name) { continue }
    if ($servers.Contains($name)) { Ok (T 'MCP server {0}' @($name)); continue }
    # A secret Claude Code's copy holds fills Gentle Shell's too.
    $server = Resolve-Mcp $name $wanted[$name] $(if ($machine.Contains($name)) { $machine[$name] } else { $null })
    if ($null -eq $server) { continue }
    Step (T 'add MCP server {0} to {1}' @($name, (Format-Home $file)))
    $servers[$name] = ConvertTo-GentleMcp $server
    $added += $name
  }
  if ($added.Count -eq 0 -or $DryRun) { return }
  Backup $file
  $json['mcpServers'] = $servers
  Write-Json $file $json
  foreach ($name in $added) { Add-InstalledRecord 'gentleMcp' $name }
}

# Doctor's part: what differs from what install would bring from and to Gentle Shell.
function Test-Gentle {
  $items = Get-GentleItems
  if (-not (Get-GentlePackage)) {
    $missing = Get-GentleMissing
    if ($missing.Count -gt 0 -or (Test-GentleAiWarning) -or (Test-GentleNone)) {
      Section 'From Gentle Shell'
      Show-GentleMissing
      if ($missing.Count -gt 0) { Warn (T 'Gentle Shell was not found, so these were not installed: {0}' @($missing -join ', ')) }
    }
  } elseif ($null -eq $items) {
    Section 'From Gentle Shell'
    Show-GentleAiWarning
    Warn (T 'Gentle Shell was not found at {0}: its skills ({1}) and agents were not installed' @((Get-GentlePackage), ($GentleSkills -join ', ')))
  }
  if ($null -ne $items) {
    Section 'From Gentle Shell'
    Show-GentleAiWarning
    foreach ($item in $items) {
      if (-not (Test-GentleFound $item)) { Warn (T 'Gentle Shell has no {0} that Claude Code can use' @($item.Label)) }
      elseif (-not (Test-Path -LiteralPath $item.Target)) { Drift-Note (T 'missing on this machine: {0}' @($item.Label)) }
      elseif (-not $item.Ok) { Drift-Note (T 'differs: {0}' @($item.Label)) }
      else { Ok $item.Label }
      if ($null -ne $item.Diff) { foreach ($relative in $item.Diff.Extra) { Drift-Note (T 'only on this machine: {0}' @("$($item.Label)/$relative")) } }
      foreach ($tool in $item.Lacks) { Warn (Get-LacksWarning $item.Label $tool) }
    }
    foreach ($old in (Get-ReplacedAgents $items)) { Drift-Note (T '{0} is still here, replaced by {1} (the next install removes it)' @($old.Label, $old.New)) }
  }
  if ($script:ProjectDir -or -not $GentleDir) { return }
  Section 'Gentle Shell'
  $base = Join-Path $GentleDir 'skills'
  foreach ($entry in $Catalog) {
    $skill = Resolve-Skill $entry
    if (-not (Test-SkillWanted $skill)) { continue }
    $state = Get-SkillState $skill $base
    if ($state -ne 'ok') { Drift-Note (T 'skill {0}: {1}' @($skill.name, (T $state))) } else { Ok "skills/$($skill.name)" }
  }
  foreach ($extra in (Get-GentleDropped)) { Drift-Note (T 'no longer in the repository: {0} {1} in Gentle Shell ({2} removes it)' @($extra.Kind, $extra.Name, 'float-ai install -Prune')) }
  $file = Join-Path $GentleDir 'mcp.json'
  $json = Read-GentleMcp $file
  if ($null -eq $json) { Warn (T '{0} is not valid: its MCP servers were left as they are' @(Format-Home $file)); return }
  $servers = if ($json.Contains('mcpServers')) { $json['mcpServers'] } else { [ordered]@{} }
  foreach ($name in @((Get-WantedMcp).Keys)) {
    if ($GentleMcpSkip -contains $name) { continue }
    if ($servers.Contains($name)) { Ok (T 'MCP server {0}' @($name)) } else { Drift-Note (T 'missing MCP server: {0}' @($name)) }
  }
}

function Update-Skills {
  $path = Join-Path $Root 'manifest/skills.json'
  $manifest = Read-Json $path
  $changed = $false
  foreach ($skill in $manifest['skills']) {
    if ($Names -and $Names -notcontains $skill.name) { continue }
    $head = Get-LatestRef $skill.repo
    if (-not $head) { Warn (T 'could not reach {0}' @($skill.repo)); continue }
    if ($head -eq $skill.ref) { Ok (T '{0} is at the latest commit' @($skill.name)); continue }
    Step (T 'update {0}: {1} {2} {3}' @($skill.name, $skill.ref.Substring(0, 7), [char] 0x2192, $head.Substring(0, 7)))
    $skill.ref = $head
    $changed = $true
    if (Test-SkillWanted $skill) { Install-Skill $skill; Install-SkillForGentle $skill }
  }
  if ($changed -and -not $DryRun) {
    Write-Json $path $manifest
    Say 'manifest/skills.json updated. Review it with git diff before you commit it.'
  }
}

# Where a selected catalog skill stands on this machine: the commit installed, the newest
# one in its repository, and whether this machine updated it past the repository's pin.
function Get-SkillUpdateState($Entry) {
  $skill = Resolve-Skill $Entry
  $dir = Join-Path $ClaudeDir "skills/$($skill.name)"
  $marker = Read-SourceMarker $dir
  $installed = if ($marker.Contains('ref')) { [string] $marker['ref'] } else { $null }
  $latest = if ($Offline) { $null } else { Get-LatestRef $skill.repo }
  $status = if (-not (Test-Path -LiteralPath $dir)) { 'missing' }
    elseif (-not $installed) { 'untracked' }
    elseif (-not $latest) { 'unknown' }
    elseif ($latest -ne $installed) { 'update' }
    # The newest commit is installed, but this setup pins another one: install would replace it.
    elseif ($installed -ne $skill.ref) { 'replaced' }
    else { 'latest' }
  return [pscustomobject]@{ Skill = $skill; Name = $skill.name; Pinned = $Entry.ref; Local = ($skill.ref -ne $Entry.ref); Installed = $installed; Latest = $latest; Status = $status }
}

function Format-SkillUpdateState($State) {
  $short = { param($ref) if ($ref) { $ref.Substring(0, [Math]::Min(7, $ref.Length)) } else { '' } }
  $text = switch ($State.Status) {
    'missing' { T 'not installed' }
    'untracked' { T 'installed by hand, not by float-ai' }
    'update' { T '{0} -> {1} available' @((& $short $State.Installed), (& $short $State.Latest)) }
    'latest' { T '{0}, the latest' @(& $short $State.Installed) }
    'replaced' { T '{0}, the latest, but install would change it to {1}' @((& $short $State.Installed), (& $short $State.Skill.ref)) }
    default { "$(& $short $State.Installed)$(if ($Offline) { '' } else { T ', newest commit not checked' })" }
  }
  if ($State.Local) { $text += T ' (updated on this machine)' }
  return $text
}

# $Text as one argument to type in a shell, left bare when it holds only letters, digits and
# the punctuation names use. Double quotes, as -Project has, work in PowerShell, cmd and POSIX
# shells while the text holds nothing they expand or end on: $, `, ", \, ! (bash and zsh
# history) and the curly double quotes PowerShell reads as straight ones. Otherwise single
# quotes keep it literal in the shell float-ai runs from on this system (PowerShell on Windows,
# a POSIX shell elsewhere), with a quote inside written as that shell expects.
function Format-Argument([string] $Text) {
  if ($Text -match '^[\w.][\w@./:+-]*$') { return $Text }
  if ($Text -notmatch '[$`"\\!\u201C-\u201E]') { return "`"$Text`"" }
  # PowerShell ends a single-quoted string on the curly single quotes too; doubling escapes each.
  if ($IsWindows) { return "'" + ($Text -replace "(['\u2018-\u201B])", '$1$1') + "'" }
  return "'" + $Text.Replace("'", "'\''") + "'"
}

# The -Project argument that keeps a command printed as a hint in this scope ('' in global scope).
function Get-ProjectArgument {
  if (-not $script:ProjectDir) { return '' }
  return " -Project `"$($script:ProjectDir)`""
}

function Show-Skills {
  Section 'Skills from their repositories (manifest/skills.json)'
  foreach ($entry in $Catalog) {
    if (-not (Test-SkillWanted $entry)) { continue }
    $state = Get-SkillUpdateState $entry
    $line = "  {0,-16} {1}" -f $state.Name, (Format-SkillUpdateState $state)
    if ($state.Status -in @('update', 'replaced')) { Say (Paint ok $line) } else { Say $line }
  }
  Say (T 'Update one with: {0}' @("float-ai skills <name>$(Get-ProjectArgument)"))
}

# Installs each named catalog skill at its repository's newest commit, for this machine only:
# the commit goes to float.local.json (skillRefs), manifest/skills.json is left as it is.
# Returns how many could not be updated.
function Update-LocalSkills([string[]] $Only) {
  $failed = 0
  $backups = $false
  # Whatever happens, an attempted update makes the saved check stale: the menu drops its star.
  try {
    foreach ($name in $Only) {
      Enter-LiveItem $name
      $entry = $Catalog | Where-Object { $_.name -eq $name } | Select-Object -First 1
      if ($null -eq $entry) { Warn (T '{0} is not a skill in manifest/skills.json' @($name)); $failed++; continue }
      # The catalog's spelling: pins are looked up by it, and case counts there.
      $name = $entry.name
      if (-not (Test-SkillWanted $entry)) { Warn (T '{0} is not selected: choose it in setup first' @($name)); $failed++; continue }
      $state = Get-SkillUpdateState $entry
      if (-not $state.Latest) { Warn (T 'skill {0}: could not reach {1}' @($name, $entry.repo)); $failed++; continue }
      if ($state.Status -eq 'latest') { Ok (T '{0} is at the latest commit' @($name)); continue }
      $target = Copy-Dict $entry
      $target['ref'] = $state.Latest
      # The newest commit may be installed already (this setup pinned another one): then only the choice is kept.
      if ($state.Installed -ne $state.Latest) {
        if (-not $DryRun -and -not $backups) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)); $backups = $true }
        Install-Skill $target
        Install-SkillForGentle $target
        if ($DryRun) { continue }
        if ((Get-SkillState $target) -ne 'ok') { Warn (T 'skill {0}: not updated' @($name)); $failed++; continue }
      } else {
        if ($DryRun) { Step (T 'keep skill {0} at {1}' @($name, $state.Latest.Substring(0, 7))) }
        Install-SkillForGentle $target
        if ($DryRun) { continue }
      }
      $local = Copy-Dict $script:Local
      $saved = Get-Choice 'skillRefs' $null
      $pins = [ordered]@{}
      # Pins the repository moved past are dropped; so is a value that is not a list of pins.
      if ($saved -is [System.Collections.IDictionary]) {
        foreach ($key in @($saved.Keys)) {
          $other = $Catalog | Where-Object { $_.name -ceq $key } | Select-Object -First 1
          if ($null -ne $other -and $saved[$key] -is [System.Collections.IDictionary] -and $saved[$key]['base'] -eq $other.ref) { $pins[$key] = $saved[$key] }
        }
      }
      # At the repository's own pin, nothing needs keeping.
      if ($state.Latest -eq $entry.ref) { $pins.Remove($name) } else { $pins[$name] = [ordered]@{ ref = $state.Latest; base = $entry.ref } }
      if ($pins.Count -gt 0 -or $local.Contains('skillRefs')) {
        if ($pins.Count -gt 0) { $local['skillRefs'] = $pins } else { $local.Remove('skillRefs') }
        Write-Json $LocalPath $local
        $script:Local = Read-Local $LocalPath
        # In a project, the choices file stays out of git, as install leaves it.
        Protect-LocalFiles
      }
      Ok (T '{0} updated to {1}' @($name, $state.Latest.Substring(0, 7)))
    }
  }
  finally { if (@($Only).Count -gt 0) { Clear-UpdateCache } }
  return $failed
}

# ------------------------------------------------------------------ extras
# What this machine has that float-ai does not manage: plugins the repository does not list,
# MCP servers outside manifest/mcp.json, and skill folders that are neither in claude/skills
# nor in the catalog. Doctor shows them; the extras command and the menu remove the ones chosen.

# The plugins installed for this scope: id -> the scope it was installed with.
function Get-InstalledPlugins {
  $out = [ordered]@{}
  $records = Get-PluginRecords
  foreach ($id in @($records.Keys)) { $out[$id] = $records[$id].Scope }
  return $out
}

# The plugins installed in the scope float-ai works on: id -> Scope, Path and Version. A plugin
# installed in several scopes has a record for each; only this scope's counts.
function Get-PluginRecords {
  $installed = Read-Json (Join-Path $PluginsDir 'installed_plugins.json')
  $out = [ordered]@{}
  if (-not $installed.Contains('plugins') -or $installed['plugins'] -isnot [System.Collections.IDictionary]) { return $out }
  foreach ($id in @($installed['plugins'].Keys)) {
    foreach ($entry in @($installed['plugins'][$id])) {
      $isDict = $entry -is [System.Collections.IDictionary]
      $scope = if ($isDict -and $entry.Contains('scope')) { [string] $entry['scope'] } else { 'user' }
      $here = if ($script:ProjectDir) {
        $scope -ne 'user' -and $isDict -and $entry.Contains('projectPath') -and ([string] $entry['projectPath']).TrimEnd('\', '/') -eq $script:ProjectDir
      } else { $scope -eq 'user' }
      if (-not $here) { continue }
      $out[$id] = [pscustomobject]@{ Scope = $scope; Path = $(if ($isDict) { [string] $entry['installPath'] } else { '' }); Version = $(if ($isDict) { [string] $entry['version'] } else { '' }) }
      break
    }
  }
  return $out
}

# The names float-ai manages, by kind: never extras, and never removed as one.
function Get-ManagedNames {
  return @{
    plugin = @((Get-RepoSettings)['enabledPlugins'].Keys)
    mcp = @((Get-RepoMcp).Keys)
    # skills/synced holds the Claude app's account skills: never one of these.
    skill = @(Get-RepoSkillNames) + @($Catalog | ForEach-Object name) + @('_shared', 'synced')
  }
}

function Get-Extras {
  $extras = [System.Collections.Generic.List[object]]::new()
  $managed = Get-ManagedNames
  $plugins = Get-InstalledPlugins
  foreach ($id in @($plugins.Keys | Sort-Object)) {
    if ($managed.plugin -ccontains $id) { continue }
    $extras.Add([pscustomobject]@{ Kind = 'plugin'; Name = $id; Scope = $plugins[$id] })
  }
  foreach ($name in @((Get-MachineMcp).Keys | Sort-Object)) {
    if ($managed.mcp -ccontains $name) { continue }
    $extras.Add([pscustomobject]@{ Kind = 'mcp'; Name = $name; Scope = '' })
  }
  $skills = Join-Path $ClaudeDir 'skills'
  if (Test-Path -LiteralPath $skills) {
    foreach ($dir in @(Get-ChildItem -LiteralPath $skills -Directory -Force | Sort-Object Name)) {
      # Only a folder with its own SKILL.md is a skill; float.json's exclude list keeps one out on purpose.
      # Linux tells folders apart by case, so a Demo folder there is not the managed demo.
      $isManaged = if ($IsLinux) { $managed.skill -ccontains $dir.Name } else { $managed.skill -contains $dir.Name }
      if ($isManaged -or -not (Test-Path -LiteralPath (Join-Path $dir.FullName 'SKILL.md'))) { continue }
      $relative = "skills/$($dir.Name)/"
      if (@($Config.exclude | Where-Object { $relative.StartsWith("$_/", [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) { continue }
      $extras.Add([pscustomobject]@{ Kind = 'skill'; Name = $dir.Name; Scope = '' })
    }
  }
  return , $extras.ToArray()
}

function Get-ExtraKind([string] $Kind) {
  switch ($Kind) { 'plugin' { T 'Plugins' } 'mcp' { T 'MCP servers' } default { T 'Skills' } }
}

function Show-Extras {
  Section 'Also on this machine'
  $extras = Get-Extras
  if ($extras.Count -eq 0) { Ok 'nothing: everything here comes from float-ai'; return }
  $dropped = Get-Dropped
  foreach ($extra in $extras) { Say ("  {0,-7} {1}{2}" -f $extra.Kind, $extra.Name, $(if (Test-Dropped $extra $dropped) { '  (float-ai installed it; no longer in the repository)' } else { '' })) }
  Say (T 'Remove one with: {0}' @("float-ai extras <name>$(Get-ProjectArgument)"))
}

# ------------------------------------------------------------------ Copilot
# GitHub Copilot reads skills written as Claude Code's from a folder of its own. With the Copilot
# component chosen, install copies there the skills of the Claude Code folder that work outside
# it (manifest/copilot.json says which do not), records them, and takes them out when the
# component or the skill is no longer chosen. A skill of yours with the same name is left alone.
$CopilotDir = if ($env:FLOAT_COPILOT_DIR) { $env:FLOAT_COPILOT_DIR } else { Join-Path $HomeDir '.copilot' }
$CopilotSkip = (Read-Json (Join-Path $Root 'manifest/copilot.json'))['skip']

function Test-CopilotWanted { return -not $script:ProjectDir -and (Test-Chosen 'components' 'copilot' $false) }

# The names of the skills Copilot gets: float-ai's, chosen here and in the Claude Code folder.
function Get-CopilotSkillNames {
  if (-not (Test-CopilotWanted)) { return @() }
  $names = @(@(Get-RepoSkillNames | Where-Object { Test-Chosen 'skills' $_ }) + @($Catalog | Where-Object { Test-SkillWanted $_ } | ForEach-Object name) + @($GentleSkills))
  return @($names | Sort-Object -Unique | Where-Object { -not $CopilotSkip.Contains($_) -and (Test-Path -LiteralPath (Join-Path $ClaudeDir "skills/$_/SKILL.md") -PathType Leaf) })
}

# The skill $Name for Copilot: its Files, where they go (Target), how that differs (Diff), and
# whether what is there is Yours: a folder float-ai did not put there, with something else in it.
function Get-CopilotSkill([string] $Name) {
  $target = Join-Path $CopilotDir "skills/$Name"
  $files = Get-FolderFiles (Join-Path $ClaudeDir "skills/$Name")
  $diff = Get-FolderDiff $target $files
  $yours = (Get-InstalledRecord 'copilotSkills') -cnotcontains $Name -and (Test-Path -LiteralPath $target) -and ($diff.Changed.Count + $diff.Extra.Count) -gt 0
  return [pscustomobject]@{ Name = $Name; Label = "Copilot: $Name"; Files = $files; Target = $target; Diff = $diff; Yours = $yours }
}

function Install-ForCopilot {
  if ($script:ProjectDir) { return }
  $names = @(Get-CopilotSkillNames)
  $gone = @(Get-InstalledRecord 'copilotSkills' | Where-Object { $names -cnotcontains $_ })
  if ($names.Count + $gone.Count -eq 0) { return }
  Section 'Copilot'
  $ours = [System.Collections.Generic.List[string]]::new()
  foreach ($name in $names) {
    $item = Get-CopilotSkill $name
    if ($item.Yours) { Warn (T 'Copilot already has a skill of yours named {0}: left as it is' @($name)); continue }
    $ours.Add($name)
    if ($item.Diff.Changed.Count -eq 0) { Ok $name } else {
      Step (T 'copy skill {0} to {1}' @($name, (Format-Home (Join-Path $CopilotDir 'skills'))))
      if (-not $DryRun) { Write-GentleSkill $item }
    }
    Resolve-GentleExtras $item
  }
  foreach ($name in $gone) { if (-not (Remove-CopilotSkill $name)) { $ours.Add($name) } }
  if (-not $DryRun) { Write-InstalledRecord 'copilotSkills' $ours.ToArray() }
}

# Moves a skill float-ai put in Copilot's folder to the backups. $false when it is still there.
function Remove-CopilotSkill([string] $Name) {
  $source = Join-Path $CopilotDir "skills/$Name"
  if (-not (Test-Path -LiteralPath $source)) { return $true }
  Step (T 'move skill {0} to the backups' @("$Name (Copilot)"))
  if ($DryRun) { return $true }
  $target = (Get-BackupCopies (Get-BackupPath $source) -Folder).Next
  try {
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    Move-Item -LiteralPath $source -Destination $target -Force
    return $true
  }
  catch { Warn (T 'could not move skill {0} to the backups: {1}' @("$Name (Copilot)", $_.Exception.Message)); return $false }
}

# Doctor's part.
function Test-ForCopilot {
  $names = @(Get-CopilotSkillNames)
  if ($names.Count -eq 0) { return }
  Section 'Copilot'
  foreach ($name in $names) {
    $item = Get-CopilotSkill $name
    if ($item.Yours) { Ok (T '{0} (yours)' @($name)) }
    elseif ($item.Diff.Changed.Count -gt 0) { Drift-Note (T 'skill {0}: {1}' @($name, (T $(if (Test-Path -LiteralPath $item.Target) { 'differs' } else { 'missing' })))) }
    else { Ok $name }
  }
}

# ------------------------------------------------------------------ dropped
# float.local.json's `installed` records, per kind (plugins, mcp, skills), what float-ai installed in
# this scope. One the repository no longer lists is "dropped": install and doctor point it
# out, and install -Prune removes it, after a backup, as it deletes a file the repository no
# longer has. A kind's first record, made over a setup float-ai installed before it kept one,
# takes what the repository asks for that is here. After that a kind gains only what install
# itself installs, written as it installs it, so one installed by hand is never dropped.

function Test-InstalledRecord([string] $Kind) {
  $record = Get-Choice 'installed' $null
  return $record -is [System.Collections.IDictionary] -and $record.Contains($Kind) -and $record[$Kind] -is [System.Collections.IList]
}

function Get-InstalledRecord([string] $Kind) {
  if (-not (Test-InstalledRecord $Kind)) { return @() }
  return @($script:Local['installed'][$Kind] | Where-Object { $_ -is [string] })
}

# Writes $Kind's record, read again from the file first, so a record another process wrote
# (the install an upgrade starts) is kept.
function Write-InstalledRecord([string] $Kind, [string[]] $Names) { Write-InstalledValue $Kind ([string[]] @($Names | Sort-Object -Unique -CaseSensitive)) }
function Write-InstalledValue([string] $Kind, $Value) {
  $local = Read-Local $LocalPath
  $record = if ($local.Contains('installed') -and $local['installed'] -is [System.Collections.IDictionary]) { Copy-Dict $local['installed'] } else { [ordered]@{} }
  if ($record.Contains($Kind) -and (Same $record[$Kind] $Value)) { $script:Local = $local; return }
  $record[$Kind] = $Value
  $local['installed'] = $record
  Write-Json $LocalPath $local
  $script:Local = Read-Local $LocalPath
}

# Install's note of one plugin, server or skill it just installed, kept at once: a run that stops
# later still has it recorded. A kind with no record yet gets its first one at the end.
function Add-InstalledRecord([string] $Kind, [string] $Name) {
  if ($DryRun -or -not (Test-InstalledRecord $Kind)) { return }
  Write-InstalledRecord $Kind (@(Get-InstalledRecord $Kind) + $Name)
}

# The note dropped once a plugin, server or skill is removed: a later one of that name, such
# as a skill folder you make yourself, was not installed by float-ai and is never pruned.
function Remove-InstalledRecord([string] $Kind, [string] $Name) {
  if ($DryRun -or -not (Test-InstalledRecord $Kind)) { return }
  $names = @(Get-InstalledRecord $Kind)
  if ($names -cnotcontains $Name) { return }
  Write-InstalledRecord $Kind @($names | Where-Object { $_ -cne $Name })
}

# The end of install: each kind's record keeps only what is here now, and a kind with no
# record yet gets its first one. With -SkipPlugins the plugins' record is left as it is.
function Save-InstalledRecord {
  if ($DryRun) { return }
  $settings = Get-WantedSettings
  $skillsDir = Join-Path $ClaudeDir 'skills'
  $present = @{
    plugins = @((Get-InstalledPlugins).Keys)
    mcp = @((Get-MachineMcp).Keys)
    skills = @(if (Test-Path -LiteralPath $skillsDir) { Get-ChildItem -LiteralPath $skillsDir -Directory -Force | ForEach-Object Name })
  }
  $asked = @{
    plugins = @($settings['enabledPlugins'].Keys | Where-Object { $settings['enabledPlugins'][$_] })
    mcp = @((Get-WantedMcp).Keys)
    skills = @(@(Get-RepoSkillNames | Where-Object { Test-Chosen 'skills' $_ }) +
      @($Catalog | ForEach-Object { Resolve-Skill $_ } | Where-Object { Test-SkillWanted $_ } | ForEach-Object name))
  }
  # Gentle Shell's folder, for the whole machine. A first record takes only what shows float-ai
  # put it there: a skill folder with its source marker, a server as the repository writes it.
  if (-not $script:ProjectDir -and $GentleDir) {
    $base = Join-Path $GentleDir 'skills'
    $servers = Get-GentleServers
    $wanted = Get-WantedMcp
    $present['gentleSkills'] = @(if (Test-Path -LiteralPath $base) { Get-ChildItem -LiteralPath $base -Directory -Force | ForEach-Object Name })
    $present['gentleMcp'] = @(if ($null -ne $servers) { $servers.Keys })
    $asked['gentleSkills'] = @(Get-GentleWantedSkills | Where-Object { (Read-SourceMarker (Join-Path $base $_)).Count -gt 0 })
    $asked['gentleMcp'] = @(Get-GentleWantedMcp | Where-Object { $null -ne $servers -and $servers.Contains($_) -and (Test-GentleServerOurs $servers[$_] $wanted[$_]) })
  }
  foreach ($kind in 'plugins', 'mcp', 'skills', 'gentleSkills', 'gentleMcp') {
    if (-not $present.Contains($kind)) { continue }
    if ($kind -eq 'plugins' -and $SkipPlugins) { continue }
    $names = if (Test-InstalledRecord $kind) { @(Get-InstalledRecord $kind) } else { $asked[$kind] }
    Write-InstalledRecord $kind @($names | Where-Object { $present[$kind] -ccontains $_ })
  }
}

# The extras float-ai installed itself, by its record: what the repository dropped.
function Get-Dropped {
  $plugins = @(Get-InstalledRecord 'plugins')
  $mcp = @(Get-InstalledRecord 'mcp')
  $skills = @(Get-InstalledRecord 'skills')
  $extras = Get-Extras
  return , @($extras | Where-Object {
      ($_.Kind -eq 'plugin' -and $plugins -ccontains $_.Name) -or ($_.Kind -eq 'mcp' -and $mcp -ccontains $_.Name) -or
      ($_.Kind -eq 'skill' -and $skills -ccontains $_.Name)
    })
}

function Test-Dropped($Extra, $Dropped) {
  return @($Dropped | Where-Object { $_.Kind -eq $Extra.Kind -and $_.Name -ceq $Extra.Name }).Count -gt 0
}

# How many dropped items install -Prune could not remove: install then exits 1.
$script:PruneFailed = 0

# Install's part: say what the repository dropped, or remove it with -Prune.
function Resolve-Dropped {
  $all = Get-Dropped
  $dropped = @($all | Where-Object { -not $SkipPlugins -or $_.Kind -ne 'plugin' })
  if ($dropped.Count -eq 0) { return }
  Section 'No longer in the repository'
  if (-not $Prune) {
    foreach ($extra in $dropped) { Warn (T 'no longer in the repository: {0} {1} (use -Prune to remove it)' @($extra.Kind, $extra.Name)) }
    return
  }
  $script:PruneFailed += Remove-Extras @($dropped | ForEach-Object { "$($_.Kind):$($_.Name)" }) -BackupsSaid
}

# Whether $Item (Kind, Name) is installed here.
function Test-ItemHere($Item) {
  switch ($Item.Kind) {
    'plugin' { return @((Get-InstalledPlugins).Keys) -ccontains $Item.Name }
    'mcp' { return @((Get-MachineMcp).Keys) -ccontains $Item.Name }
    default { return Test-Path -LiteralPath (Join-Path $ClaudeDir "skills/$($Item.Name)/SKILL.md") }
  }
}

# Takes $Item (Kind, Name, Scope) off this machine, after a backup. $false when it is still here.
function Remove-Installed($Item) {
  switch ($Item.Kind) {
    'plugin' {
      # Every file the uninstall may change: the scope's settings and the list of installed plugins.
      foreach ($file in 'settings.json', 'settings.local.json') { Backup (Join-Path $ClaudeDir $file) }
      Backup (Join-Path $PluginsDir 'installed_plugins.json')
      Invoke-Claude @('plugin', 'uninstall', $Item.Name, '--scope', $Item.Scope, '--keep-data')
    }
    'mcp' {
      $file = Get-McpFile
      Backup $file
      if ($script:ProjectDir) {
        Step (T 'remove {0} from .mcp.json' @($Item.Name))
        if (-not $DryRun) { $json = Read-Json $file; $json['mcpServers'].Remove($Item.Name); Write-Json $file $json }
      } else { Invoke-Claude @('mcp', 'remove', $Item.Name, '--scope', 'user') }
    }
    'skill' {
      Step (T 'move skill {0} to the backups' @($Item.Name))
      if (-not $DryRun) {
        # Kept under its own path, so a project's skill shows which project it came from.
        $source = Join-Path $ClaudeDir "skills/$($Item.Name)"
        # A folder of that name already moved in this run (removed, made again, removed) keeps its place.
        $target = (Get-BackupCopies (Get-BackupPath $source) -Folder).Next
        # A move that fails, even partway (a copy to another drive that stops), is a failure:
        # it is counted, the record keeps the name, and the next name still runs.
        try {
          New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
          Move-Item -LiteralPath $source -Destination $target -Force
        }
        catch { Warn (T 'could not move skill {0} to the backups: {1}' @($Item.Name, $_.Exception.Message)); return $false }
      }
    }
  }
  if ($DryRun) { return $true }
  if (Test-ItemHere $Item) { Warn (T '{0} {1} is still here' @($Item.Kind, $Item.Name)); return $false }
  Remove-InstalledRecord @{ plugin = 'plugins'; mcp = 'mcp'; skill = 'skills' }[$Item.Kind] $Item.Name
  Ok (T 'removed {0} {1}' @($Item.Kind, $Item.Name))
  return $true
}

# Removes each named extra: a plugin is uninstalled (its data kept), an MCP server removed,
# a skill folder moved to the backups. A name may carry its kind: plugin:, mcp: or skill:.
# -BackupsSaid: the caller already said where backups go. Returns how many could not be removed.
function Remove-Extras([string[]] $Only, [switch] $BackupsSaid) {
  $extras = Get-Extras
  $managed = Get-ManagedNames
  $failed = 0
  $backups = [bool] $BackupsSaid
  $done = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  foreach ($name in $Only) {
    Enter-LiveItem $name
    $kind, $bare = if ($name -match '^(plugin|mcp|skill):(.+)$') { $Matches[1], $Matches[2] } else { '', $name }
    $found = @($extras | Where-Object { $_.Name -eq $bare -and (-not $kind -or $_.Kind -eq $kind) })
    if ($found.Count -eq 0) { Warn (T '{0} is not something float-ai leaves unmanaged here (see float-ai extras)' @($name)); $failed++; continue }
    # What float-ai manages under that name, in any case and of the kind typed, if one was.
    $owned = @(foreach ($k in 'plugin', 'mcp', 'skill') {
        if ($kind -and $k -ne $kind) { continue }
        foreach ($m in $managed[$k]) { if ($m -eq $bare) { [pscustomobject]@{ Kind = $k; Name = $m } } }
      })
    $list = @(@($found | ForEach-Object { "$($_.Kind) $($_.Name)" }) + @($owned | ForEach-Object { "$($_.Kind) $($_.Name) (managed by float-ai)" })) -join ', '
    # A name in two kinds, counting what float-ai manages, needs its kind, whatever the case it was typed in.
    if (@(@($found) + @($owned) | ForEach-Object Kind | Sort-Object -Unique).Count -gt 1) {
      Warn (T '{0} names more than one thing here ({1}): add the kind, such as {2}' @($name, $list, (Format-Argument "$($found[0].Kind):$($found[0].Name)"))); $failed++; continue
    }
    # Within one kind, names may differ only in case (keys in a JSON file, folders on Linux): the one typed exactly wins.
    if ($found.Count -gt 1) { $exact = @($found | Where-Object { $_.Name -ceq $bare }); if ($exact.Count -gt 0) { $found = $exact } }
    if ($found.Count -gt 1) {
      Warn (T '{0} names more than one thing here ({1}): type one exactly: {2}' @($name, $list, (@($found | ForEach-Object { Format-Argument "$($_.Kind):$($_.Name)" }) -join ', '))); $failed++; continue
    }
    $extra = $found[0]
    # When float-ai manages that name in some case, only the extra's exact name removes the extra.
    if ($owned.Count -gt 0 -and $extra.Name -cne $bare) {
      Warn (T '{0} names more than one thing here ({1}): to remove {2} {3}, type {4}' @($name, $list, $extra.Kind, $extra.Name, (Format-Argument "$($extra.Kind):$($extra.Name)"))); $failed++; continue
    }
    # A name given twice is removed once.
    if (-not $done.Add("$($extra.Kind):$($extra.Name)")) { continue }
    if (-not $DryRun -and -not $backups) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)); $backups = $true }
    if (-not (@(Remove-Installed $extra)[-1])) { $failed++ }
  }
  return $failed
}

function Show-List {
  $settings = Get-RepoSettings
  $plugins = @($settings.enabledPlugins.Keys | Sort-Object)
  $repoSkills = @(Get-RepoSkillNames)
  $models = Get-WantedModels
  $mcp = @((Get-RepoMcp).Keys)
  # One name column for every section, wide enough for the longest name (plugin ids aside).
  $width = [Math]::Min(28, 2 + (@(@($Catalog | ForEach-Object name) + $repoSkills + @($models.Keys) + $mcp + @('Permissions') | ForEach-Object { "$_".Length }) | Measure-Object -Maximum).Maximum)
  $row = { param($Name, $Text, $Pad = $width) Say (("  {0,-$Pad} {1}" -f $Name, $Text).TrimEnd()) }
  if ($plugins.Count -gt 0) {
    Section 'Plugins and mods (manifest/settings.json)'
    $pad = [Math]::Min(48, 2 + ($plugins | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
    foreach ($id in $plugins) {
      $state = if (-not $settings.enabledPlugins[$id]) { 'off' } elseif (-not (Test-Chosen 'plugins' $id)) { 'not selected' } elseif (Test-PluginInstalled $id) { 'installed' } else { 'not installed' }
      & $row $id (T $state) $pad
    }
  }
  if ($Catalog.Count -gt 0) {
    Section 'Skills from their repositories (manifest/skills.json)'
    foreach ($entry in $Catalog) {
      $skill = Resolve-Skill $entry
      $state = T (Get-SkillState $skill)
      if (-not (Test-SkillWanted $skill)) { $state = T 'not selected' }
      elseif (-not $Offline) {
        $latest = Get-LatestRef $skill.repo
        if ($latest -and $latest -ne $skill.ref) { $state = "$([char] 0x2605) $(T 'update {0}' @($latest.Substring(0, 7)))" }
      }
      & $row $skill.name ("{0,-14} {1}  {2}" -f $state, $skill.ref.Substring(0, 7), $(if ($script:SkillText.Contains($skill.name)) { $script:SkillText[$skill.name] } else { $skill.description }))
      & $row '' (Paint faint (Format-Home ($skill.repo -replace '\.git$', '')))
    }
  }
  if ($repoSkills.Count -gt 0) {
    Section 'Skills kept in this repository (claude/skills)'
    foreach ($name in $repoSkills) { & $row $name $(if (Test-Chosen 'skills' $name) { Paint muted (Get-SkillDescription $name) } else { T 'not selected' }) }
  }
  Section (T 'Subagent models (preset: {0})' @(Get-ModelPreset))
  foreach ($name in @($models.Keys)) { & $row $name "$($models[$name].model) $(Get-Effort $models[$name])" }
  if ($mcp.Count -gt 0) {
    Section 'MCP servers (manifest/mcp.json)'
    foreach ($name in $mcp) { & $row $name $(if (Test-Chosen 'mcp' $name) { '' } else { T 'not selected' }) }
  }
  Section 'Your choices'
  & $row (T 'Persona') (Get-Persona)
  & $row (T 'Responses') (Get-Verbosity)
  & $row (T 'Permissions') (Get-PermissionMode)
  # float.local.json may hold only the menu language or skill updates (skillRefs): nothing chosen yet.
  if (-not @('components', 'mcp', 'plugins', 'skills' | Where-Object { $script:Local.Contains($_) })) {
    Say 'Nothing chosen in float.local.json: everything in the repository is selected. Run float-ai setup to choose.'
  }
  Show-Tools
}

# ------------------------------------------------------------------ tools
# manifest/tools.json lists the programs the setup uses, how to read their version,
# where their newest version is published and how to update them.

# One that only plugins need (plugins) is there while one of them is selected.
function Get-Tools {
  $listed = (Get-RepoSettings)['enabledPlugins']
  return @((Read-Json (Join-Path $Root 'manifest/tools.json'))['tools'] | Where-Object { -not $_.Contains('plugins') -or @($_.plugins | Where-Object { Test-Chosen 'plugins' $_ ([bool] $listed[$_]) }).Count -gt 0 })
}

# -1, 0 or 1, comparing dotted version numbers part by part.
function Compare-Version([string] $A, [string] $B) {
  $left = @($A.Split('.') | ForEach-Object { [long] $_ })
  $right = @($B.Split('.') | ForEach-Object { [long] $_ })
  for ($i = 0; $i -lt [Math]::Max($left.Count, $right.Count); $i++) {
    $x = if ($i -lt $left.Count) { $left[$i] } else { 0 }
    $y = if ($i -lt $right.Count) { $right[$i] } else { 0 }
    if ($x -ne $y) { return [Math]::Sign($x - $y) }
  }
  return 0
}

# The folder of a tool that is an npm package without a command (package): the one npm
# installed for the whole machine, or $null.
function Get-ToolPackage($Tool) {
  $root = Get-NpmRoot
  if (-not $root) { return $null }
  $folder = Join-Path $root $Tool.package
  if (Test-Path -LiteralPath (Join-Path $folder 'package.json') -PathType Leaf) { return $folder }
  return $null
}

function Test-ToolHere($Tool) {
  if ($Tool.Contains('package')) { return $null -ne (Get-ToolPackage $Tool) }
  return Test-Tool $Tool.name
}

function Get-ToolVersion($Tool) {
  if ($Tool.Contains('package')) {
    $folder = Get-ToolPackage $Tool
    if (-not $folder) { return $null }
    $version = try { [string] (Read-Json (Join-Path $folder 'package.json'))['version'] } catch { '' }
    return $(if ($version -match '^\d+(\.\d+)+$') { $version } else { $null })
  }
  if (-not (Test-Tool $Tool.name) -or -not $Tool.Contains('version')) { return $null }
  $argv = @($Tool.version)
  $rest = @($argv | Select-Object -Skip 1)
  $out = @(& $argv[0] @rest 2>$null) -join ' '
  $match = [regex]::Match($out, '\d+(\.\d+)+')
  if ($match.Success) { return $match.Value } else { return $null }
}

# The newest published version, or $null when it is not known, cannot be reached or -Offline.
$script:ToolLatest = @{}
function Get-ToolLatest($Tool) {
  if ($Offline -or -not $Tool.Contains('latest')) { return $null }
  if ($script:ToolLatest.ContainsKey($Tool.name)) { return $script:ToolLatest[$Tool.name] }
  $source = $Tool.latest
  $latest = $null
  if ($source.Contains('npm') -and (Test-Tool 'npm')) {
    $out = @(npm view $source.npm version 2>$null)
    if ($LASTEXITCODE -eq 0 -and $out.Count -gt 0) { $latest = "$($out[-1])".Trim() }
  } elseif ($source.Contains('github') -and (Test-Tool 'git')) {
    $tags = @(git ls-remote --tags --refs "https://github.com/$($source.github).git" 2>$null)
    foreach ($line in $tags) {
      $match = [regex]::Match($line, 'refs/tags/v?(\d+(\.\d+)+)$')
      if ($match.Success -and (-not $latest -or (Compare-Version $match.Groups[1].Value $latest) -gt 0)) { $latest = $match.Groups[1].Value }
    }
  }
  if ($latest -and $latest -notmatch '^\d+(\.\d+)+$') { $latest = $null }
  $script:ToolLatest[$Tool.name] = $latest
  return $latest
}

# The update command for this platform, or $null when the tool is updated by hand.
function Get-ToolUpdate($Tool) {
  if (-not $Tool.Contains('update')) { return $null }
  $key = if ($IsWindows) { 'windows' } else { 'other' }
  if (-not $Tool.update.Contains($key)) { return $null }
  $command = [string[]] @($Tool.update[$key])
  # gentle-ai is a program install brings: before its first run it is called where it is.
  if ($command[0] -eq 'gentle-ai' -and ($env:FLOAT_GENTLE_AI -or -not (Test-Tool 'gentle-ai'))) {
    $program = Find-GentleAi
    if (-not $program) { return $null }
    $command[0] = $program
  }
  return , $command
}

# Whether updating $Tool now closes programs that are running: on Windows gentle-ai stops every engram,
# the ones other Claude sessions and apps are using too, before it replaces the file.
function Get-ToolClosing($Tool) {
  if (-not $IsWindows -or -not $Tool.Contains('closesOnWindows')) { return $false }
  return $null -ne (Get-Process -Name $Tool.closesOnWindows -ErrorAction SilentlyContinue | Select-Object -First 1)
}

function Get-ToolState($Tool) {
  $installed = Get-ToolVersion $Tool
  $found = Test-ToolHere $Tool
  $latest = if ($found) { Get-ToolLatest $Tool } else { $null }
  $status = if (-not $found) { 'missing' }
    elseif ($installed -and $latest -and (Compare-Version $latest $installed) -gt 0) { 'update' }
    elseif ($installed -and $latest) { 'latest' }
    else { 'unknown' }
  return [pscustomobject]@{ Tool = $Tool; Name = $Tool.name; Installed = $installed; Latest = $latest; Status = $status; Command = (Get-ToolUpdate $Tool); Closing = (Get-ToolClosing $Tool) }
}

function Format-ToolState($State) {
  switch ($State.Status) {
    'missing' { return T 'missing: install with {0}' @($State.Tool.install) }
    'update' { return T '{0} -> {1} available' @($State.Installed, $State.Latest) }
    'latest' { return T '{0}, the latest' @($State.Installed) }
    default { return "$(if ($State.Installed) { $State.Installed } else { T 'installed' })$(if ($Offline) { '' } else { T ', newest version not checked' })" }
  }
}

function Show-Tools {
  Section 'Tools (manifest/tools.json)'
  foreach ($tool in Get-Tools) {
    $state = Get-ToolState $tool
    $line = "  {0,-12} {1}" -f $state.Name, (Format-ToolState $state)
    if ($state.Status -eq 'update') { Say (Paint ok $line) } else { Say $line }
  }
  Say (T 'Update one with: {0}' @('float-ai tools <name>'))
}

# Runs each named tool's update command. Returns how many failed.
function Update-Tools([string[]] $Only, [switch] $Upgrading) {
  $failed = 0
  # Whatever happens, an attempted update makes the saved check stale: the menu drops its star.
  try {
    foreach ($tool in Get-Tools) {
      if ($Only -notcontains $tool.name) { continue }
      Enter-LiveItem $tool.name
      $command = Get-ToolUpdate $tool
      if (-not (Test-ToolHere $tool)) { Warn (T '{0} is not installed: {1}' @($tool.name, $tool.install)); $failed++; continue }
      if ($null -eq $command) {
        $hint = if ($tool.Contains('updateHint')) { $tool.updateHint } else { 'update it by hand' }
        Warn (T '{0} has no update command here: {1}' @($tool.name, (T $hint)))
        continue
      }
      $before = Get-ToolVersion $tool
      Step ($command -join ' ')
      if (Get-ToolClosing $tool) { Warn (T 'this closes {0} in every program that has it open: restart Claude Code and those programs afterwards' @($tool.name)) }
      if ($DryRun) { continue }
      $saved = @{}
      foreach ($name in @($GentleAiEnv.Keys)) { $saved[$name] = [Environment]::GetEnvironmentVariable($name); [Environment]::SetEnvironmentVariable($name, $GentleAiEnv[$name]) }
      try { $code = @(Invoke-Program $command)[-1] }
      finally { foreach ($name in @($saved.Keys)) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) } }
      if ($code -ne 0) { Warn (T '{0} update failed (exit {1})' @($tool.name, $code)); $failed++; continue }
      $after = Get-ToolVersion $tool
      $latest = Get-ToolLatest $tool
      # An updater can exit 0 without updating the copy on the PATH: say so instead of ok.
      if ($after -and $latest -and (Compare-Version $latest $after) -gt 0) { Warn (T '{0} is still at {1} after the update (newest: {2})' @($tool.name, $after, $latest)); $failed++; continue }
      if ($after -and $after -ne $before) { Ok "$($tool.name) $before $([char] 0x2192) $after" } else { Ok "$($tool.name) $after" }
      # What Claude Code has of Gentle Shell is a copy: only an install brings the new one.
      if ($tool.name -eq 'gentle-pi' -and -not $Upgrading) { Say (T 'Bring it to Claude Code with: {0}' @('float-ai install')) }
    }
    foreach ($name in @($Only)) { if (-not (@(Get-Tools) | Where-Object { $_.name -eq $name })) { Warn (T 'unknown tool: {0}' @($name)); $failed++ } }
  }
  finally { if (@($Only).Count -gt 0) { Clear-UpdateCache } }
  return $failed
}

# ------------------------------------------------------------------ doctor

function Test-All {
  $script:Drift = 0
  Section 'Tools'
  foreach ($tool in Get-Tools) {
    if ($tool.Contains('package') -and -not (Test-ToolHere $tool)) { continue }
    if (-not (Test-ToolHere $tool)) { Drift-Note (T 'missing {0}, needed by {1}. Install: {2}' @($tool.name, (T $tool.neededBy), $tool.install)); continue }
    $state = Get-ToolState $tool
    if ($state.Status -eq 'update') { Update-Note (T '{0}: update available {1} {2} {3}' @($tool.name, $state.Installed, [char] 0x2192, $state.Latest)) "float-ai tools $($tool.name)" }
    else { Ok "$($tool.name) $($state.Installed)" }
  }

  Section 'Files'
  $repoFiles = Get-ManagedFiles $RepoClaude
  $machineFiles = Get-MachineFiles
  if ($repoFiles -contains 'CLAUDE.md' -and (Test-ClaudeMdBroken)) { Drift-Note $BrokenSection }
  foreach ($relative in $repoFiles) {
    $target = Join-Path $ClaudeDir $relative
    if (-not (Test-Path -LiteralPath $target)) { Drift-Note (T 'missing on this machine: {0}' @($relative)); continue }
    if (-not (Test-FileMatches $relative)) { Drift-Note (T 'differs: {0}' @($relative)) }
  }
  foreach ($relative in $machineFiles) {
    if ($repoFiles -notcontains $relative) { Drift-Note (T 'only on this machine: {0}' @($relative)) }
  }
  $rules = Get-GentleRuleFiles
  foreach ($relative in @($rules.Keys)) {
    $target = Join-Path $ClaudeDir $relative
    if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { Drift-Note (T 'missing on this machine: {0}' @($relative)) }
    elseif ((Read-Text $target) -cne $rules[$relative]) { Drift-Note (T 'differs: {0}' @($relative)) }
  }
  foreach ($relative in (Get-StaleRuleFiles $rules)) { Drift-Note (T 'only on this machine: {0}' @($relative)) }
  Show-GentleRulesMissing
  Ok (T '{0} files checked' @($repoFiles.Count + $rules.Count))

  Section 'Settings'
  $repo = Get-WantedSettings
  foreach ($target in (Get-SettingsTargets)) {
    $machine = Read-Json (Join-Path $ClaudeDir $target.File)
    $wanted = $target.Wanted
    $label = if ($script:ProjectDir) { $target.File -replace '\.json$', '' } else { 'settings' }
    # What an install would leave there, so what is yours is no difference.
    $merged = Merge-Settings $machine $target
    if ($target.OnlyMode) {
      $mode = { param($Settings) if ($Settings['permissions'] -is [System.Collections.IDictionary]) { $Settings['permissions']['defaultMode'] } }
      $want = & $mode $merged
      if ((& $mode $machine) -ne $want) { Drift-Note (T '{0} differs' @("$label.permissions.defaultMode")) } elseif ($null -ne $want) { Ok "$label.permissions.defaultMode" }
    }
    # Gentle Shell's variables: with its package, as install sets them; without it (a run
    # from a terminal), each one set must still name a file that is there.
    if ($target.Contains('Env')) {
      $have = if ($machine.Contains('env') -and $machine['env'] -is [System.Collections.IDictionary]) { $machine['env'] } else { [ordered]@{} }
      foreach ($name in @($GentleEnv.Keys)) {
        $value = if ($have.Contains($name)) { [string] $have[$name] } else { $null }
        if ($null -ne $target.Env -and $target.Env.Contains($name)) {
          $want = $target.Env[$name]
          if ($null -eq $want -and (Test-Chosen 'components' 'workflow')) { Warn (T 'Gentle Shell has no {0} that Claude Code can use' @($GentleEnv[$name])) }
          if ($value -ne $want) { Drift-Note (T '{0} differs' @("$label.env.$name")); continue }
        }
        if ($null -eq $value) { continue }
        if (Test-Path -LiteralPath $value -PathType Leaf) { Ok "$label.env.$name" }
        else { Drift-Note (T '{0} names a file that is not there: {1} (the next install fixes it)' @("$label.env.$name", $value)) }
      }
      foreach ($name in @($GentleAiEnv.Keys) + 'FLOAT_MODS_LANG') {
        if ($null -eq $target.Env -or -not $target.Env.Contains($name)) { continue }
        $value = if ($have.Contains($name)) { [string] $have[$name] } else { $null }
        if ($value -ne $target.Env[$name]) { Drift-Note (T '{0} differs' @("$label.env.$name")) } else { Ok "$label.env.$name" }
      }
    }
    foreach ($key in @($Config.settings.replace) + @($Config.settings.defaults) + @($Config.settings.merge)) {
      if (-not $wanted.Contains($key) -or ($target.OnlyMode -and $key -eq 'permissions')) { continue }
      if (-not $machine.Contains($key) -or -not (Same $machine[$key] $merged[$key])) { Drift-Note (T '{0} differs' @("$label.$key")) } else { Ok "$label.$key" }
    }
    foreach ($key in $Config.settings.union) {
      if (-not $wanted.Contains($key)) { continue }
      $have = if ($machine.Contains($key)) { $machine[$key] } else { [ordered]@{} }
      $bad = @($wanted[$key].Keys | Where-Object { -not $have.Contains($_) -or -not (Same $have[$_] $wanted[$key][$_]) })
      if ($bad.Count -gt 0) { Drift-Note (T '{0} differs: {1}' @("$label.$key", ($bad -join ', '))) } else { Ok "$label.$key" }
    }
    # A Gentle AI hook whose program is gone: install's copy deleted, or a folder Gentle Shell replaced.
    if ($machine.Contains('hooks')) {
      foreach ($program in (Get-GentleAiHookPrograms $machine['hooks'])) {
        if (-not (Test-Path -LiteralPath $program -PathType Leaf)) { Drift-Note (T "Gentle AI's hooks run {0}, which is not there (the next install fixes it)" @(Format-Home $program)) }
      }
    }
    # Gentle AI's rules call gentle-ai by name: without it on the PATH its review never starts.
    if (-not $script:ProjectDir -and (Get-GentleAiOutput) -and -not (Get-Command 'gentle-ai' -CommandType Application, ExternalScript -ErrorAction SilentlyContinue)) {
      Warn (T "gentle-ai is not on your PATH, so Gentle AI's review cannot run: add {0} to it, or run float-ai install" @((Get-LinkTarget).Bin))
    }
    # Without install's copy, Gentle AI's hooks call the installer itself (Get-GentleAiOutput).
    if ((Get-GentleAiOutput) -and $script:GentleAiRun.Bin) {
      $copy = Get-GentleAiCopyPath $script:GentleAiRun.Bin
      if (-not (Test-GentleAiOnPath $script:GentleAiRun.Bin) -and (Get-GentleAiHookTarget $script:GentleAiRun.Bin) -ne $copy) { Drift-Note (T "Gentle AI's hooks run its installer {0} because its copy {1} is not there (the next install writes it)" @((Format-Home $script:GentleAiRun.Bin), (Format-Home $copy))) }
    }
  }

  Section 'MCP servers'
  $machineMcp = Get-MachineMcp
  $repoMcp = Get-WantedMcp
  foreach ($name in @($repoMcp.Keys)) {
    if (-not $machineMcp.Contains($name)) { Drift-Note (T 'missing MCP server: {0}' @($name)); continue }
    if (-not (Same (Complete-McpType (Export-Mcp ([ordered]@{ $name = $machineMcp[$name] }))[$name]) (Complete-McpType $repoMcp[$name]))) { Drift-Note (T 'MCP server differs: {0}' @($name)) } else { Ok $name }
  }

  Section 'Skills from their repositories'
  foreach ($entry in $Catalog) {
    $skill = Resolve-Skill $entry
    if (-not (Test-SkillWanted $skill)) { continue }
    $state = Get-SkillState $skill
    if ($state -ne 'ok') { Drift-Note (T 'skill {0}: {1}' @($skill.name, (T $state))); continue }
    if ($Offline) { Ok $skill.name; continue }
    $latest = Get-LatestRef $skill.repo
    if ($null -eq $latest) { Warn (T 'skill {0}: could not reach {1}' @($skill.name, $skill.repo)) }
    elseif ($latest -ne $skill.ref) { Update-Note (T 'skill {0}: update available {1} {2} {3}' @($skill.name, $skill.ref.Substring(0, 7), [char] 0x2192, $latest.Substring(0, 7))) "float-ai skills $($skill.name)$(Get-ProjectArgument)" }
    else { Ok (T '{0} (latest)' @($skill.name)) }
  }

  Test-Gentle
  Test-ForCopilot

  Section 'Plugins'
  foreach ($id in @($repo.enabledPlugins.Keys)) {
    if (-not $repo.enabledPlugins[$id]) { continue }
    if (Test-PluginInstalled $id) { Ok $id } else { Drift-Note (T 'not installed: {0}' @($id)) }
  }

  # Differences: what float-ai installed and the repository dropped.
  $dropped = Get-Dropped
  if ($dropped.Count -gt 0) {
    Section 'No longer in the repository'
    foreach ($extra in $dropped) { Drift-Note (T 'no longer in the repository: {0} {1} ({2} removes it)' @($extra.Kind, $extra.Name, "float-ai install -Prune$(Get-ProjectArgument)")) }
  }

  # Not differences: things this machine has on its own. Shown so they can be removed on purpose.
  $extras = Get-Extras
  $extras = @($extras | Where-Object { -not (Test-Dropped $_ $dropped) })
  if ($extras.Count -gt 0) {
    Section 'Also on this machine'
    # On the menu's page, only what there is; in the listing, the command that removes each one.
    if ($script:Collecting) { foreach ($extra in $extras) { Say ((Paint muted "  $($extra.Name)") + ' ' + (Paint faint "($(Get-ExtraKind $extra.Kind))")) } }
    else { foreach ($extra in $extras) { Say ((Paint muted "  $($extra.Kind) $($extra.Name)") + ' ' + (Paint faint "(float-ai extras $(Format-Argument "$($extra.Kind):$($extra.Name)")$(Get-ProjectArgument))")) } }
  }

  if ($script:Drift -eq 0) { Done 'In sync.' }
  else {
    $count = T '{0} difference(s).' @($script:Drift)
    $hint = T "'install' brings the machine to the repo; 'export' brings the repo to the machine."
    if ($script:Events) { Write-Event 'done' "$count $hint" }
    else { Write-Host ''; Write-Row ('  ' + (Paint warn $count -Bold) + ' ' + (Paint muted $hint)) 2 }
  }
}

# ------------------------------------------------------------------ menus
# Arrow keys (or j/k) move, space marks, enter confirms, esc goes back. FLOAT_KEYS
# (comma-separated: Up, Down, Space, Enter, Escape, A, N) feeds the keys instead of the
# keyboard, so the menus can be driven by tests.

$script:KeyQueue = [System.Collections.Generic.Queue[string]]::new()
if ($env:FLOAT_KEYS) { foreach ($key in $env:FLOAT_KEYS.Split(',')) { $script:KeyQueue.Enqueue($key.Trim()) } }
$script:Scripted = $script:KeyQueue.Count -gt 0
# Set while the menu waits for the background update check's answer (Start-UpdateCheck),
# which is started once per run at most.
$script:WatchCache = $false
$script:CheckStarted = $false

function Read-MenuKey {
  if ($script:Scripted) {
    if ($script:KeyQueue.Count -eq 0) { throw 'FLOAT_KEYS ran out of keys' }
    return $script:KeyQueue.Dequeue()
  }
  # While the background update check runs, look for its answer between keys.
  if ($script:WatchCache) {
    while (-not [Console]::KeyAvailable) {
      Start-Sleep -Milliseconds 150
      $before = $script:CacheStamp
      [void] (Get-UpdateCache)
      if ($script:CacheStamp -ne $before) { $script:WatchCache = $false; return 'Refresh' }
    }
  }
  $key = [Console]::ReadKey($true)
  switch ($key.Key) {
    'UpArrow' { return 'Up' }
    'K' { return 'Up' }
    'DownArrow' { return 'Down' }
    'J' { return 'Down' }
    'Spacebar' { return 'Space' }
    'Enter' { return 'Enter' }
    'Escape' { return 'Escape' }
    'A' { return 'A' }
    'N' { return 'N' }
    'PageDown' { return 'PageDown' }
    'PageUp' { return 'PageUp' }
  }
  return ''
}

# $Badge: a short colored mark drawn after the label, such as an update star.
function New-Option([string] $Value, [string] $Label, [string] $Hint = '', [string] $Detail = '', [string] $Group = '', [string] $Badge = '') {
  return [pscustomobject]@{ Value = $Value; Label = $Label; Hint = $Hint; Detail = $Detail; Group = $Group; Badge = $Badge }
}

# Setup's progress, shown above each of its screens: @(step, total), or $null outside setup.
$script:Progress = $null

# Splits $Text into lines of at most $Width characters.
function Format-Wrap([string] $Text, [int] $Width = 72, [switch] $Break) {
  $lines = [System.Collections.Generic.List[string]]::new()
  $line = ''
  $words = @($Text -split '\s+' | Where-Object { $_ })
  # -Break cuts a word longer than a line (a path) into pieces that fit.
  if ($Break -and $Width -gt 0) {
    $words = @(foreach ($word in $words) { for ($i = 0; $i -lt $word.Length; $i += $Width) { $word.Substring($i, [Math]::Min($Width, $word.Length - $i)) } })
  }
  foreach ($word in $words) {
    if ($line -and ($line.Length + 1 + $word.Length) -gt $Width) { $lines.Add($line); $line = $word }
    else { $line = if ($line) { "$line $word" } else { $word } }
  }
  if ($line) { $lines.Add($line) }
  return , $lines.ToArray()
}

# The menus draw a whole screen into this buffer, then show it at once (no flicker).
$script:Frame = [System.Text.StringBuilder]::new()
# Where the current screen sits, shown in its header: @('Set up') and so on. Empty: the main menu.
$script:Crumbs = @()
# Setup's step names, shown with the progress.
$script:StepNames = @()

function Add-Line([string] $Text = '') { [void] $script:Frame.AppendLine($Text) }

function Show-Frame {
  $text = $script:Frame.ToString()
  [void] $script:Frame.Clear()
  if ($script:Scripted -or [Console]::IsOutputRedirected) { [Console]::Out.Write($text); return }
  # Hide the cursor, home, draw over the old screen line by line, then clear what is left below.
  # At most one line less than the window holds: a taller frame would scroll at every key.
  $lines = @($text -split "`r?`n")
  $limit = (Get-ScreenHeight) - 1
  if ($lines.Count - 1 -gt $limit) { $lines = @($lines[0..($limit - 1)]) + '' }
  [Console]::Out.Write("$Esc[?25l$Esc[H" + (($lines | ForEach-Object { "$_$Esc[K" }) -join "`n") + "$Esc[J")
}

# The cursor again, before results print or a program asks something (Show-Frame hides it).
function Show-Cursor {
  if ($script:Scripted -or [Console]::IsOutputRedirected) { return }
  [Console]::Out.Write("$Esc[?25h")
}

function Clear-Screen {
  if ($script:Scripted -or [Console]::IsOutputRedirected) { return }
  [Console]::Out.Write("$Esc[H$Esc[2J$Esc[3J")
}

$Logo = @(
  '█▀▀ █   █▀█ ▄▀█ ▀█▀ ▄▄ ▄▀█ █'
  '█▀  █▄▄ █▄█ █▀█  █     █▀█ █'
)

# This checkout's branch and commit, as "main @ 778a520", or '' when it is not a git checkout.
$script:Version = $null
function Get-FloatVersion {
  if ($null -ne $script:Version) { return $script:Version }
  $script:Version = ''
  if (Test-Path -LiteralPath (Join-Path $Root '.git')) {
    $commit = "$(& git -C $Root rev-parse --short HEAD 2>$null)".Trim()
    $branch = "$(& git -C $Root rev-parse --abbrev-ref HEAD 2>$null)".Trim()
    if ($commit) { $script:Version = if ($branch -and $branch -ne 'HEAD') { "$branch @ $commit" } else { "@ $commit" } }
  }
  return $script:Version
}

# $Left and $Right on one line $Width wide, $Right flush right. $Right is left out when both
# do not fit, and $Left is then cut (losing its colors) if it alone does not.
function Join-Row([string] $Left, [string] $Right, [int] $Width) {
  $gap = $Width - (Get-VisibleLength $Left) - (Get-VisibleLength $Right)
  if ($Right -and $gap -ge 2) { return $Left + (' ' * $gap) + $Right }
  if ((Get-VisibleLength $Left) -le $Width) { return $Left }
  return Paint muted (Limit-Text ($Left -replace "$Esc\[[0-9;]*m", '') $Width)
}

# ------------------------------------------------------------------ update check
# check-updates asks git, the tools' sources and the skills' repositories what is newer, and
# saves the answer in float.cache.json (not committed; in FLOAT_STATE_DIR when set). The menu starts it in the background
# when the saved answer is missing or older than $CheckEvery, and draws again when it lands.

$CachePath = Join-Path $StateDir 'float.cache.json'
$CheckEvery = [TimeSpan]::FromHours(6)
$script:CacheRead = $null
$script:CacheStamp = [datetime]::MinValue

# The saved answer, read again only when the file changed; $null when there is none.
function Get-UpdateCache {
  if (-not (Test-Path -LiteralPath $CachePath)) { $script:CacheRead = $null; return $null }
  $stamp = (Get-Item -LiteralPath $CachePath).LastWriteTimeUtc
  if ($stamp -ne $script:CacheStamp) {
    $script:CacheStamp = $stamp
    $script:CacheRead = try { Read-Json $CachePath } catch { $null }
  }
  return $script:CacheRead
}

# What the saved answer says about one kind: 'floatAi' (commits behind, or $null), 'tools'
# or 'skills' (names; skills only when the answer was for this scope).
function Get-CachedUpdates([string] $Kind) {
  # A file of another shape (edited by hand) counts as no answer.
  $cache = Get-UpdateCache
  if ($cache -isnot [System.Collections.IDictionary] -or -not $cache.Contains($Kind)) { return $null }
  $value = $cache[$Kind]
  if ($Kind -eq 'floatAi') {
    if ($value -isnot [System.Collections.IDictionary] -or -not $value.Contains('behind')) { return $null }
    $behind = $value['behind']
    return $(if ($behind -is [int] -or $behind -is [long]) { [int] $behind } else { $null })
  }
  if ($value -isnot [System.Collections.IList] -or $value -is [string]) { return $null }
  if ($Kind -eq 'skills' -and [string] $cache['scope'] -ne [string] $script:ProjectDir) { return $null }
  return , @($value | Where-Object { $_ -is [string] })
}

# The header's word on float-ai itself: up to date, an update, or '' when nobody checked yet.
function Get-UpdateStatus {
  $behind = Get-CachedUpdates 'floatAi'
  if ($null -eq $behind) { return '' }
  if ($behind -gt 0) { return Paint warn "$([char] 0x2605) $(T 'update available')" }
  return Paint ok "$([char] 0x2713) $(T 'up to date')"
}

# The star a main-menu option gets when the saved answer has something for it, else ''.
function Get-UpdateBadge([string] $Kind) {
  $found = Get-CachedUpdates $Kind
  if ($Kind -eq 'floatAi') {
    if ($null -ne $found -and $found -gt 0) { return Paint warn "$([char] 0x2605) $(T 'new version')" }
    # An upgrade brings a newer Gentle Shell too (Update-GentleShell).
    $tools = Get-CachedUpdates 'tools'
    if ((Test-GentleUpgradable) -and @($tools) -contains 'gentle-pi') { return Paint warn "$([char] 0x2605) $(T 'new Gentle Shell')" }
    return ''
  }
  $count = @($found).Count
  if ($null -eq $found -or $count -eq 0) { return '' }
  return Paint warn "$([char] 0x2605) $(if ($count -eq 1) { T '{0} update' @($count) } else { T '{0} updates' @($count) })"
}

# Forgets the saved check after an update, and lets the menu start a new one.
function Clear-UpdateCache {
  if ($DryRun) { return }
  Remove-Item -LiteralPath $CachePath -Force -ErrorAction SilentlyContinue
  $script:CheckStarted = $false
}

# check-updates: what is newer, saved for the menu. -Offline asks only the skills' repositories.
function Save-UpdateCheck {
  $behind = $null
  # A copy that ships with an app updates with the app: its folder is never fetched.
  if (-not $Offline -and -not $Bundled -and (Test-Path -LiteralPath (Join-Path $Root '.git')) -and (Test-Tool 'git')) {
    & git -C $Root fetch -q 2>$null
    if ($LASTEXITCODE -eq 0) {
      $count = "$(& git -C $Root rev-list --count 'HEAD..@{u}' 2>$null)".Trim()
      if ($LASTEXITCODE -eq 0 -and $count -match '^\d+$') { $behind = [int] $count }
    }
  }
  $tools = @(if (-not $Offline) { foreach ($tool in Get-Tools) { if ((Get-ToolState $tool).Status -eq 'update') { $tool.name } } })
  $skills = @(foreach ($entry in $Catalog) {
      if (-not (Test-SkillWanted $entry)) { continue }
      $state = Get-SkillUpdateState $entry
      if ($state.Status -in @('update', 'replaced')) { $state.Name }
    })
  Write-Json $CachePath ([ordered]@{
      checked = (Get-Date).ToUniversalTime().ToString('o')
      scope = [string] $script:ProjectDir
      floatAi = [ordered]@{ behind = $behind }
      tools = [string[]] $tools
      skills = [string[]] $skills
    })
}

# Starts check-updates in the background when the saved answer is missing or old, and returns
# whether the menu should watch for it. Never with scripted keys or FLOAT_NO_UPDATE_CHECK set.
function Start-UpdateCheck {
  if ($script:CheckStarted -or $script:Scripted -or [Console]::IsOutputRedirected -or [Console]::IsInputRedirected -or $env:FLOAT_NO_UPDATE_CHECK) { return $script:WatchCache }
  $cache = Get-UpdateCache
  $checked = [datetime]::MinValue
  if ($null -ne $cache -and [datetime]::TryParse([string] $cache['checked'], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref] $checked) -and
    [string] $cache['scope'] -eq [string] $script:ProjectDir -and (Get-Date).ToUniversalTime() - $checked.ToUniversalTime() -lt $CheckEvery) { return $false }
  try {
    $start = [Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
    $arguments = @('-NoProfile', '-NonInteractive', '-File', (Join-Path $Root 'float.ps1'), 'check-updates')
    if ($script:ProjectDir) { $arguments += @('-Project', $script:ProjectDir) }
    foreach ($argument in $arguments) { $start.ArgumentList.Add($argument) }
    # Its own input and output, so it never reads the keys or draws over the menu.
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    $process.StandardInput.Close()
    # Read and dropped in the background, so a full pipe never stalls the check.
    $process.BeginOutputReadLine()
    $process.BeginErrorReadLine()
    $script:CheckStarted = $true
    return $true
  }
  catch { return $false }
}

# The scope, shown at the right of the header, cut to $Width visible characters (0: whole).
function Get-ScopeBadge([int] $Width = 0) {
  $dot = "$([char] 0x25CF) "
  $name, $text = if ($script:ProjectDir) { 'warn', (T 'project: {0}' @(Split-Path -Leaf $script:ProjectDir)) } else { 'faint', (T 'global (every project)') }
  if ($Width -gt 0) { $text = Limit-Text $text ([Math]::Max(1, $Width - $dot.Length)) }
  return Paint $name ($dot + $text)
}

# The header: the logo on the main menu, else one line with where the screen sits.
# -Compact draws the one-line header on the main menu too, for short windows.
# The scope and the crumbs are cut so the line fits the window.
function Add-Header([switch] $Compact) {
  $width = Get-ScreenWidth
  Add-Line ''
  # The logo's frame: a double border, as wide as the window, with room inside for the logo.
  $inner = $width - 2 - 4
  if ($script:Crumbs.Count -eq 0 -and -not $Compact -and $inner -ge $Logo[0].Length) {
    $edge = [string] [char] 0x2550
    $side = Paint accent ([string] [char] 0x2551)
    $status = Get-UpdateStatus
    $tagText = T 'Your Claude Code setup, on any machine.'
    # The scope (and whether float-ai is up to date) gets what the tagline leaves, at least 12.
    $right = if ($status) { $status } else { '' }
    $room = $inner - $(if ($right) { (Get-VisibleLength $right) + 2 } else { 0 })
    $badge = Get-ScopeBadge ([Math]::Min([Math]::Max(12, $room - $tagText.Length - 2), [Math]::Max(3, $room)))
    $right = if ($right) { "$badge  $right" } else { $badge }
    if ((Get-VisibleLength $right) -gt $inner) { $right = $badge }
    $tag = Paint muted (Limit-Text $tagText ([Math]::Max(1, $inner - (Get-VisibleLength $right) - 2)))
    $rows = @(
      (Paint-Gradient $Logo[0])
      (Join-Row (Paint-Gradient $Logo[1]) (Paint faint (Get-FloatVersion)) $inner)
      (Join-Row $tag $right $inner)
    )
    Add-Line ('  ' + (Paint accent ([string] [char] 0x2554 + $edge * ($inner + 2) + [char] 0x2557)))
    foreach ($row in $rows) { Add-Line ("  $side $row$(' ' * [Math]::Max(0, $inner - (Get-VisibleLength $row))) $side") }
    Add-Line ('  ' + (Paint accent ([string] [char] 0x255A + $edge * ($inner + 2) + [char] 0x255D)))
    return
  } else {
    $room = $width - 2 - 2
    $left = (Paint accent ([string] [char] 0x25C6)) + ' ' + (Paint text 'float-ai' -Bold)
    $sep = "  $([char] 0x203A)  "
    $crumbs = @($script:Crumbs)
    $crumbsLength = 0
    foreach ($crumb in $crumbs) { $crumbsLength += $sep.Length + $crumb.Length }
    # The scope gets what the crumbs leave (at least 12), the crumbs share what the scope leaves.
    $free = $room - (Get-VisibleLength $left)
    $badge = Get-ScopeBadge ([Math]::Max(3, [Math]::Min([Math]::Max(12, $free - $crumbsLength), $free - $crumbs.Count * ($sep.Length + 1))))
    if ($crumbs.Count) {
      $each = [int] [Math]::Floor(($free - (Get-VisibleLength $badge)) / $crumbs.Count) - $sep.Length
      if ($each -ge 1) { foreach ($crumb in $crumbs) { $left += (Paint faint $sep) + (Paint muted (Limit-Text $crumb $each)) } }
    }
    $gap = [Math]::Max(2, $width - 2 - (Get-VisibleLength $left) - (Get-VisibleLength $badge))
    Add-Line ('  ' + $left + (' ' * $gap) + $badge)
  }
  Add-Line ('  ' + (Paint faint ([string] [char] 0x2500 * ($width - 2))))
}

# Setup's steps: done ones checked, the current one highlighted. A bar when they do not fit.
function Add-Progress {
  if (-not $script:Progress) { return }
  $done, $total = $script:Progress
  $width = Get-ScreenWidth
  $names = @($script:StepNames)
  $parts = for ($i = 0; $i -lt $total; $i++) {
    $name = if ($i -lt $names.Count) { $names[$i] } else { "$($i + 1)" }
    if ($i -lt $done - 1) { Paint ok "$([char] 0x2713) $name" }
    elseif ($i -eq $done - 1) { Paint accent "$([char] 0x25CF) $name" -Bold }
    else { Paint faint "$([char] 0x25CB) $name" }
  }
  $line = $parts -join '   '
  Add-Line ''
  if ((Get-VisibleLength $line) -le $width - 2) { Add-Line "  $line"; return }
  $current = if ($done - 1 -lt $names.Count) { $names[$done - 1] } else { '' }
  $step = T 'Step {0} of {1}' @($done, $total)
  $sep = "  $([char] 0x00B7)  "
  # The bar takes what the text leaves, up to 28; in a narrow window only the text, cut to fit.
  $bar = [Math]::Min(28, $width - 2 - 2 - $step.Length - $sep.Length - $current.Length)
  if ($bar -lt 6) {
    $text = Limit-Text "$step$sep$current" ($width - 2)
    Add-Line ('  ' + (Paint muted $text))
    return
  }
  $filled = [int] [Math]::Round($bar * $done / $total)
  Add-Line ('  ' + (Paint accent ([string] [char] 0x2501 * $filled)) + (Paint faint ([string] [char] 0x2501 * ($bar - $filled))) + '  ' +
    (Paint muted $step) + (Paint faint $sep) + (Paint text $current -Bold))
}

# Lines inside a rounded box, $Width wide, its border in palette color $Border. Lines may
# carry color; each is padded by its visible length.
function Format-BoxLines([string[]] $Lines, [int] $Width, [string] $Border = 'faint') {
  $inner = $Width - 4
  $h = [string] [char] 0x2500
  $side = Paint $Border ([string] [char] 0x2502)
  $out = [System.Collections.Generic.List[string]]::new()
  $out.Add((Paint $Border ([string] [char] 0x256D + $h * ($Width - 2) + [char] 0x256E)))
  foreach ($line in $Lines) {
    # A row wider than the box is cut (a colored one loses its colors), so the border stays in place.
    if ((Get-VisibleLength $line) -gt $inner) {
      $line = if ($line -match [regex]::Escape([string] $Esc)) { Paint muted (Limit-Text ($line -replace "$Esc\[[0-9;]*m", '') $inner) } else { Limit-Text $line $inner }
    }
    $out.Add("$side $line$(' ' * [Math]::Max(0, $inner - (Get-VisibleLength $line))) $side")
  }
  $out.Add((Paint $Border ([string] [char] 0x2570 + $h * ($Width - 2) + [char] 0x256F)))
  return , $out.ToArray()
}

# A rounded box around $Text, for the focused option's explanation. Newlines start new lines.
function Add-Box([string] $Text) {
  $width = [Math]::Min((Get-ScreenWidth) - 4, 84)
  foreach ($line in (Format-BoxLines (Format-BoxText $Text ($width - 4)) $width)) { Add-Line "  $line" }
}

# The lines inside Add-Box's box, $Inner wide. Paragraphs with their own color, and those
# that fit, stay as they are (aligned columns keep their spacing); longer ones wrap.
function Format-BoxText([string] $Text, [int] $Inner) {
  $lines = foreach ($paragraph in ($Text -split "`n")) {
    if ($paragraph -match [regex]::Escape([string] $Esc)) { $paragraph }
    elseif ($paragraph.Length -le $Inner) { if ($paragraph.Trim()) { Paint muted $paragraph } }
    else { foreach ($part in (Format-Wrap $paragraph $Inner)) { Paint muted $part } }
  }
  return , [string[]] @($lines)
}

# Pairs of key and meaning (up/down move, enter choose...) as lines that fit the window:
# a line the terminal wrapped would make the frame taller than counted.
function Format-Keys([string[]] $Pairs) {
  $width = (Get-ScreenWidth) - 2
  $sep = Paint faint "  $([char] 0x00B7)  "
  $lines = [System.Collections.Generic.List[string]]::new()
  $line = ''
  for ($i = 0; $i -lt $Pairs.Count; $i += 2) {
    $part = (Paint accent2 (T $Pairs[$i]) -Bold) + ' ' + (Paint muted (T $Pairs[$i + 1]))
    if ($line -and (Get-VisibleLength $line) + (Get-VisibleLength $sep) + (Get-VisibleLength $part) -gt $width) { $lines.Add("  $line"); $line = '' }
    $line = if ($line) { $line + $sep + $part } else { $part }
  }
  if ($line) { $lines.Add("  $line") }
  return , $lines.ToArray()
}

function Add-Keys([string[]] $Pairs) {
  Add-Line ''
  foreach ($line in (Format-Keys $Pairs)) { Add-Line $line }
}

# From this many columns on, a menu shows its options and, beside them, what the focused one is.
$ColumnsFrom = 86

# $Left and $Right side by side, a line between them, as $Height lines of the frame.
function Add-Columns([string[]] $Left, [string[]] $Right, [int] $LeftWidth, [int] $Height) {
  $rule = Paint faint ([string] [char] 0x2502)
  for ($i = 0; $i -lt $Height; $i++) {
    $a = if ($i -lt $Left.Count) { Limit-Painted $Left[$i] $LeftWidth } else { '' }
    $b = if ($i -lt $Right.Count) { " $($Right[$i])" } else { '' }
    Add-Line ("  $a$(' ' * [Math]::Max(0, $LeftWidth - (Get-VisibleLength $a))) $rule$b")
  }
}

# The right column for $Option, as lines $Width wide: its name, its hint whole, and its detail
# (or the lines it brings, on a results page). Kept, since every key draws the screen again.
$script:Panels = @{}
# The furthest the right column drawn last can scroll.
$script:PanelLast = 0
function Get-PanelLines($Option, [int] $Width) {
  $own = $Option.PSObject.Properties['Lines']
  $key = "$Width`n$($Option.Label)`n$($Option.Hint)`n$($Option.Detail)`n$(if ($own) { $own.Value.GetHashCode() })"
  if ($script:Panels.ContainsKey($key)) { return , $script:Panels[$key] }
  $lines = [System.Collections.Generic.List[string]]::new()
  foreach ($part in (Format-Painted (Paint accent2 $Option.Label.ToUpperInvariant() -Bold) $Width)) { $lines.Add($part) }
  if ($Option.Hint) { $lines.Add(''); foreach ($part in (Format-Painted (Paint text $Option.Hint) $Width)) { $lines.Add($part) } }
  if ($Option.Detail) {
    $lines.Add('')
    foreach ($paragraph in ($Option.Detail -split "`n")) {
      if ($paragraph -notmatch [regex]::Escape([string] $Esc)) { $paragraph = Paint muted $paragraph }
      foreach ($part in (Format-Painted $paragraph $Width)) { $lines.Add($part) }
    }
  }
  if ($own) { $lines.Add(''); foreach ($line in $own.Value) { foreach ($part in (Format-Painted $line $Width 2)) { $lines.Add($part) } } }
  $script:Panels[$key] = $lines.ToArray()
  return , $script:Panels[$key]
}

# Draws the menu in two columns; $false, with nothing drawn, when the window is too small for
# them. $Scroll is how many lines of the right column are above it. Its height is that of the
# longest option, so moving through the list never moves the keys.
function Show-MenuColumns([string] $Heading, [string[]] $IntroLines, [object[]] $Options, [int] $Index, $Checked, [string[]] $Keys, [int] $Scroll) {
  $width = Get-ScreenWidth
  if ($width -lt $ColumnsFrom) { return $false }
  # The left column's lines, and the option each one belongs to (-1: a heading or a blank line).
  $rows = [System.Collections.Generic.List[string]]::new()
  $owners = [System.Collections.Generic.List[int]]::new()
  $mark = if ($null -ne $Checked) { 2 } else { 0 }
  # The badges line up, after the longest name that has one.
  $aligned = [int] ($Options | Where-Object Badge | ForEach-Object { $_.Label.Length } | Measure-Object -Maximum).Maximum
  $need = 0
  foreach ($option in $Options) { $need = [Math]::Max($need, 4 + $mark + $(if ($option.Badge) { $aligned + 2 + (Get-VisibleLength $option.Badge) } else { $option.Label.Length })) }
  $leftWidth = [Math]::Min([Math]::Max(30, $need), [int] [Math]::Floor($width * 0.52))
  $group = $null
  for ($i = 0; $i -lt $Options.Count; $i++) {
    $option = $Options[$i]
    $focused = $i -eq $Index
    if ($option.Group -and $option.Group -ne $group) {
      if ($null -ne $group) { $rows.Add(''); $owners.Add(-1) }
      $rows.Add((Paint accent2 (Limit-Text $option.Group.ToUpperInvariant() $leftWidth))); $owners.Add(-1)
      $group = $option.Group
    }
    $bar = if ($focused) { Paint accent ([string] [char] 0x258C) } else { ' ' }
    $box = if ($null -eq $Checked) { '' } elseif ($Checked.Contains($option.Value)) { (Paint ok ([string] [char] 0x25C9)) + ' ' } else { (Paint faint ([string] [char] 0x25CB)) + ' ' }
    $badge = if ($option.Badge) { "$(' ' * ($aligned - $option.Label.Length))  $($option.Badge)" } else { '' }
    $room = $leftWidth - 4 - $mark - (Get-VisibleLength $badge)
    if ($room -lt [Math]::Min(12, $option.Label.Length)) { $badge = ''; $room = $leftWidth - 4 - $mark }
    $text = Limit-Text $option.Label $room
    $rows.Add("$bar $box$(if ($focused) { Paint text " $text " -Bold -Back selection } else { Paint text " $text " })$badge")
    $owners.Add($i)
  }
  $panelWidth = $width - 2 - $leftWidth - 3
  $tallest = [Math]::Max($rows.Count, 10)
  foreach ($option in $Options) { $tallest = [Math]::Max($tallest, (Get-PanelLines $option $panelWidth).Count) }
  $panel = Get-PanelLines $Options[$Index] $panelWidth
  $keyLines = Format-Keys $Keys
  $start = $script:Frame.Length
  # The logo gives its place to the options when the window cannot hold both.
  foreach ($compact in @(if ($script:Crumbs.Count -eq 0) { $false, $true } else { $false })) {
    $script:Frame.Length = $start
    Add-Header -Compact:$compact
    Add-Progress
    Add-Line ''
    Add-Line "  $Heading"
    foreach ($line in $IntroLines) { Add-Line $line }
    Add-Line ''
    # Less the lines drawn, the rule and the keys under the columns, and the line kept free.
    $height = (Get-ScreenHeight) - 1 - ([regex]::Matches($script:Frame.ToString($start, $script:Frame.Length - $start), "`n")).Count - 1 - $keyLines.Count
    if ($height -ge $rows.Count) { break }
  }
  if ($height -lt [Math]::Min($rows.Count, 8)) { $script:Frame.Length = $start; return $false }
  $height = [Math]::Min($height, $tallest)
  if ($rows.Count -gt $height) {
    # As many lines as fit around the focused option, with an arrow line where some are left out.
    $at = $owners.IndexOf($Index)
    $from = [Math]::Max(0, [Math]::Min($at - [int] [Math]::Floor($height / 2), $rows.Count - $height))
    $to = $from + $height
    $view = @($rows.GetRange($from, $height))
    if ($from -gt 0) { $view[0] = '  ' + (Paint faint ("$([char] 0x2191) " + (T '{0} more' @(@($owners.GetRange(0, $from + 1) | Where-Object { $_ -ge 0 }).Count)))) }
    if ($to -lt $rows.Count) { $view[-1] = '  ' + (Paint faint ("$([char] 0x2193) " + (T '{0} more' @(@($owners.GetRange($to - 1, $rows.Count - $to + 1) | Where-Object { $_ -ge 0 }).Count)))) }
  } else { $view = $rows.ToArray() }
  $script:PanelLast = [Math]::Max(0, $panel.Count - $height)
  # A panel longer than the column scrolls, its last line saying how much is left.
  if ($panel.Count -gt $height) {
    $first = [Math]::Min($Scroll, $panel.Count - $height)
    $left = $panel.Count - $first - $height
    $panel = @($panel[$first..($first + $height - 1)])
    if ($left -gt 0) { $panel[-1] = Paint faint "$([char] 0x2193) $(T '{0} more' @($left + 1))  $([char] 0x00B7)  $(T 'PgDn')" }
    elseif ($first -gt 0) { $panel[0] = Paint faint "$([char] 0x2191) $(T '{0} more' @($first + 1))  $([char] 0x00B7)  $(T 'PgUp')" }
  }
  Add-Columns $view $panel $leftWidth $height
  Add-Line ('  ' + (Paint faint ([string] [char] 0x2500 * ($width - 2))))
  foreach ($line in $keyLines) { Add-Line $line }
  Show-Frame
  return $true
}

function Show-Menu([string] $Title, [string[]] $Intro, [object[]] $Options, [int] $Index, $Checked, [string[]] $Keys, [string] $Extra = '', [int] $Scroll = 0) {
  $script:PanelLast = 0
  $width = Get-ScreenWidth
  # The frame holds at most one line less than the window, so redrawing it never scrolls.
  $limit = (Get-ScreenHeight) - 1
  $introLines = [System.Collections.Generic.List[string]]::new()
  foreach ($line in $Intro) {
    # Lines that carry their own color are drawn as they are; one wider than the window is
    # cut (losing its colors), since a line the terminal wrapped would be counted as one.
    if ($line -match [regex]::Escape([string] $Esc)) {
      if ((Get-VisibleLength $line) -gt $width - 2) { $line = Paint muted (Limit-Text ($line -replace "$Esc\[[0-9;]*m", '') ($width - 2)) }
      $introLines.Add("  $line")
      continue
    }
    # Short lines keep their spacing, so aligned summaries stay aligned.
    $parts = if ($line.Length -le $width - 4) { @($line) } else { Format-Wrap $line ($width - 4) }
    foreach ($part in $parts) { $introLines.Add('  ' + (Paint muted $part)) }
  }
  $detail = $Options[$Index].Detail
  # Below the options: the focused option's box (a blank line, borders and text), then the keys (a blank line and their lines).
  $boxLines = if ($detail) { 3 + (Format-BoxText $detail ([Math]::Min($width - 4, 84) - 4)).Count } else { 0 }
  $keyLines = 1 + (Format-Keys $Keys).Count
  # The lines options $from to $to - 1 take, as they are drawn below: each option and its
  # hint, a heading where a group starts (with a blank line before all but the first), and
  # an arrow line for the options left out above and below.
  $spanOf = {
    param($from, $to, $allHints)
    $lines = [int] ($from -gt 0) + [int] ($to -lt $Options.Count)
    $group = $null
    for ($i = $from; $i -lt $to; $i++) {
      $option = $Options[$i]
      if ($option.Group -and $option.Group -ne $group) { $lines += 1 + [int] ($null -ne $group); $group = $option.Group }
      $lines += 1 + [int] [bool] ($option.Hint -and ($allHints -or $i -eq $Index))
    }
    $lines
  }
  # The options shown in $room lines: all when they fit, else as many as fit around the focused one.
  $windowOf = {
    param($room, $allHints)
    if ((& $spanOf 0 $Options.Count $allHints) -le $room) { return 0, $Options.Count }
    $from = $Index
    $to = $Index + 1
    $grew = $true
    while ($grew) {
      $grew = $false
      if ($to -lt $Options.Count -and (& $spanOf $from ($to + 1) $allHints) -le $room) { $to++; $grew = $true }
      if ($from -gt 0 -and (& $spanOf ($from - 1) $to $allHints) -le $room) { $from--; $grew = $true }
    }
    return $from, $to
  }
  # Extra (such as how many are marked) sits at the right of the title, which is cut to leave it room.
  $extraLength = if ($Extra) { (Get-VisibleLength $Extra) + 2 } else { 0 }
  $heading = Paint accent (Limit-Text $Title ([Math]::Max(1, $width - 2 - $extraLength))) -Bold
  if ($Extra) { $heading += (' ' * [Math]::Max(2, $width - 2 - (Get-VisibleLength $heading) - (Get-VisibleLength $Extra))) + $Extra }
  if (Show-MenuColumns $heading $introLines.ToArray() $Options $Index $Checked $Keys $Scroll) { return }
  # Ways to draw the screen, richest first: every hint; the focused option's hint only; on the
  # main menu, the one-line header instead of the logo; last, a cut intro. The first way that
  # shows every option wins, else the one that shows the most (ties go to the richer). The
  # intro is cut only when no other way shows $least options.
  $plans = @(
    @{ AllHints = $true; Compact = $false; CutIntro = $false }
    @{ AllHints = $false; Compact = $false; CutIntro = $false }
  )
  if ($script:Crumbs.Count -eq 0) { $plans += @{ AllHints = $false; Compact = $true; CutIntro = $false } }
  $plans += @{ AllHints = $false; Compact = ($script:Crumbs.Count -eq 0); CutIntro = $true }
  $least = [Math]::Min($Options.Count, 6)
  $start = $script:Frame.Length
  # When not even the focused option fits with its box, the screen is drawn without the box.
  foreach ($withBox in @($true, $false)) {
    $below = $keyLines + $(if ($withBox) { $boxLines } else { 0 })
    $chosen = $null
    foreach ($plan in $plans) {
      if ($plan.CutIntro -and $null -ne $chosen -and $chosen.Shown -ge $least) { break }
      $script:Frame.Length = $start
      Add-Header -Compact:$plan.Compact
      Add-Progress
      Add-Line ''
      Add-Line ('  ' + $heading)
      # The lines above the options and below them, the blank line after the intro included.
      $used = ([regex]::Matches($script:Frame.ToString(), "`n")).Count + 1 + $below
      # A cut intro keeps as many lines as still let $least options show, then a "...".
      # Keeping one line less than the whole intro saves nothing: the "..." takes its place.
      $keep = if ($plan.CutIntro) { $introLines.Count - 2 } else { $introLines.Count }
      if ($keep -lt 0) { continue }
      while ($true) {
        $intro = @($introLines | Select-Object -First $keep)
        if ($keep -lt $introLines.Count) { $intro += '  ' + (Paint faint ([string] [char] 0x2026)) }
        $top, $end = & $windowOf ($limit - $used - $intro.Count) $plan.AllHints
        if (-not $plan.CutIntro -or $keep -eq 0 -or $end - $top -ge $least) { break }
        $keep--
      }
      foreach ($line in $intro) { Add-Line $line }
      Add-Line ''
      $shown = $end - $top
      if ($null -eq $chosen -or $shown -gt $chosen.Shown) {
        $chosen = @{ Text = $script:Frame.ToString($start, $script:Frame.Length - $start); Top = $top; End = $end; Shown = $shown; AllHints = $plan.AllHints; Room = $limit - $used - $intro.Count }
      }
      if ($shown -eq $Options.Count) { break }
    }
    if (-not $detail -or (& $spanOf $chosen.Top $chosen.End $chosen.AllHints) -le $chosen.Room) { break }
  }
  if (-not $withBox) { $detail = $null }
  $script:Frame.Length = $start
  [void] $script:Frame.Append($chosen.Text)
  $top, $end, $allHints = $chosen.Top, $chosen.End, $chosen.AllHints

  if ($top -gt 0) { Add-Line ('    ' + (Paint faint ("$([char] 0x2191) " + (T '{0} more' @($top))))) }
  $group = $null
  for ($i = $top; $i -lt $end; $i++) {
    $option = $Options[$i]
    $focused = $i -eq $Index
    if ($option.Group -and $option.Group -ne $group) {
      if ($null -ne $group) { Add-Line '' }
      $name = Limit-Text $option.Group.ToUpperInvariant() ($width - 4)
      Add-Line ('  ' + (Paint accent2 $name) + ' ' + (Paint faint ([string] [char] 0x2500 * [Math]::Max(1, [Math]::Min(40, $width - 3) - $name.Length))))
      $group = $option.Group
    }
    $bar = if ($focused) { Paint accent ([string] [char] 0x258C) } else { ' ' }
    $box = ''
    if ($null -ne $Checked) {
      $box = if ($Checked.Contains($option.Value)) { (Paint ok ([string] [char] 0x25C9)) + ' ' } else { (Paint faint ([string] [char] 0x25CB)) + ' ' }
    }
    # The label is cut to what the bar, the mark, its padding and the badge leave; the badge
    # is left out when the label alone barely fits.
    $badge = if ($option.Badge -and (Get-VisibleLength $option.Badge) + 2 -le $width - 4 - (Get-VisibleLength $box) - 2 - [Math]::Min(12, $option.Label.Length)) { $option.Badge } else { '' }
    $text = Limit-Text $option.Label ($width - 4 - (Get-VisibleLength $box) - 2 - $(if ($badge) { (Get-VisibleLength $badge) + 2 } else { 0 }))
    $label = if ($focused) { Paint text " $text " -Bold -Back selection } else { Paint text " $text " }
    Add-Line ("  $bar $box$label$(if ($badge) { "  $badge" })")
    if ($option.Hint -and ($allHints -or $focused)) {
      $indent = if ($null -ne $Checked) { '      ' } else { '    ' }
      $hint = Limit-Text $option.Hint ($width - $indent.Length - 4)
      Add-Line ("  $bar$indent" + $(if ($focused) { Paint muted $hint } else { Paint faint $hint }))
    }
  }
  if ($end -lt $Options.Count) { Add-Line ('    ' + (Paint faint ("$([char] 0x2193) " + (T '{0} more' @($Options.Count - $end))))) }
  if ($detail) { Add-Line ''; Add-Box $detail }
  Add-Keys $Keys
  Show-Frame
}

# True when the last menu was left with esc: there is no result on the screen to wait on.
$script:WentBack = $false

# One choice. Returns the chosen option's Value, or $null on esc. $Rebuild, when given, makes
# the options again when the background update check lands (Read-MenuKey says 'Refresh').
function Select-One([string] $Title, [object[]] $Options, [string] $Current, [string[]] $Intro = @(), [scriptblock] $Rebuild = $null) {
  $index = [Math]::Max(0, [array]::IndexOf([string[]] @($Options | ForEach-Object Value), $Current))
  $scroll = 0
  while ($true) {
    Show-Menu $Title $Intro $Options $index $null @("$([char]0x2191)$([char]0x2193)", 'move', 'enter', 'choose', 'esc', 'back') '' $scroll
    switch (Read-MenuKey) {
      'Up' { $index = ($index - 1 + $Options.Count) % $Options.Count; $scroll = 0 }
      'Down' { $index = ($index + 1) % $Options.Count; $scroll = 0 }
      'PageDown' { $scroll = [Math]::Min($scroll + 8, $script:PanelLast) }
      'PageUp' { $scroll = [Math]::Max($scroll - 8, 0) }
      'Enter' { $script:WentBack = $false; return $Options[$index].Value }
      'Escape' { $script:WentBack = $true; return $null }
      'Refresh' {
        if ($Rebuild) {
          $value = $Options[$index].Value
          # Each option on its own: Get-MainOptions returns its list as one object.
          $Options = @(& $Rebuild | ForEach-Object { $_ })
          $index = [Math]::Max(0, [array]::IndexOf([string[]] @($Options | ForEach-Object Value), $value))
        }
      }
    }
  }
}

# Several choices. Returns the Values marked (possibly none), or $null on esc.
function Select-Many([string] $Title, [object[]] $Options, [string[]] $Checked, [string[]] $Intro = @()) {
  $marked = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Checked))
  $index = 0
  $scroll = 0
  while ($true) {
    $count = Paint ok (T '{0} of {1} marked' @($marked.Count, $Options.Count))
    Show-Menu $Title $Intro $Options $index $marked @("$([char]0x2191)$([char]0x2193)", 'move', 'space', 'mark', 'a', 'all', 'n', 'none', 'enter', 'continue', 'esc', 'back') $count $scroll
    switch (Read-MenuKey) {
      'Up' { $index = ($index - 1 + $Options.Count) % $Options.Count; $scroll = 0 }
      'Down' { $index = ($index + 1) % $Options.Count; $scroll = 0 }
      'PageDown' { $scroll = [Math]::Min($scroll + 8, $script:PanelLast) }
      'PageUp' { $scroll = [Math]::Max($scroll - 8, 0) }
      'Space' { $value = $Options[$index].Value; if (-not $marked.Remove($value)) { [void] $marked.Add($value) } }
      'A' { foreach ($option in $Options) { [void] $marked.Add($option.Value) } }
      'N' { $marked.Clear() }
      'Enter' { $script:WentBack = $false; return , [string[]] @($Options | Where-Object { $marked.Contains($_.Value) } | ForEach-Object Value) }
      'Escape' { $script:WentBack = $true; return $null }
    }
  }
}

# The header of a page that prints results (check, list, install...), before they print.
function Show-Page([string] $Crumb) {
  $was = $script:Crumbs
  $script:Crumbs = @($Crumb)
  Clear-Screen
  Add-Header
  Show-Frame
  Show-Cursor
  $script:Crumbs = $was
}

# Runs $Run, a page that prints a listing (check, list...), and shows what it printed as a
# screen to move through: its sections, and beside them the lines of the focused one, starting
# at the first with something to look at. Returns $true once the person is done with it. Where
# the window is narrow, or there is no terminal, it prints as it always did and returns $false.
function Invoke-Page([string] $Title, [scriptblock] $Run) {
  if (-not (Test-LiveWanted) -or (Get-ScreenWidth) -lt $ColumnsFrom) { Show-Page $Title; $null = & $Run; return $false }
  $was = $script:Crumbs
  $script:Crumbs = @($Title)
  $sections = [System.Collections.Generic.List[object]]::new()
  $lines = [System.Collections.Generic.List[string]]::new()
  $page = @{ Spin = 0; At = [datetime]::MinValue }
  try {
    Clear-Screen
    $script:Collecting = $true
    & $Run 6>&1 | ForEach-Object {
      if ($_ -isnot [System.Management.Automation.InformationRecord]) { return }
      $line = [string] $_.MessageData
      $name = [regex]::Match(($line -replace "$Esc\[[0-9;]*m", ''), "^\s*$([char] 0x25C6) (.+)$").Groups[1].Value
      if ($name) {
        $lines = [System.Collections.Generic.List[string]]::new()
        $sections.Add([pscustomobject]@{ Name = $name; Lines = $lines })
      } else { $lines.Add($line) }
      if (((Get-Date) - $page.At).TotalMilliseconds -lt 100) { return }
      $page.At = Get-Date
      $page.Spin++
      Add-Header
      Add-Line ''
      Add-Line ('  ' + (Paint warn ([string] $Spinner[$page.Spin % $Spinner.Count])) + ' ' + (Paint muted $(if ($sections.Count) { $sections[-1].Name } else { $Title })))
      Show-Frame
    }
  }
  finally { $script:Collecting = $false; $script:Crumbs = $was }
  if ($sections.Count -eq 0) { $sections.Add([pscustomobject]@{ Name = $Title; Lines = $lines }) }
  # The listing's last word (how many differences, in sync) comes after a blank line: it heads the screen.
  $last = $sections[-1].Lines
  $summary = @()
  $blank = $last.LastIndexOf('')
  if ($blank -ge 0 -and $blank -lt $last.Count - 1) { $summary = @($last.GetRange($blank + 1, $last.Count - $blank - 1) | ForEach-Object { $_ -replace '^ +', '' }); $last.RemoveRange($blank, $last.Count - $blank) }
  # A section that said nothing is left out, unless none said anything.
  $sections = @($sections | Where-Object { @($_.Lines | Where-Object { $_ }).Count -gt 0 })
  if ($sections.Count -eq 0) { $sections = @([pscustomobject]@{ Name = $Title; Lines = @() }) }
  $intro = @(foreach ($line in $summary) { Format-Painted $line ((Get-ScreenWidth) - 4) })
  $options = @(for ($n = 0; $n -lt $sections.Count; $n++) {
      # The listing's own indent is dropped: the column already sets the lines apart.
      $own = [string[]] @($sections[$n].Lines | Where-Object { $_ -ne '' } | ForEach-Object { $_ -replace '^ {2,4}', '' })
      $marks = @($own | ForEach-Object { ($_ -replace "$Esc\[[0-9;]*m", '').TrimStart() } | Where-Object { $_ } | ForEach-Object { $_.Substring(0, 1) })
      $warned = @($marks | Where-Object { $_ -in $WarnMark, '~' }).Count
      $newer = @($marks | Where-Object { $_ -eq [string] [char] 0x2605 }).Count
      $badge = @(if ($warned) { Paint warn "$WarnMark $warned" }; if ($newer) { Paint warn "$([char] 0x2605) $newer" }; if (-not $warned -and -not $newer -and $marks -contains $OkMark) { Paint ok $OkMark }) -join ' '
      $option = New-Option "$n" $sections[$n].Name '' '' '' $badge
      $option | Add-Member -NotePropertyName Lines -NotePropertyValue $own
      $option | Add-Member -NotePropertyName Warned -NotePropertyValue $warned
      $option
    })
  $index = 0
  while ($index -lt $options.Count -and -not $options[$index].Warned) { $index++ }
  if ($index -eq $options.Count) { $index = 0 }
  Show-Reader $Title $options $index $intro
  return $true
}

# A list to read, with nothing to choose: enter and esc both go back.
function Show-Reader([string] $Title, [object[]] $Options, [int] $Index = 0, [string[]] $Intro = @()) {
  $was = $script:Crumbs
  $script:Crumbs = @($Title)
  $scroll = 0
  try {
    while ($true) {
      Show-Menu $Title $Intro $Options $Index $null @("$([char]0x2191)$([char]0x2193)", 'move', 'PgUp PgDn', 'read on', 'enter', 'back to the menu') '' $scroll
      switch (Read-MenuKey) {
        'Up' { $Index = ($Index - 1 + $Options.Count) % $Options.Count; $scroll = 0 }
        'Down' { $Index = ($Index + 1) % $Options.Count; $scroll = 0 }
        'PageDown' { $scroll = [Math]::Min($scroll + 8, $script:PanelLast) }
        'PageUp' { $scroll = [Math]::Max($scroll - 8, 0) }
        'Enter' { return }
        'Escape' { return }
      }
    }
  }
  finally { $script:Crumbs = $was; $script:WentBack = $true }
}

# Runs $Run, which updates or removes $Items and returns how many failed, on the live screen
# when there is a terminal, and closes with $Done or, when some failed, with $Failed (its
# text with the count in place of {0}).
function Invoke-Task([string] $Title, [string[]] $Items, [scriptblock] $Run, [string] $Done, [string] $Failed) {
  if ($DryRun) { $Done = 'Preview done: nothing was changed.' }
  Show-Page $Title
  if (Test-LiveWanted) { Start-Live $Title $Items -Task }
  try {
    $count = & $Run
    if ($script:Live) { if ($count -gt 0) { Stop-Live (T $Failed @($count)) -Failed } else { Stop-Live (T $Done) } }
    elseif ($count -gt 0) { Warn (T $Failed @($count)) } else { Say (T $Done) }
  }
  finally { Exit-Live }
}

function Wait-Menu {
  Show-Cursor
  Write-Host ''
  Write-Host ('  ' + (Paint faint ([string] [char] 0x2500 * ((Get-ScreenWidth) - 2))))
  Write-Host ('  ' + (Paint accent2 'enter' -Bold) + ' ' + (Paint muted (T 'back to the menu')))
  while ((Read-MenuKey) -notin @('Enter', 'Escape')) { }
}

function Get-SkillDescription([string] $Name) {
  if ($script:SkillText.Contains($Name)) { return [string] $script:SkillText[$Name] }
  $path = Join-Path $RepoClaude "skills/$Name/SKILL.md"
  # A skill float-ai takes from Gentle Shell is described by Gentle Shell's copy.
  if (-not (Test-Path -LiteralPath $path) -and $GentleSkills -contains $Name -and (Test-GentlePackage)) { $path = Join-Path (Get-GentlePackage) "skills/$Name/SKILL.md" }
  # One only Gentle AI's installer brings, by its copy once a run wrote it (the menu runs no installer for it).
  if (-not (Test-Path -LiteralPath $path) -and $null -ne $script:GentleAiRun -and $script:GentleAiRun.Dir) { $path = Join-Path $script:GentleAiRun.Dir "skills/$Name/SKILL.md" }
  if (-not (Test-Path -LiteralPath $path)) { return '' }
  $text = Read-Text $path
  $line = [regex]::Match($text, '(?m)^description:\s*"?(.*?)"?\s*$').Groups[1].Value
  $line = $line -replace '^Trigger:[^.]*\.\s*', ''
  if ($line.Length -gt 70) { $line = $line.Substring(0, 69) + '...' }
  return $line
}

# What each subagent does, from manifest/models.json: label, summary and detail.
function Get-Role([string] $Name) {
  $roles = (Get-ModelsManifest)['roles']
  if ($roles -and $roles.Contains($Name)) {
    $role = $roles[$Name]
    return @{ label = (T $role.label); summary = (T $role.summary); detail = (T $role.detail) }
  }
  return @{ label = $Name; summary = ''; detail = '' }
}

function Get-PresetDetail([string] $Name) {
  $agents = (Get-ModelsManifest)['presets'][$Name]['agents']
  $lines = foreach ($agent in @($agents.Keys)) { Format-ModelRow (Get-Role $agent).label $agents[$agent] }
  return $lines -join "`n"
}

# One subagent's model as a colored row: label, model and effort.
function Format-ModelRow([string] $Label, $Model) {
  $effort = if ($Model.effort) { Paint faint "$([char] 0x00B7) $($Model.effort)" } else { '' }
  return (Paint muted $Label.PadRight(26)) + (Paint text $Model.model -Bold) + ' ' + $effort
}

function Get-AgentIntro {
  $lines = @(T 'Subagents are helpers Claude starts for one job and then closes:')
  foreach ($name in @((Get-DefaultModels).Keys)) {
    $role = Get-Role $name
    $lines += (Paint accent2 "  $([char] 0x2022) ") + (Paint text $role.label) + (Paint muted ": $($role.summary).")
  }
  return , $lines
}

# The choices to start setup from: float.local.json, else everything in the repository.
function Get-CurrentChoices {
  $settings = Expand-Tokens (Get-RepoSettings)
  $plugins = @($settings['enabledPlugins'].Keys | Where-Object { $settings['enabledPlugins'][$_] })
  return [ordered]@{
    persona = Get-Persona
    verbosity = Get-Verbosity
    components = [string[]] @(@(Get-ComponentNames | Where-Object { Test-Chosen 'components' $_ ($_ -ne 'copilot') }) + @(@((Get-RepoMcp).Keys) | Where-Object { Test-Chosen 'mcp' $_ } | ForEach-Object { "mcp:$_" }))
    permissions = Get-PermissionMode
    allPlugins = [string[]] $plugins
    plugins = [string[]] @($plugins | Where-Object { Test-Chosen 'plugins' $_ })
    allSkills = [string[]] (@(Get-RepoSkillNames) + @($Catalog | ForEach-Object name))
    skills = [string[]] (@(Get-RepoSkillNames | Where-Object { Test-Chosen 'skills' $_ }) + @($Catalog | Where-Object { Test-SkillWanted $_ } | ForEach-Object name))
    modelPreset = Get-ModelPreset
    models = Copy-Dict (Get-WantedModels)
  }
}

# The install record $Installed without the output style and the permission mode it last wrote:
# they were just chosen again, so the next install applies them over what Claude Code has.
function Clear-ChosenSettings($Installed) {
  if ($Installed -isnot [System.Collections.IDictionary] -or $Installed['settings'] -isnot [System.Collections.IDictionary]) { return $Installed }
  $out = Copy-Dict $Installed
  $files = [ordered]@{}
  foreach ($file in @($Installed['settings'].Keys)) {
    $files[$file] = Copy-Dict $Installed['settings'][$file]
    foreach ($key in 'outputStyle', 'defaultMode') { $files[$file].Remove($key) }
  }
  $out['settings'] = $files
  return $out
}

function Save-Choices($Choices) {
  $mcp = [ordered]@{}
  foreach ($name in @((Get-RepoMcp).Keys)) { $mcp[$name] = $Choices.components -contains "mcp:$name" }
  $plugins = [ordered]@{}
  foreach ($id in $Choices.allPlugins) { $plugins[$id] = $Choices.plugins -contains $id }
  $skills = [ordered]@{}
  foreach ($name in $Choices.allSkills) { $skills[$name] = $Choices.skills -contains $name }
  $local = [ordered]@{
    persona = $Choices.persona
    verbosity = $Choices.verbosity
    permissions = $Choices.permissions
    components = [ordered]@{ workflow = $Choices.components -contains 'workflow'; themes = $Choices.components -contains 'themes'; copilot = $Choices.components -contains 'copilot' }
    mcp = $mcp
    plugins = $plugins
    skills = $skills
    modelPreset = $Choices.modelPreset
  }
  if ($Choices.modelPreset -eq 'custom') { $local['models'] = $Choices.models }
  # Skills updated on this machine stay at the commit chosen.
  if ($script:Local.Contains('skillRefs')) { $local['skillRefs'] = $script:Local['skillRefs'] }
  # What install recorded as its own, so it can still tell what the repository dropped.
  if ($script:Local.Contains('installed')) { $local['installed'] = Clear-ChosenSettings $script:Local['installed'] }
  # The menu language lives in this file too, in global scope: keep it.
  if ($script:Local.Contains('language')) { $local.Insert(0, 'language', $script:Local['language']) }
  Write-Json $LocalPath $local
  $script:Local = Read-Local $LocalPath
}

# ------------------------------------------------------------------ api
# float-ai api state: the choices, what can be chosen, the scope, the version and the saved
# update check, as one JSON object. float-ai api save [<file>]: choices as JSON (from the file,
# else from standard input) merged over the current ones, checked, then saved to float.local.json.
# Both answer in JSON; a refused save exits 1 with {"error": ...}.

# Where a skill float-ai keeps is installed, for api state. claude: ok, outdated (differs from
# what install puts there), or missing. gentle: builtin for the skills float-ai takes from
# Gentle Shell (they come with it), else $null (float-ai does not put them there).
function Get-RepoSkillInstalled([string] $Name) {
  $target = Join-Path $ClaudeDir "skills/$Name"
  $claude = 'missing'
  if (Test-Path -LiteralPath (Join-Path $target 'SKILL.md')) {
    $claude = 'ok'
    if ($GentleSkills -contains $Name -and (Test-GentlePackage)) {
      $files = Get-GentleSkillFiles $Name
      if ($null -ne $files -and (Get-FolderDiff $target $files).Changed.Count -gt 0) { $claude = 'outdated' }
    }
  }
  return [ordered]@{ claude = $claude; gentle = $(if ($GentleSkills -contains $Name) { 'builtin' } else { $null }) }
}

# Where a catalog skill is installed, for api state: Get-SkillState in the Claude Code
# folder and in Gentle Shell's (ok, outdated, untracked or missing); gentle is $null when
# Gentle Shell was not found or the scope is a project, where float-ai does not put it.
function Get-CatalogSkillInstalled($Skill) {
  $skill = Resolve-Skill $Skill
  $gentle = if (-not $script:ProjectDir -and $GentleDir) { Get-SkillState $skill (Join-Path $GentleDir 'skills') } else { $null }
  return [ordered]@{ claude = Get-SkillState $skill; gentle = $gentle }
}

function Get-ApiState {
  $descriptions = $Config.descriptions
  $choices = Get-CurrentChoices
  $variants = $Config.verbosity.variants
  $presets = (Get-ModelsManifest)['presets']
  $option = { param($Value, $Label, $Detail) [ordered]@{ value = $Value; label = $Label; detail = $Detail } }
  $components = @(foreach ($name in (Get-ComponentNames)) { , (& $option $name (Get-ComponentLabel $name) (T $descriptions.components[$name])) })
  foreach ($name in @((Get-RepoMcp).Keys)) {
    $components += , (& $option "mcp:$name" $name $(if ($descriptions.mcp.Contains($name)) { T $descriptions.mcp[$name] } else { '' }))
  }
  return [ordered]@{
    version = Get-FloatVersion
    scope = [ordered]@{ project = [string] $script:ProjectDir; label = Get-ScopeLabel }
    language = $script:Language
    choices = $choices
    options = [ordered]@{
      personas = @(
        (& $option 'gentleman' 'Gentleman' (T 'warm mentor voice, Rioplatense Spanish')),
        (& $option 'neutral' 'Neutral' (T 'same mentor, neutral professional voice')),
        (& $option 'none' (T 'No persona') (T "Claude Code's own voice")))
      verbosity = @(foreach ($name in @($variants.Keys)) { , (& $option $name (T $variants[$name].label) (T $variants[$name].hint)) })
      permissions = @(
        (& $option 'ask' (T 'Ask before acting') (T "Claude asks you before it edits a file or runs a command (Claude Code's default)")),
        (& $option 'bypass' (T 'Act without asking') (T 'faster: Claude edits files and runs commands on its own')))
      components = $components
      plugins = @(foreach ($id in $choices.allPlugins) { , [ordered]@{ id = $id; name = $id.Split('@')[0]; source = $id.Split('@')[-1] } })
      skills = @(@(foreach ($name in (Get-RepoSkillNames)) { , [ordered]@{ name = $name; kind = 'repository'; description = Get-SkillDescription $name; installed = Get-RepoSkillInstalled $name } }) +
        @(foreach ($skill in $Catalog) { , [ordered]@{ name = $skill.name; kind = 'catalog'; description = $(if ($script:SkillText.Contains($skill.name)) { $script:SkillText[$skill.name] } else { $skill.description }); repo = $skill.repo; installed = Get-CatalogSkillInstalled $skill } }))
      modelPresets = @(@(foreach ($name in @($presets.Keys)) { , [ordered]@{ value = $name; detail = T $presets[$name]['description']; agents = $presets[$name]['agents'] } }) +
        @(, [ordered]@{ value = 'custom'; detail = T 'choose the model and effort of each agent'; agents = $null }))
      models = $ValidModels
      efforts = $ValidEfforts
    }
    updates = [ordered]@{ floatAi = Get-CachedUpdates 'floatAi'; tools = Get-CachedUpdates 'tools'; skills = Get-CachedUpdates 'skills' }
  }
}

# The choices in $Given merged over the current ones; throws with the reason when one is not valid.
function Resolve-ApiChoices($Given) {
  if ($Given -isnot [System.Collections.IDictionary]) { throw 'the choices must be a JSON object' }
  $choices = Get-CurrentChoices
  $allowed = @('persona', 'verbosity', 'components', 'permissions', 'plugins', 'skills', 'modelPreset', 'models')
  foreach ($key in @($Given.Keys)) {
    if ($key -in @('allPlugins', 'allSkills')) { continue }
    if ($allowed -notcontains $key) { throw "unknown choice '$key'" }
    $choices[$key] = $Given[$key]
  }
  $one = { param($Name, $Value, $Valid) if ([string] $Value -notin $Valid) { throw "$Name '$Value' is not one of: $($Valid -join ', ')" } }
  $many = { param($Name, $Values, $Valid) foreach ($value in @($Values)) { if ([string] $value -notin $Valid) { throw "$Name '$value' is not one of: $($Valid -join ', ')" } } }
  & $one 'persona' $choices.persona @('gentleman', 'neutral', 'none')
  & $one 'verbosity' $choices.verbosity @($Config.verbosity.variants.Keys)
  & $one 'permissions' $choices.permissions @('ask', 'bypass')
  & $many 'component' $choices.components (@(Get-ComponentNames) + @(@((Get-RepoMcp).Keys) | ForEach-Object { "mcp:$_" }))
  & $many 'plugin' $choices.plugins $choices.allPlugins
  & $many 'skill' $choices.skills $choices.allSkills
  $presets = @((Get-ModelsManifest)['presets'].Keys)
  & $one 'modelPreset' $choices.modelPreset ($presets + 'custom')
  if ($choices.modelPreset -eq 'custom') {
    if ($choices.models -isnot [System.Collections.IDictionary]) { throw 'custom models must be an object of agent -> {model, effort}' }
    foreach ($name in @($choices.models.Keys)) {
      $choice = $choices.models[$name]
      if ($choice -isnot [System.Collections.IDictionary] -or $ValidModels -notcontains $choice['model']) { throw "agent '$name' has no valid model" }
      $effort = if ($choice.Contains('effort')) { [string] $choice['effort'] } else { '' }
      if ($ValidEfforts -notcontains $effort -or ($choice['model'] -eq 'haiku' -and $effort)) { throw "agent '$name' has no valid effort" }
    }
  } else { $choices.models = Copy-Dict (Get-ModelsManifest)['presets'][$choices.modelPreset]['agents'] }
  $choices.components = [string[]] @($choices.components)
  $choices.plugins = [string[]] @($choices.plugins)
  $choices.skills = [string[]] @($choices.skills)
  return $choices
}

function Invoke-Api {
  $verb = if ($Names.Count -gt 0) { $Names[0] } else { '' }
  $json = { param($Value) [Console]::Out.WriteLine((ConvertTo-Json -InputObject $Value -Depth 10)) }
  switch ($verb) {
    'state' { & $json (Get-ApiState); return 0 }
    'save' {
      try {
        $text = if ($Names.Count -gt 1) { [IO.File]::ReadAllText($Names[1]) } else { [Console]::In.ReadToEnd() }
        $given = ConvertFrom-Json -InputObject $text -AsHashtable
        Save-Choices (Resolve-ApiChoices $given)
        & $json ([ordered]@{ saved = $true; path = $LocalPath })
        return 0
      }
      catch { & $json ([ordered]@{ error = "$($_.Exception.Message)" }); return 1 }
    }
    default { & $json ([ordered]@{ error = "unknown api verb '$verb': use state or save" }); return 2 }
  }
}

# Custom models: a model, then an effort, per agent. Returns $false on esc.
function Select-CustomModels($Choices) {
  $names = @($Choices.models.Keys)
  $i = 0
  while ($i -lt $names.Count) {
    if ($i -lt 0) { return $false }
    $name = $names[$i]
    $current = $Choices.models[$name]
    $role = Get-Role $name
    $intro = @((T 'Agent {0} of {1}: {2}' @(($i + 1), $names.Count, $name)), $role.detail)
    $model = Select-One (T '{0}: model' @($role.label)) @(
      New-Option 'fable' 'fable' (T 'highest reasoning, highest cost')
      New-Option 'opus' 'opus' (T 'deep reasoning')
      New-Option 'sonnet' 'sonnet' (T 'balanced')
      New-Option 'haiku' 'haiku' (T 'fast and cheap')
    ) $current.model $intro
    if ($null -eq $model) { $i--; continue }
    $effort = ''
    if ($model -ne 'haiku') {
      $effort = Select-One (T '{0}: effort on {1}' @($role.label, $model)) @(
        New-Option 'default' (T 'default') (T "the model's own default")
        New-Option 'low' 'low' (T 'quickest, fewest tokens')
        New-Option 'medium' 'medium'
        New-Option 'high' 'high' (T 'thinks longer on hard problems')
        New-Option 'xhigh' 'xhigh'
        New-Option 'max' 'max' (T 'slowest, most tokens')
      ) $(if ($current.effort) { $current.effort } else { 'default' }) @($intro + @(T 'Effort is how long the model thinks before answering.'))
      if ($null -eq $effort) { continue }
      if ($effort -eq 'default') { $effort = '' }
    }
    $Choices.models[$name] = [ordered]@{ model = $model; effort = $effort }
    $i++
  }
  return $true
}

function Select-Models($Choices) {
  $presets = (Get-ModelsManifest)['presets']
  $options = @(foreach ($name in @($presets.Keys)) { New-Option $name $name (T $presets[$name]['description']) (Get-PresetDetail $name) }) +
    @(New-Option 'custom' (T 'custom') (T 'choose the model and effort of each agent') (T 'One screen per agent, each explaining what that agent does.'))
  $preset = Select-One (T 'Subagent models') $options $Choices.modelPreset (Get-AgentIntro)
  if ($null -eq $preset) { return $false }
  $Choices.modelPreset = $preset
  if ($preset -ne 'custom') { $Choices.models = Copy-Dict $presets[$preset]['agents']; return $true }
  return (Select-CustomModels $Choices)
}

function Get-Summary($Choices) {
  $rows = [System.Collections.Generic.List[string]]::new()
  $row = { param($label, $value) $rows.Add((Paint muted "$(T $label)".PadRight(16)) + (Paint text $value)) }
  & $row 'Scope' (Get-ScopeLabel)
  & $row 'Persona' $Choices.persona
  & $row 'Responses' (T $Config.verbosity.variants[$Choices.verbosity].label)
  & $row 'Components' (($Choices.components | ForEach-Object { Get-ComponentLabel ($_ -replace '^mcp:', '') }) -join ', ')
  & $row 'Permissions' $(if ($Choices.permissions -eq 'bypass') { T 'Act without asking' } else { T 'Ask before acting' })
  & $row 'Plugins' (T '{0} of {1}' @($Choices.plugins.Count, $Choices.allPlugins.Count))
  & $row 'Skills' (T '{0} of {1}' @($Choices.skills.Count, $Choices.allSkills.Count))
  & $row 'Models' $(if ($Choices.modelPreset -eq 'custom') { T 'custom' } else { $Choices.modelPreset })
  foreach ($name in @($Choices.models.Keys)) { $rows.Add((' ' * 16) + (Format-ModelRow (Get-Role $name).label $Choices.models[$name])) }
  $width = [Math]::Min((Get-ScreenWidth) - 4, 84)
  return , (Format-BoxLines $rows.ToArray() $width)
}

# The folder float-ai was started from, offered as the project in the scope step.
$StartDir = (Get-Location).Path

# $Path with the home folder shown as ~, to keep the menus short.
function Format-Home([string] $Path) {
  if ($Path.StartsWith($HomeDir, [StringComparison]::OrdinalIgnoreCase)) { return '~' + $Path.Substring($HomeDir.Length) }
  return $Path
}

function Select-Scope {
  $here = if ($script:ProjectDir) { $script:ProjectDir } else { $StartDir }
  $options = @(
    New-Option 'global' (T 'Global') (T 'every project on this machine') (T 'Installs into {0}. Claude Code uses it in every folder you open.' @(Format-Home $GlobalClaudeDir))
  )
  $intro = @(T 'Global sets up Claude Code for you everywhere. A project setup travels with the repository, so the whole team gets it.')
  if (Test-HomeFolder $here) {
    $intro = @(T 'Global sets up Claude Code for you everywhere. To set up one project, open float-ai inside that project folder.')
  } else {
    $options += New-Option 'project' (T 'This project') (Format-Home $here) (T 'Installs into .claude and .mcp.json inside this folder, so it applies to this folder only and can be committed with it. Themes and plugin options stay global, as Claude Code reads them only from your user folder.')
  }
  $value = Select-One (T 'Where to install') $options $(if ($script:ProjectDir) { 'project' } else { 'global' }) $intro
  if ($null -eq $value) { return $null }
  if ($value -eq 'project') { Set-Scope $here } else { Set-Scope '' }
  return $value
}

function Invoke-Setup {
  $descriptions = $Config.descriptions
  $total = 9
  $step = 0
  $last = 0
  $choices = $null
  $script:Crumbs = @(T 'Set up')
  $script:StepNames = @(foreach ($name in 'Where', 'Persona', 'Responses', 'Components', 'Permissions', 'Plugins', 'Skills', 'Models', 'Summary') { T $name })
  try {
    while ($true) {
      $script:Progress = @(($step + 1), $total)
      # A step with nothing to choose is passed over, the way the user was going.
      $back = $step -lt $last
      $last = $step
      switch ($step) {
        -1 { return }
        0 {
          if ($null -eq (Select-Scope)) { $step--; continue }
          # Each scope keeps its own choices.
          $choices = Get-CurrentChoices
          $step++
        }
        1 {
          $value = Select-One (T 'Persona') @(
            New-Option 'gentleman' 'Gentleman' (T 'warm mentor voice, Rioplatense Spanish')
            New-Option 'neutral' 'Neutral' (T 'same mentor, neutral professional voice')
            New-Option 'none' (T 'No persona') (T "Claude Code's own voice")
          ) $choices.persona @(T 'How Claude talks to you.')
          if ($null -eq $value) { $step--; continue }
          $choices.persona = $value; $step++
        }
        2 {
          $variants = $Config.verbosity.variants
          $options = @(foreach ($name in @($variants.Keys)) { New-Option $name (T $variants[$name].label) (T $variants[$name].hint) })
          $value = Select-One (T 'Responses') $options $choices.verbosity @(T "How long Claude's answers are.")
          if ($null -eq $value) { $step--; continue }
          $choices.verbosity = $value; $step++
        }
        3 {
          $options = @(foreach ($name in (Get-ComponentNames)) { New-Option $name (Get-ComponentLabel $name) (T $descriptions.components[$name]) })
          $options += @(foreach ($name in @((Get-RepoMcp).Keys)) {
              $hint = if ($descriptions.mcp.Contains($name)) { T 'MCP server: {0}' @(T $descriptions.mcp[$name]) } else { T 'MCP server' }
              New-Option "mcp:$name" $name $hint
            })
          $value = Select-Many (T 'Components') $options $choices.components @(T 'What to install.')
          if ($null -eq $value) { $step--; continue }
          $choices.components = $value; $step++
        }
        4 {
          $value = Select-One (T 'Permissions') @(
            New-Option 'ask' (T 'Ask before acting') (T "Claude asks you before it edits a file or runs a command (Claude Code's default)") (T 'Slower, but you see and approve every action.')
            New-Option 'bypass' (T 'Act without asking') (T 'faster: Claude edits files and runs commands on its own') (T 'Turns on bypassPermissions. Nothing stops a wrong edit or command before it runs, so use it in projects under git, where you can undo changes.')
          ) $choices.permissions @(T 'Whether Claude asks for your approval before it edits files or runs commands.')
          if ($null -eq $value) { $step--; continue }
          $choices.permissions = $value; $step++
        }
        5 {
          $options = @(foreach ($id in $choices.allPlugins) { New-Option $id ($id.Split('@')[0]) (T 'from {0}' @($id.Split('@')[-1])) })
          if ($options.Count -eq 0) { $choices.plugins = [string[]] @(); if ($back) { $step-- } else { $step++ }; continue }
          $value = Select-Many (T 'Plugins and mods') $options $choices.plugins @(T 'Extensions for Claude Code. Mods change its interface, such as /inventory.')
          if ($null -eq $value) { $step--; continue }
          $choices.plugins = $value; $step++
        }
        6 {
          $kept = T 'Kept in float-ai'
          $remote = T 'From their own repositories'
          $options = @(foreach ($name in (Get-RepoSkillNames)) { New-Option $name $name (Get-SkillDescription $name) '' $kept }) +
            @(foreach ($skill in $Catalog) {
                $text = if ($script:SkillText.Contains($skill.name)) { $script:SkillText[$skill.name] } else { $skill.description }
                New-Option $skill.name $skill.name $text '' $remote
              })
          $value = Select-Many (T 'Skills') $options $choices.skills @(T 'Instructions Claude loads when a task matches them.')
          if ($null -eq $value) { $step--; continue }
          $choices.skills = $value; $step++
        }
        7 { if (Select-Models $choices) { $step++ } else { $step-- } }
        8 {
          $value = Select-One (T 'Summary') @(
            New-Option 'install' (T 'Install now') (T 'save these choices and apply them')
            New-Option 'preview' (T 'Preview') (T 'save these choices and show what install would change')
            New-Option 'save' (T 'Save only') (T 'save these choices to {0}' @(Split-Path -Leaf $LocalPath))
            New-Option 'cancel' (T 'Cancel') (T 'keep the previous choices')
          ) 'install' (Get-Summary $choices)
          if ($null -eq $value) { $step--; continue }
          if ($value -eq 'cancel') { $script:WentBack = $true; return }
          $script:Progress = $null
          Show-Page (T 'Set up')
          Save-Choices $choices
          Ok (T 'Saved your choices to {0}' @($LocalPath))
          if ($value -eq 'install') { Invoke-Install }
          if ($value -eq 'preview') { Invoke-Install -Preview }
          return
        }
      }
    }
  }
  finally { $script:Progress = $null; $script:Crumbs = @() }
}

function Invoke-ModelsMenu {
  $choices = Get-CurrentChoices
  $script:Crumbs = @(T 'Subagent models')
  try { $chosen = Select-Models $choices } finally { $script:Crumbs = @() }
  if (-not $chosen) { return }
  Show-Page (T 'Subagent models')
  $local = Copy-Dict $script:Local
  $local['modelPreset'] = $choices.modelPreset
  if ($choices.modelPreset -eq 'custom') { $local['models'] = $choices.models } else { $local.Remove('models') }
  Write-Json $LocalPath $local
  $script:Local = Read-Local $LocalPath
  Say ''
  Install-Agents
}

# What the list says beside a tool or a skill: the version it has, or the one it can go to. Only
# in two columns: in one, the line under the name says it.
function Get-StateBadge([string] $Status, [string] $Installed, [string] $Latest) {
  if ((Get-ScreenWidth) -lt $ColumnsFrom) { return '' }
  switch ($Status) {
    'missing' { return Paint warn $WarnMark }
    { $_ -in 'update', 'replaced' } { return Paint warn "$([char] 0x2605) $Installed $([char] 0x2192) $Latest" }
    'latest' { return (Paint ok $OkMark) + ' ' + (Paint faint $Installed) }
    default { return Paint faint $Installed }
  }
}

function Invoke-ToolsMenu {
  Show-Page (T 'Update tools')
  Say (Paint muted (T 'Checking versions...'))
  $states = @(foreach ($tool in Get-Tools) { Get-ToolState $tool })
  $options = @(foreach ($state in $states) {
      $how = if ($state.Command) { T 'Runs: {0}' @($state.Command -join ' ') }
        elseif ($state.Tool.Contains('updateHint')) { T 'Updated by hand: {0}' @(T $state.Tool.updateHint) }
        else { T 'Updated by hand.' }
      if ($state.Command -and $state.Closing) { $how += "`n`n" + (T 'It closes {0} in every program that has it open, so it is not marked: restart Claude Code and those programs afterwards.' @($state.Name)) }
      New-Option $state.Name $state.Name (Format-ToolState $state) ((T 'Needed by {0}.' @(T $state.Tool.neededBy)) + "`n`n" + $how) '' (Get-StateBadge $state.Status $state.Installed $state.Latest)
    })
  $checked = @($states | Where-Object { $_.Status -eq 'update' -and $_.Command -and -not $_.Closing } | ForEach-Object Name)
  $script:Crumbs = @(T 'Update tools')
  try { $chosen = Select-Many (T 'Update tools') $options $checked @(T 'The programs float-ai uses. Marked: the ones with a newer version and an update command.') }
  finally { $script:Crumbs = @() }
  if ($null -eq $chosen) { return }
  if ($chosen.Count -eq 0) { Show-Page (T 'Update tools'); Say (T 'Nothing to update.'); return }
  Invoke-Task (T 'Update tools') $chosen { Update-Tools $chosen } 'Done. Restart Claude Code so it uses the new versions.' '{0} tool(s) could not be updated'
}

# CLAUDE.md and backups: the .md files float-ai saved.
# Returns $true when there is nothing left on the screen to read before the main menu.
function Invoke-ClaudeMdMenu {
  $options = @(
    New-Option 'backups' (T 'Show backups') (T 'the .md files float-ai saved before replacing them, with their paths')
    New-Option 'optimize' (T 'Optimize your CLAUDE.md') (T "Claude tightens your own rules and finds the ones that clash with float-ai's (uses your Claude account's usage)")
  )
  $script:Crumbs = @(T 'CLAUDE.md and backups')
  try { $choice = Select-One (T 'CLAUDE.md and backups') $options 'backups' }
  finally { $script:Crumbs = @() }
  if ($null -eq $choice) { return $true }
  $label = ($options | Where-Object Value -eq $choice | Select-Object -First 1).Label
  if ($choice -eq 'backups') { return Invoke-Page $label { Show-Backups } }
  Show-Page $label
  $null = Invoke-Optimize
  return $false
}

# What $Extra is, in its own words: a plugin's or a skill's description, or what runs an MCP
# server. Only the program or the site: its arguments and address may carry a key.
function Get-ExtraText($Extra) {
  $text = ''
  try {
    switch ($Extra.Kind) {
      'plugin' {
        $path = (Get-PluginRecords)[$Extra.Name].Path
        if ($path) { $text = [string] (Read-Json (Join-Path $path '.claude-plugin/plugin.json'))['description'] }
      }
      'mcp' {
        $server = (Get-MachineMcp)[$Extra.Name]
        if ($server['url']) { $text = T 'Connects to {0}.' @(([uri] $server['url']).Host) }
        elseif ($server['command']) { $text = T 'Runs {0}.' @([IO.Path]::GetFileName([string] $server['command'])) }
      }
      default { $text = Get-FrontMatter (Join-Path $ClaudeDir "skills/$($Extra.Name)/SKILL.md") 'description' }
    }
  }
  catch { }
  return $text
}

# ------------------------------------------------------------------ Claude's commands

# Whether Claude Code has the plugin $Id turned on here: installed, and not off in the settings.
function Test-PluginOn([string] $Id) {
  if (-not (Test-PluginInstalled $Id)) { return $false }
  foreach ($dir in @($ClaudeDir, $GlobalClaudeDir)) {
    foreach ($file in 'settings.local.json', 'settings.json') {
      $on = (Read-Json (Join-Path $dir $file))['enabledPlugins']
      if ($on -is [System.Collections.IDictionary] -and $on.Contains($Id)) { return [bool] $on[$Id] }
    }
  }
  return $true
}

# The skills turned off here, by folder name: skillOverrides in the settings Claude Code reads,
# where a project's own win over the global ones. (A plugin's skills go with their plugin.)
function Get-SkillsOff {
  $states = [System.Collections.Hashtable]::new([StringComparer]::Ordinal)
  $files = @((Join-Path $GlobalClaudeDir 'settings.json'); if ($script:ProjectDir) { Join-Path $ClaudeDir 'settings.json'; Join-Path $ClaudeDir 'settings.local.json' })
  foreach ($file in $files) {
    $own = (Read-Json $file)['skillOverrides']
    if ($own -is [System.Collections.IDictionary]) { foreach ($name in @($own.Keys)) { $states[$name] = $own[$name] } }
  }
  return @($states.Keys | Where-Object { $states[$_] -eq 'off' })
}

# Turns the skill $Name on or off: in a project only for this person, in its local settings.
# Off is one entry in skillOverrides; on takes it out, or says 'on' where the global settings
# turn it off. Returns whether it ended as asked.
function Set-SkillOn([string] $Name, [bool] $On) {
  $file = Join-Path $ClaudeDir $(if ($script:ProjectDir) { 'settings.local.json' } else { 'settings.json' })
  Step (T $(if ($On) { 'turn on skill {0} in {1}' } else { 'turn off skill {0} in {1}' }) @($Name, (Format-Home $file)))
  if ($DryRun) { return $true }
  Backup $file
  $settings = Read-Json $file
  $skills = if ($settings['skillOverrides'] -is [System.Collections.IDictionary]) { Copy-Dict $settings['skillOverrides'] } else { [ordered]@{} }
  $save = {
    if ($skills.Count -gt 0) { $settings['skillOverrides'] = $skills } else { $settings.Remove('skillOverrides') }
    Write-Json $file $settings
  }
  if ($On) { $skills.Remove($Name) } else { $skills[$Name] = 'off' }
  & $save
  if ($On -and @(Get-SkillsOff) -ccontains $Name) { $skills[$Name] = 'on'; & $save }
  Protect-LocalFiles
  return $On -ne (@(Get-SkillsOff) -ccontains $Name)
}

# One line of a Markdown file's front matter, without its quotes; '' when it has none.
function Get-FrontMatter([string] $Path, [string] $Name) {
  $head = [regex]::Match((Read-Text $Path), '(?ms)\A---\s*$(.*?)^---').Groups[1].Value
  return [regex]::Match($head, "(?m)^$([regex]::Escape($Name)):[ \t]*(?:[>|][+-]?[ \t]*\r?\n)?[ \t]*[`"']?(.*?)[`"']?[ \t]*\r?$").Groups[1].Value
}

# What can be typed in Claude Code after a slash on this machine: each command's name, what
# goes after it, what it does, where it comes from, and whether its mod is on. A mod registers
# its commands as it runs, so theirs are listed in manifest/commands.json; the rest is read here.
function Get-ClaudeCommands {
  $out = [System.Collections.Generic.List[object]]::new()
  $off = @(Get-SkillsOff)
  $add = { param($Name, $Arguments, $Text, $Group, $From, $On = $true, $More = @()) $out.Add([pscustomobject]@{ Name = $Name; Args = $Arguments; Text = $Text; Group = $Group; From = $From; On = $On; More = $More }) }
  foreach ($command in @((Read-Json (Join-Path $Root 'manifest/commands.json'))['commands'])) {
    if (-not (Test-PluginInstalled $command.plugin)) { continue }
    & $add $command.name (T ([string] $command['args'])) (T $command.text) 'Mods' $command.plugin (Test-PluginOn $command.plugin)
  }
  foreach ($dir in @($ClaudeDir, $GlobalClaudeDir | Select-Object -Unique)) {
    foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $dir 'commands') -Filter '*.md' -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
      & $add $file.BaseName (Get-FrontMatter $file.FullName 'argument-hint') (T (Get-FrontMatter $file.FullName 'description')) 'Commands' ''
    }
  }
  foreach ($dir in @($ClaudeDir, $GlobalClaudeDir | Select-Object -Unique)) {
    foreach ($folder in @(Get-ChildItem -LiteralPath (Join-Path $dir 'skills') -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
      $file = Join-Path $folder.FullName 'SKILL.md'
      if (-not (Test-Path -LiteralPath $file) -or (Get-FrontMatter $file 'user-invocable') -eq 'false') { continue }
      $text = if ($script:SkillText.Contains($folder.Name)) { [string] $script:SkillText[$folder.Name] } else { Get-FrontMatter $file 'description' }
      & $add $folder.Name '' $text 'Skills' '' ($off -cnotcontains $folder.Name)
    }
  }
  $installed = (Read-Json (Join-Path $PluginsDir 'installed_plugins.json'))['plugins']
  if ($installed -is [System.Collections.IDictionary]) {
    foreach ($id in @($installed.Keys | Sort-Object)) {
      if (-not (Test-PluginOn $id)) { continue }
      $entry = @($installed[$id])[0]
      if ($entry -isnot [System.Collections.IDictionary] -or -not $entry['installPath']) { continue }
      $plugin = $id.Split('@')[0]
      $names = @(Get-ChildItem -LiteralPath (Join-Path $entry['installPath'] 'skills') -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') } | Sort-Object Name | ForEach-Object { "/${plugin}:$($_.Name)" })
      # A plugin that is one skill keeps it at its own root.
      $alone = Join-Path $entry['installPath'] 'SKILL.md'
      if ($names.Count -eq 0 -and (Test-Path -LiteralPath $alone)) { $names = @("/${plugin}:$((Get-FrontMatter $alone 'name') -replace '^$', $plugin)") }
      if ($names.Count -eq 0) { continue }
      # A plugin may bring dozens: one entry, which lists them.
      $text = try { [string] (Read-Json (Join-Path $entry['installPath'] '.claude-plugin/plugin.json'))['description'] } catch { '' }
      & $add "${plugin}:$([char] 0x2026)" '' $text 'Plugins' $id $true $names
    }
  }
  return , $out.ToArray()
}

# commands: the same as plain lines.
function Show-Commands {
  $group = ''
  foreach ($command in (Get-ClaudeCommands)) {
    if ($command.Group -ne $group) { $group = $command.Group; Section $group }
    if ($command.More.Count -gt 0) { foreach ($name in $command.More) { Say "  $name" }; continue }
    Say ((Paint text "  $("/$($command.Name) $($command.Args)".TrimEnd())") + '  ' + (Paint muted $command.Text) + $(if (-not $command.On) { '  ' + (Paint warn $(if ($command.From) { T '(its mod is off)' } else { T '(off)' })) }))
  }
}

function Invoke-CommandsMenu {
  $title = T "Claude's commands"
  $commands = Get-ClaudeCommands
  if ($commands.Count -eq 0) { Show-Page $title; Say (T 'No mod, skill or plugin here adds a command.'); $script:WentBack = $false; return }
  $options = @(foreach ($command in $commands) {
      $detail = @(
        if ($command.Args) { T 'Type: {0}' @("/$($command.Name) $($command.Args)") }
        if (-not $command.On -and $command.From) { T 'Its mod is off. Turn it on in Mods, plugins and skills, or with: {0}' @("claude plugin enable $($command.From)") }
        elseif (-not $command.On) { T 'It is off: Claude does not load it. Turn it on in Mods, plugins and skills.' }
        elseif ($command.From -and $command.More.Count -eq 0) { T 'From the mod {0}.' @($command.From.Split('@')[0]) }
      ) -join "`n`n"
      $option = New-Option $command.Name "/$($command.Name)" $command.Text $detail (T $command.Group) $(if (-not $command.On) { Paint warn (T 'off') })
      if ($command.More.Count -gt 0) { $option | Add-Member -NotePropertyName Lines -NotePropertyValue ([string[]] $command.More) }
      $option
    })
  Show-Reader $title $options 0 @(T 'What you can type in Claude Code. Skills also start on their own, when what you ask matches them.')
}

# ------------------------------------------------------------------ mods, plugins and skills

# Everything installed here, float-ai's and the person's own: Kind, Name, Scope, Group (mods
# apart from the other plugins), Own (float-ai does not manage it), On, Version and Way, how it
# is updated (Get-UpdateWay).
function Get-Pieces {
  $out = [System.Collections.Generic.List[object]]::new()
  $managed = Get-ManagedNames
  $plugins = Get-PluginRecords
  $off = @(Get-SkillsOff)
  $add = { param($Kind, $Name, $Scope, $Group, $Own, $On, $Version)
    $item = [pscustomobject]@{ Kind = $Kind; Name = $Name; Scope = $Scope; Group = $Group; Own = $Own; On = $On; Version = $Version; Way = '' }
    $item.Way = Get-UpdateWay $item
    $out.Add($item) }
  $found = @(foreach ($id in @($plugins.Keys | Sort-Object)) {
      $path = $plugins[$id].Path
      # A mod is a plugin whose hooks file names modules, the code that draws in Claude Code.
      $isMod = $false
      if ($path) { try { $isMod = (Read-Json (Join-Path $path 'hooks/hooks.json')).Contains('modules') } catch { } }
      [pscustomobject]@{ Id = $id; Mod = $isMod }
    })
  foreach ($plugin in @($found | Where-Object Mod) + @($found | Where-Object { -not $_.Mod })) {
    & $add 'plugin' $plugin.Id $plugins[$plugin.Id].Scope $(if ($plugin.Mod) { 'Mods' } else { 'Plugins' }) ($managed.plugin -cnotcontains $plugin.Id) (Test-PluginOn $plugin.Id) $plugins[$plugin.Id].Version
  }
  $extras = Get-Extras
  foreach ($name in $managed.skill | Where-Object { $_ -notin '_shared', 'synced' } | Sort-Object) {
    if (Test-ItemHere ([pscustomobject]@{ Kind = 'skill'; Name = $name })) { & $add 'skill' $name '' 'Skills' $false ($off -cnotcontains $name) '' }
  }
  foreach ($extra in @($extras | Where-Object Kind -eq 'skill')) { & $add 'skill' $extra.Name '' 'Skills' $true ($off -cnotcontains $extra.Name) '' }
  foreach ($name in @((Get-MachineMcp).Keys | Sort-Object)) { & $add 'mcp' $name '' 'MCP servers' ($managed.mcp -cnotcontains $name) $true '' }
  return , $out.ToArray()
}

# How $Item is updated: 'claude' (its marketplace), 'clone' (a marketplace float-ai cloned),
# 'skill' (float-ai's catalog, from its repository), 'git' (a skill folder that is a clone);
# or why not here: 'float-ai' or 'tools' bring it, 'unselected' in float-ai, or '' when nothing
# says where it came from.
function Get-UpdateWay($Item) {
  switch ($Item.Kind) {
    'plugin' {
      $market = (Read-Json (Join-Path $PluginsDir 'known_marketplaces.json'))[$Item.Name.Split('@')[-1]]
      if ($market -isnot [System.Collections.IDictionary] -or $market['source'] -isnot [System.Collections.IDictionary]) { return '' }
      if ($market['source']['source'] -ne 'directory') { return 'claude' }
      $path = [string] $market['source']['path']
      if (Test-InFolder $path $Root) { return 'float-ai' }
      if ($null -ne (Get-CloneOf $path)) { return 'clone' }
      return ''
    }
    'skill' {
      $entry = $Catalog | Where-Object { $_.name -ceq $Item.Name } | Select-Object -First 1
      # "Update skills" refuses one that is not selected, so it is not offered.
      if ($entry) { return $(if (Test-SkillWanted $entry) { 'skill' } else { 'unselected' }) }
      if (@(Get-RepoSkillNames) -ccontains $Item.Name) { return 'float-ai' }
      return $(if (Test-Path -LiteralPath (Join-Path $ClaudeDir "skills/$($Item.Name)/.git")) { 'git' } else { '' })
    }
    default {
      # Only float-ai's own servers: one of the person's may share a tool's name.
      if (@((Get-RepoMcp).Keys) -cnotcontains $Item.Name) { return '' }
      return $(if (@(Get-Tools | ForEach-Object { $_.name }) -ccontains $Item.Name) { 'tools' } else { 'float-ai' })
    }
  }
}
$UpdateWays = 'claude', 'clone', 'skill', 'git'

function Test-InFolder([string] $Path, [string] $Folder) {
  if (-not $Path) { return $false }
  $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
  $end = [IO.Path]::DirectorySeparatorChar
  try { return ([IO.Path]::GetFullPath($Path).TrimEnd($end) + $end).StartsWith([IO.Path]::GetFullPath($Folder).TrimEnd($end) + $end, $comparison) } catch { return $false }
}

# The clone of manifest/clones.json that the folder $Path is in, or $null.
function Get-CloneOf([string] $Path) {
  foreach ($clone in (Read-Json (Join-Path $Root 'manifest/clones.json'))['clones']) {
    if (Test-InFolder $Path (Join-Path $GlobalClaudeDir "local-marketplaces/$($clone.dir)")) { return $clone }
  }
  return $null
}

# Pulls a marketplace float-ai cloned. The one file it patches there is put back as the
# repository has it for the pull, and patched again after it, whether or not the pull worked.
function Update-Clone($Clone) {
  $dir = Join-Path $GlobalClaudeDir "local-marketplaces/$($Clone.dir)"
  $file = '.claude-plugin/marketplace.json'
  $patched = $false
  if ($Clone.Contains('marketplacePatch')) {
    # Only when it holds nothing but the patch: other edits are the person's, and stay.
    $was = [IO.File]::ReadAllText((Join-Path $dir $file))
    $theirs = try { (@(git -C $dir show "HEAD:$file" 2>$null) -join "`n") | ConvertFrom-Json -AsHashtable } catch { $null }
    if ($null -ne $theirs) {
      foreach ($key in @($Clone.marketplacePatch.Keys)) { $theirs[$key] = $Clone.marketplacePatch[$key] }
      $patched = Same (Read-Json (Join-Path $dir $file)) $theirs
    }
    if ($patched) { git -C $dir checkout -q -- $file 2>$null }
  }
  try { $code = @(Invoke-Program @('git', '-C', $dir, 'pull', '--ff-only'))[-1] }
  finally {
    if ($patched) {
      try {
        $json = Read-Json (Join-Path $dir $file)
        foreach ($key in @($Clone.marketplacePatch.Keys)) { $json[$key] = $Clone.marketplacePatch[$key] }
        Write-Json (Join-Path $dir $file) $json
      }
      catch { [IO.File]::WriteAllText((Join-Path $dir $file), $was) }
    }
  }
  return $code -eq 0
}

# Updates each of $Items the way it is updated (one of $UpdateWays). Returns how many failed: one
# that breaks is counted, and the rest go on.
function Update-Pieces([object[]] $Items) {
  $failed = 0
  # A marketplace several plugins share is refreshed once.
  $fresh = @{}
  foreach ($item in $Items) {
    try { $failed += [int] @(Update-Piece $item $fresh)[-1] }
    catch { Warn (T '{0} was not updated: {1}' @($item.Name, $_.Exception.Message)); $failed++ }
  }
  return $failed
}

# Updates one. $Fresh remembers which marketplaces were refreshed, and whether that worked.
# Returns 1 when it failed, else 0.
function Update-Piece($Item, [hashtable] $Fresh) {
  # Update-LocalSkills names the skill on the screen itself.
  if ($Item.Way -eq 'skill') { return Update-LocalSkills @($Item.Name) }
  Enter-LiveItem $Item.Name
  if ($Item.Way -eq 'git') {
    $dir = Join-Path $ClaudeDir "skills/$($Item.Name)"
    Step (T '{0} in {1}' @('git pull --ff-only', (Format-Home $dir)))
    if ($DryRun) { return 0 }
    $before = "$(git -C $dir rev-parse --short HEAD 2>$null)".Trim()
    if (@(Invoke-Program @('git', '-C', $dir, 'pull', '--ff-only'))[-1] -ne 0) { Warn (T '{0} was not updated' @($Item.Name)); return 1 }
    $after = "$(git -C $dir rev-parse --short HEAD 2>$null)".Trim()
    Ok $(if ($after -eq $before) { T '{0} is up to date ({1})' @($Item.Name, $after) } else { "$($Item.Name) $before $([char] 0x2192) $after" })
    return 0
  }
  $market = $Item.Name.Split('@')[-1]
  if (-not $Fresh.ContainsKey($market)) {
    # Failed until it worked: one that breaks is not tried again for its other plugins.
    $Fresh[$market] = $false
    if ($Item.Way -eq 'clone') {
      $clone = Get-CloneOf ([string] (Read-Json (Join-Path $PluginsDir 'known_marketplaces.json'))[$market]['source']['path'])
      Step (T 'update {0}' @($clone.repo))
      $Fresh[$market] = $DryRun -or @(Update-Clone $clone)[-1]
    } else {
      Invoke-Claude @('plugin', 'marketplace', 'update', $market)
      $Fresh[$market] = $script:ClaudeCode -eq 0
    }
  }
  if (-not $Fresh[$market]) { Warn (T '{0} was not updated: its marketplace {1} could not be refreshed' @($Item.Name, $market)); return 1 }
  # Without -y: a marketplace whose install runs a new command is refused here, for the person
  # to read and accept with claude itself.
  Invoke-Claude @('plugin', 'update', $Item.Name, '--scope', $Item.Scope)
  if ($DryRun) { return 0 }
  if ($script:ClaudeCode -ne 0) { Warn (T '{0} was not updated: run claude plugin update {0} to see why' @($Item.Name)); return 1 }
  $now = (Get-PluginRecords)[$Item.Name]
  Ok $(if (-not $now -or $now.Version -eq $Item.Version) { T '{0} is up to date ({1})' @($Item.Name, $Item.Version) } else { "$($Item.Name) $($Item.Version) $([char] 0x2192) $($now.Version)" })
  return 0
}

# Turns each of $Items the other way: off when it is on, on when it is off. It stays installed.
# Returns how many failed: one that breaks is counted, and the rest go on.
function Switch-Pieces([object[]] $Items) {
  $failed = 0
  foreach ($item in $Items) {
    Enter-LiveItem $item.Name
    $on = -not $item.On
    $why = ''
    try {
      $done = if ($item.Kind -eq 'skill') { @(Set-SkillOn $item.Name $on)[-1] } else {
        Backup (Join-Path $ClaudeDir $(if ($item.Scope -eq 'local') { 'settings.local.json' } else { 'settings.json' }))
        Invoke-Claude @('plugin', $(if ($on) { 'enable' } else { 'disable' }), $item.Name, '--scope', $item.Scope)
        $DryRun -or ($script:ClaudeCode -eq 0 -and (Test-PluginOn $item.Name) -eq $on)
      }
    }
    catch { $done = $false; $why = ": $($_.Exception.Message)" }
    if (-not $done) { Warn ((T $(if ($on) { '{0} could not be turned on' } else { '{0} could not be turned off' }) @($item.Name)) + $why); $failed++ }
    elseif (-not $DryRun) { Ok (T $(if ($on) { '{0} is on' } else { '{0} is off' }) @($item.Name)) }
  }
  return $failed
}

# Uninstalls $Item. One float-ai manages is deselected too, or the next install would bring it
# back; only once it is gone, so a removal that failed leaves the choice as it was.
function Remove-Piece($Item) {
  Enter-LiveItem $Item.Name
  if (-not $DryRun) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)) }
  if (-not (@(Remove-Installed $Item)[-1])) { return 1 }
  if ($DryRun) { return 0 }
  # The saved check may still name it: the menu would keep a star for something gone.
  if ($Item.Kind -eq 'skill') { Clear-UpdateCache }
  # Its switch goes too, or the same skill would come back turned off.
  if ($Item.Kind -eq 'skill' -and -not $Item.On) { $null = Set-SkillOn $Item.Name $true }
  if (-not $Item.Own) {
    $group = @{ plugin = 'plugins'; mcp = 'mcp'; skill = 'skills' }[$Item.Kind]
    $local = Copy-Dict $script:Local
    $map = if ($local[$group] -is [System.Collections.IDictionary]) { Copy-Dict $local[$group] } else { [ordered]@{} }
    $map[$Item.Name] = $false
    $local[$group] = $map
    Write-Json $LocalPath $local
    $script:Local = Read-Local $LocalPath
    Protect-LocalFiles
  }
  return 0
}

# The page: everything installed, whose it is and what can be done with it. Choosing one offers
# to update it, turn it off or on, or uninstall it, starting on leaving it as it is.
function Invoke-PiecesMenu {
  $title = T 'Mods, plugins and skills'
  $at = ''
  $script:Crumbs = @($title)
  try {
    while ($true) {
      $items = Get-Pieces
      if ($items.Count -eq 0) { Show-Page $title; Say (T 'Nothing is installed yet: start with Set up.'); $script:WentBack = $false; return }
      $dropped = Get-Dropped
      # Its list comes as one object: taken first, then spread.
      $newer = Get-CachedUpdates 'skills'
      $newer = @($newer)
      $can = @($items | Where-Object { $_.Way -in $UpdateWays })
      # An MCP server has no switch here.
      $switches = @($items | Where-Object { $_.Kind -ne 'mcp' })
      $options = @(
        if ($can.Count -gt 0) { New-Option '*' (T 'Update everything') (T 'looks for a newer version of the {0} that can be updated here, and installs it' @($can.Count)) '' }
        if ($switches.Count -gt 0) { New-Option 'switch' (T 'Turn on or off') (T 'choose which mods, plugins and skills Claude Code loads; the ones turned off stay installed') '' }
        foreach ($item in $items) {
          $detail = @(
            if (-not $item.Own) { T 'It came with float-ai.' } elseif (Test-Dropped $item $dropped) { T 'float-ai installed it before, and no longer includes it.' } else { T 'It is yours: float-ai did not install it and leaves it as it is.' }
            if ($item.Version) { T 'Version: {0}' @($item.Version) }
            Get-UpdateText $item
          ) -join "`n`n"
          $badge = @(
            if ($item.Kind -eq 'skill' -and $newer -ccontains $item.Name) { Paint warn "$([char] 0x2605)" }
            if (-not $item.On) { Paint warn (T 'off') }
            if ($item.Own) { Paint accent2 (T 'yours') }
          ) -join ' '
          New-Option "$($item.Kind):$($item.Name)" $item.Name.Split('@')[0] (Get-ExtraText $item) $detail (T $item.Group) $badge
        })
      $at = Select-One $title $options $at @(T 'Everything installed for Claude Code here. Choose one to update it, turn it off or uninstall it.')
      if ($null -eq $at) { return }
      if ($at -eq '*') {
        Invoke-Task $title @($can | ForEach-Object Name) { Update-Pieces $can } 'Done. Restart Claude Code so it uses the new versions.' '{0} could not be updated'
        return
      }
      if ($at -eq 'switch') {
        $changed = Select-Switches $switches
        if ($changed.Count -eq 0) { continue }
        Invoke-Task $title @($changed | ForEach-Object Name) { Switch-Pieces $changed } 'Done. Restart Claude Code so it takes the change.' '{0} could not be changed'
        return
      }
      $item = $items | Where-Object { "$($_.Kind):$($_.Name)" -ceq $at } | Select-Object -First 1
      $how = switch ($item.Kind) {
        'plugin' { T 'Uninstalled with claude plugin uninstall; its data is kept.' }
        'mcp' { T 'Removed from the MCP servers; the file is backed up first.' }
        default { T 'Its folder moves to the backups.' }
      }
      $back = if ($item.Own) { '' } else { T 'float-ai deselects it too, so the next install does not bring it back. To have it again, mark it in Set up.' }
      $short = $item.Name.Split('@')[0]
      $script:Crumbs = @($title, $short)
      $choice = Select-One $short @(
        New-Option 'keep' (T 'Leave it') (T 'back to the list, changing nothing')
        if ($item.Way -in $UpdateWays) { New-Option 'update' (T 'Update') (Get-UpdateText $item) }
        if ($item.Kind -ne 'mcp') { New-Option 'switch' $(if ($item.On) { T 'Turn off' } else { T 'Turn on' }) (Get-SwitchText $item) }
        New-Option 'remove' (T 'Uninstall') $how $back
      ) 'keep' @(if ($item.Way -notin $UpdateWays) { Get-UpdateText $item })
      $script:Crumbs = @($title)
      if ($choice -eq 'update') { Invoke-Task $title @($item.Name) { Update-Pieces @($item) } 'Done. Restart Claude Code so it uses the new versions.' '{0} could not be updated'; return }
      if ($choice -eq 'switch') { Invoke-Task $title @($item.Name) { Switch-Pieces @($item) } 'Done. Restart Claude Code so it takes the change.' '{0} could not be changed'; return }
      if ($choice -eq 'remove') { Invoke-Task $title @($item.Name) { Remove-Piece $item } 'Done. Restart Claude Code so it stops loading it.' '{0} could not be removed'; return }
    }
  }
  finally { $script:Crumbs = @() }
}

# The list to turn several on or off: marked is on. Returns the ones whose mark changed.
function Select-Switches([object[]] $Items) {
  $options = @(foreach ($item in $Items) { New-Option "$($item.Kind):$($item.Name)" $item.Name.Split('@')[0] (Get-ExtraText $item) '' (T $item.Group) })
  $was = @($Items | Where-Object On | ForEach-Object { "$($_.Kind):$($_.Name)" })
  $crumbs = $script:Crumbs
  $script:Crumbs = @($crumbs) + (T 'Turn on or off')
  try { $marked = Select-Many (T 'Turn on or off') $options $was @(T 'Marked: Claude Code loads it. Turned off, it stays installed and uses no context. A plugin takes its skills with it.') }
  finally { $script:Crumbs = $crumbs }
  if ($null -eq $marked) { return , @() }
  return , @($Items | Where-Object { $_.On -ne ($marked -ccontains "$($_.Kind):$($_.Name)") })
}

function Get-SwitchText($Item) {
  if (-not $Item.On) { return T 'Claude Code loads it again.' }
  if ($Item.Kind -eq 'skill') { return T 'Claude Code stops loading it, so it uses no context. It stays installed.' }
  return T 'Claude Code stops loading it and what it brings, so it uses no context. It stays installed.'
}

# In words, how $Item is updated or why it cannot be here.
function Get-UpdateText($Item) {
  switch ($Item.Way) {
    'claude' { return T 'Updated from its marketplace, {0}.' @($Item.Name.Split('@')[-1]) }
    'clone' { return T 'Updated from its marketplace, {0}.' @($Item.Name.Split('@')[-1]) }
    'skill' { return T 'Updated from its own repository.' }
    'git' { return T 'Updated with git pull: its folder is a clone.' }
    'float-ai' { return T 'It updates with float-ai: Update float-ai.' }
    'tools' { return T 'Its program is updated in Update tools.' }
    'unselected' { return T 'It is not selected in float-ai: mark it in Set up to update it.' }
    default { return T 'It cannot be updated from here: nothing says where it came from.' }
  }
}

function Invoke-SkillsMenu {
  Show-Page (T 'Update skills')
  Say (Paint muted (T 'Checking versions...'))
  $states = @(foreach ($entry in $Catalog) { if (Test-SkillWanted $entry) { Get-SkillUpdateState $entry } })
  if ($states.Count -eq 0) { Say (T 'No skill from another repository is selected.'); return }
  $options = @(foreach ($state in $states) {
      $short = { param($Ref) if ($Ref) { $Ref.Substring(0, [Math]::Min(7, $Ref.Length)) } else { '' } }
      $detail = (T 'Repository: {0}' @($state.Skill.repo -replace '\.git$', '')) + "`n" + (T 'Pinned by float-ai: {0}' @($state.Pinned.Substring(0, 7)))
      if ($state.Local) { $detail += "`n" + (T 'Updated on this machine: {0}' @($state.Skill.ref.Substring(0, 7))) }
      New-Option $state.Name $state.Name (Format-SkillUpdateState $state) $detail '' (Get-StateBadge $state.Status (& $short $state.Installed) (& $short $state.Latest))
    })
  $checked = @($states | Where-Object Status -in @('update', 'replaced') | ForEach-Object Name)
  $script:Crumbs = @(T 'Update skills')
  try { $chosen = Select-Many (T 'Update skills') $options $checked @(T 'Skills installed from their own repositories. Marked: the ones with a newer commit. The update stays on this machine until float-ai pins another commit.') }
  finally { $script:Crumbs = @() }
  if ($null -eq $chosen) { return }
  if ($chosen.Count -eq 0) { Show-Page (T 'Update skills'); Say (T 'Nothing to update.'); return }
  Invoke-Task (T 'Update skills') $chosen { Update-LocalSkills $chosen } 'Done. Restart Claude Code so it loads the new skills.' '{0} skill(s) could not be updated'
}

# The menu language, saved for this machine. Returns the language, or $null on esc.
function Select-Language {
  $value = Select-One 'Language / Idioma' @(
    New-Option 'en' 'English' 'menus in English'
    New-Option 'es' 'Español' 'menús en español'
  ) $script:Language
  if ($null -ne $value) { Save-Language $value; Sync-ModsLanguage }
  return $value
}

# Asks for the language the first time the menus open on this machine.
function Confirm-Language {
  if ($env:FLOAT_LANG -or (Get-SavedLanguage)) { return }
  [void] (Select-Language)
}

# The main menu's options, with an update star where the saved update check found one.
function Get-MainOptions {
  $setUp = T 'Set up'
  $keep = T 'Keep up to date'
  $more = T 'More'
  $options = @(
    New-Option 'setup' (T 'Set up') (T 'choose where, persona, components, plugins, skills and models, then install') '' $setUp
    New-Option 'models' (T 'Subagent models') (T 'a preset, or a model and effort per agent') '' $setUp
    New-Option 'upgrade' (T 'Update float-ai') (T 'get the latest float-ai and Gentle Shell, and reinstall with your choices') '' $keep (Get-UpdateBadge 'floatAi')
    New-Option 'tools' (T 'Update tools') (T 'claude, codegraph, engram, ffmpeg, gentle-pi, git, node: see versions and update them') '' $keep (Get-UpdateBadge 'tools')
    New-Option 'skills' (T 'Update skills') (T 'skills from their own repositories: see commits and update them') '' $keep (Get-UpdateBadge 'skills')
    New-Option 'doctor' (T 'Check') (T 'what differs from your choices') '' $keep
    New-Option 'list' (T 'List everything') (T 'what float-ai can install and what is installed') '' $keep
    New-Option 'pieces' (T 'Mods, plugins and skills') (T 'everything installed, from float-ai or yours: see what each one is, update it, turn it off or uninstall it') '' $keep
    New-Option 'commands' (T "Claude's commands") (T 'what you can type in Claude Code after a slash, such as /inventory, and what each one does') '' $keep
  )
  $options += New-Option 'claudemd' (T 'CLAUDE.md and backups') (T 'see the .md backups, or tighten your own rules with Claude') '' $more
  if (-not $script:ProjectDir) { $options += New-Option 'export' (T "Save this machine's changes") (T 'copy them into the repository, then review with git diff') '' $more }
  if ($script:ProjectDir) { $options += New-Option 'global' (T 'Switch to global') (T 'work on the setup for every project') '' $more }
  elseif ($StartDir -ne $Root -and -not (Test-HomeFolder $StartDir)) { $options += New-Option 'project' (T 'Switch to this project') (Format-Home $StartDir) '' $more }
  if (-not (Test-Tool 'float-ai')) { $options += New-Option 'link' (T 'Add the float-ai command') (T 'open this menu from any folder by typing float-ai') '' $more }
  $options += New-Option 'language' 'Language / Idioma' $(if ($script:Language -eq 'es') { 'Español' } else { 'English' }) '' $more
  $options += New-Option 'quit' (T 'Quit') '' '' $more
  return , $options
}

function Invoke-Menu {
  :menu while ($true) {
    $script:WatchCache = Start-UpdateCheck
    $options = Get-MainOptions
    $choice = Select-One (T 'What do you want to do?') $options 'setup' @() { Get-MainOptions }
    if ($null -eq $choice -or $choice -eq 'quit') { return }
    if ($choice -eq 'language') { [void] (Select-Language); continue }
    if ($choice -eq 'project') { Set-Scope $StartDir; continue }
    if ($choice -eq 'global') { Set-Scope ''; continue }
    $label = ($options | Where-Object Value -eq $choice | Select-Object -First 1).Label
    if ($choice -in @('upgrade', 'link')) { Show-Page $label }
    $pages = @{ doctor = { Test-All }; list = { Show-List }; export = { Export-All } }
    if ($pages.ContainsKey($choice)) {
      if (-not (Invoke-Page $label $pages[$choice])) { Wait-Menu }
      continue
    }
    switch ($choice) {
      'setup' { Invoke-Setup }
      'models' { Invoke-ModelsMenu }
      'upgrade' {
        $code = Invoke-Upgrade
        if ($code -ne 0) { Warn (T 'the update did not finish (exit code {0})' @($code)) }
        elseif (-not $DryRun) { Say (T 'Updated. Quit and reopen float-ai so the new version runs: this menu is still running the old one.') }
      }
      'tools' { Invoke-ToolsMenu }
      'skills' { Invoke-SkillsMenu }
      'pieces' { Invoke-PiecesMenu }
      'commands' { Invoke-CommandsMenu }
      'claudemd' { if (Invoke-ClaudeMdMenu) { continue menu } }
      'link' { $null = Install-Link }
    }
    if (-not $script:WentBack) { Wait-Menu }
  }
}

function Invoke-Install([switch] $Preview) {
  $was = $DryRun
  if ($Preview) { $script:DryRun = [switch] $true }
  try {
    if (Test-LiveWanted) {
      $sections = @('Models', 'Files', 'Settings')
      if (-not $SkipPlugins) { $sections += @('Local marketplaces', 'Marketplaces and plugins') }
      $sections += 'Skills from their repositories'
      if ((Get-GentlePackage)) { $sections += 'From Gentle Shell' }
      $sections += 'MCP servers'
      if ($GentleDir -and -not $script:ProjectDir) { $sections += 'Gentle Shell' }
      if (Test-CopilotWanted) { $sections += 'Copilot' }
      Start-Live $(if ($DryRun) { T 'Previewing the install' } else { T 'Installing' }) $sections
    }
    if (-not $DryRun) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)) }
    Sync-Models
    Install-Files
    Install-Settings
    Protect-LocalFiles
    if (-not $SkipPlugins) { Install-Clones; Install-Plugins }
    Install-Skills
    Install-FromGentle
    Install-Mcp
    Install-ForGentle
    Install-ForCopilot
    if ($GentleDir -and -not $script:ProjectDir) { Resolve-GentleDropped }
    Resolve-Dropped
    Save-InstalledRecord
    Install-LinkIfMissing
    Done $(if ($DryRun) { 'Preview done: nothing was changed.' } else { 'Done. Restart Claude Code so it reads the new settings.' })
  }
  finally {
    # A run that stopped early leaves the live screen as it was, with its log written.
    if ($script:Live) { $log = $script:Live.LogPath; Exit-Live; Write-Host ''; Say (T 'Full log: {0}' @(Format-Home $log)) }
    $script:DryRun = $was
  }
}

# ------------------------------------------------------------------ upgrade and link

# Pulls the latest float-ai, then installs it with a fresh process, so the new script runs.
# Returns the exit code: 1 when the pull fails, otherwise the install's.
# Whether an upgrade may update Gentle Shell: only the package npm installed for the whole
# machine, never a folder FLOAT_GENTLE_PACKAGE names, nor for one project.
function Test-GentleUpgradable { return -not $env:FLOAT_GENTLE_PACKAGE -and -not $script:ProjectDir }

# Updates Gentle Shell when it is installed and npm has a newer one. Returns whether that went
# well; without the package, a newer version or an answer from npm there is nothing to do.
function Update-GentleShell {
  if ($Offline -or -not (Test-GentleUpgradable)) { return $true }
  $tool = @(Get-Tools | Where-Object { $_.name -eq 'gentle-pi' }) | Select-Object -First 1
  if (-not $tool -or (Get-ToolState $tool).Status -ne 'update') { return $true }
  return (Update-Tools @('gentle-pi') -Upgrading) -eq 0
}

function Invoke-Upgrade {
  $live = -not $Bundled -and -not $DryRun -and (Test-LiveWanted)
  if ($live) { Start-Live (T 'Update float-ai') @('float-ai', 'gentle-pi') -Task; Enter-LiveItem 'float-ai' } else { Section 'Update float-ai' }
  # The copy that ships with an app is never pulled: the app's own update replaces it.
  if ($Bundled) { Warn (T 'this float-ai ships with the app and updates with it: update the app to get a newer float-ai'); return 1 }
  Step (T '{0} in {1}' @('git pull --ff-only', (Format-Home $Root)))
  if (-not $DryRun) {
    # A local branch with no remote branch to follow has nothing to pull: say so, instead of git's advice.
    $upstream = "$(git -C $Root rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null)".Trim()
    if ($LASTEXITCODE -ne 0 -or $upstream -eq '') {
      $branch = "$(git -C $Root rev-parse --abbrev-ref HEAD 2>$null)".Trim()
      Warn (T 'the float-ai folder is on branch {0}, which follows no remote branch: run git -C "{1}" switch main, then try again' @($branch, $Root))
      if ($live) { Stop-Live (T 'float-ai was not updated.') -Failed }
      return 1
    }
    $code = @(Invoke-Program @('git', '-C', $Root, 'pull', '--ff-only'))[-1]
    if ($code -ne 0) { Warn (T 'could not pull {0} without a merge: local changes or local commits are in the way (see git''s message above)' @($upstream)); if ($live) { Stop-Live (T 'float-ai was not updated.') -Failed }; return 1 }
    # The checkout is now at its upstream, whatever the install after it does: the saved check is stale.
    Clear-UpdateCache
  }
  # Before the install, which copies what the package holds. When it cannot be updated, the
  # install goes on with the version that is here, and the upgrade still ends as failed.
  $gentle = Update-GentleShell
  $gentleText = T 'Gentle Shell was not updated: close it and try again, or run {0} in a terminal with permission to write there' @('npm install -g gentle-pi@latest')
  if (-not $gentle) { Warn $gentleText }
  # The install draws a screen of its own.
  if ($live) { Exit-Live }
  $arguments = @('-NoProfile', '-File', (Join-Path $Root 'float.ps1'), 'install')
  if ($script:ProjectDir) { $arguments += @('-Project', $script:ProjectDir) }
  if ($Prune) { $arguments += '-Prune' }
  if ($SkipPlugins) { $arguments += '-SkipPlugins' }
  if ($DryRun) { $arguments += '-DryRun' }
  if ($script:Scripted -or [Console]::IsOutputRedirected) {
    & (Get-Process -Id $PID).Path @arguments | Out-Host
    $code = [int] $LASTEXITCODE
  } else {
    # On the terminal itself, so the install draws its live screen.
    $start = [Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
    foreach ($argument in $arguments) { $start.ArgumentList.Add($argument) }
    $start.UseShellExecute = $false
    $process = [Diagnostics.Process]::Start($start)
    $process.WaitForExit()
    $code = $process.ExitCode
  }
  # The install wrote float.local.json (its record of what it installed): a menu that stays
  # open must save its next choices over that file, not over what it read before.
  $script:Local = Read-Local $script:LocalPath
  # Said again below the install's screen, which took the place of the first one.
  if ($live -and -not $gentle) { Warn $gentleText }
  if ($code -eq 0 -and -not $gentle) { return 1 }
  return $code
}

# A float-ai command on the PATH that opens this checkout's menu from any folder.
# Exit codes: 0 written and on PATH, 3 written but the folder is not on PATH (the line to add is printed).
# Where the float-ai command goes and what it holds.
function Get-LinkTarget {
  $script = Join-Path $Root 'float.ps1'
  $bin = if ($env:FLOAT_AI_BIN) { $env:FLOAT_AI_BIN }
    elseif ($IsWindows) { Join-Path $env:LOCALAPPDATA 'float-ai/bin' }
    else { Join-Path $HomeDir '.local/bin' }
  $file = Join-Path $bin $(if ($IsWindows) { 'float-ai.cmd' } else { 'float-ai' })
  # Quotes and percent signs in the path would otherwise end the string or expand as variables.
  $text = if ($IsWindows) { "@echo off`r`npwsh -NoProfile -File `"$($script.Replace('%', '%%'))`" %*`r`n" }
    else { "#!/bin/sh`nexec pwsh -NoProfile -File '$($script.Replace("'", "'\''"))' `"`$@`"`n" }
  return [pscustomobject]@{ Bin = $bin; File = $file; Text = $text }
}

# The <Name>.ps1 that a former <Name> command Install-Link wrote runs: the path after -File,
# quoted for cmd.exe or for sh. $null for any other file.
function Get-FormerLinkScript([string] $Text, [string] $Name) {
  $match = [regex]::Match($Text, @'
pwsh -NoProfile -File (?:"([^"\r\n]+)"|'((?:[^'\r\n]|'\\'')+)')
'@)
  if (-not $match.Success) { return $null }
  $path = if ($match.Groups[1].Success) { $match.Groups[1].Value.Replace('%%', '%') }
    else { $match.Groups[2].Value.Replace("'\''", "'") }
  # Either separator: a command written on Windows names a Windows path wherever it is read.
  if (($path -split '[\\/]')[-1] -ne "$Name.ps1") { return $null }
  return $path
}

# Under its earlier names the command was batrix, then poly, written next to where float-ai
# goes (on Windows in its own batrix/bin or poly/bin folder). Each ran batrix.ps1 or poly.ps1:
# remove it when that script is gone or is this kit's own former one, and keep one that runs
# a script of that name still there elsewhere (another checkout that still uses the name).
function Remove-FormerLink {
  foreach ($name in @('batrix', 'poly')) {
    $bin = if ($env:FLOAT_AI_BIN) { $env:FLOAT_AI_BIN }
      elseif ($IsWindows) { Join-Path $env:LOCALAPPDATA "$name/bin" }
      else { Join-Path $HomeDir '.local/bin' }
    $file = Join-Path $bin $(if ($IsWindows) { "$name.cmd" } else { $name })
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
    $script = Get-FormerLinkScript ([IO.File]::ReadAllText($file)) $name
    if (-not $script) { continue }
    $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    $own = try { [string]::Equals([IO.Path]::GetFullPath($script), [IO.Path]::GetFullPath((Join-Path $Root "$name.ps1")), $comparison) } catch { $false }
    if (-not $own -and (Test-Path -LiteralPath $script -PathType Leaf)) { continue }
    Step (T 'remove the former command {0}' @($file))
    if ($DryRun) { continue }
    Remove-Item -LiteralPath $file -Force
    # Its own folder goes too once empty; an empty folder left on the PATH does no harm.
    if ($IsWindows -and -not $env:FLOAT_AI_BIN) {
      foreach ($dir in @($bin, (Split-Path -Parent $bin))) {
        if ((Test-Path -LiteralPath $dir) -and -not (Get-ChildItem -LiteralPath $dir -Force)) { Remove-Item -LiteralPath $dir -Force }
      }
    }
  }
}

# Every install adds the float-ai command when it is missing, so it does not depend on the installer.
function Install-LinkIfMissing {
  if ($script:ProjectDir) { return }
  Remove-FormerLink
  $target = Get-LinkTarget
  if ((Test-Tool 'float-ai') -or ((Test-Path -LiteralPath $target.File) -and [IO.File]::ReadAllText($target.File) -eq $target.Text)) { return }
  Section 'float-ai command'
  [void] (Install-Link)
}

function Install-Link {
  $script = Join-Path $Root 'float.ps1'
  $onWindows = $IsWindows
  $target = Get-LinkTarget
  $bin = $target.Bin
  $file = $target.File
  $text = $target.Text
  Step (T 'write {0}' @($file))
  if ($DryRun) { return 0 }
  New-Item -ItemType Directory -Path $bin -Force | Out-Null
  [IO.File]::WriteAllText($file, $text, [Text.UTF8Encoding]::new($false))
  if (-not $onWindows) { chmod +x $file }
  Remove-FormerLink
  $separator = [IO.Path]::PathSeparator
  if ($onWindows -and -not $env:FLOAT_AI_BIN) {
    # Read the user PATH as stored (unexpanded, same value kind) so %VARS% in it survive.
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try {
      $raw = [string] $key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
      $kind = try { $key.GetValueKind('Path') } catch { [Microsoft.Win32.RegistryValueKind]::ExpandString }
      $parts = @($raw -split [regex]::Escape($separator) | Where-Object { $_ })
      $present = @($parts | Where-Object { $_.TrimEnd('\') -ieq $bin.TrimEnd('\') -or [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -ieq $bin.TrimEnd('\') }).Count -gt 0
      if (-not $present) {
        Step (T 'add {0} to your PATH' @($bin))
        $key.SetValue('Path', ((@($parts) + $bin) -join $separator), $kind)
        # Setting and removing a temporary variable broadcasts the change to running programs.
        [Environment]::SetEnvironmentVariable('FLOAT_AI_PATH_REFRESH', '1', 'User')
        [Environment]::SetEnvironmentVariable('FLOAT_AI_PATH_REFRESH', $null, 'User')
      }
    }
    finally { $key.Dispose() }
    if (@($env:Path -split [regex]::Escape($separator)) -notcontains $bin) { $env:Path = "$env:Path$separator$bin" }
  } elseif (@($env:PATH -split [regex]::Escape($separator)) -notcontains $bin) {
    Warn (T '{0} is not on your PATH.' @($bin))
    if ($onWindows) { Note (T 'Add {0} to your PATH, or run {1} directly.' @($bin, $script)) }
    else {
      $folder = if ($bin -eq (Join-Path $HomeDir '.local/bin')) { '$HOME/.local/bin' } else { $bin }
      Note 'Add this line to ~/.zshrc or ~/.bashrc, then open a new terminal:'
      Note "  export PATH=`"${folder}:`$PATH`""
    }
    return 3
  }
  # Inside a live install, the line joins install's summary box: Done there would close the screen early.
  $next = 'Open a new terminal and run float-ai from any folder (float-ai setup -Project . for one project).'
  if ($script:Live) { Note $next } else { Done (T 'Done. {0}' @(T $next)) }
  return 0
}

# ------------------------------------------------------------------ main

try { if ($Project) { Set-Scope $Project } }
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
    'skills' {
      if (-not $Names) { Show-Skills }
      else { exit ([int] ((Update-LocalSkills $Names) -gt 0)) }
    }
  }
}
finally {
  # What an update changed makes the saved check old: forget it, so no star stays behind.
  # upgrade, tools and skills clear it themselves, from the command line and the menu alike.
  if ($Command -eq 'update') { Clear-UpdateCache }
  try { Limit-Backups } catch { Warn (T 'could not tidy the old backups: {0}' @($_.Exception.Message)) }
  if ($Interactive) { [Console]::Out.Write("$Esc[?25h") }
  if ($OutputEncodingWas) { try { [Console]::OutputEncoding = $OutputEncodingWas } catch { } }
  foreach ($dir in $script:Checkouts.Values) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
  Remove-GentleAiStage
}
