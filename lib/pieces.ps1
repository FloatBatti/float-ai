# ------------------------------------------------------------------ mods, plugins and skills

# Everything installed here, float-ai's and the person's own: Kind, Name, Scope, Group (mods
# apart from the other plugins), Own (float-ai does not manage it), On, Version and Way, how it
# is updated (Get-UpdateWay). Label is its name on the page, and Stays says why it is not
# uninstalled by itself ('' when it can be): something float-ai installs uses it.
function Get-Pieces {
  $out = [System.Collections.Generic.List[object]]::new()
  $managed = Get-ManagedNames
  $plugins = Get-PluginRecords
  $off = @(Get-SkillsOff)
  $add = { param($Kind, $Name, $Scope, $Group, $Own, $On, $Version, $Label = $Name.Split('@')[0], $Stays = '')
    $item = [pscustomobject]@{ Kind = $Kind; Name = $Name; Label = $Label; Scope = $Scope; Group = $Group; Own = $Own; On = $On; Version = $Version; Way = ''; Stays = $Stays }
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
  $agents = @(Get-AgentNames)
  # float-ai's first, in the order of the models page.
  foreach ($name in @($GentleAgents | Where-Object { $agents -ccontains $_ }) + @($agents | Where-Object { $GentleAgents -cnotcontains $_ })) {
    $own = $GentleAgents -cnotcontains $name
    & $add 'agent' $name '' 'Agents' $own $true '' $(if ($own) { $name } else { (Get-Role $name).label }) $(if ($own) { '' } else { Get-AgentUse $name })
  }
  return , $out.ToArray()
}

# The agents in the Claude Code folder, by their path under agents/ without .md.
function Get-AgentNames {
  $dir = Join-Path $ClaudeDir 'agents'
  if (-not (Test-Path -LiteralPath $dir -PathType Container)) { return }
  foreach ($file in @(Get-ChildItem -LiteralPath $dir -Recurse -File -Force -Filter '*.md' | Sort-Object FullName)) {
    [IO.Path]::GetRelativePath($dir, $file.FullName).Replace('\', '/') -replace '\.md$', ''
  }
}

# What uses float-ai's agent $Name, and so keeps it here; '' when the skill that used it is gone.
function Get-AgentUse([string] $Name) {
  $skill = Get-AgentSkill $Name
  if ($skill) {
    if (-not (Test-ItemHere ([pscustomobject]@{ Kind = 'skill'; Name = $skill }))) { return '' }
    return T 'The skill {0} uses it: uninstall that skill and it goes too.' @($skill)
  }
  if ($GentleInstallerAgents -ccontains $Name) { return T "Gentle AI's automatic review uses it, so it stays while that review is here." }
  return T "Gentle AI's rules, which float-ai installs, use it in everyday work, so it stays with them."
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
    'agent' { return $(if ($GentleAgents -cnotcontains $Item.Name) { '' } elseif (Test-AgentWanted $Item.Name) { 'float-ai' } else { 'unselected' }) }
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
# back; only once it is gone, so a removal that failed leaves the choice as it was. The agents
# only that skill uses go with it.
function Remove-Piece($Item) {
  Enter-LiveItem $Item.Name
  if (-not (@(Remove-Installed $Item)[-1])) { return 1 }
  $failed = 0
  if ($Item.Kind -eq 'skill' -and $GentleSkillAgents.Contains($Item.Name)) {
    foreach ($name in $GentleSkillAgents[$Item.Name]) {
      $agent = [pscustomobject]@{ Kind = 'agent'; Name = $name; Scope = '' }
      if ((Test-ItemHere $agent) -and -not (@(Remove-Installed $agent)[-1])) { $failed = 1 }
    }
  }
  if ($DryRun) { return $failed }
  # The saved check may still name it: the menu would keep a star for something gone.
  if ($Item.Kind -eq 'skill') { Clear-UpdateCache }
  # Its switch goes too, or the same skill would come back turned off.
  if ($Item.Kind -eq 'skill' -and -not $Item.On) { $null = Set-SkillOn $Item.Name $true }
  if (-not $Item.Own -and $Item.Kind -ne 'agent') {
    $group = @{ plugin = 'plugins'; mcp = 'mcp'; skill = 'skills' }[$Item.Kind]
    $local = Copy-Dict $script:Local
    $map = if ($local[$group] -is [System.Collections.IDictionary]) { Copy-Dict $local[$group] } else { [ordered]@{} }
    $map[$Item.Name] = $false
    $local[$group] = $map
    Write-Json $LocalPath $local
    $script:Local = Read-Local $LocalPath
    Protect-LocalFiles
  }
  return $failed
}

# Uninstalls each of $Items. Returns how many failed: one that breaks is counted, and the rest go on.
function Remove-Pieces([object[]] $Items) {
  if (-not $DryRun) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)) }
  $failed = 0
  foreach ($item in $Items) {
    try { $failed += @(Remove-Piece $item)[-1] }
    catch { Warn (T '{0} was not uninstalled: {1}' @($item.Name, $_.Exception.Message)); $failed++ }
  }
  return $failed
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
      # An MCP server has no switch here, and Claude Code has none for an agent.
      $switches = @($items | Where-Object { $_.Kind -notin 'mcp', 'agent' })
      $removable = @($items | Where-Object { -not $_.Stays })
      $options = @(
        if ($can.Count -gt 0) { New-Option '*' (T 'Update everything') (T 'looks for a newer version of the {0} that can be updated here, and installs it' @($can.Count)) '' }
        if ($switches.Count -gt 0) { New-Option 'switch' (T 'Turn on or off') (T 'choose which mods, plugins and skills Claude Code loads; the ones turned off stay installed') '' }
        if ($removable.Count -gt 0) { New-Option 'several' (T 'Uninstall several') (T 'mark all the ones to take out and uninstall them together') '' }
        foreach ($item in $items) {
          $detail = @(
            if (-not $item.Own) { T 'It came with float-ai.' } elseif (Test-Dropped $item $dropped) { T 'float-ai installed it before, and no longer includes it.' } else { T 'It is yours: float-ai did not install it and leaves it as it is.' }
            if ($item.Version) { T 'Version: {0}' @($item.Version) }
            Get-UpdateText $item
            if ($item.Stays) { $item.Stays }
          ) -join "`n`n"
          $badge = @(
            if ($item.Kind -eq 'skill' -and $newer -ccontains $item.Name) { Paint warn "$([char] 0x2605)" }
            if (-not $item.On) { Paint warn (T 'off') }
            if ($item.Own) { Paint accent2 (T 'yours') }
          ) -join ' '
          New-Option "$($item.Kind):$($item.Name)" $item.Label (Get-ExtraText $item) $detail (T $item.Group) $badge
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
      if ($at -eq 'several') {
        $chosen = Select-Removals $removable
        if ($chosen.Count -eq 0) { continue }
        Invoke-Task $title @($chosen | ForEach-Object Name) { Remove-Pieces $chosen } 'Done. Restart Claude Code so it stops loading them.' '{0} could not be removed'
        return
      }
      $item = $items | Where-Object { "$($_.Kind):$($_.Name)" -ceq $at } | Select-Object -First 1
      $how = switch ($item.Kind) {
        'plugin' { T 'Uninstalled with claude plugin uninstall; its data is kept.' }
        'mcp' { T 'Removed from the MCP servers; the file is backed up first.' }
        'agent' { T 'Its file moves to the backups.' }
        default { T 'Its folder moves to the backups.' }
      }
      $back = @(
        if ($item.Kind -eq 'skill' -and $GentleSkillAgents.Contains($item.Name)) { T 'The agents only it uses go too: {0}.' @(@($GentleSkillAgents[$item.Name] | ForEach-Object { (Get-Role $_).label }) -join ', ') }
        if (-not $item.Own -and $item.Kind -ne 'agent') { T 'float-ai deselects it too, so the next install does not bring it back. To have it again, mark it in Set up.' }
      ) -join "`n`n"
      $short = $item.Label
      $script:Crumbs = @($title, $short)
      $choice = Select-One $short @(
        New-Option 'keep' (T 'Leave it') (T 'back to the list, changing nothing')
        if ($item.Way -in $UpdateWays) { New-Option 'update' (T 'Update') (Get-UpdateText $item) }
        if ($item.Kind -notin 'mcp', 'agent') { New-Option 'switch' $(if ($item.On) { T 'Turn off' } else { T 'Turn on' }) (Get-SwitchText $item) }
        if (-not $item.Stays) { New-Option 'remove' (T 'Uninstall') $how $back }
      ) 'keep' @(if ($item.Way -notin $UpdateWays) { Get-UpdateText $item }; if ($item.Stays) { $item.Stays })
      $script:Crumbs = @($title)
      if ($choice -eq 'update') { Invoke-Task $title @($item.Name) { Update-Pieces @($item) } 'Done. Restart Claude Code so it uses the new versions.' '{0} could not be updated'; return }
      if ($choice -eq 'switch') { Invoke-Task $title @($item.Name) { Switch-Pieces @($item) } 'Done. Restart Claude Code so it takes the change.' '{0} could not be changed'; return }
      if ($choice -eq 'remove') { Invoke-Task $title @($item.Name) { Remove-Pieces @($item) } 'Done. Restart Claude Code so it stops loading it.' '{0} could not be removed'; return }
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

# The list to uninstall several at once, none marked at first, and a last question that names
# them. Returns the ones to take out, none when it was left.
function Select-Removals([object[]] $Items) {
  $title = T 'Uninstall several'
  $options = @(foreach ($item in $Items) {
      New-Option "$($item.Kind):$($item.Name)" $item.Label (Get-ExtraText $item) $(if ($item.Own) { '' } else { T 'It came with float-ai.' }) (T $item.Group) $(if ($item.Own) { Paint accent2 (T 'yours') } else { '' })
    })
  $crumbs = $script:Crumbs
  $script:Crumbs = @($crumbs) + $title
  $marked = @()
  try {
    while ($true) {
      $marked = Select-Many $title $options $marked @(T 'Marked: it is uninstalled. Skills and agents go to the backups, and a plugin keeps its data. Nothing changes until you confirm.')
      if ($null -eq $marked -or $marked.Count -eq 0) { return , @() }
      $chosen = @($Items | Where-Object { $marked -ccontains "$($_.Kind):$($_.Name)" })
      $agents = @(foreach ($item in $chosen) { if ($item.Kind -eq 'skill' -and $GentleSkillAgents.Contains($item.Name)) { $GentleSkillAgents[$item.Name] | ForEach-Object { (Get-Role $_).label } } })
      $choice = Select-One $title @(
        New-Option 'back' (T 'Go back') (T 'to the list, changing nothing')
        New-Option 'remove' (T 'Uninstall') (T "take them out now; float-ai's do not come back with the next install")
      ) 'back' @(
        T '{0} to uninstall: {1}' @($chosen.Count, (@($chosen | ForEach-Object Label) -join ', '))
        if ($agents.Count -gt 0) { T 'The agents only those use go too: {0}.' @($agents -join ', ') }
      )
      if ($choice -eq 'remove') { return , $chosen }
    }
  }
  finally { $script:Crumbs = $crumbs }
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
    New-Option 'help' (T "float-ai's commands") (T 'what you can type in a terminal after float-ai, with examples') '' $keep
  )
  $options += New-Option 'claudemd' (T 'CLAUDE.md and backups') (T 'see the .md backups, or tighten your own rules with Claude') '' $more
  if (-not $script:ProjectDir) { $options += New-Option 'replace' (T 'Replace what is here') (T "take out what Gentle AI's own installer or you had for Claude Code, with backups, and leave float-ai in its place") '' $more }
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
      'help' { Invoke-HelpMenu }
      'replace' { Invoke-ReplaceMenu }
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
