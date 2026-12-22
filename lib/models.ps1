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
