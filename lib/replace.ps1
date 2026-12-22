# ------------------------------------------------------------------ replace
# What Claude Code has here that is not float-ai's, to leave float-ai alone in its place: what
# Gentle AI's own installer left (float-ai brings Gentle AI's rules, skills and hooks itself, so
# both would be read), and what is yours. Everything taken out goes to the backups first.

# A hook command Gentle AI's installer writes, by name or by a path, alone or inside a shell's
# -Command: only the ones it writes, as a hook of yours may run gentle-ai too.
$GentleOwnHook = '(?<![\w-])gentle-ai(?:\.\w+)?"?\s+(?:review\s+stop-hook|telemetry\s+runtime|skill-registry\s+refresh|sdd-preflight-hook)(?![\w-])'
# The skills, agents and commands earlier versions of it wrote, by name.
$GentleOwnName = '^(?:sdd-(?:apply|archive|continue|design|explore|ff|init|new|onboard|orchestrator|propose|research|spec|status|tasks|verify)|go-testing|\.gentle-ai.*)(?:\.md)?$'

# Your text around float-ai's section of CLAUDE.md, without Gentle AI's marked sections and
# with only those: Mine and Gentle. $null when the file is not there or its marks do not pair up.
function Get-ClaudeMdRest {
  $target = Join-Path $ClaudeDir 'CLAUDE.md'
  if (-not (Test-Path -LiteralPath $target)) { return $null }
  $text = Read-Text $target
  $parts = Split-ClaudeMd $text
  if ($parts.Kind -in 'old', 'broken') { return $null }
  $around = if ($parts.Kind -eq 'section') { @($parts.Before, $parts.After) } else { @('', $text) }
  $mine = @($around | ForEach-Object { Remove-GentleAiSections $_ })
  return [pscustomobject]@{
    Section = $(if ($parts.Kind -eq 'section') { $SectionStart + $parts.Inner + $SectionEnd } else { '' })
    Before = $around[0]; After = $around[1]
    MineBefore = $mine[0]; MineAfter = $mine[1]
    HasGentle = ($mine[0] -cne $around[0] -or $mine[1] -cne $around[1])
    HasMine = ("$($mine[0])$($mine[1])".Trim() -ne '')
  }
}

# Whose a hook of settings.json is: 'float', 'gentle' (Gentle AI's installer wrote it) or 'yours'.
function Get-HookOwner([string] $Event, $Hook, $WantNames) {
  $command = if ($Hook -is [System.Collections.IDictionary]) { [string] $Hook['command'] } else { '' }
  if ($WantNames.Contains("$Event`n$command")) { return 'float' }
  # float-ai's copy of the program, also when its hooks are not known now.
  $program = Get-GentleAiHookProgram $command
  if ($program -and (Test-GentleAiOwnProgram $program)) { return 'float' }
  if ($command -match $GentleOwnHook) { return 'gentle' }
  return 'yours'
}

# $Hooks without the ones of the $Owners given, nor the groups and events left with none.
function Remove-HooksOf($Hooks, [string[]] $Owners, $WantNames) {
  $out = [ordered]@{}
  foreach ($event in @($Hooks.Keys)) {
    $groups = @(foreach ($group in @($Hooks[$event] | Where-Object { $_ -is [System.Collections.IDictionary] })) {
        $kept = @($group['hooks'] | Where-Object { $null -ne $_ -and $Owners -cnotcontains (Get-HookOwner $event $_ $WantNames) })
        if ($kept.Count -eq 0) { continue }
        $copy = Copy-Dict $group
        $copy['hooks'] = [object[]] $kept
        $copy
      })
    if ($groups.Count -gt 0) { $out[$event] = [object[]] $groups }
  }
  return $out
}

