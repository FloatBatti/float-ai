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
