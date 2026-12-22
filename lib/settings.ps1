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

# Whether the person chose $Key ('persona', 'permissions') in the menu, or with api save, since
# the last install: that choice is applied over what Claude Code has. Install clears it.
function Test-JustChosen([string] $Key) { return (Get-InstalledRecord 'chosen') -ccontains $Key }

# float-ai's value for one setting ($Want), or yours ($Mine, $null when it is not set) when you
# changed or removed it since the last install. $Now: it was just chosen in the menu, so it is
# applied. $First: it also goes over a value the last install did not write.
function Select-Setting($Mine, $Want, $Last, [string] $Key, [bool] $Now, [bool] $First) {
  if ($Now -or (Same $Mine $Want)) { return $Want }
  if ($Last.Contains($Key)) {
    if (Same $Mine $Last[$Key]) { return $Want }
    if (Same $Want $Last[$Key]) { return $Mine }
  }
  if ($First -or $null -eq $Mine) { return $Want }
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

# The hooks of a Get-HookMap by event and command alone, whatever their matcher.
function Get-HookNames($Map) {
  $out = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  foreach ($key in $Map.Keys) { $parts = $key.Split("`n", 3); [void] $out.Add("$($parts[0])`n$($parts[2])") }
  return , $out
}

# Your hooks with float-ai's: each of its hooks is there once, as you left it if you changed it
# or gave it another matcher; the ones it no longer wants go. The rest are yours. Gentle AI's
# hooks name its program by a path that may change: one found under an older path gets the new one.
function Merge-Hooks($Mine, $Wanted, $Repo, $Last) {
  $want = Get-HookMap $Wanted
  $repoHooks = Get-HookMap $Repo
  $lastHooks = Get-HookMap $Last
  $have = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  $wantNames = Get-HookNames $want
  $lastNames = Get-HookNames $lastHooks
  # Its hooks under a matcher of yours, by event and command.
  $moved = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  $out = [ordered]@{}
  $gentle = Get-GentleAiHooks
  # The command each of Gentle AI's hooks wanted here runs now, by event and arguments.
  $current = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
  foreach ($event in @($Wanted.Keys)) { foreach ($command in (Get-HookCommands ([ordered]@{ $event = $Wanted[$event] }))) { if (Test-GentleAiPathCommand $command) { $current["$event`n$(Get-HookArguments $command)"] = $command } } }
  if ($Mine -isnot [System.Collections.IDictionary]) { $Mine = [ordered]@{} }
  $byName = if ($gentle.Count -gt 0) { Remove-GentleAiDuplicates $Mine $gentle } else { $Mine }
  foreach ($event in @($Mine.Keys)) {
    if (@($Mine[$event] | Where-Object { $null -ne $_ }).Count -eq 0) { $out[$event] = $Mine[$event]; continue }
    if (-not $byName.Contains($event)) { continue }
    $groups = [System.Collections.Generic.List[object]]::new()
    foreach ($group in @($byName[$event])) {
      if ($group -isnot [System.Collections.IDictionary] -or @($group['hooks'] | Where-Object { $null -ne $_ }).Count -eq 0) { $groups.Add($group); continue }
      $kept = @(foreach ($hook in @($group['hooks'] | Where-Object { $null -ne $_ })) {
          $was = Get-HookKey $event $group $hook
          $program = if ($hook -is [System.Collections.IDictionary]) { Get-GentleAiHookProgram ([string] $hook['command']) }
          $now = ''
          if ($program -and $current.TryGetValue("$event`n$(Get-HookArguments ([string] $hook['command']))", [ref] $now) -and $now -cne [string] $hook['command']) {
            $hook = Copy-Dict $hook
            $hook['command'] = $now
          }
          $key = Get-HookKey $event $group $hook
          if ($want.ContainsKey($key)) {
            if (-not $have.Add($key)) { continue }
            $before = if ($lastHooks.ContainsKey($was)) { Copy-Dict $lastHooks[$was] }
            if ($before -and $before.Contains('command') -and $hook.Contains('command')) { $before['command'] = $hook['command'] }
            if ($before -and (Same $hook $before)) { $want[$key] } else { $hook }
            continue
          }
          if ($repoHooks.ContainsKey($was) -or $lastHooks.ContainsKey($was)) { continue }
          # One the last install wrote and nothing wants now goes under your matcher too.
          if ($lastNames.Contains("$event`n$($was.Split("`n", 3)[2])") -and -not $wantNames.Contains("$event`n$($key.Split("`n", 3)[2])")) { continue }
          # An install from before the record: one of Gentle AI's that it no longer has.
          if ($program -and $null -eq $Last -and -not $now -and (Test-GentleAiOwnProgram $program)) { continue }
          if ($hook -is [System.Collections.IDictionary] -and $hook.Contains('command')) { [void] $moved.Add("$event`n$($hook['command'])") }
          $hook
        })
      if ($kept.Count -eq 0) { continue }
      $copy = Copy-Dict $group
      $copy['hooks'] = [object[]] $kept
      $groups.Add($copy)
    }
    if ($groups.Count -gt 0) { $out[$event] = $groups.ToArray() }
  }
  foreach ($event in @($Wanted.Keys)) {
    foreach ($group in @($Wanted[$event])) {
      $missing = @($group['hooks'] | Where-Object { -not $moved.Contains("$event`n$($_['command'])") -and $have.Add((Get-HookKey $event $group $_)) })
      if ($missing.Count -eq 0) { continue }
      $copy = Copy-Dict $group
      $copy['hooks'] = [object[]] $missing
      $out[$event] = [object[]] @(@($out[$event] | Where-Object { $null -ne $_ }) + $copy)
    }
  }
  return $out
}

# Whether $Program is a gentle-ai float-ai's hooks run: install's copy, or one it recorded.
function Test-GentleAiOwnProgram([string] $Program) {
  $path = [IO.Path]::GetFullPath($Program)
  $bin = [IO.Path]::GetFullPath((Join-Path $GlobalClaudeDir 'float-ai/bin'))
  $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
  if ([string]::Equals((Split-Path -Parent $path), $bin, $comparison)) { return $true }
  foreach ($recorded in @(Get-GentleAiRecordedPrograms)) { if ([IO.Path]::IsPathRooted($recorded) -and [string]::Equals($path, [IO.Path]::GetFullPath($recorded), $comparison)) { return $true } }
  return $false
}

# The settings $Machine with what float-ai wants in the file of $Target (Get-SettingsTargets),
# keeping what is yours: what you added to the permissions and the hooks, a preference you
# changed, and every key float-ai does not manage.
function Merge-Settings($Machine, $Target) {
  $out = Copy-Dict $Machine
  $wanted = $Target.Wanted
  # A file with nothing in it starts over, whatever the last install wrote.
  $last = if ($Machine.Count -eq 0) { [ordered]@{} } else { Get-SettingsRecord $Target.File }
  $repo = Expand-Tokens (Get-RepoSettings)
  $choose = { param($Name, $Now, $First)
    $value = Select-Setting $out[$Name] $wanted[$Name] $last $Name $Now $First
    if ($null -eq $value) { $out.Remove($Name) } else { $out[$Name] = $value }
  }
  foreach ($key in $Config.settings.replace) {
    if ($wanted.Contains($key)) { & $choose $key ($key -eq 'outputStyle' -and (Test-JustChosen 'persona')) ($key -ne 'outputStyle' -or $script:Local.Contains('persona')) }
  }
  foreach ($key in $Config.settings.defaults) {
    if ($wanted.Contains($key)) { & $choose $key $false $false }
  }
  # No persona: float-ai's own style goes, unless you set it yourself since.
  if ($Target.OwnsMode -and -not $wanted.Contains('outputStyle') -and $out['outputStyle'] -cin @('Gentleman', 'Neutral')) {
    if ((Test-JustChosen 'persona') -or $last.Count -eq 0 -or (Same $out['outputStyle'] $last['outputStyle'])) { $out.Remove('outputStyle') }
  }
  if ($wanted.Contains('hooks')) {
    $out['hooks'] = Merge-Hooks $out['hooks'] $wanted['hooks'] $repo['hooks'] $(if ($last.Contains('hooks')) { $last['hooks'] })
  }
  if ($wanted.Contains('permissions') -and -not $Target.OnlyMode) {
    $rules = [ordered]@{ allow = @(Get-GentleRulesPermission) }
    $out['permissions'] = Merge-Permissions $out['permissions'] $wanted['permissions'] @($repo['permissions'], $last['permissions'], $rules)
  }
  if ($Target.OwnsMode) {
    $permissions = if ($out['permissions'] -is [System.Collections.IDictionary]) { Copy-Dict $out['permissions'] } else { [ordered]@{} }
    $want = Get-WantedMode $Target
    # Without a record of what the last install wrote, a mode found here only gives way to asking.
    $first = $script:Local.Contains('permissions') -and $null -eq $want -and $permissions['defaultMode'] -cnotin @('plan', 'dontAsk')
    $mode = Select-Setting $permissions['defaultMode'] $want $last 'defaultMode' (Test-JustChosen 'permissions') $first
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
  foreach ($key in @($Config.settings.merge) + @($Config.settings.replace) + @($Config.settings.defaults) + @($Config.settings.union)) {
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