# Everything here that is not float-ai's: Kind, Name, Scope and Gentle (Gentle AI's installer
# left it). "$Kind:$Name" names each one on the command line.
function Get-Others {
  $out = [System.Collections.Generic.List[object]]::new()
  $add = { param($Kind, $Name, $Gentle, $Scope = '') $out.Add([pscustomobject]@{ Kind = $Kind; Name = $Name; Scope = $Scope; Gentle = [bool] $Gentle }) }
  $target = Get-SettingsTargets
  $target = $target[0]
  $settings = Read-Json (Join-Path $ClaudeDir 'settings.json')

  $rest = Get-ClaudeMdRest
  if ($rest -and $rest.HasGentle) { & $add 'rules' 'gentle-ai' $true }
  $names = Get-HookNames (Get-HookMap $target.Wanted['hooks'])
  $owners = @(if ($settings['hooks'] -is [System.Collections.IDictionary]) {
      foreach ($event in @($settings['hooks'].Keys)) { foreach ($group in @($settings['hooks'][$event])) { if ($group -is [System.Collections.IDictionary]) { foreach ($hook in @($group['hooks'] | Where-Object { $null -ne $_ })) { Get-HookOwner $event $hook $names } } } }
    })
  if ($owners -ccontains 'gentle') { & $add 'hooks' 'gentle-ai' $true }
  # The skills this Gentle AI's installer brings: one float-ai leaves out is still Gentle AI's.
  $stage = Get-GentleAiOutput
  $brings = @(if ($stage -and (Test-Path -LiteralPath (Join-Path $stage 'skills'))) { Get-ChildItem -LiteralPath (Join-Path $stage 'skills') -Directory | ForEach-Object Name })
  foreach ($extra in (Get-Extras)) {
    $gentle = switch ($extra.Kind) {
      'skill' { $brings -contains $extra.Name -or $extra.Name -match $GentleOwnName }
      default { $false }
    }
    & $add $extra.Kind $extra.Name $gentle $extra.Scope
  }
  foreach ($folder in 'agents', 'commands', 'output-styles', 'rules', 'themes') {
    $path = Join-Path $ClaudeDir $folder
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { continue }
    foreach ($file in @(Get-ChildItem -LiteralPath $path -Recurse -File -Force | Sort-Object FullName)) {
      $relative = [IO.Path]::GetRelativePath($ClaudeDir, $file.FullName).Replace('\', '/')
      if ((Test-Excluded $relative) -or (Test-Path -LiteralPath (Join-Path $RepoClaude $relative))) { continue }
      & $add 'file' $relative ($file.Name -match $GentleOwnName)
    }
  }
  if ($owners -ccontains 'yours') { & $add 'hooks' 'yours' $false }
  if (Test-OwnSettings $settings $target) { & $add 'settings' 'yours' $false }
  if ($rest -and $rest.HasMine) { & $add 'rules' 'yours' $false }
  return , @(@($out | Where-Object Gentle) + @($out | Where-Object { -not $_.Gentle }))
}

# Whether $Settings has permissions, a permission mode, an output style or a status line that
# are not float-ai's.
function Test-OwnSettings($Settings, $Target) {
  $wanted = if ($Target.Wanted['permissions'] -is [System.Collections.IDictionary]) { $Target.Wanted['permissions'] } else { [ordered]@{} }
  $mine = if ($Settings['permissions'] -is [System.Collections.IDictionary]) { $Settings['permissions'] } else { [ordered]@{} }
  foreach ($key in @($mine.Keys)) {
    if ($key -cin 'allow', 'deny', 'ask') { if (@($mine[$key] | Where-Object { $null -ne $_ -and @($wanted[$key]) -cnotcontains $_ }).Count -gt 0) { return $true } }
    elseif (-not (Same $mine[$key] $wanted[$key])) { return $true }
  }
  foreach ($key in 'outputStyle', 'statusLine') { if ($Settings.Contains($key) -and -not (Same $Settings[$key] $Target.Wanted[$key])) { return $true } }
  return $false
}

# What an item of Get-Others is, in words.
function Get-OtherText($Item) {
  switch ("$($Item.Kind):$($Item.Name)") {
    'rules:gentle-ai' { return T "Gentle AI's rules in CLAUDE.md: float-ai already brings them, so Claude reads them twice" }
    'rules:yours' { return T 'your own rules in CLAUDE.md' }
    'hooks:gentle-ai' { return T "hooks Gentle AI's installer wrote, its usage reports among them" }
    'hooks:yours' { return T 'your own hooks in settings.json' }
    'settings:yours' { return T "your permissions, permission mode, output style and status line: float-ai's take their place" }
  }
  if ($Item.Kind -eq 'file') { return T 'a file float-ai does not include' }
  return Get-ExtraText $Item
}

# A preview that takes Gentle AI's rules out leaves them there: install need not point at them.
$script:TakingRules = $false

# Takes $Items (Get-Others) out, each after a backup. Returns how many could not be.
function Remove-Others([object[]] $Items) {
  $failed = 0
  $file = Join-Path $ClaudeDir 'settings.json'
  $script:TakingRules = $DryRun -and @($Items | Where-Object { $_.Kind -eq 'rules' -and $_.Gentle }).Count -gt 0
  foreach ($item in $Items) {
    Enter-LiveItem $item.Name
    try {
      if ($item.Kind -in 'plugin', 'mcp', 'skill') { if (-not (@(Remove-Installed $item)[-1])) { $failed++ }; continue }
      Step (T 'take out {0}, after a backup' @("$($item.Kind):$($item.Name)"))
      if ($DryRun) { continue }
      switch ($item.Kind) {
        'file' {
          $path = Join-Path $ClaudeDir $item.Name
          Backup $path
          Remove-Item -LiteralPath $path -Force
        }
        'rules' {
          $path = Join-Path $ClaudeDir 'CLAUDE.md'
          $rest = Get-ClaudeMdRest
          Backup $path
          $before, $after = if ($item.Name -eq 'gentle-ai') { $rest.MineBefore, $rest.MineAfter }
            # Yours goes; Gentle AI's stays unless it was chosen too.
            else { @($rest.Before, $rest.After | ForEach-Object { @([regex]::Matches($_, $GentleSection) | ForEach-Object Value) -join '' }) }
          Write-Text $path (($before + $rest.Section + $after).TrimEnd() + "`n")
        }
        'hooks' {
          $settings = Read-Json $file
          $target = Get-SettingsTargets
          Backup $file
          $hooks = Remove-HooksOf $settings['hooks'] @($(if ($item.Name -eq 'gentle-ai') { 'gentle' } else { 'yours' })) (Get-HookNames (Get-HookMap $target[0].Wanted['hooks']))
          if ($hooks.Count -gt 0) { $settings['hooks'] = $hooks } else { $settings.Remove('hooks') }
          Write-Json $file $settings
        }
        'settings' {
          $settings = Read-Json $file
          $target = Get-SettingsTargets
          Backup $file
          foreach ($key in 'outputStyle', 'statusLine') { $settings.Remove($key) }
          $settings['permissions'] = $target[0].Wanted['permissions']
          Write-Json $file $settings
          # The install that follows applies the persona and the permission mode chosen in Set up.
          Write-InstalledRecord 'chosen' @('persona', 'permissions')
        }
      }
    }
    catch { Warn (T 'could not take out {0}: {1}' @("$($item.Kind):$($item.Name)", $_.Exception.Message)); $failed++ }
  }
  return $failed
}

# Whether $Items can go: Gentle AI's rules and hooks and your settings only when float-ai has its
# own to put there, which it takes from Gentle AI's installer. Says why not.
function Test-CanReplace([object[]] $Items) {
  $null = Get-GentleAiOutput
  if (-not $script:GentleAiRun.Warning -or @($Items | Where-Object { $_.Kind -in 'hooks', 'rules', 'settings' }).Count -eq 0) { return $true }
  Warn $script:GentleAiRun.Warning
  Warn (T "Gentle AI's rules, its hooks and your settings stay for now, as there is nothing to put in their place: nothing was changed")
  return $false
}

# After Gentle AI's own files are out: what keeps them out.
function Show-GentleKeeper([object[]] $Items) {
  if (@($Items | Where-Object Gentle).Count -eq 0) { return }
  Say (T "From now on 'float-ai upgrade' keeps Gentle AI up to date here. 'gentle-ai install' and 'gentle-ai sync' for Claude Code would bring its own files back.")
}

# replace, from the command line. Without names it lists; 'gentle', 'all' or the names listed
# take those out and then install float-ai. Returns the exit code.
function Invoke-Replace([string[]] $Only) {
  if ($script:ProjectDir) { Warn (T 'replace works on the whole machine: run it without -Project'); return 2 }
  # Broken marks hide what CLAUDE.md has: nothing can be taken out until they are mended.
  $broken = Test-ClaudeMdBroken
  if ($broken) { Warn $BrokenSection; if ($Only) { return 1 } }
  $others = Get-Others
  if (-not $Only) {
    Section 'Not from float-ai'
    if ($script:GentleAiRun.Warning) { Warn $script:GentleAiRun.Warning }
    if ($others.Count -eq 0) { if (-not $broken) { Ok 'nothing: everything here comes from float-ai, besides preferences it leaves alone, such as your model and environment variables' }; return 0 }
    foreach ($item in $others) { Say ("  {0,-9} {1}  {2}" -f $(if ($item.Gentle) { 'Gentle AI' } else { T 'yours' }), "$($item.Kind):$($item.Name)", (Format-OtherText $item)) }
    Say (T "Take out what Gentle AI's own installer left with 'float-ai replace gentle', everything with 'float-ai replace all', or name some, such as '{0}'. Each goes to the backups, and float-ai is installed after. -DryRun shows it and changes nothing." @("float-ai replace $(Format-Argument "$($others[0].Kind):$($others[0].Name)")"))
    return 0
  }
  $chosen = @($others | Where-Object { $Only -contains 'all' -or ($_.Gentle -and $Only -contains 'gentle') -or $Only -ccontains "$($_.Kind):$($_.Name)" })
  $known = @($others | ForEach-Object { "$($_.Kind):$($_.Name)" }) + @('all', 'gentle')
  $unknown = @($Only | Where-Object { $known -cnotcontains $_ })
  if ($unknown.Count -gt 0) { Warn (T "{0} is not in the list of 'float-ai replace': nothing was changed" @($unknown -join ', ')); return 1 }
  if (-not (Test-CanReplace $chosen)) { return 1 }
  if (-not $DryRun) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)) }
  $failed = 0
  if ($chosen.Count -gt 0) { Section 'Replace'; $failed = @(Remove-Others $chosen)[-1] }
  Invoke-Install
  if ($failed -gt 0) { Warn (T '{0} could not be taken out' @($failed)) }
  Show-GentleKeeper $chosen
  return [int] ($failed -gt 0 -or $script:PruneFailed -gt 0)
}

