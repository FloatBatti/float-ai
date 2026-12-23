# ------------------------------------------------------------------ api
# float-ai api state: the choices, what can be chosen, the scope, the version and the saved
# update check, as one JSON object. float-ai api save [<file>]: choices as JSON (from the file,
# else from standard input) merged over the current ones, checked, then saved to float.local.json.
# Both answer in JSON; a refused save exits 1 with {"error": ...}.

# Where a skill float-ai keeps is installed, for api state. claude: ok, outdated (differs from
# what install puts there), or missing. gentle: builtin for the skills float-ai takes from
# Gentle Shell (they come with it), else $null (float-ai does not put them there).
function Get-RepoSkillInstalled([string] $Name) {
  $target = Join-Path $ClaudeDir "skills/$Name"
  $claude = 'missing'
  if (Test-Path -LiteralPath (Join-Path $target 'SKILL.md')) {
    $claude = 'ok'
    if ($GentleSkills -contains $Name -and (Test-GentlePackage)) {
      $files = Get-GentleSkillFiles $Name
      if ($null -ne $files -and (Get-FolderDiff $target $files).Changed.Count -gt 0) { $claude = 'outdated' }
    }
  }
  return [ordered]@{ claude = $claude; gentle = $(if ($GentleSkills -contains $Name) { 'builtin' } else { $null }) }
}

# Where a catalog skill is installed, for api state: Get-SkillState in the Claude Code
# folder and in Gentle Shell's (ok, outdated, untracked or missing); gentle is $null when
# Gentle Shell was not found or the scope is a project, where float-ai does not put it.
function Get-CatalogSkillInstalled($Skill) {
  $skill = Resolve-Skill $Skill
  $gentle = if (-not $script:ProjectDir -and $GentleDir) { Get-SkillState $skill (Join-Path $GentleDir 'skills') } else { $null }
  return [ordered]@{ claude = Get-SkillState $skill; gentle = $gentle }
}

function Get-ApiState {
  $descriptions = $Config.descriptions
  $choices = Get-CurrentChoices
  $variants = $Config.verbosity.variants
  $presets = (Get-ModelsManifest)['presets']
  $option = { param($Value, $Label, $Detail) [ordered]@{ value = $Value; label = $Label; detail = $Detail } }
  $components = @(foreach ($name in (Get-ComponentNames)) { , (& $option $name (Get-ComponentLabel $name) (T $descriptions.components[$name])) })
  foreach ($name in @((Get-RepoMcp).Keys)) {
    $components += , (& $option "mcp:$name" $name $(if ($descriptions.mcp.Contains($name)) { T $descriptions.mcp[$name] } else { '' }))
  }
  return [ordered]@{
    version = Get-FloatVersion
    scope = [ordered]@{ project = [string] $script:ProjectDir; label = Get-ScopeLabel }
    language = $script:Language
    choices = $choices
    options = [ordered]@{
      personas = @(
        (& $option 'gentleman' 'Gentleman' (T 'warm mentor voice, Rioplatense Spanish')),
        (& $option 'neutral' 'Neutral' (T 'same mentor, neutral professional voice')),
        (& $option 'none' (T 'No persona') (T "Claude Code's own voice")))
      verbosity = @(foreach ($name in @($variants.Keys)) { , (& $option $name (T $variants[$name].label) (T $variants[$name].hint)) })
      permissions = @(
        (& $option 'ask' (T 'Ask before acting') (T "Claude asks you before it edits a file or runs a command (Claude Code's default)")),
        (& $option 'bypass' (T 'Act without asking') (T 'faster: Claude edits files and runs commands on its own')))
      components = $components
      plugins = @(foreach ($id in $choices.allPlugins) { , [ordered]@{ id = $id; name = $id.Split('@')[0]; source = $id.Split('@')[-1] } })
      skills = @(@(foreach ($name in (Get-RepoSkillNames)) { , [ordered]@{ name = $name; kind = 'repository'; description = Get-SkillDescription $name; installed = Get-RepoSkillInstalled $name } }) +
        @(foreach ($skill in $Catalog) { , [ordered]@{ name = $skill.name; kind = 'catalog'; description = $(if ($script:SkillText.Contains($skill.name)) { $script:SkillText[$skill.name] } else { $skill.description }); repo = $skill.repo; installed = Get-CatalogSkillInstalled $skill } }))
      modelPresets = @(@(foreach ($name in @($presets.Keys)) { , [ordered]@{ value = $name; detail = T $presets[$name]['description']; agents = $presets[$name]['agents'] } }) +
        @(, [ordered]@{ value = 'custom'; detail = T 'choose the model and effort of each agent'; agents = $null }))
      models = $ValidModels
      efforts = $ValidEfforts
    }
    updates = [ordered]@{ floatAi = Get-CachedUpdates 'floatAi'; tools = Get-CachedUpdates 'tools'; skills = Get-CachedUpdates 'skills' }
  }
}

