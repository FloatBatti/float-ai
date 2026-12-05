#Requires -Version 7.5
<#
.SYNOPSIS
  Install, export and check the float-ai Claude Code workspace.

.DESCRIPTION
  install  Makes this machine match the repository: copies the files under claude/
           into ~/.claude, merges manifest/settings.json into ~/.claude/settings.json,
           adds the MCP servers in manifest/mcp.json, clones the local marketplaces in
           manifest/clones.json, and installs every enabled plugin. Everything it is about
           to overwrite is backed up first under ~/.claude/backups/workspace-<time>/.
  export   Copies this machine's state back into the repository (the reverse of install).
  doctor   Reports what differs between the repository and this machine. Changes nothing.
  list     Lists everything float-ai can install: plugins and mods, skills (with their pinned
           commit and whether a newer one exists), subagent models, MCP servers, tools.
  update   Moves catalog skills (manifest/skills.json) to their repository's latest commit
           and installs them. Review the new refs with git diff.

  Skills in manifest/skills.json are not stored here: install fetches each from its
  repository at the pinned commit (ref) into ~/.claude/skills/<name>.

.EXAMPLE
  ./float.ps1 doctor
  ./float.ps1 install -DryRun
  ./float.ps1 install
  ./float.ps1 export
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0, Mandatory)]
  [ValidateSet('install', 'export', 'doctor', 'list', 'update')]
  [string] $Command,
  # Show what install would change, and change nothing.
  [switch] $DryRun,
  # On install, also delete files under the managed folders that the repository does not have.
  [switch] $Prune,
  # On install, skip marketplaces and plugins.
  [switch] $SkipPlugins,
  # For doctor and list: do not ask the skills' repositories for newer commits.
  [switch] $Offline,
  # For update: the catalog skills to update. Default: all of them.
  [Parameter(Position = 1, ValueFromRemainingArguments)]
  [string[]] $Names
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$Root = $PSScriptRoot
$HomeDir = [Environment]::GetFolderPath('UserProfile')
$ClaudeDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HomeDir '.claude' }
$ClaudeJson = if ($env:CLAUDE_CONFIG_DIR) { Join-Path $env:CLAUDE_CONFIG_DIR '.claude.json' } else { Join-Path $HomeDir '.claude.json' }
$RepoClaude = Join-Path $Root 'claude'
$Secret = '{{SECRET}}'
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$BackupDir = Join-Path $ClaudeDir "backups/float-$Stamp"
$script:Drift = 0

# ------------------------------------------------------------------ output

function Say([string] $Text) { Write-Host $Text }
function Step([string] $Text) { Write-Host "  $(if ($DryRun) { 'would ' } else { '' })$Text" -ForegroundColor Cyan }
function Warn([string] $Text) { Write-Host "  ! $Text" -ForegroundColor Yellow }
function Drift-Note([string] $Text) { $script:Drift++; Write-Host "  ~ $Text" -ForegroundColor Yellow }
function Ok([string] $Text) { Write-Host "  ok $Text" -ForegroundColor DarkGray }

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
  [IO.File]::WriteAllText($tmp, (ConvertTo-JsonText $Value) + "`n", [Text.UTF8Encoding]::new($false))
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

function Test-Excluded([string] $Relative) {
  # Catalog skills come from their own repositories, not from claude/.
  foreach ($skill in $Catalog) {
    if ($Relative.StartsWith("skills/$($skill.name)/")) { return $true }
  }
  foreach ($prefix in $Config.exclude) {
    if ($Relative -eq $prefix -or $Relative.StartsWith("$prefix/")) { return $true }
  }
  foreach ($segment in $Relative.Split('/')) {
    if ($Config.excludeSegments -contains $segment) { return $true }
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
  $kept = @($files | Where-Object { -not (Test-Excluded $_) } | Sort-Object)
  return , $kept
}

function Get-Hash([string] $Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }

function Backup([string] $Path) {
  if ($DryRun -or -not (Test-Path -LiteralPath $Path)) { return }
  $relative = [IO.Path]::GetRelativePath($HomeDir, $Path)
  $target = Join-Path $BackupDir $relative
  New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
  Copy-Item -LiteralPath $Path -Destination $target -Force
}

function Test-Tool([string] $Name) { return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue) }

