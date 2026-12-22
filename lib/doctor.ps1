# ------------------------------------------------------------------ doctor

# The first folder of the PATH with a quote of no pair, or ''. On Windows a quoted folder may hold
# semicolons, so a program that follows that rule reads what comes after that quote as one folder.
function Get-StrayQuote {
  if (-not $IsWindows) { return '' }
  $unquoted = $env:PATH -replace '(?<=^|;)"[^"]*"(?=;|$)', ''
  return "$($unquoted.Split(';') | Where-Object { $_.Split('"').Count % 2 -eq 0 } | Select-Object -First 1)"
}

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
  $quoted = Get-StrayQuote
  if ($quoted) { Warn (T "your PATH has a stray quote in {0}: some programs, such as Gentle AI's reviews, find nothing in the folders after it. Take it out in Windows' environment variables" @($quoted)) }

  Section 'Files'
  $repoFiles = Get-ManagedFiles $RepoClaude
  $machineFiles = Get-MachineFiles
  if ($repoFiles -contains 'CLAUDE.md' -and (Test-ClaudeMdBroken)) { Drift-Note $BrokenSection }
  if ($repoFiles -contains 'CLAUDE.md') { Show-GentleTwice }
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
      if ($machine.Contains($key) -ne $merged.Contains($key) -or -not (Same $machine[$key] $merged[$key])) { Drift-Note (T '{0} differs' @("$label.$key")) } else { Ok "$label.$key" }
    }
    foreach ($key in $Config.settings.union) {
      if (-not $wanted.Contains($key)) { continue }
      $have = if ($machine.Contains($key)) { $machine[$key] } else { [ordered]@{} }
      $bad = @($wanted[$key].Keys | Where-Object { -not $have.Contains($_) -or -not (Same $have[$_] $wanted[$key][$_]) })
      if ($bad.Count -gt 0) { Drift-Note (T '{0} differs: {1}' @("$label.$key", ($bad -join ', '))) } else { Ok "$label.$key" }
    }
    # A Gentle AI hook whose program is gone: install's copy deleted, or a folder Gentle Shell replaced.
    # One an install would leave as it is, and that float-ai never wrote, is yours.
    if ($machine.Contains('hooks')) {
      $stay = Get-GentleAiHookPrograms $merged['hooks']
      foreach ($program in (Get-GentleAiHookPrograms $machine['hooks'])) {
        if ($stay -ccontains $program -and -not (Test-GentleAiOwnProgram $program)) { continue }
        if (-not (Test-Path -LiteralPath $program -PathType Leaf)) { Drift-Note (T "Gentle AI's hooks run {0}, which is not there (the next install fixes it)" @(Format-Home $program)) }
      }
    }
    # Gentle AI's rules call gentle-ai by name: without it on the PATH its review never starts.
    if (-not $script:ProjectDir -and (Get-GentleAiOutput) -and -not (Get-Command 'gentle-ai' -CommandType Application, ExternalScript -ErrorAction SilentlyContinue)) {
      Warn (T "gentle-ai is not on your PATH, so Gentle AI's review cannot run: add {0} to it, or run float-ai install" @((Get-LinkTarget).Bin))
    }
    try { $old = Get-GentleAiOldRecord; if ($old) { Drift-Note (T "Gentle AI's record {0} is from another version, so Gentle AI's review does not start (the next install brings it up to date)" @(Format-Home $old.File)) } }
    catch { Drift-Note (T "could not read Gentle AI's record or bring it up to date, so its review may not start: {0}" @($_.Exception.Message)) }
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