# The choices in $Given merged over the current ones; throws with the reason when one is not valid.
function Resolve-ApiChoices($Given) {
  if ($Given -isnot [System.Collections.IDictionary]) { throw 'the choices must be a JSON object' }
  $choices = Get-CurrentChoices
  $allowed = @('persona', 'verbosity', 'components', 'permissions', 'plugins', 'skills', 'modelPreset', 'models')
  foreach ($key in @($Given.Keys)) {
    if ($key -in @('allPlugins', 'allSkills')) { continue }
    if ($allowed -notcontains $key) { throw "unknown choice '$key'" }
    $choices[$key] = $Given[$key]
  }
  $one = { param($Name, $Value, $Valid) if ([string] $Value -notin $Valid) { throw "$Name '$Value' is not one of: $($Valid -join ', ')" } }
  $many = { param($Name, $Values, $Valid) foreach ($value in @($Values)) { if ([string] $value -notin $Valid) { throw "$Name '$value' is not one of: $($Valid -join ', ')" } } }
  & $one 'persona' $choices.persona @('gentleman', 'neutral', 'none')
  & $one 'verbosity' $choices.verbosity @($Config.verbosity.variants.Keys)
  & $one 'permissions' $choices.permissions @('ask', 'bypass')
  & $many 'component' $choices.components (@(Get-ComponentNames) + @(@((Get-RepoMcp).Keys) | ForEach-Object { "mcp:$_" }))
  & $many 'plugin' $choices.plugins $choices.allPlugins
  & $many 'skill' $choices.skills $choices.allSkills
  $presets = @((Get-ModelsManifest)['presets'].Keys)
  & $one 'modelPreset' $choices.modelPreset ($presets + 'custom')
  if ($choices.modelPreset -eq 'custom') {
    if ($choices.models -isnot [System.Collections.IDictionary]) { throw 'custom models must be an object of agent -> {model, effort}' }
    foreach ($name in @($choices.models.Keys)) {
      $choice = $choices.models[$name]
      if ($choice -isnot [System.Collections.IDictionary] -or $ValidModels -notcontains $choice['model']) { throw "agent '$name' has no valid model" }
      $effort = if ($choice.Contains('effort')) { [string] $choice['effort'] } else { '' }
      if ($ValidEfforts -notcontains $effort -or ($choice['model'] -eq 'haiku' -and $effort)) { throw "agent '$name' has no valid effort" }
    }
  } else { $choices.models = Copy-Dict (Get-ModelsManifest)['presets'][$choices.modelPreset]['agents'] }
  $choices.components = [string[]] @($choices.components)
  $choices.plugins = [string[]] @($choices.plugins)
  $choices.skills = [string[]] @($choices.skills)
  return $choices
}

function Invoke-Api {
  $verb = if ($Names.Count -gt 0) { $Names[0] } else { '' }
  $json = { param($Value) [Console]::Out.WriteLine((ConvertTo-Json -InputObject $Value -Depth 10)) }
  switch ($verb) {
    'state' { & $json (Get-ApiState); return 0 }
    'save' {
      try {
        $text = if ($Names.Count -gt 1) { [IO.File]::ReadAllText($Names[1]) } else { [Console]::In.ReadToEnd() }
        $given = ConvertFrom-Json -InputObject $text -AsHashtable
        Save-Choices (Resolve-ApiChoices $given) @('persona', 'permissions' | Where-Object { $given.Contains($_) })
        & $json ([ordered]@{ saved = $true; path = $LocalPath })
        return 0
      }
      catch { & $json ([ordered]@{ error = "$($_.Exception.Message)" }); return 1 }
    }
    default { & $json ([ordered]@{ error = "unknown api verb '$verb': use state or save" }); return 2 }
  }
}

