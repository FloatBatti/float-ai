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