# One line of an item's text, short enough for a list.
function Format-OtherText($Item) {
  $text = "$(Get-OtherText $Item)" -replace '\s+', ' '
  return $(if ($text.Length -gt 100) { $text.Substring(0, 99) + [char] 0x2026 } else { $text })
}

# The menu's page: what is not float-ai's, with what Gentle AI left marked, then what to do.
function Invoke-ReplaceMenu {
  $title = T 'Replace what is here'
  $script:Crumbs = @($title)
  $was = $DryRun
  try {
    if (Test-ClaudeMdBroken) { Show-Page $title; Warn $BrokenSection; $script:WentBack = $false; return }
    $others = Get-Others
    if ($others.Count -eq 0) { Show-Page $title; Ok (T 'nothing: everything here comes from float-ai, besides preferences it leaves alone, such as your model and environment variables'); $script:WentBack = $false; return }
    $marked = @($others | Where-Object Gentle | ForEach-Object { "$($_.Kind):$($_.Name)" })
    while ($true) {
      $options = @(foreach ($item in $others) {
          $label = if ($item.Kind -in 'plugin', 'mcp', 'skill', 'file') { $item.Name.Split('@')[0] } else { T @{ rules = 'Rules in CLAUDE.md'; hooks = 'Hooks'; settings = 'Permissions and output style' }[$item.Kind] }
          New-Option "$($item.Kind):$($item.Name)" $label (Get-OtherText $item) '' $(if ($item.Gentle) { T 'From Gentle AI' } else { T 'Yours' })
        })
      $marked = Select-Many $title $options $marked @(T 'Marked: it goes to the backups, and float-ai is installed in its place. What Gentle AI left comes marked; press a to mark everything.')
      if ($null -eq $marked) { $script:WentBack = $true; return }
      $chosen = @($others | Where-Object { $marked -ccontains "$($_.Kind):$($_.Name)" })
      $choice = Select-One $title @(
        New-Option 'back' (T 'Go back') (T 'to the list, changing nothing')
        New-Option 'preview' (T 'Preview') (T 'show what it would do, changing nothing')
        New-Option 'replace' (T 'Replace now') (T 'back them up, take them out and install float-ai with your choices')
      ) 'back' @(T '{0} to take out: {1}' @($chosen.Count, $(if ($chosen.Count -gt 0) { ($options | Where-Object { $marked -ccontains $_.Value } | ForEach-Object { "$($_.Label) ($($_.Group))" }) -join ', ' } else { '-' })))
      if ($null -eq $choice -or $choice -eq 'back') { continue }
      if (-not (Test-CanReplace $chosen)) { $script:WentBack = $false; return }
      if ($choice -eq 'preview') { $script:DryRun = [switch] $true }
      $script:ReplaceFailed = 0
      if ($chosen.Count -gt 0) { Invoke-Task $title @($chosen | ForEach-Object Name) { $script:ReplaceFailed = @(Remove-Others $chosen)[-1]; $script:ReplaceFailed } 'Done.' '{0} could not be taken out' }
      Invoke-Install
      if ($script:ReplaceFailed -gt 0) { Warn (T '{0} could not be taken out' @($script:ReplaceFailed)) }
      Show-GentleKeeper $chosen
      $script:WentBack = $false
      return
    }
  }
  finally { $script:DryRun = $was; $script:TakingRules = $false; $script:Crumbs = @() }
}
