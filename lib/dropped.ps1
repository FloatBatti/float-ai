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
    'agent' { return Test-Path -LiteralPath (Join-Path $ClaudeDir "agents/$($Item.Name).md") -PathType Leaf }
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
    'agent' {
      Step (T 'move agent {0} to the backups' @($Item.Name))
      if (-not $DryRun) {
        $source = Join-Path $ClaudeDir "agents/$($Item.Name).md"
        try { Backup $source; Remove-Item -LiteralPath $source -Force }
        catch { Warn (T 'could not move agent {0} to the backups: {1}' @($Item.Name, $_.Exception.Message)); return $false }
      }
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
  $kind = if ($Item.Kind -eq 'agent') { T 'agent' } else { $Item.Kind }
  if (Test-ItemHere $Item) { Warn (T '{0} {1} is still here' @($kind, $Item.Name)); return $false }
  # Agents are not in the install record.
  if ($Item.Kind -ne 'agent') { Remove-InstalledRecord @{ plugin = 'plugins'; mcp = 'mcp'; skill = 'skills' }[$Item.Kind] $Item.Name }
  Ok (T 'removed {0} {1}' @($kind, $Item.Name))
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