# Custom models: a model, then an effort, per agent. Returns $false on esc.
function Select-CustomModels($Choices) {
  $names = @(Select-AgentsOf @($Choices.models.Keys) $Choices.skills)
  $i = 0
  while ($i -lt $names.Count) {
    if ($i -lt 0) { return $false }
    $name = $names[$i]
    $current = $Choices.models[$name]
    $role = Get-Role $name
    $intro = @((T 'Agent {0} of {1}: {2}' @(($i + 1), $names.Count, $name)), $role.detail)
    $model = Select-One (T '{0}: model' @($role.label)) @(
      New-Option 'fable' 'fable' (T 'highest reasoning, highest cost')
      New-Option 'opus' 'opus' (T 'deep reasoning')
      New-Option 'sonnet' 'sonnet' (T 'balanced')
      New-Option 'haiku' 'haiku' (T 'fast and cheap')
    ) $current.model $intro
    if ($null -eq $model) { $i--; continue }
    $effort = ''
    if ($model -ne 'haiku') {
      $effort = Select-One (T '{0}: effort on {1}' @($role.label, $model)) @(
        New-Option 'default' (T 'default') (T "the model's own default")
        New-Option 'low' 'low' (T 'quickest, fewest tokens')
        New-Option 'medium' 'medium'
        New-Option 'high' 'high' (T 'thinks longer on hard problems')
        New-Option 'xhigh' 'xhigh'
        New-Option 'max' 'max' (T 'slowest, most tokens')
      ) $(if ($current.effort) { $current.effort } else { 'default' }) @($intro + @(T 'Effort is how long the model thinks before answering.'))
      if ($null -eq $effort) { continue }
      if ($effort -eq 'default') { $effort = '' }
    }
    $Choices.models[$name] = [ordered]@{ model = $model; effort = $effort }
    $i++
  }
  return $true
}

function Select-Models($Choices) {
  $presets = (Get-ModelsManifest)['presets']
  $options = @(foreach ($name in @($presets.Keys)) { New-Option $name $name (T $presets[$name]['description']) (Get-PresetDetail $name $Choices) }) +
    @(New-Option 'custom' (T 'custom') (T 'choose the model and effort of each agent') (T 'One screen per agent, each explaining what that agent does.'))
  $preset = Select-One (T 'Subagent models') $options $Choices.modelPreset (Get-AgentIntro $Choices)
  if ($null -eq $preset) { return $false }
  $Choices.modelPreset = $preset
  if ($preset -ne 'custom') { $Choices.models = Copy-Dict $presets[$preset]['agents']; return $true }
  return (Select-CustomModels $Choices)
}

function Get-Summary($Choices) {
  $rows = [System.Collections.Generic.List[string]]::new()
  $row = { param($label, $value) $rows.Add((Paint muted "$(T $label)".PadRight(16)) + (Paint text $value)) }
  & $row 'Scope' (Get-ScopeLabel)
  & $row 'Persona' $Choices.persona
  & $row 'Responses' (T $Config.verbosity.variants[$Choices.verbosity].label)
  & $row 'Components' (($Choices.components | ForEach-Object { Get-ComponentLabel ($_ -replace '^mcp:', '') }) -join ', ')
  & $row 'Permissions' $(if ($Choices.permissions -eq 'bypass') { T 'Act without asking' } else { T 'Ask before acting' })
  & $row 'Plugins' (T '{0} of {1}' @($Choices.plugins.Count, $Choices.allPlugins.Count))
  & $row 'Skills' (T '{0} of {1}' @($Choices.skills.Count, $Choices.allSkills.Count))
  & $row 'Models' $(if ($Choices.modelPreset -eq 'custom') { T 'custom' } else { $Choices.modelPreset })
  foreach ($name in (Select-AgentsOf @($Choices.models.Keys) $Choices.skills)) { $rows.Add((' ' * 16) + (Format-ModelRow (Get-Role $name).label $Choices.models[$name])) }
  $width = [Math]::Min((Get-ScreenWidth) - 4, 84)
  return , (Format-BoxLines $rows.ToArray() $width)
}

