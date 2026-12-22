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