function Invoke-Claude([string[]] $Arguments, [string] $Stdin) {
  Step "claude $($Arguments -join ' ')"
  if ($DryRun) { return }
  if ($PSBoundParameters.ContainsKey('Stdin')) { $Stdin | & claude @Arguments | Out-Host } else { & claude @Arguments | Out-Host }
  if ($LASTEXITCODE -ne 0) { Warn "claude $($Arguments -join ' ') failed (exit $LASTEXITCODE)" }
}

# ------------------------------------------------------------------ settings

function Get-RepoSettings { return Read-Json (Join-Path $Root 'manifest/settings.json') }

function Merge-Settings($Machine, $Repo) {
  $out = Copy-Dict $Machine
  foreach ($key in $Config.settings.replace) {
    if ($Repo.Contains($key)) { $out[$key] = $Repo[$key] }
  }
  foreach ($key in $Config.settings.union) {
    if (-not $Repo.Contains($key)) { continue }
    $merged = if ($out.Contains($key) -and $out[$key] -is [System.Collections.IDictionary]) { Copy-Dict $out[$key] } else { [ordered]@{} }
    foreach ($entry in @($Repo[$key].Keys)) { $merged[$entry] = $Repo[$key][$entry] }
    $out[$key] = $merged
  }
  return $out
}