# The folder float-ai was started from, offered as the project in the scope step.
$StartDir = (Get-Location).Path

# $Path with the home folder shown as ~, to keep the menus short.
function Format-Home([string] $Path) {
  if ($Path.StartsWith($HomeDir, [StringComparison]::OrdinalIgnoreCase)) { return '~' + $Path.Substring($HomeDir.Length) }
  return $Path
}

function Select-Scope {
  $here = if ($script:ProjectDir) { $script:ProjectDir } else { $StartDir }
  $options = @(
    New-Option 'global' (T 'Global') (T 'every project on this machine') (T 'Installs into {0}. Claude Code uses it in every folder you open.' @(Format-Home $GlobalClaudeDir))
  )
  $intro = @(T 'Global sets up Claude Code for you everywhere. A project setup travels with the repository, so the whole team gets it.')
  if (Test-HomeFolder $here) {
    $intro = @(T 'Global sets up Claude Code for you everywhere. To set up one project, open float-ai inside that project folder.')
  } else {
    $options += New-Option 'project' (T 'This project') (Format-Home $here) (T 'Installs into .claude and .mcp.json inside this folder, so it applies to this folder only and can be committed with it. Themes and plugin options stay global, as Claude Code reads them only from your user folder.')
  }
  $value = Select-One (T 'Where to install') $options $(if ($script:ProjectDir) { 'project' } else { 'global' }) $intro
  if ($null -eq $value) { return $null }
  if ($value -eq 'project') { Set-Scope $here } else { Set-Scope '' }
  return $value
}

function Invoke-Setup {
  $descriptions = $Config.descriptions
  $total = 9
  $step = 0
  $last = 0
  $choices = $null
  $script:Crumbs = @(T 'Set up')
  $script:StepNames = @(foreach ($name in 'Where', 'Persona', 'Responses', 'Components', 'Permissions', 'Plugins', 'Skills', 'Models', 'Summary') { T $name })
  try {
    while ($true) {
      $script:Progress = @(($step + 1), $total)
      # A step with nothing to choose is passed over, the way the user was going.
      $back = $step -lt $last
      $last = $step
      switch ($step) {
        -1 { return }
        0 {
          if ($null -eq (Select-Scope)) { $step--; continue }
          # Each scope keeps its own choices.
          $choices = Get-CurrentChoices
          $step++
        }
        1 {
          $value = Select-One (T 'Persona') @(
            New-Option 'gentleman' 'Gentleman' (T 'warm mentor voice, Rioplatense Spanish')
            New-Option 'neutral' 'Neutral' (T 'same mentor, neutral professional voice')
            New-Option 'none' (T 'No persona') (T "Claude Code's own voice")
          ) $choices.persona @(T 'How Claude talks to you.')
          if ($null -eq $value) { $step--; continue }
          $choices.persona = $value; $step++
        }
        2 {
          $variants = $Config.verbosity.variants
          $options = @(foreach ($name in @($variants.Keys)) { New-Option $name (T $variants[$name].label) (T $variants[$name].hint) })
          $value = Select-One (T 'Responses') $options $choices.verbosity @(T "How long Claude's answers are.")
          if ($null -eq $value) { $step--; continue }
          $choices.verbosity = $value; $step++
        }
        3 {
          $options = @(foreach ($name in (Get-ComponentNames)) { New-Option $name (Get-ComponentLabel $name) (T $descriptions.components[$name]) })
          $options += @(foreach ($name in @((Get-RepoMcp).Keys)) {
              $hint = if ($descriptions.mcp.Contains($name)) { T 'MCP server: {0}' @(T $descriptions.mcp[$name]) } else { T 'MCP server' }
              New-Option "mcp:$name" $name $hint
            })
          $value = Select-Many (T 'Components') $options $choices.components @(T 'What to install.')
          if ($null -eq $value) { $step--; continue }
          $choices.components = $value; $step++
        }
        4 {
          $value = Select-One (T 'Permissions') @(
            New-Option 'ask' (T 'Ask before acting') (T "Claude asks you before it edits a file or runs a command (Claude Code's default)") (T 'Slower, but you see and approve every action.')
            New-Option 'bypass' (T 'Act without asking') (T 'faster: Claude edits files and runs commands on its own') (T 'Turns on bypassPermissions. Nothing stops a wrong edit or command before it runs, so use it in projects under git, where you can undo changes.')
          ) $choices.permissions @(T 'Whether Claude asks for your approval before it edits files or runs commands.')
          if ($null -eq $value) { $step--; continue }
          $choices.permissions = $value; $step++
        }
        5 {
          $options = @(foreach ($id in $choices.allPlugins) { New-Option $id ($id.Split('@')[0]) (T 'from {0}' @($id.Split('@')[-1])) })
          if ($options.Count -eq 0) { $choices.plugins = [string[]] @(); if ($back) { $step-- } else { $step++ }; continue }
          $value = Select-Many (T 'Plugins and mods') $options $choices.plugins @(T 'Extensions for Claude Code. Mods change its interface, such as /inventory.')
          if ($null -eq $value) { $step--; continue }
          $choices.plugins = $value; $step++
        }
        6 {
          $kept = T 'Kept in float-ai'
          $remote = T 'From their own repositories'
          $options = @(foreach ($name in (Get-RepoSkillNames)) { New-Option $name $name (Get-SkillDescription $name) '' $kept }) +
            @(foreach ($skill in $Catalog) {
                $text = if ($script:SkillText.Contains($skill.name)) { $script:SkillText[$skill.name] } else { $skill.description }
                New-Option $skill.name $skill.name $text '' $remote
              })
          $value = Select-Many (T 'Skills') $options $choices.skills @(T 'Instructions Claude loads when a task matches them.')
          if ($null -eq $value) { $step--; continue }
          $choices.skills = $value; $step++
        }
        7 { if (Select-Models $choices) { $step++ } else { $step-- } }
        8 {
          $value = Select-One (T 'Summary') @(
            New-Option 'install' (T 'Install now') (T 'save these choices and apply them')
            New-Option 'preview' (T 'Preview') (T 'save these choices and show what install would change')
            New-Option 'save' (T 'Save only') (T 'save these choices to {0}' @(Split-Path -Leaf $LocalPath))
            New-Option 'cancel' (T 'Cancel') (T 'keep the previous choices')
          ) 'install' (Get-Summary $choices)
          if ($null -eq $value) { $step--; continue }
          if ($value -eq 'cancel') { $script:WentBack = $true; return }
          $script:Progress = $null
          Show-Page (T 'Set up')
          Save-Choices $choices
          Ok (T 'Saved your choices to {0}' @($LocalPath))
          if ($value -eq 'install') { Invoke-Install }
          if ($value -eq 'preview') { Invoke-Install -Preview }
          return
        }
      }
    }
  }
  finally { $script:Progress = $null; $script:Crumbs = @() }
}

function Invoke-ModelsMenu {
  $choices = Get-CurrentChoices
  $script:Crumbs = @(T 'Subagent models')
  try { $chosen = Select-Models $choices } finally { $script:Crumbs = @() }
  if (-not $chosen) { return }
  Show-Page (T 'Subagent models')
  $local = Copy-Dict $script:Local
  $local['modelPreset'] = $choices.modelPreset
  if ($choices.modelPreset -eq 'custom') { $local['models'] = $choices.models } else { $local.Remove('models') }
  Write-Json $LocalPath $local
  $script:Local = Read-Local $LocalPath
  Say ''
  Install-Agents
}

# What the list says beside a tool or a skill: the version it has, or the one it can go to. Only
# in two columns: in one, the line under the name says it.
function Get-StateBadge([string] $Status, [string] $Installed, [string] $Latest) {
  if ((Get-ScreenWidth) -lt $ColumnsFrom) { return '' }
  switch ($Status) {
    'missing' { return Paint warn $WarnMark }
    { $_ -in 'update', 'replaced' } { return Paint warn "$([char] 0x2605) $Installed $([char] 0x2192) $Latest" }
    'latest' { return (Paint ok $OkMark) + ' ' + (Paint faint $Installed) }
    default { return Paint faint $Installed }
  }
}