# The machine's values for the managed keys. For union keys, entries only the repo has
# (added there and not installed here yet) are kept; delete them from the manifest by hand.
function Export-Settings($Machine, $Repo) {
  $out = [ordered]@{}
  $drop = $Config.settings.dropOnExport
  foreach ($key in @($Config.settings.replace) + @($Config.settings.union)) {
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
      if ($null -eq $known) { Warn "MCP server '$Name' needs $field.${key}: add it by hand with 'claude mcp add-json'"; return $null }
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

function Get-MachineMcp {
  $json = Read-Json $ClaudeJson
  if ($json.Contains('mcpServers')) { return $json['mcpServers'] }
  return [ordered]@{}
}

# ------------------------------------------------------------------ models
# manifest/models.json sets the model and effort of each subagent; they live in the
# frontmatter of claude/agents/<name>.md.

$ModelsPath = Join-Path $Root 'manifest/models.json'
$ValidModels = @('fable', 'opus', 'sonnet', 'haiku')
$ValidEfforts = @('', 'low', 'medium', 'high', 'xhigh', 'max')

function Get-AgentFrontmatter([string] $Path) {
  $text = [IO.File]::ReadAllText($Path)
  $match = [regex]::Match($text, '\A---\r?\n([\s\S]*?)\r?\n---')
  if (-not $match.Success) { return $null }
  $out = @{ model = ''; effort = '' }
  foreach ($line in $match.Groups[1].Value -split '\r?\n') {
    if ($line -match '^(model|effort):\s*(\S*)\s*$') { $out[$Matches[1]] = $Matches[2] }
  }
  return $out
}

# Writes model and effort into the agent file's frontmatter. Returns $true when the file changed.
function Set-AgentFrontmatter([string] $Path, [string] $Model, [string] $Effort) {
  $text = [IO.File]::ReadAllText($Path)
  $match = [regex]::Match($text, '\A---\r?\n([\s\S]*?)\r?\n---')
  if (-not $match.Success) { Warn "no frontmatter in $Path"; return $false }
  $lines = [System.Collections.Generic.List[string]]::new()
  foreach ($line in $match.Groups[1].Value -split '\r?\n') {
    if ($line -notmatch '^(model|effort):') { $lines.Add($line) }
  }
  $at = $lines.Count
  for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^tools:') { $at = $i; break } }
  $insert = @("model: $Model") + $(if ($Effort) { @("effort: $Effort") } else { @() })
  $lines.InsertRange($at, [string[]] $insert)
  $updated = "---`n" + ($lines -join "`n") + "`n---" + $text.Substring($match.Length)
  if ($updated -ceq $text) { return $false }
  if (-not $DryRun) { [IO.File]::WriteAllText($Path, $updated, [Text.UTF8Encoding]::new($false)) }
  return $true
}

function Test-ModelChoice([string] $Name, $Choice) {
  if ($ValidModels -notcontains $Choice.model) { Warn "models.json: '$Name' has unknown model '$($Choice.model)'"; return $false }
  $effort = if ($Choice.Contains('effort')) { [string] $Choice.effort } else { '' }
  if ($ValidEfforts -notcontains $effort) { Warn "models.json: '$Name' has unknown effort '$effort'"; return $false }
  if ($Choice.model -eq 'haiku' -and $effort) { Warn "models.json: '$Name' uses haiku, which takes no effort"; return $false }
  return $true
}

# models.json -> claude/agents (in the repository, before the files are copied).
function Sync-Models {
  Say 'Models'
  $models = (Read-Json $ModelsPath)['agents']
  foreach ($name in @($models.Keys)) {
    $choice = $models[$name]
    if (-not (Test-ModelChoice $name $choice)) { continue }
    $path = Join-Path $RepoClaude "agents/$name.md"
    if (-not (Test-Path -LiteralPath $path)) { Warn "models.json names '$name', but claude/agents/$name.md does not exist"; continue }
    $effort = if ($choice.Contains('effort')) { [string] $choice.effort } else { '' }
    if (Set-AgentFrontmatter $path $choice.model $effort) { Step "set $name to $($choice.model) $effort" } else { Ok "$name $($choice.model) $effort" }
  }
}

# claude/agents -> models.json (after export took the machine's agent files).
function Export-Models {
  $manifest = Read-Json $ModelsPath
  foreach ($name in @($manifest['agents'].Keys)) {
    $path = Join-Path $RepoClaude "agents/$name.md"
    if (-not (Test-Path -LiteralPath $path)) { continue }
    $front = Get-AgentFrontmatter $path
    if ($null -eq $front -or -not $front.model) { continue }
    $manifest['agents'][$name] = [ordered]@{ model = $front.model; effort = $front.effort }
  }
  Write-Json $ModelsPath $manifest
  Ok 'manifest/models.json'
}

function Test-Models {
  Say 'Models'
  $models = (Read-Json $ModelsPath)['agents']
  foreach ($name in @($models.Keys)) {
    $choice = $models[$name]
    if (-not (Test-ModelChoice $name $choice)) { $script:Drift++; continue }
    $path = Join-Path $ClaudeDir "agents/$name.md"
    if (-not (Test-Path -LiteralPath $path)) { Drift-Note "agent $name is not installed"; continue }
    $front = Get-AgentFrontmatter $path
    $effort = if ($choice.Contains('effort')) { [string] $choice.effort } else { '' }
    if ($front.model -ne $choice.model -or $front.effort -ne $effort) {
      Drift-Note "agent $name runs $($front.model) $($front.effort), models.json says $($choice.model) $effort"
    } else { Ok "$name $($choice.model) $effort" }
  }
}

# ------------------------------------------------------------------ install

function Install-Files {
  Say 'Files'
  $repoFiles = Get-ManagedFiles $RepoClaude
  foreach ($relative in $repoFiles) {
    $source = Join-Path $RepoClaude $relative
    $target = Join-Path $ClaudeDir $relative
    if ((Test-Path -LiteralPath $target) -and (Get-Hash $source) -eq (Get-Hash $target)) { continue }
    Step "copy $relative"
    if ($DryRun) { continue }
    Backup $target
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    Copy-Item -LiteralPath $source -Destination $target -Force
  }
  foreach ($relative in (Get-ManagedFiles $ClaudeDir)) {
    if ($repoFiles -contains $relative) { continue }
    if (-not $Prune) { Warn "only on this machine: $relative (use -Prune to delete it)"; continue }
    Step "delete $relative"
    if ($DryRun) { continue }
    Backup (Join-Path $ClaudeDir $relative)
    Remove-Item -LiteralPath (Join-Path $ClaudeDir $relative) -Force
  }
}

function Install-Settings {
  Say 'Settings'
  $path = Join-Path $ClaudeDir 'settings.json'
  $machine = Read-Json $path
  $merged = Merge-Settings $machine (Expand-Tokens (Get-RepoSettings))
  if (Same $machine $merged) { Ok 'settings.json'; return }
  Step 'update settings.json'
  if ($DryRun) { return }
  Backup $path
  Write-Json $path $merged
}

function Install-Mcp {
  Say 'MCP servers'
  $repo = (Read-Json (Join-Path $Root 'manifest/mcp.json'))['mcpServers']
  $machine = Get-MachineMcp
  if (-not $DryRun) { Backup $ClaudeJson }
  foreach ($name in @($repo.Keys)) {
    $current = if ($machine.Contains($name)) { $machine[$name] } else { $null }
    $wanted = Resolve-Mcp $name $repo[$name] $current
    if ($null -eq $wanted) { continue }
    if ($null -ne $current -and (Same (Complete-McpType $current) (Complete-McpType $wanted))) { Ok $name; continue }
    if ($null -ne $current) { Invoke-Claude @('mcp', 'remove', $name, '--scope', 'user') }
    Invoke-Claude @('mcp', 'add-json', $name, (ConvertTo-JsonText $wanted -Compress), '--scope', 'user')
  }
}

function Install-Clones {
  Say 'Local marketplaces'
  $base = Join-Path $ClaudeDir 'local-marketplaces'
  foreach ($clone in (Read-Json (Join-Path $Root 'manifest/clones.json'))['clones']) {
    $dir = Join-Path $base $clone.dir
    if (-not (Test-Path -LiteralPath $dir)) {
      Step "clone $($clone.repo)"
      if (-not $DryRun) {
        git clone --depth 1 $clone.repo $dir
        if ($LASTEXITCODE -ne 0) { Warn "could not clone $($clone.repo)"; continue }
      }
    }
    if (-not $clone.Contains('marketplacePatch')) { Ok $clone.dir; continue }
    $file = Join-Path $dir '.claude-plugin/marketplace.json'
    $current = Read-Json $file
    $patched = Copy-Dict $current
    foreach ($key in @($clone.marketplacePatch.Keys)) { $patched[$key] = $clone.marketplacePatch[$key] }
    if (Same $current $patched) { Ok $clone.dir; continue }
    Step "patch $($clone.dir)/.claude-plugin/marketplace.json"
    if (-not $DryRun) { Write-Json $file $patched }
  }
}

function Install-Plugins {
  Say 'Marketplaces and plugins'
  $settings = Expand-Tokens (Get-RepoSettings)
  $known = Read-Json (Join-Path $ClaudeDir 'plugins/known_marketplaces.json')
  foreach ($name in @($settings.extraKnownMarketplaces.Keys)) {
    if ($known.Contains($name)) { continue }
    $source = $settings.extraKnownMarketplaces[$name].source
    $where = switch ($source.source) {
      'github' { $source.repo }
      'directory' { $source.path }
      'git' { $source.url }
      'url' { $source.url }
      default { $null }
    }
    if ($null -eq $where) { Warn "marketplace '$name' has a source this script does not know: add it by hand"; continue }
    Invoke-Claude @('plugin', 'marketplace', 'add', $where)
  }
  $installed = (Read-Json (Join-Path $ClaudeDir 'plugins/installed_plugins.json'))
  $plugins = if ($installed.Contains('plugins')) { $installed['plugins'] } else { [ordered]@{} }
  foreach ($id in @($settings.enabledPlugins.Keys)) {
    if ($plugins.Contains($id)) { continue }
    Invoke-Claude @('plugin', 'install', $id)
  }
}

# ------------------------------------------------------------------ export

function Export-All {
  Say 'Files'
  $machineFiles = Get-ManagedFiles $ClaudeDir
  # Every file under claude/, excluded ones too, so a newly excluded path leaves the repo.
  $repoFiles = @(Get-ChildItem -LiteralPath $RepoClaude -Recurse -File -Force |
      ForEach-Object { [IO.Path]::GetRelativePath($RepoClaude, $_.FullName).Replace('\', '/') })
  foreach ($relative in $machineFiles) {
    $source = Join-Path $ClaudeDir $relative
    $target = Join-Path $RepoClaude $relative
    if ((Test-Path -LiteralPath $target) -and (Get-Hash $source) -eq (Get-Hash $target)) { continue }
    Step "take $relative"
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    Copy-Item -LiteralPath $source -Destination $target -Force
  }
  foreach ($relative in $repoFiles) {
    if ($machineFiles -contains $relative) { continue }
    Step "drop $relative (gone from this machine)"
    Remove-Item -LiteralPath (Join-Path $RepoClaude $relative) -Force
  }
  Get-ChildItem -LiteralPath $RepoClaude -Recurse -Directory | Sort-Object { $_.FullName.Length } -Descending |
    Where-Object { -not (Get-ChildItem -LiteralPath $_.FullName -Force) } | Remove-Item -Force

  Say 'Models'
  Export-Models

  Say 'Settings'
  Write-Json (Join-Path $Root 'manifest/settings.json') (Export-Settings (Read-Json (Join-Path $ClaudeDir 'settings.json')) (Expand-Tokens (Get-RepoSettings)))
  Ok 'manifest/settings.json'

  Say 'MCP servers'
  Write-Json (Join-Path $Root 'manifest/mcp.json') ([ordered]@{ mcpServers = Export-Mcp (Get-MachineMcp) })
  Ok 'manifest/mcp.json'
  Say 'Review the change with git diff before you commit it.'
}

# ------------------------------------------------------------------ catalog skills

function Get-SkillState($Skill) {
  $dir = Join-Path $ClaudeDir "skills/$($Skill.name)"
  if (-not (Test-Path -LiteralPath $dir)) { return 'missing' }
  $marker = Read-Json (Join-Path $dir $SourceMarker)
  if ($marker.Count -eq 0) { return 'untracked' }
  if ($marker['repo'] -ne $Skill.repo -or $marker['path'] -ne $Skill.path -or $marker['ref'] -ne $Skill.ref) { return 'outdated' }
  return 'ok'
}

# A checkout of $Repo at $Ref, cached for this run.
$script:Checkouts = @{}
function Get-Checkout([string] $Repo, [string] $Ref) {
  $key = "$Repo@$Ref"
  if ($script:Checkouts.ContainsKey($key)) { return $script:Checkouts[$key] }
  $dir = Join-Path ([IO.Path]::GetTempPath()) "float-ai-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
  git init -q $dir
  git -C $dir fetch -q --depth 1 $Repo $Ref
  if ($LASTEXITCODE -ne 0) { Warn "could not fetch $Repo at $Ref"; return $null }
  git -C $dir -c advice.detachedHead=false checkout -q FETCH_HEAD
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

function Install-Skill($Skill) {
  $target = Join-Path $ClaudeDir "skills/$($Skill.name)"
  Step "install skill $($Skill.name) from $($Skill.repo) at $($Skill.ref.Substring(0, 7))"
  if ($DryRun) { return }
  $checkout = Get-Checkout $Skill.repo $Skill.ref
  if ($null -eq $checkout) { return }
  $source = if ($Skill.path) { Join-Path $checkout $Skill.path } else { $checkout }
  if (-not (Test-Path -LiteralPath (Join-Path $source 'SKILL.md'))) { Warn "no SKILL.md at $($Skill.path) in $($Skill.repo)"; return }
  if (Test-Path -LiteralPath $target) {
    $backup = Join-Path $BackupDir ".claude/skills/$($Skill.name)"
    New-Item -ItemType Directory -Path (Split-Path -Parent $backup) -Force | Out-Null
    Move-Item -LiteralPath $target -Destination $backup -Force
  }
  New-Item -ItemType Directory -Path $target -Force | Out-Null
  Get-ChildItem -LiteralPath $source -Force | Where-Object { $_.Name -ne '.git' } |
    Copy-Item -Destination $target -Recurse -Force
  Write-Marker $target $Skill
}

function Install-Skills {
  Say 'Skills from their repositories'
  foreach ($skill in $Catalog) {
    if (-not $skill.install) { continue }
    if ((Get-SkillState $skill) -eq 'ok') {
      $dir = Join-Path $ClaudeDir "skills/$($skill.name)"
      $marker = Read-Json (Join-Path $dir $SourceMarker)
      if ($marker['workspace'] -ne $Root.Replace('\', '/') -and -not $DryRun) { Write-Marker $dir $skill }
      Ok $skill.name
      continue
    }
    Install-Skill $skill
  }
}

function Update-Skills {
  $path = Join-Path $Root 'manifest/skills.json'
  $manifest = Read-Json $path
  $changed = $false
  foreach ($skill in $manifest['skills']) {
    if ($Names -and $Names -notcontains $skill.name) { continue }
    $head = Get-LatestRef $skill.repo
    if (-not $head) { Warn "could not reach $($skill.repo)"; continue }
    if ($head -eq $skill.ref) { Ok "$($skill.name) is at the latest commit"; continue }
    Step "update $($skill.name): $($skill.ref.Substring(0, 7)) -> $($head.Substring(0, 7))"
    $skill.ref = $head
    $changed = $true
    if ($skill.install) { Install-Skill $skill }
  }
  if ($changed -and -not $DryRun) {
    Write-Json $path $manifest
    Say 'manifest/skills.json updated. Review it with git diff before you commit it.'
  }
}

function Show-List {
  $settings = Get-RepoSettings
  $installed = Read-Json (Join-Path $ClaudeDir 'plugins/installed_plugins.json')
  $plugins = if ($installed.Contains('plugins')) { $installed['plugins'] } else { [ordered]@{} }
  Say 'Plugins and mods (manifest/settings.json)'
  foreach ($id in @($settings.enabledPlugins.Keys | Sort-Object)) {
    $state = if (-not $settings.enabledPlugins[$id]) { 'off' } elseif ($plugins.Contains($id)) { 'installed' } else { 'not installed' }
    Say ("  {0,-48} {1}" -f $id, $state)
  }
  Say 'Skills from their repositories (manifest/skills.json)'
  foreach ($skill in $Catalog) {
    $state = Get-SkillState $skill
    if (-not $skill.install) { $state = "off ($state)" }
    elseif (-not $Offline) {
      $latest = Get-LatestRef $skill.repo
      if ($latest -and $latest -ne $skill.ref) { $state = "update ($($latest.Substring(0, 7)))" }
    }
    Say ("  {0,-16} {1,-12} {2,-9} {3}" -f $skill.name, $state, $skill.ref.Substring(0, 7), $skill.description)
    Say ("  {0,-16} {1}" -f '', ($skill.repo -replace '\.git$', ''))
  }
  Say 'Skills kept in this repository (claude/skills)'
  foreach ($dir in Get-ChildItem -LiteralPath (Join-Path $RepoClaude 'skills') -Directory) { Say "  $($dir.Name)" }
  Say 'Subagent models (manifest/models.json)'
  $models = (Read-Json $ModelsPath)['agents']
  foreach ($name in @($models.Keys)) { Say ("  {0,-16} {1} {2}" -f $name, $models[$name].model, $models[$name].effort) }
  Say 'MCP servers (manifest/mcp.json)'
  foreach ($name in @((Read-Json (Join-Path $Root 'manifest/mcp.json'))['mcpServers'].Keys)) { Say "  $name" }
  Say 'Tools (manifest/tools.json)'
  foreach ($tool in (Read-Json (Join-Path $Root 'manifest/tools.json'))['tools']) {
    Say ("  {0,-12} {1}" -f $tool.name, $(if (Test-Tool $tool.name) { 'found' } else { "missing: $($tool.install)" }))
  }
}

# ------------------------------------------------------------------ doctor

function Test-All {
  Say 'Tools'
  foreach ($tool in (Read-Json (Join-Path $Root 'manifest/tools.json'))['tools']) {
    if (Test-Tool $tool.name) { Ok $tool.name } else { Drift-Note "missing $($tool.name), needed by $($tool.neededBy). Install: $($tool.install)" }
  }

  Say 'Files'
  $repoFiles = Get-ManagedFiles $RepoClaude
  $machineFiles = Get-ManagedFiles $ClaudeDir
  foreach ($relative in $repoFiles) {
    $target = Join-Path $ClaudeDir $relative
    if (-not (Test-Path -LiteralPath $target)) { Drift-Note "missing on this machine: $relative"; continue }
    if ((Get-Hash (Join-Path $RepoClaude $relative)) -ne (Get-Hash $target)) { Drift-Note "differs: $relative" }
  }
  foreach ($relative in $machineFiles) {
    if ($repoFiles -notcontains $relative) { Drift-Note "only on this machine: $relative" }
  }
  Ok "$($repoFiles.Count) files checked"

  Say 'Settings'
  $machine = Read-Json (Join-Path $ClaudeDir 'settings.json')
  $repo = Expand-Tokens (Get-RepoSettings)
  foreach ($key in $Config.settings.replace) {
    if (-not $repo.Contains($key)) { continue }
    if (-not $machine.Contains($key) -or -not (Same $machine[$key] $repo[$key])) { Drift-Note "settings.$key differs" } else { Ok "settings.$key" }
  }
  foreach ($key in $Config.settings.union) {
    if (-not $repo.Contains($key)) { continue }
    $have = if ($machine.Contains($key)) { $machine[$key] } else { [ordered]@{} }
    $bad = @($repo[$key].Keys | Where-Object { -not $have.Contains($_) -or -not (Same $have[$_] $repo[$key][$_]) })
    if ($bad.Count -gt 0) { Drift-Note "settings.$key differs: $($bad -join ', ')" } else { Ok "settings.$key" }
  }

  Say 'MCP servers'
  $machineMcp = Get-MachineMcp
  $repoMcp = (Read-Json (Join-Path $Root 'manifest/mcp.json'))['mcpServers']
  foreach ($name in @($repoMcp.Keys)) {
    if (-not $machineMcp.Contains($name)) { Drift-Note "missing MCP server: $name"; continue }
    if (-not (Same (Complete-McpType (Export-Mcp ([ordered]@{ $name = $machineMcp[$name] }))[$name]) (Complete-McpType $repoMcp[$name]))) { Drift-Note "MCP server differs: $name" } else { Ok $name }
  }

  Test-Models

  Say 'Skills from their repositories'
  foreach ($skill in $Catalog) {
    if (-not $skill.install) { continue }
    $state = Get-SkillState $skill
    if ($state -ne 'ok') { Drift-Note "skill $($skill.name): $state"; continue }
    if ($Offline) { Ok $skill.name; continue }
    $latest = Get-LatestRef $skill.repo
    if ($null -eq $latest) { Warn "skill $($skill.name): could not reach $($skill.repo)" }
    elseif ($latest -ne $skill.ref) { Write-Host "  ^ skill $($skill.name): update available $($skill.ref.Substring(0, 7)) -> $($latest.Substring(0, 7)) (./float.ps1 update $($skill.name))" -ForegroundColor Green }
    else { Ok "$($skill.name) (latest)" }
  }

  Say 'Plugins'
  $installed = Read-Json (Join-Path $ClaudeDir 'plugins/installed_plugins.json')
  $plugins = if ($installed.Contains('plugins')) { $installed['plugins'] } else { [ordered]@{} }
  foreach ($id in @($repo.enabledPlugins.Keys)) {
    if ($plugins.Contains($id)) { Ok $id } else { Drift-Note "not installed: $id" }
  }

  Say ''
  if ($script:Drift -eq 0) { Say 'In sync.' } else { Say "$($script:Drift) difference(s). 'install' brings the machine to the repo; 'export' brings the repo to the machine." }
}

# ------------------------------------------------------------------ main

try {
  switch ($Command) {
    'install' {
      if (-not $DryRun) { Say "Backups go to $BackupDir" }
      Sync-Models
      Install-Files
      Install-Settings
      if (-not $SkipPlugins) { Install-Clones; Install-Plugins }
      Install-Skills
      Install-Mcp
      Say 'Done. Restart Claude Code so it reads the new settings.'
    }
    'export' { Export-All }
    'doctor' { Test-All; exit ([int]($script:Drift -gt 0)) }
    'list' { Show-List }
    'update' { if (-not $DryRun) { Say "Backups go to $BackupDir" }; Update-Skills }
  }
}
finally {
  foreach ($dir in $script:Checkouts.Values) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
}