function Invoke-ToolsMenu {
  Show-Page (T 'Update tools')
  Say (Paint muted (T 'Checking versions...'))
  $states = @(foreach ($tool in Get-Tools) { Get-ToolState $tool })
  $options = @(foreach ($state in $states) {
      $how = if ($state.Command) { T 'Runs: {0}' @($state.Command -join ' ') }
        elseif ($state.Tool.Contains('updateHint')) { T 'Updated by hand: {0}' @(T $state.Tool.updateHint) }
        else { T 'Updated by hand.' }
      if ($state.Command -and $state.Closing) { $how += "`n`n" + (T 'It closes {0} in every program that has it open, so it is not marked: restart Claude Code and those programs afterwards.' @($state.Name)) }
      New-Option $state.Name $state.Name (Format-ToolState $state) ((T 'Needed by {0}.' @(T $state.Tool.neededBy)) + "`n`n" + $how) '' (Get-StateBadge $state.Status $state.Installed $state.Latest)
    })
  $checked = @($states | Where-Object { $_.Status -eq 'update' -and $_.Command -and -not $_.Closing } | ForEach-Object Name)
  $script:Crumbs = @(T 'Update tools')
  try { $chosen = Select-Many (T 'Update tools') $options $checked @(T 'The programs float-ai uses. Marked: the ones with a newer version and an update command.') }
  finally { $script:Crumbs = @() }
  if ($null -eq $chosen) { return }
  if ($chosen.Count -eq 0) { Show-Page (T 'Update tools'); Say (T 'Nothing to update.'); return }
  Invoke-Task (T 'Update tools') $chosen { Update-Tools $chosen } 'Done. Restart Claude Code so it uses the new versions.' '{0} tool(s) could not be updated'
}

# CLAUDE.md and backups: the .md files float-ai saved.
# Returns $true when there is nothing left on the screen to read before the main menu.
function Invoke-ClaudeMdMenu {
  $options = @(
    New-Option 'backups' (T 'Show backups') (T 'the .md files float-ai saved before replacing them, with their paths')
    New-Option 'optimize' (T 'Optimize your CLAUDE.md') (T "Claude tightens your own rules and finds the ones that clash with float-ai's (uses your Claude account's usage)")
  )
  $script:Crumbs = @(T 'CLAUDE.md and backups')
  try { $choice = Select-One (T 'CLAUDE.md and backups') $options 'backups' }
  finally { $script:Crumbs = @() }
  if ($null -eq $choice) { return $true }
  $label = ($options | Where-Object Value -eq $choice | Select-Object -First 1).Label
  if ($choice -eq 'backups') { return Invoke-Page $label { Show-Backups } }
  Show-Page $label
  $null = Invoke-Optimize
  return $false
}

# What $Extra is, in its own words: a plugin's or a skill's description, or what runs an MCP
# server. Only the program or the site: its arguments and address may carry a key.
function Get-ExtraText($Extra) {
  $text = ''
  try {
    switch ($Extra.Kind) {
      'plugin' {
        $path = (Get-PluginRecords)[$Extra.Name].Path
        if ($path) { $text = [string] (Read-Json (Join-Path $path '.claude-plugin/plugin.json'))['description'] }
      }
      'mcp' {
        $server = (Get-MachineMcp)[$Extra.Name]
        if ($server['url']) { $text = T 'Connects to {0}.' @(([uri] $server['url']).Host) }
        elseif ($server['command']) { $text = T 'Runs {0}.' @([IO.Path]::GetFileName([string] $server['command'])) }
      }
      'agent' {
        # float-ai's are said in the menu's language, as in the models page.
        $text = (Get-Role $Extra.Name).detail
        if (-not $text) { $text = Get-FrontMatter (Join-Path $ClaudeDir "agents/$($Extra.Name).md") 'description' }
      }
      default { $text = Get-FrontMatter (Join-Path $ClaudeDir "skills/$($Extra.Name)/SKILL.md") 'description' }
    }
  }
  catch { }
  return $text
}
