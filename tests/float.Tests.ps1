#Requires -Version 7.5
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }
# Tests for float.ps1. Each block runs the script in a fresh pwsh against a sandbox:
# a copy of the repository, a fake Claude Code home and a claude shim (see TestHelpers.ps1).
# Run them with: ./tests/run.ps1

BeforeAll {
  . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
  $script:Arrow = [string] [char] 0x2192
  $script:Check = [string] [char] 0x2713
}

Describe 'the manifest lists the Claude Code mods' {
  It 'enables float-ai''s own mods and the community ones, from marketplaces it adds' {
    $settings = Read-TestJson (Join-Path $RepoRoot 'manifest/settings.json')
    $mods = 'filetree@claude-code-filetree', 'skins@hellosverre-mods', 'reflect-mod@claude-reflect-marketplace', 'next-steps@claude-community',
      'recording-mode@nateherk-mods', 'flightdeck@claude-flightdeck', 'blast-radius@claude-code-playground-mods',
      'secret-box@ray-amjad-mods', 'inventory@float-ai', 'prompt-polish@float-ai', 'delegate@float-ai'
    foreach ($id in $mods) { $settings['enabledPlugins'][$id] | Should -BeTrue -Because $id }
    # The unreal-engine plugin and the replay mod stay out.
    @($settings['enabledPlugins'].Keys) | Should -Not -Contain 'unreal-engine-skills-for-claude-code@claude-plugins-official'
    @($settings['enabledPlugins'].Keys) | Should -Not -Contain 'replay-theater@claude-code-playground-mods'
    $settings['pluginConfigs']['filetree@claude-code-filetree']['options']['hidden'] | Should -Be 'show'
    $settings['pluginConfigs']['next-steps@claude-community']['options']['suggestSkills'] | Should -BeFalse
    # Every plugin's marketplace is one it adds or Claude Code's own, and every marketplace it adds serves a plugin it lists.
    $plugins = @($settings['enabledPlugins'].Keys)
    $markets = @($settings['extraKnownMarketplaces'].Keys)
    $used = @($plugins | ForEach-Object { $_.Split('@')[1] } | Sort-Object -Unique)
    @($used | Where-Object { $markets -notcontains $_ -and $_ -ne 'anthropic-plugin-directory' }) | Should -BeNullOrEmpty
    @($markets | Where-Object { $used -notcontains $_ }) | Should -BeNullOrEmpty
    $settings['extraKnownMarketplaces']['float-ai']['source']['path'] | Should -Be '{{WORKSPACE}}/mods'
    # brag's full mode hands its film to Hyperframes. Its repository is large: only the plugin's folders come down.
    $settings['enabledPlugins']['hyperframes@hyperframes'] | Should -BeTrue
    $settings['extraKnownMarketplaces']['hyperframes']['source']['sparsePaths'] | Should -Be @('.claude-plugin', 'skills')
    # What the plugins that work on video need besides themselves.
    $settings['enabledPlugins']['watch-video@claude-watch-video'] | Should -BeTrue
    $ffmpeg = @((Read-TestJson (Join-Path $RepoRoot 'manifest/tools.json'))['tools'] | Where-Object { $_['name'] -eq 'ffmpeg' })[0]
    foreach ($id in $ffmpeg['plugins']) { $plugins | Should -Contain $id }
    $clones = @((Read-TestJson (Join-Path $RepoRoot 'manifest/clones.json'))['clones'])
    @($clones | ForEach-Object { $_['dir'] }) | Should -Be @('claude-code-playground', 'ray-amjad-claude-code-mods')
    $clones[1]['marketplacePatch']['name'] | Should -Be 'ray-amjad-mods'
    # The mods made here form a marketplace named float-ai, with one folder per plugin.
    $marketplace = Read-TestJson (Join-Path $RepoRoot 'mods/.claude-plugin/marketplace.json')
    $marketplace['name'] | Should -Be 'float-ai'
    @($marketplace['plugins'] | ForEach-Object { $_['name'] } | Sort-Object) | Should -Be @('delegate', 'inventory', 'prompt-polish')
    foreach ($name in 'inventory', 'prompt-polish', 'delegate') {
      (Read-TestJson (Join-Path $RepoRoot "mods/$name/.claude-plugin/plugin.json"))['name'] | Should -Be $name
    }
  }
}

Describe 'install and doctor, global scope' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'global')
    $install = Invoke-Float $sb @('install', '-SkipPlugins')
  }

  It 'installs without errors' {
    $install.ExitCode | Should -Be 0
  }

  It 'asks before acting until the person chooses otherwise, and keeps that choice' {
    (Read-TestJson (Join-Path $sb.Home 'settings.json'))['permissions'].Contains('defaultMode') | Should -BeFalse
    $free = New-FloatSandbox (Join-Path $TestDrive 'global-bypass')
    Write-TestJson (Join-Path $free.Repo 'float.local.json') ([ordered]@{ permissions = 'bypass' })
    (Invoke-Float $free @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    (Read-TestJson (Join-Path $free.Home 'settings.json'))['permissions']['defaultMode'] | Should -Be 'bypassPermissions'
    (Invoke-Float $free @('doctor')).ExitCode | Should -Be 0
  }

  It 'leaves the effort and the compaction chosen for each model as they are' {
    $own = New-FloatSandbox (Join-Path $TestDrive 'global-models')
    $file = Join-Path $own.Home 'settings.json'
    $chosen = [ordered]@{ 'claude-opus-5-5' = [ordered]@{ effortLevel = 'high' }; 'claude-opus-5-6' = [ordered]@{ autoCompactWindow = 400000 } }
    Write-TestJson $file ([ordered]@{ modelSettings = $chosen })
    (Invoke-Float $own @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $kept = (Read-TestJson $file)['modelSettings']
    $kept['claude-opus-5-5']['effortLevel'] | Should -Be 'high'
    $kept['claude-opus-5-6']['autoCompactWindow'] | Should -Be 400000
    # Nor do they become everyone's on export.
    (Invoke-Float $own @('export')).ExitCode | Should -Be 0
    (Read-TestJson (Join-Path $own.Repo 'manifest/settings.json')).Contains('modelSettings') | Should -BeFalse
  }

  It 'tells the mods the language chosen for the menus, and leaves the rest of env alone' {
    $spanish = New-FloatSandbox (Join-Path $TestDrive 'global-language')
    $file = Join-Path $spanish.Home 'settings.json'
    Write-TestJson $file ([ordered]@{ env = [ordered]@{ MINE = '1' } })
    # Nothing chosen yet: nothing is said for the person.
    (Invoke-Float $spanish @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    (Read-TestJson $file)['env'].Contains('FLOAT_MODS_LANG') | Should -BeFalse
    Write-TestJson (Join-Path $spanish.Repo 'float.local.json') ([ordered]@{ language = 'es' })
    (Invoke-Float $spanish @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $vars = (Read-TestJson $file)['env']
    $vars['FLOAT_MODS_LANG'] | Should -Be 'es'
    $vars['MINE'] | Should -Be '1'
    (Invoke-Float $spanish @('doctor', '-Offline')).ExitCode | Should -Be 0
    # Another language in the menu reaches the mods without an install: Language is the last but one, open on English.
    [void] (Invoke-Float $spanish -Environment @{ FLOAT_KEYS = 'Up,Up,Enter,Enter,Escape'; FLOAT_LINES = '40'; FLOAT_COLUMNS = '100' })
    (Read-TestJson (Join-Path $spanish.Repo 'float.local.json'))['language'] | Should -Be 'en'
    $vars = (Read-TestJson $file)['env']
    $vars['FLOAT_MODS_LANG'] | Should -Be 'en'
    $vars['MINE'] | Should -Be '1'
    # Check says so when it is no longer the one chosen.
    Write-TestJson (Join-Path $spanish.Repo 'float.local.json') ([ordered]@{ language = 'es' })
    $check = Invoke-Float $spanish @('doctor', '-Offline')
    $check.ExitCode | Should -Not -Be 0
    $check.Text | Should -Match 'settings\.env\.FLOAT_MODS_LANG'
  }

  It 'gives every mod made here the same way to know the language' {
    $texts = @(foreach ($name in 'inventory', 'prompt-polish', 'delegate') { Get-Content -Raw -LiteralPath (Join-Path $RepoRoot "mods/$name/hooks/language.ts") })
    @($texts | Select-Object -Unique).Count | Should -Be 1
  }

  It 'copies the files under claude/ into the Claude Code home' {
    Join-Path $sb.Home 'CLAUDE.md' | Should -Exist
    Join-Path $sb.Home 'skills/own-one/SKILL.md' | Should -Exist
  }

  It 'installs a catalog skill at its pinned commit, with its source marker' {
    $marker = Read-TestJson (Join-Path $sb.Home 'skills/demo/.float-source.json')
    $marker['ref'] | Should -Be $sb.Refs[0]
    Get-Content -Raw (Join-Path $sb.Home 'skills/demo/SKILL.md') | Should -Match 'Version A'
  }

  It 'adds the MCP servers through claude mcp add-json' {
    Get-Content $sb.Log | Should -Contain 'mcp add-json engram {"args":["mcp","--tools=agent"],"command":"engram"} --scope user'
    (Read-TestJson (Join-Path $sb.Home '.claude.json'))['mcpServers'].Keys | Should -Contain 'codegraph'
  }

  It 'leaves nothing for doctor to report' {
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }

  It 'changes nothing when it runs again' {
    $again = Invoke-Float $sb @('install', '-SkipPlugins')
    $again.ExitCode | Should -Be 0
    $again.Text | Should -Not -Match ([regex]::Escape($Arrow))
  }

  It 'makes doctor report a file edited by hand, and exit 1' {
    Edit-FloatSection (Join-Path $sb.Home 'CLAUDE.md') 'edited by hand'
    $doctor = Invoke-Float $sb @('doctor', '-Offline')
    $doctor.ExitCode | Should -Be 1
    $doctor.Text | Should -Match 'CLAUDE\.md'
  }

  It 'puts the edited file back, with a backup' {
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md') | Should -Not -Match 'edited by hand'
    @(Get-ChildItem -Recurse -Force -Filter 'CLAUDE.md' (Join-Path $sb.Home 'backups')) | Where-Object { (Get-Content -Raw $_.FullName) -match 'edited by hand' } | Should -Not -BeNullOrEmpty
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }
}

Describe 'install keeps what you changed in the settings' {
  BeforeAll {
    function Get-Commands($Hooks, [string] $Event) { return @($Hooks[$Event] | Where-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { $_['command'] }) }
    $sb = New-FloatSandbox (Join-Path $TestDrive 'own-settings')
    $file = Join-Path $sb.Home 'settings.json'
  }

  It 'adds its permissions and hooks to yours on a first install, and keeps your preferences' {
    Write-TestJson $file ([ordered]@{
        permissions = [ordered]@{ allow = @('Bash(npm test)'); deny = @('Read(private/**)'); additionalDirectories = @('../other'); defaultMode = 'acceptEdits' }
        hooks = [ordered]@{
          UserPromptSubmit = @([ordered]@{ hooks = @([ordered]@{ type = 'command'; command = 'my-prompt-hook' }) })
          Stop = @([ordered]@{ matcher = ''; hooks = @([ordered]@{ type = 'command'; command = 'my-stop-hook' }) })
        }
        outputStyle = 'Mine'; tui = 'default'; autoUpdatesChannel = 'stable'; agentPushNotifEnabled = $false
      })
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $settings = Read-TestJson $file
    $settings['permissions']['allow'] | Should -Contain 'Bash(npm test)'
    $settings['permissions']['allow'] | Should -Contain 'mcp__codegraph__*'
    $settings['permissions']['deny'] | Should -Contain 'Read(private/**)'
    $settings['permissions']['deny'] | Should -Contain 'Read(.env)'
    $settings['permissions']['additionalDirectories'] | Should -Be @('../other')
    $settings['permissions']['defaultMode'] | Should -Be 'acceptEdits'
    Get-Commands $settings['hooks'] 'Stop' | Should -Be @('my-stop-hook')
    Get-Commands $settings['hooks'] 'UserPromptSubmit' | Should -Be @('my-prompt-hook', 'codegraph.cmd prompt-hook')
    $settings['outputStyle'] | Should -Be 'Mine'
    $settings['tui'] | Should -Be 'default'
    $settings['autoUpdatesChannel'] | Should -Be 'stable'
    $settings['agentPushNotifEnabled'] | Should -BeFalse
  }

  It 'changes nothing on a second install, and check finds nothing to report' {
    $before = Get-Content -Raw -LiteralPath $file
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    Get-Content -Raw -LiteralPath $file | Should -BeExactly $before
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }

  It 'puts back what is missing of its own, and takes out only what it no longer wants' {
    $settings = Read-TestJson $file
    $settings['permissions']['deny'] = @($settings['permissions']['deny'] | Where-Object { $_ -ne 'Read(.env)' })
    # Your timeout on its hook is yours; the hook is still there only once.
    $settings['hooks']['UserPromptSubmit'][1]['hooks'][0]['timeout'] = 7
    Write-TestJson $file $settings
    (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Match 'settings\.permissions differs'
    $manifest = Join-Path $sb.Repo 'manifest/settings.json'
    $repo = Read-TestJson $manifest
    $repo['permissions']['deny'] = @($repo['permissions']['deny'] | Where-Object { $_ -ne 'Read(**/*.pem)' })
    $repo['tui'] = 'other'
    Write-TestJson $manifest $repo
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $settings = Read-TestJson $file
    $settings['permissions']['deny'] | Should -Contain 'Read(.env)'
    $settings['permissions']['deny'] | Should -Contain 'Read(private/**)'
    $settings['permissions']['deny'] | Should -Not -Contain 'Read(**/*.pem)'
    $settings['tui'] | Should -Be 'default'
    Get-Commands $settings['hooks'] 'UserPromptSubmit' | Should -Be @('my-prompt-hook', 'codegraph.cmd prompt-hook')
    $settings['hooks']['UserPromptSubmit'][1]['hooks'][0]['timeout'] | Should -Be 7
    # Its hook goes with the server it belongs to; yours stays.
    $local = Read-TestJson (Join-Path $sb.Repo 'float.local.json')
    $local['mcp'] = [ordered]@{ codegraph = $false }
    Write-TestJson (Join-Path $sb.Repo 'float.local.json') $local
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    Get-Commands (Read-TestJson $file)['hooks'] 'UserPromptSubmit' | Should -Be @('my-prompt-hook')
  }

  It 'follows the persona and the permissions chosen in the menu, until you change them in Claude Code' {
    $chosen = New-FloatSandbox (Join-Path $TestDrive 'own-choices')
    $own = Join-Path $chosen.Home 'settings.json'
    $local = Join-Path $chosen.Repo 'float.local.json'
    $save = { param($Choices) $given = Join-Path $chosen.Work 'choices.json'; Write-TestJson $given $Choices; (Invoke-Float $chosen @('api', 'save', $given)).ExitCode | Should -Be 0 }
    Write-TestJson $own ([ordered]@{ outputStyle = 'Mine'; permissions = [ordered]@{ defaultMode = 'plan' } })
    & $save ([ordered]@{ persona = 'neutral'; permissions = 'bypass' })
    (Invoke-Float $chosen @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $settings = Read-TestJson $own
    $settings['outputStyle'] | Should -Be 'Neutral'
    $settings['permissions']['defaultMode'] | Should -Be 'bypassPermissions'
    # Changed in Claude Code after that: the next install leaves them and says so.
    $settings['outputStyle'] = 'Mine'
    $settings['permissions']['defaultMode'] = 'plan'
    Write-TestJson $own $settings
    $again = Invoke-Float $chosen @('install', '-SkipPlugins')
    $again.Text | Should -Match 'left as you have it in Claude Code: outputStyle, permissions\.defaultMode'
    $settings = Read-TestJson $own
    $settings['outputStyle'] | Should -Be 'Mine'
    $settings['permissions']['defaultMode'] | Should -Be 'plan'
    (Invoke-Float $chosen @('doctor', '-Offline')).ExitCode | Should -Be 0
    # Chosen again in the menu, even the same ones: they are applied.
    & $save ([ordered]@{ persona = 'neutral'; permissions = 'ask' })
    (Invoke-Float $chosen @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $settings = Read-TestJson $own
    $settings['outputStyle'] | Should -Be 'Neutral'
    $settings['permissions'].Contains('defaultMode') | Should -BeFalse
  }

  It "keeps a project's own permissions, hooks and mode in the files its team shares" {
    $project = Join-Path $TestDrive 'own-project'
    $shared = Join-Path $project '.claude/settings.json'
    Write-TestJson $shared ([ordered]@{
        permissions = [ordered]@{ allow = @('Bash(make)'); defaultMode = 'plan' }
        hooks = [ordered]@{ Stop = @([ordered]@{ hooks = @([ordered]@{ type = 'command'; command = 'team-hook' }) }) }
      })
    (Invoke-Float $sb @('install', '-SkipPlugins', '-Project', $project)).ExitCode | Should -Be 0
    $settings = Read-TestJson $shared
    $settings['permissions']['allow'] | Should -Contain 'Bash(make)'
    $settings['permissions']['allow'] | Should -Contain 'mcp__codegraph__*'
    $settings['permissions']['defaultMode'] | Should -Be 'plan'
    Get-Commands $settings['hooks'] 'Stop' | Should -Be @('team-hook')
    (Invoke-Float $sb @('doctor', '-Offline', '-Project', $project)).Text | Should -Not -Match 'settings\S* differs'
  }

  It "refreshes Gentle AI's hooks beside yours, each once" {
    $gentle = New-FloatSandbox (Join-Path $TestDrive 'own-gentle')
    $ai = Join-Path $gentle.Root 'gentle/gentle-ai.ps1'
    New-GentleAiInstaller $ai
    $own = Join-Path $gentle.Home 'settings.json'
    Write-TestJson $own ([ordered]@{ hooks = [ordered]@{ Stop = @([ordered]@{ matcher = ''; hooks = @(
                [ordered]@{ type = 'command'; command = '"' + (Join-Path $gentle.Root 'old/gentle-ai.ps1') + '" review stop-hook --agent claude-code'; timeout = 60 }
                [ordered]@{ type = 'command'; command = 'my-stop-hook' }) }) } })
    foreach ($run in 1..2) { (Invoke-Float $gentle @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $ai }).ExitCode | Should -Be 0 }
    $commands = Get-Commands (Read-TestJson $own)['hooks'] 'Stop'
    $commands | Should -HaveCount 2
    # In its place, under the path of now.
    $commands[1] | Should -Be 'my-stop-hook'
    $commands[0] | Should -Match 'float-ai[\\/]bin[\\/]gentle-ai\.ps1" review stop-hook'
  }
}

Describe 'install and the choices you changed in Claude Code' {
  BeforeAll {
    function Get-Commands($Hooks, [string] $Event) { return @($Hooks[$Event] | Where-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { $_['command'] }) }
    function Save-Choice($Sandbox, $Choices) { $file = Join-Path $Sandbox.Work 'choices.json'; Write-TestJson $file $Choices; (Invoke-Float $Sandbox @('api', 'save', $file)).ExitCode | Should -Be 0 }
    function Install($Sandbox, [hashtable] $With = @{}) { (Invoke-Float $Sandbox @('install', '-SkipPlugins') -Environment $With).ExitCode | Should -Be 0 }
  }

  It 'never brings acting without asking back because of another choice, or because its key was removed' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'mode')
    $file = Join-Path $sb.Home 'settings.json'
    Save-Choice $sb ([ordered]@{ permissions = 'bypass' })
    Install $sb
    $settings = Read-TestJson $file
    $settings['permissions']['defaultMode'] = 'plan'
    $settings['outputStyle'] = 'Mine'
    Write-TestJson $file $settings
    Save-Choice $sb ([ordered]@{ verbosity = 'detailed' })
    Install $sb
    (Read-TestJson $file)['permissions']['defaultMode'] | Should -Be 'plan'
    (Read-TestJson $file)['outputStyle'] | Should -Be 'Mine'
    $settings['permissions'].Remove('defaultMode')
    $settings.Remove('tui')
    Write-TestJson $file $settings
    Install $sb
    (Read-TestJson $file)['permissions'].Contains('defaultMode') | Should -BeFalse
    (Read-TestJson $file).Contains('tui') | Should -BeFalse
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
    # Chosen again, it is applied; and on a machine an older float-ai set up, a stricter mode stays.
    Save-Choice $sb ([ordered]@{ permissions = 'bypass' })
    Install $sb
    (Read-TestJson $file)['permissions']['defaultMode'] | Should -Be 'bypassPermissions'
    $local = Read-TestJson (Join-Path $sb.Repo 'float.local.json')
    $local['installed'].Remove('settings')
    Write-TestJson (Join-Path $sb.Repo 'float.local.json') $local
    $settings['permissions']['defaultMode'] = 'plan'
    Write-TestJson $file $settings
    Install $sb
    (Read-TestJson $file)['permissions']['defaultMode'] | Should -Be 'plan'
    # A settings file that is gone starts over.
    Remove-Item -LiteralPath $file
    Install $sb
    (Read-TestJson $file)['permissions']['defaultMode'] | Should -Be 'bypassPermissions'
  }

  It "takes its output style out when no persona is chosen, and never one of yours" {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'style')
    $file = Join-Path $sb.Home 'settings.json'
    Install $sb
    (Read-TestJson $file)['outputStyle'] | Should -Be 'Gentleman'
    Save-Choice $sb ([ordered]@{ persona = 'none' })
    Install $sb
    (Read-TestJson $file).Contains('outputStyle') | Should -BeFalse
    foreach ($style in 'Mine', 'Neutral') {
      $settings = Read-TestJson $file
      $settings['outputStyle'] = $style
      Write-TestJson $file $settings
      Install $sb
      (Read-TestJson $file)['outputStyle'] | Should -Be $style
    }
  }

  It 'keeps your own hooks that run gentle-ai, and the matcher you gave one of its hooks' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'matcher')
    $file = Join-Path $sb.Home 'settings.json'
    $ai = Join-Path $sb.Root 'gentle/gentle-ai.ps1'
    New-GentleAiInstaller $ai
    $with = @{ FLOAT_GENTLE_AI = $ai }
    $mine = '"C:/tools/gentle-ai.exe" my-own-check'
    Write-TestJson $file ([ordered]@{ hooks = [ordered]@{ PreToolUse = @([ordered]@{ matcher = 'Bash'; hooks = @([ordered]@{ type = 'command'; command = $mine }) }); Notification = @(); PreCompact = $null } })
    Install $sb $with
    $settings = Read-TestJson $file
    Get-Commands $settings['hooks'] 'PreToolUse' | Should -Be @($mine)
    # What means nothing to float-ai is written back as it was.
    (Get-Content -Raw -LiteralPath $file) | Should -Match '"Notification": \[\]'
    (Get-Content -Raw -LiteralPath $file) | Should -Match '"PreCompact": null'
    $settings['hooks']['SessionStart'][0]['matcher'] = 'startup|resume'
    ($settings['hooks']['UserPromptSubmit'] | Where-Object { $_['hooks'][0]['command'] -match 'codegraph' })['matcher'] = 'mine'
    Write-TestJson $file $settings
    Install $sb $with
    $settings = Read-TestJson $file
    Get-Commands $settings['hooks'] 'SessionStart' | Should -HaveCount 1
    $settings['hooks']['SessionStart'][0]['matcher'] | Should -Be 'startup|resume'
    @(Get-Commands $settings['hooks'] 'UserPromptSubmit' | Where-Object { $_ -match 'codegraph' }) | Should -HaveCount 1
    (Invoke-Float $sb @('doctor', '-Offline') -Environment $with).ExitCode | Should -Be 0
  }

  It 'takes out a hook it no longer wants, also under a matcher of yours' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'moved')
    $file = Join-Path $sb.Home 'settings.json'
    $local = Join-Path $sb.Repo 'float.local.json'
    Install $sb
    $settings = Read-TestJson $file
    $group = $settings['hooks']['UserPromptSubmit'] | Where-Object { $_['hooks'][0]['command'] -match 'codegraph' }
    $group['matcher'] = 'mine'
    $group['hooks'] = @($group['hooks']) + [ordered]@{ type = 'command'; command = 'my-own' }
    Write-TestJson $file $settings
    Install $sb
    @(Get-Commands (Read-TestJson $file)['hooks'] 'UserPromptSubmit') | Should -HaveCount 2
    $choices = Read-TestJson $local
    $choices['mcp'] = [ordered]@{ codegraph = $false }
    Write-TestJson $local $choices
    Install $sb
    Get-Commands (Read-TestJson $file)['hooks'] 'UserPromptSubmit' | Should -Be @('my-own')
  }

  It "keeps the order of the repository's settings on export" {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'order')
    Install $sb
    (Invoke-Float $sb @('export')).ExitCode | Should -Be 0
    @((Read-TestJson (Join-Path $sb.Repo 'manifest/settings.json')).Keys)[0..5] | Should -Be @('permissions', 'hooks', 'outputStyle', 'autoUpdatesChannel', 'agentPushNotifEnabled', 'tui')
  }
}

Describe 'the same skills for Copilot' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'copilot')
    $copilot = Join-Path $sb.Root 'copilot'
    $skills = Join-Path $copilot 'skills'
    $with = @{ FLOAT_COPILOT_DIR = $copilot }
    function Set-Components($Value) {
      $file = Join-Path $sb.Repo 'float.local.json'
      $local = if (Test-Path -LiteralPath $file) { Read-TestJson $file } else { [ordered]@{} }
      $local['components'] = $Value
      Write-TestJson $file $local
    }
  }

  It 'writes nothing there until it is chosen' {
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $with).ExitCode | Should -Be 0
    Test-Path -LiteralPath $copilot | Should -BeFalse
    $state = (Invoke-Float $sb @('api', 'state') -Environment $with).Text | ConvertFrom-Json -AsHashtable
    $state['choices']['components'] | Should -Not -Contain 'copilot'
    @($state['options']['components'] | ForEach-Object { $_['value'] }) | Should -Contain 'copilot'
  }

  It 'copies the chosen skills but the ones that need Claude Code, and leaves yours alone' {
    New-Item -ItemType Directory -Force -Path (Join-Path $skills 'own-two') | Out-Null
    [IO.File]::WriteAllText((Join-Path $skills 'own-two/SKILL.md'), "mine`n")
    $given = Join-Path $sb.Work 'choices.json'
    Write-TestJson $given ([ordered]@{ components = @('workflow', 'themes', 'copilot') })
    (Invoke-Float $sb @('api', 'save', $given) -Environment $with).ExitCode | Should -Be 0
    $preview = Invoke-Float $sb @('install', '-SkipPlugins', '-DryRun') -Environment $with
    $preview.Text | Should -Match 'copy skill own-one'
    Test-Path -LiteralPath (Join-Path $skills 'own-one') | Should -BeFalse
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $with
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match 'Copilot already has a skill of yours named own-two'
    Get-Content -Raw -LiteralPath (Join-Path $skills 'own-two/SKILL.md') | Should -Be "mine`n"
    foreach ($file in 'own-one/SKILL.md', 'own-one/references/notes.md', 'demo/SKILL.md', 'comment-writer/SKILL.md') {
      Get-Content -Raw -LiteralPath (Join-Path $skills $file) | Should -BeExactly (Get-Content -Raw -LiteralPath (Join-Path $sb.Home "skills/$file"))
    }
    Test-Path -LiteralPath (Join-Path $sb.Home 'skills/judgment-day/SKILL.md') | Should -BeTrue
    Test-Path -LiteralPath (Join-Path $skills 'judgment-day') | Should -BeFalse
    (Invoke-Float $sb @('doctor', '-Offline') -Environment $with).ExitCode | Should -Be 0
  }

  It 'says when one changed there, puts it back after a backup, and takes them out when no longer chosen' {
    [IO.File]::WriteAllText((Join-Path $skills 'own-one/SKILL.md'), "changed`n")
    $check = Invoke-Float $sb @('doctor', '-Offline') -Environment $with
    $check.ExitCode | Should -Not -Be 0
    $check.Text | Should -Match 'skill own-one: differs'
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $with).ExitCode | Should -Be 0
    Get-Content -Raw -LiteralPath (Join-Path $skills 'own-one/SKILL.md') | Should -Match 'Skill own-one'
    @(Get-ChildItem -LiteralPath (Join-Path $sb.Home 'backups') -Recurse -File -Filter 'SKILL.md' | Where-Object { (Get-Content -Raw -LiteralPath $_.FullName) -eq "changed`n" }) | Should -HaveCount 1
    # One skill no longer chosen goes; then all of them, with the component. Yours stays.
    $file = Join-Path $sb.Repo 'float.local.json'
    $local = Read-TestJson $file
    $local['skills']['own-one'] = $false
    Write-TestJson $file $local
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $with).ExitCode | Should -Be 0
    Test-Path -LiteralPath (Join-Path $skills 'own-one') | Should -BeFalse
    Test-Path -LiteralPath (Join-Path $skills 'demo/SKILL.md') | Should -BeTrue
    Set-Components ([ordered]@{ workflow = $true; themes = $true; copilot = $false })
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $with).ExitCode | Should -Be 0
    @(Get-ChildItem -LiteralPath $skills -Directory | ForEach-Object Name) | Should -Be @('own-two')
  }
}

Describe "CLAUDE.md: float-ai's own section" {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'section')
    $file = Join-Path $sb.Home 'CLAUDE.md'
    $repoFile = Join-Path $sb.Repo 'claude/CLAUDE.md'
    $heading = '## Engram memory'
    function Get-Count([string] $Text, [string] $Part) { return ([regex]::Matches($Text, [regex]::Escape($Part))).Count }
    # The user's own CLAUDE.md, there before float-ai's first install.
    Set-Content -LiteralPath $file -Value "# My rules`nAlways use tabs." -NoNewline
    $first = Invoke-Float $sb @('install', '-SkipPlugins')
  }

  It "puts its section on top of a CLAUDE.md the user already had, and keeps the user's text below" {
    $first.ExitCode | Should -Be 0 -Because $first.Text
    $text = Get-Content -Raw $file
    $text | Should -Match '^<!-- float:start -->'
    (Get-Count $text '<!-- float:start -->') | Should -Be 1
    (Get-Count $text '<!-- float:end -->') | Should -Be 1
    (Get-Count $text $heading) | Should -Be 1
    $text.IndexOf('Always use tabs.') | Should -BeGreaterThan $text.IndexOf('<!-- float:end -->')
    @(Get-ChildItem -Recurse -Force -Filter 'CLAUDE.md' (Join-Path $sb.Home 'backups') | Where-Object { (Get-Content -Raw $_.FullName) -ceq "# My rules`nAlways use tabs." }) | Should -Not -BeNullOrEmpty
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }

  It 'leaves text the user adds outside its section, and doctor reports nothing' {
    Add-Content -LiteralPath $file -Value 'Prefer small functions.'
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.Text | Should -Not -Match 'copy CLAUDE\.md'
    Get-Content -Raw $file | Should -Match 'Prefer small functions\.'
  }

  It 'puts its section back after an edit inside it, and keeps the rest' {
    Edit-FloatSection $file 'edited inside'
    $doctor = Invoke-Float $sb @('doctor', '-Offline')
    $doctor.ExitCode | Should -Be 1
    $doctor.Text | Should -Match 'differs: CLAUDE\.md'
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $text = Get-Content -Raw $file
    $text | Should -Not -Match 'edited inside'
    $text | Should -Match 'Always use tabs\.'
    $text | Should -Match 'Prefer small functions\.'
  }

  It 'brings back only its section on export, never the text outside it' {
    Edit-FloatSection $file 'a rule for the repository'
    (Invoke-Float $sb @('export')).ExitCode | Should -Be 0
    $repo = Get-Content -Raw $repoFile
    $repo | Should -Match 'a rule for the repository'
    $repo | Should -Not -Match 'Always use tabs|Prefer small functions|float:start|float:end|poly:start|poly:end'
    (Get-Count $repo $heading) | Should -Be 1
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }

  It 'turns a CLAUDE.md an older float-ai wrote whole into its section, without a second copy' {
    $other = New-FloatSandbox (Join-Path $TestDrive 'section-old')
    $old = Join-Path $other.Home 'CLAUDE.md'
    Copy-Item -LiteralPath (Join-Path $other.Repo 'claude/CLAUDE.md') -Destination $old
    Add-Content -LiteralPath $old -Value 'A rule added by hand.'
    $preview = Invoke-Float $other @('install', '-SkipPlugins', '-DryRun')
    $preview.Text | Should -Match 'CLAUDE\.md was written whole by an older float-ai'
    # A preview names the file the copy would be, and writes nothing there.
    $preview.Text -match 'the backup at (\S+?CLAUDE(?:-\d+)?\.md)' | Should -BeTrue -Because $preview.Text
    $Matches[1] | Should -Not -Exist
    Get-Content -Raw $old | Should -Match 'A rule added by hand'
    $run = Invoke-Float $other @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match 'CLAUDE\.md was written whole by an older float-ai'
    @(Get-ChildItem -Recurse -Force -Filter 'CLAUDE.md' (Join-Path $other.Home 'backups') | Where-Object { (Get-Content -Raw $_.FullName) -match 'A rule added by hand' }) | Should -Not -BeNullOrEmpty
    # The warning names the backup file itself, not only its folder.
    $run.Text -match 'the backup at (\S+?CLAUDE(?:-\d+)?\.md)' | Should -BeTrue -Because $run.Text
    Get-Content -Raw $Matches[1] | Should -Match 'A rule added by hand'
    $text = Get-Content -Raw $old
    $text | Should -Not -Match 'A rule added by hand'
    $text | Should -Match '^<!-- float:start -->'
    (Get-Count $text $heading) | Should -Be 1
    $text.TrimEnd() | Should -Match '<!-- float:end -->$'
  }

  It 'leaves a CLAUDE.md with broken section marks as it is, and says so' {
    Add-Content -LiteralPath $file -Value '<!-- float:start -->'
    $before = Get-Content -Raw $file
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.Text | Should -Match 'CLAUDE\.md: float-ai.s section marks are broken'
    Get-Content -Raw $file | Should -BeExactly $before
    $doctor = Invoke-Float $sb @('doctor', '-Offline')
    $doctor.ExitCode | Should -Be 1
    $doctor.Text | Should -Match 'CLAUDE\.md: float-ai.s section marks are broken'
    (Invoke-Float $sb @('export')).Text | Should -Match 'CLAUDE\.md: float-ai.s section marks are broken'
  }
}

Describe 'install -DryRun' {
  It 'shows the changes and makes none' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'dry')
    $run = Invoke-Float $sb @('install', '-DryRun', '-SkipPlugins')
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match 'would install skill demo'
    Join-Path $sb.Home 'CLAUDE.md' | Should -Not -Exist
    $sb.Log | Should -Not -Exist
  }
}

Describe 'project scope' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'project')
    $project = Join-Path $TestDrive 'project/app'
    New-Item -ItemType Directory -Force -Path $project | Out-Null
    Invoke-TestGit $project @('init', '-q') | Out-Null
    $install = Invoke-Float $sb @('install', '-SkipPlugins', '-Project', $project)
  }

  It 'installs into the project and leaves the global setup alone' {
    $install.ExitCode | Should -Be 0
    Join-Path $project '.claude/skills/demo/SKILL.md' | Should -Exist
    Join-Path $sb.Home 'CLAUDE.md' | Should -Not -Exist
  }

  It 'writes the MCP servers to the project .mcp.json, without calling claude' {
    (Read-TestJson (Join-Path $project '.mcp.json'))['mcpServers'].Keys | Should -Contain 'engram'
    $sb.Log | Should -Not -Exist
  }

  It 'keeps the machine-only files out of git' {
    foreach ($file in '.claude/settings.local.json', '.claude/float.local.json') {
      & git -C $project check-ignore -q --no-index $file
      $LASTEXITCODE | Should -Be 0 -Because "$file must be ignored"
    }
  }

  It 'refuses the home folder as a project' {
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Project', (Split-Path -Parent $sb.Home))
    $run.ExitCode | Should -Not -Be 0
    $run.Text | Should -Match 'home folder'
  }
}

Describe 'skills: updates kept per machine' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'skills')
    $manifest = Join-Path $sb.Repo 'manifest/skills.json'
    $local = Join-Path $sb.Repo 'float.local.json'
    $A, $B, $C = $sb.Refs
  }

  It 'shows a selected skill that is not installed yet' {
    $run = Invoke-Float $sb @('skills')
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match 'demo\s+not installed'
  }

  It 'installs the newest commit and keeps it in float.local.json, not in the manifest' {
    $before = Get-FileHash $manifest
    $run = Invoke-Float $sb @('skills', 'demo')
    $run.ExitCode | Should -Be 0
    (Read-TestJson (Join-Path $sb.Home 'skills/demo/.float-source.json'))['ref'] | Should -Be $C
    $pin = (Read-TestJson $local)['skillRefs']['demo']
    $pin['ref'] | Should -Be $C
    $pin['base'] | Should -Be $A
    (Get-FileHash $manifest).Hash | Should -Be $before.Hash
  }

  It 'is honored by install, doctor and the skills view' {
    (Invoke-Float $sb @('install', '-DryRun', '-SkipPlugins')).Text | Should -Not -Match 'would install skill demo'
    (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Not -Match 'skill demo: outdated'
    (Invoke-Float $sb @('skills')).Text | Should -Match 'the latest \(updated on this machine\)'
  }

  It 'gives way when float-ai pins another commit, and can keep the newer one' {
    Set-SkillPin $sb $B
    (Invoke-Float $sb @('skills')).Text | Should -Match 'the latest, but install would change it to'
    (Invoke-Float $sb @('install', '-DryRun', '-SkipPlugins')).Text | Should -Match 'would install skill demo'
    (Invoke-Float $sb @('skills', 'demo')).ExitCode | Should -Be 0
    $pin = (Read-TestJson $local)['skillRefs']['demo']
    $pin['ref'] | Should -Be $C
    $pin['base'] | Should -Be $B
    (Invoke-Float $sb @('install', '-DryRun', '-SkipPlugins')).Text | Should -Not -Match 'would install skill demo'
  }

  It 'saves the pin under the catalog name, whatever the case typed' {
    Set-SkillPin $sb $A
    Write-TestJson $local ([ordered]@{ skillRefs = [ordered]@{ Demo = [ordered]@{ ref = $C; base = $A } } })
    (Invoke-Float $sb @('skills', 'DEMO')).ExitCode | Should -Be 0
    @((Read-TestJson $local)['skillRefs'].Keys) | Should -Be @('demo')
  }

  It 'survives a hand-broken skillRefs' {
    Write-TestJson $local ([ordered]@{ skillRefs = 'oops' })
    (Invoke-Float $sb @('skills', 'demo')).ExitCode | Should -Be 0
    (Read-TestJson $local)['skillRefs']['demo']['ref'] | Should -Be $C
  }

  It 'ignores a pin that is not a commit id' {
    Write-TestJson $local ([ordered]@{ skillRefs = [ordered]@{ demo = [ordered]@{ ref = 'main'; base = $A } } })
    (Invoke-Float $sb @('install', '-DryRun', '-SkipPlugins')).ExitCode | Should -Be 0
    (Invoke-Float $sb @('list', '-Offline')).ExitCode | Should -Be 0
  }

  It 'fails for a skill the catalog does not have' {
    $run = Invoke-Float $sb @('skills', 'nope')
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'not a skill in manifest/skills.json'
  }

  It 'keeps a project''s update in the project, out of git' {
    $project = Join-Path $TestDrive 'skills/app'
    New-Item -ItemType Directory -Force -Path $project | Out-Null
    Invoke-TestGit $project @('init', '-q') | Out-Null
    Remove-Item -LiteralPath $local
    (Invoke-Float $sb @('skills', 'demo', '-Project', $project)).ExitCode | Should -Be 0
    (Read-TestJson (Join-Path $project '.claude/float.local.json'))['skillRefs']['demo']['ref'] | Should -Be $C
    & git -C $project check-ignore -q --no-index '.claude/float.local.json'
    $LASTEXITCODE | Should -Be 0
    $local | Should -Not -Exist
  }
}

Describe 'menus fit the window' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'menus')
    # Enough plugins for the plugins step to scroll; setup only lists them.
    $settingsPath = Join-Path $sb.Repo 'manifest/settings.json'
    $settings = Read-TestJson $settingsPath
    foreach ($n in 1..16) { $settings['enabledPlugins']["plugin-$n@market-$n"] = $true }
    Write-TestJson $settingsPath $settings
    # Through setup: the first steps, then down every list, then back out.
    $walk = Join-Keys @('Enter', 3, 'Down', 12, 'Enter', 'Down', 12, 'Enter', 'Down', 30, 'Enter', 'Down', 15, 'Escape', 12)
  }

  It 'keeps every setup screen within <lines> lines and <columns> columns (<language>)' -TestCases @(
    @{ lines = 24; columns = 80; language = 'en' }
    @{ lines = 24; columns = 80; language = 'es' }
    @{ lines = 24; columns = 40; language = 'es' }
    @{ lines = 20; columns = 50; language = 'en' }
    @{ lines = 30; columns = 100; language = 'es' }
  ) {
    $run = Invoke-Float $sb -Environment @{ FLOAT_KEYS = $walk; FLOAT_LINES = "$lines"; FLOAT_COLUMNS = "$columns"; FLOAT_LANG = $language }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $frames = Get-MenuFrames $run.Text
    $frames.Count | Should -BeGreaterThan 40
    foreach ($frame in $frames) {
      $frame.Count | Should -BeLessOrEqual ($lines - 1) -Because ($frame -join "`n")
      ($frame | Measure-Object -Property Length -Maximum).Maximum | Should -BeLessOrEqual $columns -Because ($frame -join "`n")
    }
  }

  It 'shows most of the main menu in 24 lines and all of it, with the logo, in 33' {
    $short = Get-MenuFrames (Invoke-Float $sb -Environment @{ FLOAT_KEYS = 'Escape'; FLOAT_LINES = '24'; FLOAT_COLUMNS = '80' }).Text
    $short[0].Count | Should -BeLessOrEqual 23
    ($short[0] -join "`n") | Should -Match 'Update skills'
    $tall = Get-MenuFrames (Invoke-Float $sb -Environment @{ FLOAT_KEYS = 'Escape'; FLOAT_LINES = '33'; FLOAT_COLUMNS = '100' }).Text
    ($tall[0] -join "`n") | Should -Match ([regex]::Escape([string] [char] 0x2554))
    ($tall[0] -join "`n") | Should -Match ([regex]::Escape([string] [char] 0x2588))
    ($tall[0] -join "`n") | Should -Match 'Quit'
    ($tall[0] -join "`n") | Should -Not -Match '\d+ more'
  }

  It 'speaks Spanish with FLOAT_LANG=es' {
    (Invoke-Float $sb -Environment @{ FLOAT_KEYS = 'Escape'; FLOAT_LANG = 'es' }).Text | Should -Match 'Qué quieres hacer'
  }

  It 'keeps the menu open, on the same option, when the update check lands' {
    # Read-MenuKey answers Refresh when the background check saved its result.
    $run = Invoke-Float $sb -Environment @{ FLOAT_KEYS = 'Down,Down,Refresh,Escape'; FLOAT_LINES = '40'; FLOAT_COLUMNS = '100' }
    $run.ExitCode | Should -Be 0
    $frames = Get-MenuFrames $run.Text
    $frames.Count | Should -Be 4
    ($frames[3] -join "`n") | Should -Match "$([char] 0x258C)\s+Update float-ai"
    ($frames[3] -join "`n") | Should -Match 'Quit'
  }

  It 'keeps a space between a subagent and its model, however long its name' {
    $keys = Join-Keys @('Enter', 9, 'Escape', 10)
    foreach ($language in 'en', 'es') {
      $run = Invoke-Float $sb -Environment @{ FLOAT_KEYS = $keys; FLOAT_LINES = '60'; FLOAT_COLUMNS = '110'; FLOAT_LANG = $language }
      $rows = @($run.Text -split "`n" | Where-Object { $_ -match "(opus|sonnet|haiku) $([char] 0x00B7) " })
      $rows.Count | Should -BeGreaterThan 0
      @($rows | Where-Object { $_ -match '\S(opus|sonnet|haiku) ' }) | Should -BeNullOrEmpty
    }
  }

  It 'saves setup choices and keeps the language, skill updates and install record already saved' {
    $local = Join-Path $sb.Repo 'float.local.json'
    Write-TestJson $local ([ordered]@{
        language = 'es'
        skillRefs = [ordered]@{ demo = [ordered]@{ ref = $sb.Refs[2]; base = $sb.Refs[0] } }
        installed = [ordered]@{ plugins = @('p@m'); mcp = @('engram') }
      })
    # Setup, through its eight steps, then "Save only" on the summary.
    $keys = Join-Keys @('Enter', 9, 'Down', 2, 'Enter', 'Enter', 'Escape', 2)
    $run = Invoke-Float $sb -Environment @{ FLOAT_KEYS = $keys; FLOAT_LINES = '40'; FLOAT_COLUMNS = '100' }
    $run.Text | Should -Match 'Saved your choices'
    $saved = Read-TestJson $local
    @($saved.Keys) | Should -Contain 'persona'
    @($saved.Keys) | Should -Contain 'skills'
    $saved['language'] | Should -Be 'es'
    $saved['skillRefs']['demo']['ref'] | Should -Be $sb.Refs[2]
    @($saved['installed']['plugins']) | Should -Be @('p@m')
  }
}

Describe 'the console: header, update stars, live install and its summary' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'look')
    $cache = Join-Path $sb.Repo 'float.cache.json'
    $star = [string] [char] 0x2605
    function Get-MainFrame { return (Get-MenuFrames (Invoke-Float $sb -Environment @{ FLOAT_KEYS = 'Escape'; FLOAT_LINES = '33'; FLOAT_COLUMNS = '100' }).Text)[0] -join "`n" }
    # The part of a live install's output from its summary box on.
    function Get-Summary([string] $Text) { return $Text.Substring($Text.LastIndexOf("$([char] 0x256D)")) }
  }

  It 'frames the logo with the version and the scope' {
    & git -C $sb.Repo init -q
    & git -C $sb.Repo add -A
    & git -C $sb.Repo -c user.name=test -c user.email=test@example.com commit -q -m init
    $sha = "$(& git -C $sb.Repo rev-parse --short HEAD)".Trim()
    $frame = Get-MainFrame
    $frame | Should -Match ([regex]::Escape("  $([char] 0x2554)"))
    $frame | Should -Match ([regex]::Escape([string] [char] 0x2588))
    $frame | Should -Match ([regex]::Escape("@ $sha"))
    $frame | Should -Match 'global'
  }

  It 'says whether float-ai is up to date, and stars what has an update, from the saved check' {
    Write-TestJson $cache ([ordered]@{ checked = (Get-Date).ToUniversalTime().ToString('o'); floatAi = [ordered]@{ behind = 0 }; tools = @(); skills = @() })
    $frame = Get-MainFrame
    $frame | Should -Match 'up to date'
    $frame | Should -Not -Match $star
    Write-TestJson $cache ([ordered]@{ checked = (Get-Date).ToUniversalTime().ToString('o'); floatAi = [ordered]@{ behind = 3 }; tools = @('git'); skills = @('demo', 'other') })
    $frame = Get-MainFrame
    $frame | Should -Match "Update float-ai\s+$star new version"
    $frame | Should -Match "Update tools\s+$star 1 update"
    $frame | Should -Match "Update skills\s+$star 2 updates"
    $frame | Should -Match "$star update available"
  }

  It 'check-updates saves which skills have a newer commit' {
    Remove-Item -LiteralPath $cache -Force -ErrorAction SilentlyContinue
    # No tools to ask: the tests never use the network. demo is installed at its first commit.
    Write-TestJson (Join-Path $sb.Repo 'manifest/tools.json') ([ordered]@{ tools = @() })
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $run = Invoke-Float $sb @('check-updates')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $saved = Read-TestJson $cache
    $saved.Contains('checked') | Should -BeTrue
    @($saved['skills']) | Should -Contain 'demo'
  }

  It 'check-updates -Offline asks the skills only: the rest stays as the last check left it, with its time' {
    Write-TestJson (Join-Path $sb.Repo 'manifest/tools.json') ([ordered]@{ tools = @() })
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $time = '2026-01-02T03:04:05.0000000Z'
    Write-TestJson $cache ([ordered]@{ checked = $time; scope = ''; floatAi = [ordered]@{ behind = 3 }; tools = @('codegraph', 'engram'); skills = @() })
    $run = Invoke-Float $sb @('check-updates', '-Offline')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $saved = Read-TestJson $cache
    @($saved['skills']) | Should -Contain 'demo'
    @($saved['tools']) | Should -Be @('codegraph', 'engram')
    $saved['floatAi']['behind'] | Should -Be 3
    ([datetime] $saved['checked']).ToUniversalTime() | Should -Be ([datetime] $time).ToUniversalTime()
    # Without an earlier check there is no time to keep: the menu then looks for everything.
    Remove-Item -LiteralPath $cache -Force
    (Invoke-Float $sb @('check-updates', '-Offline')).ExitCode | Should -Be 0
    $saved = Read-TestJson $cache
    @($saved['skills']) | Should -Contain 'demo'
    $saved['checked'] | Should -BeNullOrEmpty
    $saved['tools'].Count | Should -Be 0
    (Invoke-Float $sb @('help', 'check-updates')).Text | Should -Match "-Offline +asks only the skills' repositories"
  }

  It 'skills <name> -Offline says it did not look, not that it could not reach the repository' {
    $run = Invoke-Float $sb @('skills', 'demo', '-Offline')
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match 'skill demo: not updated, because -Offline does not look for its newest commit'
    $run.Text | Should -Not -Match 'could not reach'
  }

  It 'shows install as a live screen with a bar, each section and the last lines, then a summary box' {
    $live = New-FloatSandbox (Join-Path $TestDrive 'look-live')
    $run = Invoke-Float $live @('install', '-SkipPlugins') -Environment @{ FLOAT_LIVE = '1'; FLOAT_COLUMNS = '100'; FLOAT_LINES = '40' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'Installing'
    $run.Text | Should -Match ([regex]::Escape([string] [char] 0x2501))
    $run.Text | Should -Match '100%'
    $run.Text | Should -Match "$([char] 0x2713) Files"
    $summary = Get-Summary $run.Text
    $summary | Should -Match "$([char] 0x2713) Done"
    $summary | Should -Match 'Files \d+'
    $summary | Should -Match 'Restart Claude Code'
    # The log lives in the Claude folder; a long path wraps onto the next line of the box.
    ($summary -replace "[\s$([char] 0x2502)]", '') | Should -Match ([regex]::Escape('Fulllog:') + '.+' + [regex]::Escape((Join-Path 'home' '.claude') + [IO.Path]::DirectorySeparatorChar + 'float-ai-install.log'))
  }

  It 'never shows or logs an MCP secret it fills in, keeps short values and colors intact, and keeps the log in the Claude folder (live: <live>)' -TestCases @(
    @{ live = $true }
    @{ live = $false }
  ) {
    $sb2 = New-FloatSandbox (Join-Path $TestDrive "look-secret-$live")
    $value = 'tok-9f3k2-very-secret'
    # The repository's server needs a secret this machine already has, and differs in its args,
    # so install adds it again through claude with the secret filled in.
    $mcpFile = Join-Path $sb2.Repo 'manifest/mcp.json'
    $mcp = Read-TestJson $mcpFile
    $mcp['mcpServers']['vault'] = [ordered]@{ command = 'vault'; args = @('serve', '--v2'); env = [ordered]@{ TOKEN = '{{SECRET}}'; DEBUG = '{{SECRET}}' } }
    Write-TestJson $mcpFile $mcp
    Write-TestJson (Join-Path $sb2.Home '.claude.json') ([ordered]@{ mcpServers = [ordered]@{ vault = [ordered]@{ command = 'vault'; args = @('serve'); env = [ordered]@{ TOKEN = $value; DEBUG = '1' } } } })
    $environment = if ($live) { @{ FLOAT_LIVE = '1'; FLOAT_COLUMNS = '100'; FLOAT_LINES = '40'; FLOAT_COLOR = '1' } } else { @{ FLOAT_PLAIN = '1'; FLOAT_COLOR = '1' } }
    $run = Invoke-Float $sb2 @('install', '-SkipPlugins') -Environment $environment
    $run.ExitCode | Should -Be 0 -Because $run.Text
    # The server did get its secret.
    (Read-TestJson (Join-Path $sb2.Home '.claude.json'))['mcpServers']['vault']['env']['TOKEN'] | Should -Be $value
    $run.Text | Should -Match 'mcp add-json vault'
    $run.Text | Should -Not -Match ([regex]::Escape($value))
    # A short value (a flag, a port) is no credential: it stays as it is, and so do the colors around it.
    # The live screen cuts the long add-json line, so there the full line is read from the log.
    $log = Join-Path $sb2.Home 'float-ai-install.log'
    $full = if ($live) { [IO.File]::ReadAllText($log) } else { $run.Text }
    $full | Should -Match ([regex]::Escape('"DEBUG":"1"'))
    $full | Should -Match '--scope user'
    $run.Text | Should -Not -Match '\[\d+;2;'
    if ($live) {
      Test-Path -LiteralPath $log | Should -BeTrue
      [IO.File]::ReadAllText($log) | Should -Match 'mcp add-json vault'
      [IO.File]::ReadAllText($log) | Should -Not -Match ([regex]::Escape($value))
      if (-not $IsWindows) { [IO.File]::GetUnixFileMode($log) | Should -Be ([IO.UnixFileMode] 'UserRead, UserWrite') }
      $flat = (Get-Summary $run.Text) -replace "[\s$([char] 0x2502)]", ''
      $flat | Should -Match 'Fulllog:'
      $flat | Should -Match ([regex]::Escape((Join-Path 'home' '.claude') + [IO.Path]::DirectorySeparatorChar + 'float-ai-install.log'))
    }
  }

  It 'lists every warning in the summary box, and runs the plugin commands under the live screen' {
    $live = New-FloatSandbox (Join-Path $TestDrive 'look-warn')
    # Gentle Shell as it ships, with Gentle AI's installer: no warning of its own.
    $installer = Join-Path $TestDrive 'look-warn/installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    (Invoke-Float $live @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }).ExitCode | Should -Be 0
    Set-Content -LiteralPath (Join-Path $live.Home 'agents/stray.md') -Value 'stray'
    # A file install replaces (so a backup is made), and a plugin to install through claude.
    Set-Content -LiteralPath (Join-Path $live.Home 'skills/own-one/SKILL.md') -Value 'changed here'
    $settingsFile = Join-Path $live.Repo 'manifest/settings.json'
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins']['new@m'] = $true
    Write-TestJson $settingsFile $settings
    Set-Content -LiteralPath $live.Log -Value $null
    $run = Invoke-Float $live @('install') -Environment @{ FLOAT_LIVE = '1'; FLOAT_COLUMNS = '100'; FLOAT_LINES = '40'; FLOAT_GENTLE_AI = $installer }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $summary = Get-Summary $run.Text
    $summary | Should -Match '1 warning'
    $summary | Should -Match 'only on this machine: agents/stray.md'
    $summary | Should -Match 'Backups:'
    $summary | Should -Match 'float-\d{8}-\d{6}'
    Get-Content $live.Log | Should -Contain 'plugin install new@m'
  }

  It 'ends a first install, which also adds the float-ai command, with one summary box (bin on PATH: <onPath>)' -TestCases @(
    @{ onPath = $true }
    @{ onPath = $false }
  ) {
    $first = New-FloatSandbox (Join-Path $TestDrive "look-first-$onPath")
    Remove-Item -LiteralPath (Join-Path $first.Shim 'float-ai.ps1') -Force
    # No float-ai command anywhere on PATH, as on a machine float-ai was never installed on.
    $sep = [IO.Path]::PathSeparator
    $path = @($first.Shim) + @(if ($onPath) { $first.Bin }) + @($env:PATH -split [regex]::Escape($sep) | Where-Object { $_ -and -not (Get-ChildItem -LiteralPath $_ -Filter 'float-ai*' -ErrorAction SilentlyContinue) })
    $run = Invoke-Float $first @('install', '-SkipPlugins') -Environment @{ FLOAT_LIVE = '1'; FLOAT_COLUMNS = '100'; FLOAT_LINES = '40'; PATH = ($path -join $sep) }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    ([regex]::Matches($run.Text, [regex]::Escape("$([char] 0x2713) Done"))).Count | Should -Be 1 -Because $run.Text
    $summary = Get-Summary $run.Text
    $summary | Should -Match 'Restart Claude Code'
    $summary | Should -Match 'float-ai command'
    # Every line of the box keeps its right border: a long path wraps instead of being cut.
    foreach ($line in @($summary -split "`n" | Where-Object { $_ -match [char] 0x2502 })) { $line.TrimEnd() | Should -Match "$([char] 0x2502)$" }
    $flat = $summary -replace "[\s$([char] 0x2502)]", ''
    if ($onPath) { $flat | Should -Match 'Openanewterminal' }
    else {
      $flat | Should -Match ([regex]::Escape("$($first.Bin)isnotonyourPATH"))
      # Windows says where to add it; Linux and macOS give the line for the shell profile.
      $advice = if ($IsWindows) { "Add$($first.Bin)toyourPATH,orrun" } else { "exportPATH=`"$($first.Bin):`$PATH`"" }
      $flat | Should -Match ([regex]::Escape($advice))
    }
  }

  It 'shows no star and keeps working when float.cache.json is not what check-updates writes' -TestCases @(
    @{ text = '5' }
    @{ text = '[1]' }
    @{ text = '{"float-ai": null}' }
    @{ text = '{"float-ai": 5, "tools": "abc", "skills": {"a": 1}}' }
    @{ text = '{"float-ai": {"behind": "many"}, "tools": [1, 2]}' }
  ) {
    Set-Content -LiteralPath $cache -Value $text
    $run = Invoke-Float $sb -Environment @{ FLOAT_KEYS = 'Escape'; FLOAT_LINES = '33'; FLOAT_COLUMNS = '100' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Not -Match $star
  }

  It 'forgets the saved check once something is updated, so its star goes' {
    Write-TestJson $cache ([ordered]@{ checked = (Get-Date).ToUniversalTime().ToString('o'); scope = ''; floatAi = [ordered]@{ behind = 0 }; tools = @(); skills = @('demo') })
    $run = Invoke-Float $sb @('skills', 'demo')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $cache | Should -Not -Exist
  }

  It 'forgets the saved check after an update chosen in the menu, so the menu drops its star' {
    Write-TestJson $cache ([ordered]@{ checked = (Get-Date).ToUniversalTime().ToString('o'); scope = ''; floatAi = [ordered]@{ behind = 0 }; tools = @(); skills = @('demo') })
    # Main menu: Update skills; mark demo; update; back to the menu; quit.
    $keys = Join-Keys @('Down', 4, 'Enter', 'Space', 'Enter', 'Enter', 'Escape')
    $run = Invoke-Float $sb -Environment @{ FLOAT_KEYS = $keys; FLOAT_LINES = '33'; FLOAT_COLUMNS = '100' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'Restart Claude Code so it loads the new skills'
    $cache | Should -Not -Exist
    $frames = Get-MenuFrames $run.Text
    ($frames[0] -join "`n") | Should -Match "Update skills\s+$star 1 update"
    ($frames[-1] -join "`n") | Should -Not -Match $star
  }

  It 'keeps the saved check when an upgrade cannot pull' {
    Write-TestJson $cache ([ordered]@{ checked = (Get-Date).ToUniversalTime().ToString('o'); scope = ''; floatAi = [ordered]@{ behind = 2 }; tools = @(); skills = @() })
    # The sandbox's repository follows no remote branch, so the pull cannot run.
    $run = Invoke-Float $sb @('upgrade')
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $cache | Should -Exist
  }

  It 'forgets the saved check once the pull went through, even when the install after it fails' {
    $up = New-FloatSandbox (Join-Path $TestDrive 'look-pulled')
    $remote = Join-Path $TestDrive 'look-pulled/remote.git'
    Invoke-TestGit $up.Repo @('init', '-q') | Out-Null
    Invoke-TestGit $up.Repo @('add', '-A') | Out-Null
    Invoke-TestGit $up.Repo @('commit', '-q', '-m', 'sandbox') | Out-Null
    Invoke-TestGit $TestDrive @('clone', '-q', '--bare', $up.Repo, $remote) | Out-Null
    Invoke-TestGit $up.Repo @('remote', 'add', 'origin', $remote) | Out-Null
    Invoke-TestGit $up.Repo @('fetch', '-q', 'origin') | Out-Null
    $branch = "$(Invoke-TestGit $up.Repo @('rev-parse', '--abbrev-ref', 'HEAD'))".Trim()
    Invoke-TestGit $up.Repo @('branch', '-q', '-u', "origin/$branch") | Out-Null
    $upCache = Join-Path $up.Repo 'float.cache.json'
    Write-TestJson $upCache ([ordered]@{ checked = (Get-Date).ToUniversalTime().ToString('o'); scope = ''; floatAi = [ordered]@{ behind = 1 }; tools = @(); skills = @() })
    # The pull has nothing to bring and succeeds; the install after it cannot read its MCP manifest.
    Set-Content -LiteralPath (Join-Path $up.Repo 'manifest/mcp.json') -Value '{'
    $run = Invoke-Float $up @('upgrade')
    $run.ExitCode | Should -Not -Be 0 -Because $run.Text
    $upCache | Should -Not -Exist
  }

  It 'asks for a program only plugins need while one of them is chosen' {
    $toolsFile = Join-Path $sb.Repo 'manifest/tools.json'
    $settingsFile = Join-Path $sb.Repo 'manifest/settings.json'
    $choices = Join-Path $sb.Repo 'float.local.json'
    $saved = @{}
    foreach ($file in $toolsFile, $settingsFile, $choices) { $saved[$file] = if (Test-Path -LiteralPath $file) { [IO.File]::ReadAllText($file) } else { $null } }
    $program = [ordered]@{ name = 'float-no-such-program'; plugins = @('video@market', 'other@market'); neededBy = 'tests'; install = 'get-it'; version = @('float-no-such-program', '--version') }
    Write-TestJson $toolsFile ([ordered]@{ tools = @($program) })
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins']['video@market'] = $true
    Write-TestJson $settingsFile $settings
    try {
      (Invoke-Float $sb @('tools', '-Offline')).Text | Should -Match 'float-no-such-program +missing'
      (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Match 'missing float-no-such-program, needed by tests\. Install: get-it'
      Write-TestJson $choices ([ordered]@{ plugins = [ordered]@{ 'video@market' = $false } })
      (Invoke-Float $sb @('tools', '-Offline')).Text | Should -Not -Match 'float-no-such-program'
      (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Not -Match 'float-no-such-program'
    }
    finally { foreach ($file in $saved.Keys) { if ($null -eq $saved[$file]) { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue } else { [IO.File]::WriteAllText($file, $saved[$file]) } } }
  }

  It 'forgets the saved check when a tool update stops with an error' {
    $toolsFile = Join-Path $sb.Repo 'manifest/tools.json'
    $saved = [IO.File]::ReadAllText($toolsFile)
    # git is on every test machine; its updater here is a program that does not exist.
    $git = [ordered]@{ name = 'git'; neededBy = 'tests'; install = 'git'; version = @('git', '--version'); update = [ordered]@{ windows = @('float-no-such-updater'); other = @('float-no-such-updater') } }
    Write-TestJson $toolsFile ([ordered]@{ tools = @($git) })
    try {
      Write-TestJson $cache ([ordered]@{ checked = (Get-Date).ToUniversalTime().ToString('o'); scope = ''; floatAi = [ordered]@{ behind = 0 }; tools = @('git'); skills = @() })
      $run = Invoke-Float $sb @('tools', 'git')
      $run.ExitCode | Should -Not -Be 0 -Because $run.Text
      $cache | Should -Not -Exist
    }
    finally { [IO.File]::WriteAllText($toolsFile, $saved) }
  }

  It 'keeps the plain listing when the output is not a terminal' {
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "$([char] 0x25C6) Files"
    $run.Text | Should -Not -Match '100%'
    $run.Text | Should -Not -Match ([regex]::Escape([string] [char] 0x256D))
  }
}

Describe 'the console in two columns' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'columns')
    $rule = [string] [char] 0x2502
    $wide = @{ FLOAT_LINES = '40'; FLOAT_COLUMNS = '110' }
    $live = $wide + @{ FLOAT_LIVE = '1' }
    # Everything installed, so a check has nothing to say but what a test changes.
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    # The last frame of a run: what is on the screen at the end of it.
    function Get-LastFrame([string] $Text) { return $Text.Substring($Text.LastIndexOf("  $([char] 0x25C6) float-ai  $([char] 0x203A)")) }
  }

  It 'explains the focused option beside the list, and the keys stay in place as it moves' {
    $frames = Get-MenuFrames (Invoke-Float $sb -Environment ($wide + @{ FLOAT_KEYS = 'Down,Down,Escape' })).Text
    $frames.Count | Should -Be 3
    ($frames[0] -join "`n") | Should -Match "Set up\s+$rule SET UP"
    ($frames[2] -join "`n") | Should -Match "$rule UPDATE FLOAT-AI"
    ($frames[2] -join "`n") | Should -Match "$rule get the latest float-ai and Gentle Shell"
    @($frames | ForEach-Object { $_.Count } | Sort-Object -Unique).Count | Should -Be 1
  }

  It 'keeps one column in a narrow window' {
    $frames = Get-MenuFrames (Invoke-Float $sb -Environment @{ FLOAT_KEYS = 'Escape'; FLOAT_LINES = '40'; FLOAT_COLUMNS = '80' }).Text
    ($frames[0] -join "`n") | Should -Not -Match "$rule SET UP"
    ($frames[0] -join "`n") | Should -Match 'choose where, persona'
  }

  It 'shows a check by its sections, first the one that differs, and reads on in a long one' {
    $skill = Join-Path $sb.Home 'skills/own-one/SKILL.md'
    $saved = [IO.File]::ReadAllText($skill)
    [IO.File]::WriteAllText($skill, 'changed here')
    try {
      # Main menu: Check; then its first section, read on; back; quit.
      $keys = Join-Keys @('Down', 5, 'Enter', 'Up', 'PageDown', 'Enter', 'Escape')
      $run = Invoke-Float $sb -Environment @{ FLOAT_KEYS = $keys; FLOAT_LIVE = '1'; FLOAT_COLUMNS = '110'; FLOAT_LINES = '24' }
      $run.ExitCode | Should -Be 0 -Because $run.Text
      $page = @((Get-MenuFrames $run.Text) | Where-Object { ($_ -join "`n") -match 'PgUp PgDn' })
      $page.Count | Should -Be 3
      ($page[0] -join "`n") | Should -Match '1 difference'
      ($page[0] -join "`n") | Should -Match "$([char] 0x258C)\s+Files\s+$([char] 0x25B2) 1\s+$rule"
      ($page[0] -join "`n") | Should -Match "$rule FILES"
      ($page[0] -join "`n") | Should -Match "$rule ~ .*own-one"
      foreach ($frame in $page) { $frame.Count | Should -BeLessOrEqual 23 }
    }
    finally { [IO.File]::WriteAllText($skill, $saved) }
  }

  It 'updates on one screen, which ends with what each one went to' {
    $keys = Join-Keys @('Down', 4, 'Enter', 'A', 'Enter', 'Enter', 'Escape')
    $run = Invoke-Float $sb -Environment ($live + @{ FLOAT_KEYS = $keys })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $end = $run.Text.Substring($run.Text.IndexOf('100%'))
    $end | Should -Match "$rule $([char] 0x2713) Done\."
    $end | Should -Match "$rule $([char] 0x2713) demo updated to"
    $end | Should -Match 'Restart Claude Code so it loads the new skills'
    $end | Should -Match 'float-ai-update\.log'
  }

  It 'heads the box with the failure, and a warning wraps inside it' {
    $tools = Join-Path $sb.Repo 'manifest/tools.json'
    $saved = [IO.File]::ReadAllText($tools)
    $fails = Join-Path $sb.Shim 'float-test-fails.ps1'
    Set-Content -LiteralPath $fails -Value 'Write-Output "could not reach https://example.com/a-release"; exit 4'
    $git = [ordered]@{ name = 'git'; neededBy = 'tests'; install = 'git'; version = @('git', '--version'); update = [ordered]@{ windows = @('float-test-fails'); other = @('float-test-fails') } }
    Write-TestJson $tools ([ordered]@{ tools = @($git) })
    try {
      $keys = Join-Keys @('Down', 3, 'Enter', 'A', 'Enter', 'Enter', 'Escape')
      $run = Invoke-Float $sb -Environment ($live + @{ FLOAT_KEYS = $keys })
      $run.ExitCode | Should -Be 0 -Because $run.Text
      $end = $run.Text.Substring($run.Text.IndexOf('100%'))
      $end | Should -Match "$rule $([char] 0x25B2) 1 tool\(s\) could not be updated"
      $end | Should -Match 'git update failed \(exit 4\)'
      $end | Should -Not -Match "$([char] 0x2713) Done"
      Get-Content -Raw -LiteralPath (Join-Path $sb.Home 'float-ai-update.log') | Should -Match 'https://example.com/a-release'
    }
    finally { [IO.File]::WriteAllText($tools, $saved); Remove-Item -LiteralPath $fails }
  }

  It 'goes straight back to the menu from a list left with esc' {
    $keys = Join-Keys @('Down', 4, 'Enter', 'Escape', 'Escape')
    $run = Invoke-Float $sb -Environment ($wide + @{ FLOAT_KEYS = $keys })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Not -Match 'back to the menu'
  }
}

Describe 'the console output speaks the menu language' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'spanish')
    $es = @{ FLOAT_LANG = 'es' }
    # The section names install, doctor and list print in English.
    $english = @('Models', 'Files', 'Settings', 'MCP servers', 'Skills from their repositories', 'Also on this machine', 'Tools', 'Plugins and mods', 'Subagent models')
    function Get-Sections([string] $Text) { return @([regex]::Matches($Text, "(?m)^\s*$([char] 0x25C6) (.+?)\s*$") | ForEach-Object { $_.Groups[1].Value }) }
  }

  It 'has a Spanish translation for every fixed text the script translates' {
    $source = @(@(Join-Path $PSScriptRoot '../float.ps1') + @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot '../lib') -Filter '*.ps1' | ForEach-Object FullName) | ForEach-Object { Get-Content -Raw -LiteralPath $_ }) -join "`n"
    $strings = (Read-TestJson (Join-Path $PSScriptRoot '../locales/es.json'))['strings']
    $keys = @([regex]::Matches($source, "\bT '((?:[^']|'')*)'") | ForEach-Object { $_.Groups[1].Value.Replace("''", "'") }) +
      @([regex]::Matches($source, "\b(?:Section|Say|Ok|Warn|Step|Done|Note|Drift-Note) '((?:[^']|'')+)'") | ForEach-Object { $_.Groups[1].Value.Replace("''", "'") })
    $missing = @($keys | Sort-Object -Unique | Where-Object { -not $strings.Contains($_) })
    $missing | Should -BeNullOrEmpty
  }

  It 'prints install, its summary box, doctor and list in Spanish' {
    $plain = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $es
    $plain.ExitCode | Should -Be 0 -Because $plain.Text
    $live = Invoke-Float $sb @('install', '-SkipPlugins') -Environment ($es + @{ FLOAT_LIVE = '1'; FLOAT_COLUMNS = '100'; FLOAT_LINES = '40' })
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment $es
    $list = Invoke-Float $sb @('list', '-Offline') -Environment $es
    foreach ($run in $plain, $doctor, $list) {
      foreach ($name in (Get-Sections $run.Text)) { $name | Should -Not -BeIn $english -Because $run.Text }
    }
    $plain.Text | Should -Match "$([char] 0x25C6) Modelos"
    $plain.Text | Should -Not -Match 'Backups go to|Restart Claude Code|Done\.'
    $summary = $live.Text.Substring($live.Text.LastIndexOf([string] [char] 0x256D))
    $summary | Should -Not -Match 'Done|Restart|Models|Files'
    $doctor.Text | Should -Not -Match 'In sync|files checked'
    $list.Text | Should -Not -Match 'Update one with|Skills kept in this repository'
  }
}

Describe 'the machine interface: api state, api save and JSON events' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'api')
    # Each line a program reads: one JSON object per event.
    function Get-Events([string] $Text) {
      return @($Text -split "`n" | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json -AsHashtable })
    }
  }

  It 'describes the choices, what can be chosen, the scope and the version as JSON' {
    $run = Invoke-Float $sb @('api', 'state')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $state = $run.Text | ConvertFrom-Json -AsHashtable
    $state['choices']['persona'] | Should -Be 'gentleman'
    @($state['choices']['skills']) | Should -Contain 'demo'
    @($state['options']['personas'] | ForEach-Object { $_['value'] }) | Should -Contain 'neutral'
    @($state['options']['skills'] | ForEach-Object { $_['name'] }) | Should -Contain 'demo'
    # Nothing installed yet, and no Gentle Shell on this machine.
    $demo = @($state['options']['skills'] | Where-Object { $_['name'] -eq 'demo' })[0]
    $demo['installed']['claude'] | Should -Be 'missing'
    $demo['installed']['gentle'] | Should -BeNullOrEmpty
    @($state['options']['modelPresets'] | ForEach-Object { $_['value'] }) | Should -Contain 'balanced'
    $state['scope']['project'] | Should -BeNullOrEmpty
    $state.Contains('version') | Should -BeTrue
    $state.Contains('updates') | Should -BeTrue
  }

  It 'answers when the repository has no claude/skills folder, as a fresh clone has' {
    $bare = New-FloatSandbox (Join-Path $TestDrive 'api-no-skills')
    Remove-Item -LiteralPath (Join-Path $bare.Repo 'claude/skills') -Recurse -Force
    $run = Invoke-Float $bare @('api', 'state')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $state = $run.Text | ConvertFrom-Json -AsHashtable
    @($state['options']['skills'] | ForEach-Object { $_['name'] }) | Should -Contain 'demo'
    @($state['options']['skills'] | Where-Object { $_['kind'] -eq 'repository' } | ForEach-Object { $_['name'] }) | Should -Not -Contain 'own-one'
  }

  It 'saves choices given as JSON, and api state reads them back' {
    $choices = (Invoke-Float $sb @('api', 'state')).Text | ConvertFrom-Json -AsHashtable
    $wanted = $choices['choices']
    $wanted['persona'] = 'neutral'
    $wanted['skills'] = @($wanted['skills'] | Where-Object { $_ -ne 'demo' })
    $file = Join-Path $TestDrive 'api-choices.json'
    Write-TestJson $file $wanted
    $run = Invoke-Float $sb @('api', 'save', $file)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    ($run.Text | ConvertFrom-Json -AsHashtable)['saved'] | Should -BeTrue
    $local = Read-TestJson (Join-Path $sb.Repo 'float.local.json')
    $local['persona'] | Should -Be 'neutral'
    $local['skills']['demo'] | Should -BeFalse
    $again = (Invoke-Float $sb @('api', 'state')).Text | ConvertFrom-Json -AsHashtable
    $again['choices']['persona'] | Should -Be 'neutral'
  }

  It 'refuses choices it does not know, and says why as JSON' {
    $file = Join-Path $TestDrive 'api-bad.json'
    Set-Content -LiteralPath $file -Value '{"persona": "pirate"}'
    $before = [IO.File]::ReadAllText((Join-Path $sb.Repo 'float.local.json'))
    $run = Invoke-Float $sb @('api', 'save', $file)
    $run.ExitCode | Should -Be 1 -Because $run.Text
    ($run.Text | ConvertFrom-Json -AsHashtable)['error'] | Should -Match 'pirate'
    [IO.File]::ReadAllText((Join-Path $sb.Repo 'float.local.json')) | Should -Be $before
  }

  It 'reports install as one JSON event per line, from its first section to done' {
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_EVENTS = 'json'; FLOAT_LIVE = '1' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $events = Get-Events $run.Text
    $events[0]['type'] | Should -BeIn @('section', 'say')
    $events[-1]['type'] | Should -Be 'done'
    @($events | Where-Object { $_['type'] -eq 'section' } | ForEach-Object { $_['text'] }) | Should -Contain 'MCP servers'
    @($events | Where-Object { $_['type'] -eq 'step' }).Count | Should -BeGreaterThan 0
    # The claude commands run under the events too: their own lines arrive as output events.
    @($events | Where-Object { $_['type'] -eq 'step' -and $_['text'] -match '^claude mcp' }).Count | Should -BeGreaterThan 0
  }

  It 'reports doctor as JSON events, differences included' {
    Remove-Item -LiteralPath (Join-Path $sb.Home 'CLAUDE.md') -Force
    $run = Invoke-Float $sb @('doctor', '-Offline') -Environment @{ FLOAT_EVENTS = 'json' }
    $events = Get-Events $run.Text
    @($events | Where-Object { $_['type'] -eq 'drift' -and $_['text'] -match 'CLAUDE\.md' }).Count | Should -Be 1
    @($events | Where-Object { $_['type'] -eq 'ok' }).Count | Should -BeGreaterThan 0
  }
}

Describe 'a marketplace in a large repository' {
  It 'is added with only the folders it names' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'sparse')
    $settingsFile = Join-Path $sb.Repo 'manifest/settings.json'
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins'] = [ordered]@{ 'film@big' = $true; 'tool@small' = $true }
    $settings['extraKnownMarketplaces'] = [ordered]@{
      big = [ordered]@{ source = [ordered]@{ source = 'github'; repo = 'a/big'; sparsePaths = @('.claude-plugin', 'skills') } }
      small = [ordered]@{ source = [ordered]@{ source = 'github'; repo = 'a/small' } }
    }
    Write-TestJson $settingsFile $settings
    $run = Invoke-Float $sb @('install')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Get-Content $sb.Log | Should -Contain 'plugin marketplace add a/big --sparse .claude-plugin skills'
    Get-Content $sb.Log | Should -Contain 'plugin marketplace add a/small'
  }
}

Describe 'setup with no plugins listed' {
  It 'passes over the plugins step, going forward and back' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'noplugins')
    # Forward to the skills step, back once (to permissions, past the empty plugins step), then out.
    $keys = Join-Keys @('Enter', 6, 'Escape', 'Escape', 8)
    $run = Invoke-Float $sb -Environment @{ FLOAT_KEYS = $keys; FLOAT_LINES = '40'; FLOAT_COLUMNS = '100' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $titles = @(foreach ($frame in (Get-MenuFrames $run.Text)) { $frame | Where-Object { $_ -match 'Step \d of 9' } | Select-Object -First 1 })
    ($titles -join "`n") | Should -Not -Match 'Step 6 of 9'
    ($titles -join "`n") | Should -Match 'Step 7 of 9'
    $titles[6] | Should -Match 'Step 5 of 9'
  }
}

Describe 'backups of a replaced skill' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'skill-backups')
    Invoke-Float $sb @('install', '-SkipPlugins') | Out-Null
  }

  It 'numbers the copy when the backups already hold that skill' {
    # Another run in the same second, or an earlier replacement in this run, already moved demo
    # to the backups. The stamp is not known in advance, so every second ahead is taken.
    $demo = Join-Path $sb.Home 'skills/demo'
    $relative = [IO.Path]::GetRelativePath([Environment]::GetFolderPath('UserProfile'), $demo)
    if ([IO.Path]::IsPathRooted($relative) -or $relative.StartsWith('..')) {
      $relative = 'outside-home/' + ([IO.Path]::GetFullPath($demo).Replace(':', '').TrimStart('\', '/'))
    }
    $start = Get-Date
    foreach ($second in 0..60) {
      $taken = Join-Path $sb.Home "backups/float-$($start.AddSeconds($second).ToString('yyyyMMdd-HHmmss'))/$relative"
      New-Item -ItemType Directory -Force -Path $taken | Out-Null
      Set-Content -LiteralPath (Join-Path $taken 'SKILL.md') -Value 'earlier backup'
    }
    $run = Invoke-Float $sb @('skills', 'demo')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Get-Content -Raw (Join-Path $demo 'SKILL.md') | Should -Not -Match 'Version A'
    $copies = @(Get-ChildItem -Recurse -Force -Directory (Join-Path $sb.Home 'backups') -Filter 'demo-2')
    $copies.Count | Should -Be 1
    Get-Content -Raw (Join-Path $copies[0].FullName 'SKILL.md') | Should -Match 'Version A'
    # The earlier backup is left as it was: nothing moved into it.
    Join-Path $copies[0].Parent.FullName 'demo/demo' | Should -Not -Exist
    Get-Content -Raw (Join-Path $copies[0].Parent.FullName 'demo/SKILL.md') | Should -Match 'earlier backup'
  }
}

Describe 'extras: what float-ai does not manage' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'extras')
    Invoke-Float $sb @('install', '-SkipPlugins') | Out-Null
    Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') ([ordered]@{
        version = 2
        plugins = [ordered]@{ 'extra@market' = @([ordered]@{ scope = 'user'; installPath = 'x' }) }
      })
    $claudeJson = Join-Path $sb.Home '.claude.json'
    $json = Read-TestJson $claudeJson
    $json['mcpServers']['higgsfield'] = [ordered]@{ type = 'http'; url = 'https://example.com/mcp' }
    Write-TestJson $claudeJson $json
  }

  It 'shows a plugin and an MCP server in doctor without counting them as differences' {
    $doctor = Invoke-Float $sb @('doctor', '-Offline')
    $doctor.ExitCode | Should -Be 0 -Because $doctor.Text
    $doctor.Text | Should -Match 'Also on this machine'
    $doctor.Text | Should -Match 'float-ai extras mcp:higgsfield'
  }

  It 'lists the plugins, MCP servers and skills outside the catalog, and nothing else' {
    # The app's synced skills, an excluded skill (float.json) and a folder without SKILL.md are left out.
    # Unity-MCP-Skill: float.json excludes skills/unity-mcp-skill, whatever the case.
    foreach ($dir in 'skills/mine', 'skills/synced/account/kept', 'skills/Unity-MCP-Skill') {
      New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home $dir) | Out-Null
      Set-Content -LiteralPath (Join-Path $sb.Home "$dir/SKILL.md") -Value "---`nname: x`n---"
    }
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/not-a-skill') | Out-Null
    $run = Invoke-Float $sb @('extras')
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match 'plugin\s+extra@market'
    $run.Text | Should -Match 'mcp\s+higgsfield'
    $run.Text | Should -Match 'skill\s+mine'
    foreach ($kept in 'synced', 'unity-mcp-skill', 'not-a-skill', 'demo', 'own-one', 'codegraph') { $run.Text | Should -Not -Match "\s$kept\b" }
  }

  It 'removes nothing with -DryRun' {
    (Invoke-Float $sb @('extras', 'skill:mine', 'higgsfield', '-DryRun')).ExitCode | Should -Be 0
    Join-Path $sb.Home 'skills/mine/SKILL.md' | Should -Exist
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Contain 'higgsfield'
  }

  It 'removes the ones named, with backups, and leaves the rest' {
    $run = Invoke-Float $sb @('extras', 'mine', 'higgsfield', 'extra@market')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $sb.Home 'skills/mine' | Should -Not -Exist
    @(Get-ChildItem -Recurse -Force -Filter 'SKILL.md' (Join-Path $sb.Home 'backups') | Where-Object { $_.Directory.Name -eq 'mine' }) | Should -Not -BeNullOrEmpty
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Not -Contain 'higgsfield'
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Contain 'engram'
    Get-Content $sb.Log | Should -Contain 'plugin uninstall extra@market --scope user --keep-data'
    Join-Path $sb.Home 'skills/synced/account/kept/SKILL.md' | Should -Exist
    (Invoke-Float $sb @('extras')).Text | Should -Match 'nothing: everything here comes from float-ai'
  }

  It 'refuses a name it does not find' {
    $run = Invoke-Float $sb @('extras', 'nope')
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'nope is not something float-ai leaves unmanaged here'
  }

  It 'refuses what float-ai manages' {
    (Invoke-Float $sb @('extras', 'demo')).ExitCode | Should -Be 1
    (Invoke-Float $sb @('extras', 'mcp:engram')).ExitCode | Should -Be 1
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Contain 'engram'
  }

  It 'removes a name given twice once' {
    $json = Read-TestJson $claudeJson
    $json['mcpServers']['twice'] = [ordered]@{ type = 'http'; url = 'https://example.com/twice' }
    Write-TestJson $claudeJson $json
    (Invoke-Float $sb @('extras', 'twice', 'mcp:TWICE')).ExitCode | Should -Be 0
    @(Get-Content $sb.Log | Where-Object { $_ -eq 'mcp remove twice --scope user' }).Count | Should -Be 1
  }

  It 'quotes a name with a space in the hint, and takes it back as written' {
    $json = Read-TestJson $claudeJson
    $json['mcpServers']['my server'] = [ordered]@{ type = 'http'; url = 'https://example.com/spaced' }
    Write-TestJson $claudeJson $json
    (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Match ([regex]::Escape('float-ai extras "mcp:my server"'))
    (Invoke-Float $sb @('extras', 'mcp:my server')).ExitCode | Should -Be 0
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Not -Contain 'my server'
  }

  It 'puts a name a shell would expand in single quotes' {
    $json = Read-TestJson $claudeJson
    # $ expands in PowerShell and POSIX shells, ! in interactive bash and zsh, a curly double
    # quote closes a double-quoted string in PowerShell.
    $curly = "say$([char] 0x201C)hi$([char] 0x201D)"
    foreach ($name in 'a$b', 'a!b', $curly) { $json['mcpServers'][$name] = [ordered]@{ type = 'http'; url = 'https://example.com/odd' } }
    Write-TestJson $claudeJson $json
    $doctor = (Invoke-Float $sb @('doctor', '-Offline')).Text
    foreach ($name in 'a$b', 'a!b', $curly) { $doctor | Should -Match ([regex]::Escape("float-ai extras 'mcp:$name'")) }
    (Invoke-Float $sb @('extras', 'mcp:a$b', 'mcp:a!b', "mcp:$curly")).ExitCode | Should -Be 0
  }

  It 'writes a single quote in a name as the shell reads it' {
    $json = Read-TestJson $claudeJson
    $json['mcpServers']["it's`$x"] = [ordered]@{ type = 'http'; url = 'https://example.com/quote' }
    Write-TestJson $claudeJson $json
    $expected = if ($IsWindows) { "'mcp:it''s`$x'" } else { "'mcp:it'\''s`$x'" }
    (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Match ([regex]::Escape("float-ai extras $expected"))
    (Invoke-Float $sb @('extras', "mcp:it's`$x")).ExitCode | Should -Be 0
  }

  It 'removes an extra named like a managed one only by its exact name' {
    $json = Read-TestJson $claudeJson
    $json['mcpServers']['Engram'] = [ordered]@{ type = 'http'; url = 'https://example.com/Engram' }
    Write-TestJson $claudeJson $json
    # engram is the managed server's name; ENGRAM matches both: neither is the extra's own.
    foreach ($typed in 'engram', 'ENGRAM') {
      $run = Invoke-Float $sb @('extras', $typed)
      $run.ExitCode | Should -Be 1
      $run.Text | Should -Match 'mcp engram \(managed by float-ai\)'
      $run.Text | Should -Match 'type mcp:Engram'
    }
    $servers = @((Read-TestJson $claudeJson)['mcpServers'].Keys)
    $servers -ccontains 'Engram' | Should -BeTrue
    $servers -ccontains 'engram' | Should -BeTrue
    (Invoke-Float $sb @('extras', 'Engram')).ExitCode | Should -Be 0
    @((Read-TestJson $claudeJson)['mcpServers'].Keys) -ccontains 'Engram' | Should -BeFalse
  }

  It 'asks for the kind when float-ai manages the name under another kind' {
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/engram') | Out-Null
    Set-Content -LiteralPath (Join-Path $sb.Home 'skills/engram/SKILL.md') -Value "---`nname: engram`n---"
    $run = Invoke-Float $sb @('extras', 'engram')
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'add the kind, such as skill:engram'
    Join-Path $sb.Home 'skills/engram/SKILL.md' | Should -Exist
    (Invoke-Float $sb @('extras', 'skill:engram')).ExitCode | Should -Be 0
    Join-Path $sb.Home 'skills/engram' | Should -Not -Exist
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Contain 'engram'
  }

  It 'asks for the kind even when only one of the two kinds matches the case typed' {
    $json = Read-TestJson $claudeJson
    $json['mcpServers']['Delta'] = [ordered]@{ type = 'http'; url = 'https://example.com/Delta' }
    Write-TestJson $claudeJson $json
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/delta') | Out-Null
    Set-Content -LiteralPath (Join-Path $sb.Home 'skills/delta/SKILL.md') -Value "---`nname: delta`n---"
    $run = Invoke-Float $sb @('extras', 'delta')
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'add the kind'
    Join-Path $sb.Home 'skills/delta/SKILL.md' | Should -Exist
    (Invoke-Float $sb @('extras', 'mcp:Delta', 'skill:delta')).ExitCode | Should -Be 0
  }

  It 'quotes the name in the hint that asks for the kind' {
    $json = Read-TestJson $claudeJson
    $json['mcpServers']['my thing'] = [ordered]@{ type = 'http'; url = 'https://example.com/thing' }
    Write-TestJson $claudeJson $json
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/my thing') | Out-Null
    Set-Content -LiteralPath (Join-Path $sb.Home 'skills/my thing/SKILL.md') -Value "---`nname: my-thing`n---"
    $run = Invoke-Float $sb @('extras', 'my thing')
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match ([regex]::Escape('add the kind, such as "mcp:my thing"'))
    (Invoke-Float $sb @('extras', 'mcp:my thing', 'skill:my thing')).ExitCode | Should -Be 0
  }

  It 'tells apart names that differ only in case' {
    # Keys in .claude.json keep their case, so both servers exist on every system.
    $json = Read-TestJson $claudeJson
    foreach ($name in 'Gamma', 'gamma') { $json['mcpServers'][$name] = [ordered]@{ type = 'http'; url = "https://example.com/$name" } }
    Write-TestJson $claudeJson $json
    $neither = Invoke-Float $sb @('extras', 'GAMMA')
    $neither.ExitCode | Should -Be 1
    $neither.Text | Should -Match 'type one exactly: mcp:Gamma, mcp:gamma'
    $run = Invoke-Float $sb @('extras', 'gamma')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $servers = @((Read-TestJson $claudeJson)['mcpServers'].Keys)
    $servers -ccontains 'Gamma' | Should -BeTrue
    $servers -ccontains 'gamma' | Should -BeFalse
    (Invoke-Float $sb @('extras', 'Gamma')).ExitCode | Should -Be 0
    @((Read-TestJson $claudeJson)['mcpServers'].Keys) | Should -Not -Contain 'Gamma'
  }

  It 'asks for the kind when a name belongs to things of two kinds' {
    $json = Read-TestJson $claudeJson
    $json['mcpServers']['both'] = [ordered]@{ type = 'http'; url = 'https://example.com/both' }
    Write-TestJson $claudeJson $json
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/both') | Out-Null
    Set-Content -LiteralPath (Join-Path $sb.Home 'skills/both/SKILL.md') -Value "---`nname: both`n---"
    $run = Invoke-Float $sb @('extras', 'both')
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'add the kind, such as mcp:both'
    (Invoke-Float $sb @('extras', 'mcp:both', 'skill:both')).ExitCode | Should -Be 0
  }

  It 'lists a skill whose name differs from a managed one only in case, on a case-sensitive system' -Skip:(-not $IsLinux) {
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/Demo') | Out-Null
    Set-Content -LiteralPath (Join-Path $sb.Home 'skills/Demo/SKILL.md') -Value "---`nname: Demo`n---"
    (Invoke-Float $sb @('extras')).Text | Should -Match 'skill\s+Demo'
    # demo, typed exactly, is the managed skill: Demo stays.
    (Invoke-Float $sb @('extras', 'demo')).ExitCode | Should -Be 1
    Join-Path $sb.Home 'skills/Demo/SKILL.md' | Should -Exist
    (Invoke-Float $sb @('extras', 'Demo')).ExitCode | Should -Be 0
    Join-Path $sb.Home 'skills/Demo' | Should -Not -Exist
    Join-Path $sb.Home 'skills/demo/SKILL.md' | Should -Exist
  }

  It 'keeps every removed server in the backup when it removes several at once' {
    $json = Read-TestJson $claudeJson
    foreach ($name in 'alpha', 'beta') { $json['mcpServers'][$name] = [ordered]@{ type = 'http'; url = "https://example.com/$name" } }
    Write-TestJson $claudeJson $json
    $run = Invoke-Float $sb @('extras', 'alpha', 'beta')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Not -Contain 'alpha'
    # The first copy holds the file as it was before the first removal; the copy taken before
    # the second removal goes beside it with a number, so neither overwrites the other.
    # The number goes before the extension (.claude-2.json), so a copy still opens as JSON.
    $copies = @(Get-ChildItem -Recurse -Force -File (Join-Path $sb.Home 'backups') | Where-Object { $_.Name -match '^\.claude(-\d+)?\.json$' })
    $both = @($copies | Where-Object { $servers = (Read-TestJson $_.FullName)['mcpServers']; $servers.Contains('alpha') -and $servers.Contains('beta') })
    $both.Count | Should -BeGreaterThan 0
    $after = @($copies | Where-Object { $servers = (Read-TestJson $_.FullName)['mcpServers']; $servers.Contains('beta') -and -not $servers.Contains('alpha') })
    $after.Count | Should -BeGreaterThan 0
    $after[-1].Name | Should -Match '^\.claude-\d+\.json$'
  }

  It 'writes no second copy of a file that did not change' {
    Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') ([ordered]@{
        version = 2
        plugins = [ordered]@{ 'one@market' = @([ordered]@{ scope = 'user' }); 'two@market' = @([ordered]@{ scope = 'user' }) }
      })
    $run = Invoke-Float $sb @('extras', 'one@market', 'two@market')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $files = @(Get-ChildItem -Recurse -Force -File (Join-Path $sb.Home 'backups') | ForEach-Object Name)
    # The uninstall changes installed_plugins.json between the two removals, and not settings.json.
    $files | Should -Contain 'installed_plugins-2.json'
    @($files | Where-Object { $_ -match '^settings-\d+\.json$' }).Count | Should -Be 0
  }
}

Describe "Claude's commands" {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'commands-page')
    $size = @{ FLOAT_LINES = '40'; FLOAT_COLUMNS = '110' }
    # Two mods installed, one of them off; a plugin with two skills; a command file; and two skills, one not for typing.
    $tool = Join-Path $sb.Root 'tool-plugin'
    foreach ($name in 'alpha', 'beta') {
      New-Item -ItemType Directory -Force -Path (Join-Path $tool "skills/$name") | Out-Null
      Set-Content -LiteralPath (Join-Path $tool "skills/$name/SKILL.md") -Value "---`nname: $name`n---"
    }
    Write-TestJson (Join-Path $tool '.claude-plugin/plugin.json') ([ordered]@{ name = 'tool'; description = 'A plugin with skills' })
    # A plugin that is one skill, at its own root.
    $solo = Join-Path $sb.Root 'solo-plugin'
    New-Item -ItemType Directory -Force -Path $solo | Out-Null
    Set-Content -LiteralPath (Join-Path $solo 'SKILL.md') -Value "---`nname: solo`n---"
    Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') ([ordered]@{ version = 2; plugins = [ordered]@{
          'inventory@float-ai' = @([ordered]@{ scope = 'user' })
          'filetree@claude-code-filetree' = @([ordered]@{ scope = 'user' })
          'tool@market' = @([ordered]@{ scope = 'user'; installPath = $tool })
          'solo@market' = @([ordered]@{ scope = 'user'; installPath = $solo })
        } })
    Write-TestJson (Join-Path $sb.Home 'settings.json') ([ordered]@{ enabledPlugins = [ordered]@{ 'inventory@float-ai' = $true; 'filetree@claude-code-filetree' = $false; 'tool@market' = $true } })
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'commands') | Out-Null
    Set-Content -LiteralPath (Join-Path $sb.Home 'commands/hello.md') -Value "---`ndescription: Says hello`nargument-hint: `"[name]`"`n---`nHi"
    foreach ($skill in @{ name = 'typed'; more = '' }, @{ name = 'silent'; more = "user-invocable: false`n" }) {
      New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home "skills/$($skill.name)") | Out-Null
      Set-Content -LiteralPath (Join-Path $sb.Home "skills/$($skill.name)/SKILL.md") -Value "---`nname: $($skill.name)`ndescription: The $($skill.name) skill`n$($skill.more)---"
    }
  }

  It 'lists what can be typed here, and says when its mod is off' {
    $run = Invoke-Float $sb @('commands')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match '/inventory  Opens a panel'
    $run.Text | Should -Not -Match '/inventory.*its mod is off'
    $run.Text | Should -Match '/filetree .*its mod is off'
    $run.Text | Should -Match '/hello \[name\]  Says hello'
    $run.Text | Should -Match '/typed  The typed skill'
    $run.Text | Should -Match '/tool:alpha'
    $run.Text | Should -Match '/solo:solo'
    $run.Text | Should -Not -Match 'silent'
    # A mod that is not installed adds no command.
    $run.Text | Should -Not -Match '/skin'
  }

  It 'explains each one in the menu, and goes back to it' {
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-Keys @('Down', 8, 'Enter', 'Down', 'Escape', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'Type: /filetree'
    # The right column on its own, where the command wraps.
    $right = @($run.Text -split "`n" | ForEach-Object { ($_ -split [char] 0x2502)[1] }) -join ''
    ($right -replace '\s', '') | Should -Match 'claudepluginenablefiletree@claude-code-filetree'
    ((Get-MenuFrames $run.Text)[-1] -join "`n") | Should -Match 'What do you want to do'
  }

  It "names every command float-ai's own mods register, and only mods it lists" {
    $listed = (Read-TestJson (Join-Path $RepoRoot 'manifest/commands.json'))['commands']
    foreach ($mod in 'inventory', 'prompt-polish', 'delegate') {
      $code = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot "mods/$mod/hooks/register.tsx")
      $names = @([regex]::Matches($code, "command\.register\(\{\s*name: '([^']+)'") | ForEach-Object { $_.Groups[1].Value })
      $names.Count | Should -BeGreaterThan 0
      @($listed | Where-Object { $_['plugin'] -eq "$mod@float-ai" } | ForEach-Object { $_['name'] }) | Should -Be $names
    }
    $plugins = @((Read-TestJson (Join-Path $RepoRoot 'manifest/settings.json'))['enabledPlugins'].Keys)
    foreach ($command in $listed) { $plugins | Should -Contain $command['plugin'] }
    @($listed | ForEach-Object { $_['name'] }) | Should -Contain 'secrets'
    $spanish = (Read-TestJson (Join-Path $RepoRoot 'locales/es.json'))['strings']
    @($listed | Where-Object { -not $spanish.Contains($_['text']) } | ForEach-Object { $_['name'] }) | Should -BeNullOrEmpty
  }
}

Describe 'mods, plugins and skills: update or uninstall each one' {
  BeforeAll {
    $size = @{ FLOAT_LINES = '50'; FLOAT_COLUMNS = '110' }
    # The steps of the main menu down to the page, then $Down lines down it.
    function Join-PageKeys([int] $Down, [object[]] $Then) { return Join-Keys (@('Down', 7, 'Enter', 'Down', $Down) + $Then) }
    # A sandbox with one plugin of float-ai's and one of the person's, and a skill of each.
    function New-PiecesSandbox([string] $Name) {
      $sb = New-FloatSandbox (Join-Path $TestDrive "pieces-$Name")
      $settingsFile = Join-Path $sb.Repo 'manifest/settings.json'
      $settings = Read-TestJson $settingsFile
      $settings['enabledPlugins']['kit@market'] = $true
      Write-TestJson $settingsFile $settings
      $mod = Join-Path $sb.Root 'kit-files'
      Write-TestJson (Join-Path $mod 'hooks/hooks.json') ([ordered]@{ modules = @('./register.tsx') })
      Write-TestJson (Join-Path $mod '.claude-plugin/plugin.json') ([ordered]@{ name = 'kit'; description = 'Draws a thing' })
      Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') ([ordered]@{ version = 2; plugins = [ordered]@{
            'kit@market' = @([ordered]@{ scope = 'user'; installPath = $mod; version = '1.0.0' })
            'mine@other' = @([ordered]@{ scope = 'user'; installPath = $sb.Root; version = '1.0.0' })
          } })
      $source = [ordered]@{ source = [ordered]@{ source = 'github'; repo = 'a/b' } }
      Write-TestJson (Join-Path $sb.Home 'plugins/known_marketplaces.json') ([ordered]@{ market = $source; other = $source; 'broken-market' = $source })
      New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/own-one'), (Join-Path $sb.Home 'skills/hand-made') | Out-Null
      Set-Content -LiteralPath (Join-Path $sb.Home 'skills/own-one/SKILL.md') -Value "---`nname: own-one`n---"
      Set-Content -LiteralPath (Join-Path $sb.Home 'skills/hand-made/SKILL.md') -Value "---`nname: hand-made`ndescription: Made by hand`n---"
      Write-TestJson (Join-Path $sb.Home '.claude.json') ([ordered]@{ mcpServers = [ordered]@{
            local = [ordered]@{ command = 'runner'; args = @('--key', 'args-secret-value') }
            remote = [ordered]@{ type = 'http'; url = 'https://mcp.example.com/v1?key=url-secret-value' }
          } })
      return $sb
    }
    # Order on the page: Update everything, Turn on or off, Uninstall several, kit (a mod), mine (a plugin), own-one, hand-made, local, remote.

    # That one with judgment-day, its agents, one of the review's, one of everyday work and one of the person's.
    function New-AgentsSandbox([string] $Name) {
      $sb = New-PiecesSandbox $Name
      New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/judgment-day'), (Join-Path $sb.Home 'agents/team') | Out-Null
      Set-Content -LiteralPath (Join-Path $sb.Home 'skills/judgment-day/SKILL.md') -Value "---`nname: judgment-day`n---"
      foreach ($agent in 'jd-judge-a', 'jd-judge-b', 'jd-fix-agent', 'review-risk', 'gentle-ai-verify') { Set-Content -LiteralPath (Join-Path $sb.Home "agents/$agent.md") -Value "---`nname: $agent`n---" }
      Set-Content -LiteralPath (Join-Path $sb.Home 'agents/team/mine-too.md') -Value "---`nname: mine-too`ndescription: Mine too`n---"
      return $sb
    }
  }

  It 'says of each one whose it is, what it is and how it is updated, and never a key' {
    $sb = New-PiecesSandbox 'list'
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 8 @('Escape', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $right = (@($run.Text -split "`n" | ForEach-Object { ($_ -split [char] 0x2502)[1] }) -join ' ') -replace '\s+', ' '
    $right | Should -Match 'KIT Draws a thing It came with float-ai\. Version: 1\.0\.0 Updated from its marketplace, market\.'
    $right | Should -Match 'MINE It is yours'
    $right | Should -Match 'OWN-ONE .*It came with float-ai\. It updates with float-ai'
    $right | Should -Match 'HAND-MADE Made by hand It is yours.*It cannot be updated from here'
    $right | Should -Match 'Runs runner\.'
    $right | Should -Match 'Connects to mcp\.example\.com\.'
    $run.Text | Should -Not -Match 'secret-value'
  }

  It "uninstalls one of float-ai's and keeps the next install from bringing it back" {
    $sb = New-PiecesSandbox 'kit'
    # kit: Leave it, Update, Turn off, Uninstall.
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 3 @('Enter', 'Down', 3, 'Enter', 'Enter', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Get-Content $sb.Log | Should -Contain 'plugin uninstall kit@market --scope user --keep-data'
    (Read-TestJson (Join-Path $sb.Repo 'float.local.json'))['plugins']['kit@market'] | Should -BeFalse
    (Invoke-Float $sb @('install')).ExitCode | Should -Be 0
    Get-Content $sb.Log | Should -Not -Contain 'plugin install kit@market'
    @((Read-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json'))['plugins'].Keys) | Should -Be @('mine@other')
  }

  It 'uninstalls a skill of each kind into the backups, and one left alone stays' {
    $sb = New-PiecesSandbox 'skills'
    # own-one: Leave it, Turn off, Uninstall. The list then has hand-made in its place.
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 5 @('Enter', 'Down', 2, 'Enter', 'Enter', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $sb.Home 'skills/own-one' | Should -Not -Exist
    @(Get-ChildItem -Recurse -Force -File (Join-Path $sb.Home 'backups') -Filter 'SKILL.md').Count | Should -Be 1
    (Read-TestJson (Join-Path $sb.Repo 'float.local.json'))['skills']['own-one'] | Should -BeFalse
    # Entering one starts on leaving it.
    (Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 5 @('Enter', 'Enter', 'Escape', 'Escape')) })).ExitCode | Should -Be 0
    Join-Path $sb.Home 'skills/hand-made/SKILL.md' | Should -Exist
    (Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 5 @('Enter', 'Down', 2, 'Enter', 'Enter', 'Escape')) })).ExitCode | Should -Be 0
    Join-Path $sb.Home 'skills/hand-made' | Should -Not -Exist
    # What is the person's own is no choice of float-ai's to save.
    @((Read-TestJson (Join-Path $sb.Repo 'float.local.json'))['skills'].Keys) | Should -Not -Contain 'hand-made'
  }

  It 'updates one, and everything that can be updated' {
    $sb = New-PiecesSandbox 'update'
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 4 @('Enter', 'Down', 'Enter', 'Enter', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "mine@other 1\.0\.0 $([char] 0x2192) 2\.0\.0"
    Get-Content $sb.Log | Should -Contain 'plugin marketplace update other'
    Get-Content $sb.Log | Should -Not -Contain 'plugin update kit@market --scope user'
    $all = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 0 @('Enter', 'Enter', 'Escape')) })
    $all.Text | Should -Match "kit@market 1\.0\.0 $([char] 0x2192) 2\.0\.0"
    $all.Text | Should -Match 'mine@other is up to date \(2\.0\.0\)'
  }

  It 'keeps the choice when an uninstall fails, and says which update failed' {
    $sb = New-PiecesSandbox 'stuck'
    $settingsFile = Join-Path $sb.Repo 'manifest/settings.json'
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins'].Remove('kit@market')
    $settings['enabledPlugins']['stuck@market'] = $true
    Write-TestJson $settingsFile $settings
    Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') ([ordered]@{ version = 2; plugins = [ordered]@{
          'stuck@market' = @([ordered]@{ scope = 'user'; installPath = $sb.Root; version = '1.0.0' })
          'tool@broken-market' = @([ordered]@{ scope = 'user'; installPath = $sb.Root; version = '1.0.0' })
        } })
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 3 @('Enter', 'Down', 3, 'Enter', 'Enter', 'Escape')) })
    $run.Text | Should -Match 'plugin stuck@market is still here'
    $local = Join-Path $sb.Repo 'float.local.json'
    if (Test-Path -LiteralPath $local) { @((Read-TestJson $local)['plugins'].Keys) | Should -Not -Contain 'stuck@market' }
    $all = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 0 @('Enter', 'Enter', 'Escape')) })
    $all.Text | Should -Match 'stuck@market was not updated'
    $all.Text | Should -Match 'tool@broken-market was not updated: its marketplace broken-market could not be refreshed'
    $all.Text | Should -Match '2 could not be updated'
  }

  It 'pulls a marketplace float-ai cloned and patched, and keeps the patch' {
    $sb = New-PiecesSandbox 'clone'
    $origin = Join-Path $sb.Root 'origin'
    Write-TestJson (Join-Path $origin '.claude-plugin/marketplace.json') ([ordered]@{ name = 'theirs'; plugins = @('a') })
    Invoke-TestGit $origin @('init', '-q') | Out-Null
    Invoke-TestGit $origin @('add', '-A') | Out-Null
    Invoke-TestGit $origin @('commit', '-q', '-m', 'one') | Out-Null
    $clone = Join-Path $sb.Home 'local-marketplaces/cloned'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $clone) | Out-Null
    Invoke-TestGit $sb.Root @('clone', '-q', $origin, $clone) | Out-Null
    $file = Join-Path $clone '.claude-plugin/marketplace.json'
    Write-TestJson $file ([ordered]@{ name = 'ours'; plugins = @('a') })
    Write-TestJson (Join-Path $sb.Repo 'manifest/clones.json') ([ordered]@{ clones = @([ordered]@{ dir = 'cloned'; repo = $origin; marketplacePatch = [ordered]@{ name = 'ours' } }) })
    Write-TestJson (Join-Path $sb.Home 'plugins/known_marketplaces.json') ([ordered]@{ market = [ordered]@{ source = [ordered]@{ source = 'directory'; path = $clone } } })
    Write-TestJson (Join-Path $origin '.claude-plugin/marketplace.json') ([ordered]@{ name = 'theirs'; plugins = @('a', 'b') })
    Invoke-TestGit $origin @('commit', '-q', '-am', 'two') | Out-Null
    $keys = @{ FLOAT_KEYS = (Join-PageKeys 3 @('Enter', 'Down', 'Enter', 'Enter', 'Escape')) }
    $run = Invoke-Float $sb -Environment ($size + $keys)
    $run.Text | Should -Match "kit@market 1\.0\.0 $([char] 0x2192) 2\.0\.0"
    (Read-TestJson $file)['name'] | Should -Be 'ours'
    @((Read-TestJson $file)['plugins']) | Should -Be @('a', 'b')
    # An edit of the person's own there is never thrown away: the pull is refused instead.
    Write-TestJson $file ([ordered]@{ name = 'ours'; plugins = @('a', 'b', 'mine') })
    Write-TestJson (Join-Path $origin '.claude-plugin/marketplace.json') ([ordered]@{ name = 'theirs'; plugins = @('c') })
    Invoke-TestGit $origin @('commit', '-q', '-am', 'three') | Out-Null
    $kept = Invoke-Float $sb -Environment ($size + $keys)
    $kept.Text | Should -Match 'could not be refreshed'
    @((Read-TestJson $file)['plugins']) | Should -Be @('a', 'b', 'mine')
  }

  It 'changes nothing with -DryRun, neither the choices nor any folder' {
    $sb = New-PiecesSandbox 'dry'
    # A skill of the person's own that is a clone, with something new to pull.
    $origin = Join-Path $sb.Root 'skill-origin'
    New-Item -ItemType Directory -Force -Path $origin | Out-Null
    Set-Content -LiteralPath (Join-Path $origin 'SKILL.md') -Value "---`nname: cloned`n---"
    Invoke-TestGit $origin @('init', '-q') | Out-Null
    Invoke-TestGit $origin @('add', '-A') | Out-Null
    Invoke-TestGit $origin @('commit', '-q', '-m', 'one') | Out-Null
    $cloned = Join-Path $sb.Home 'skills/cloned'
    Invoke-TestGit $sb.Root @('clone', '-q', $origin, $cloned) | Out-Null
    Set-Content -LiteralPath (Join-Path $origin 'new.md') -Value 'new'
    Invoke-TestGit $origin @('add', '-A') | Out-Null
    Invoke-TestGit $origin @('commit', '-q', '-m', 'two') | Out-Null
    $all = Invoke-Float $sb @('-DryRun') -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 0 @('Enter', 'Enter', 'Escape')) })
    $all.ExitCode | Should -Be 0 -Because $all.Text
    $all.Text | Should -Not -Match 'is up to date'
    $all.Text | Should -Match 'Preview done: nothing was changed'
    Join-Path $cloned 'new.md' | Should -Not -Exist
    $run = Invoke-Float $sb @('-DryRun') -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 3 @('Enter', 'Down', 3, 'Enter', 'Enter', 'Escape')) })
    $run.Text | Should -Match 'would claude plugin uninstall kit@market'
    Join-Path $sb.Repo 'float.local.json' | Should -Not -Exist
    Get-Content $sb.Log -ErrorAction SilentlyContinue | Should -Not -Contain 'plugin uninstall kit@market --scope user --keep-data'
    # Without it, the same choice does pull.
    $real = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 0 @('Enter', 'Enter', 'Escape')) })
    $real.ExitCode | Should -Be 0 -Because $real.Text
    Join-Path $cloned 'new.md' | Should -Exist
  }

  It 'counts one that breaks and goes on with the rest' {
    $sb = New-PiecesSandbox 'breaks'
    # The cloned marketplace of kit lost its files; mine is updated after it.
    Write-TestJson (Join-Path $sb.Repo 'manifest/clones.json') ([ordered]@{ clones = @([ordered]@{ dir = 'gone'; repo = 'x'; marketplacePatch = [ordered]@{ name = 'ours' } }) })
    $known = Read-TestJson (Join-Path $sb.Home 'plugins/known_marketplaces.json')
    $known['market'] = [ordered]@{ source = [ordered]@{ source = 'directory'; path = (Join-Path $sb.Home 'local-marketplaces/gone') } }
    Write-TestJson (Join-Path $sb.Home 'plugins/known_marketplaces.json') $known
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 0 @('Enter', 'Enter', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'kit@market was not updated'
    $run.Text | Should -Match "mine@other 1\.0\.0 $([char] 0x2192) 2\.0\.0"
    $run.Text | Should -Match '1 could not be updated'
  }

  It 'reads the version of the scope it works on, stars what has an update, and does not offer one that would fail' {
    $sb = New-PiecesSandbox 'details'
    Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') ([ordered]@{ version = 2; plugins = [ordered]@{
          'kit@market' = @(
            [ordered]@{ scope = 'project'; projectPath = $sb.Root; installPath = $sb.Root; version = '0.1.0' }
            [ordered]@{ scope = 'user'; installPath = (Join-Path $sb.Root 'kit-files'); version = '1.0.0' }
          )
        } })
    # The catalog's skill is here but no longer selected; a server of the person's shares a tool's name.
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/demo') | Out-Null
    Set-Content -LiteralPath (Join-Path $sb.Home 'skills/demo/SKILL.md') -Value "---`nname: demo`n---"
    Write-TestJson (Join-Path $sb.Repo 'float.local.json') ([ordered]@{ skills = [ordered]@{ demo = $false } })
    Write-TestJson (Join-Path $sb.Home '.claude.json') ([ordered]@{ mcpServers = [ordered]@{ git = [ordered]@{ command = 'my-git-server' } } })
    Write-TestJson (Join-Path $sb.Repo 'float.cache.json') ([ordered]@{ checked = (Get-Date).ToUniversalTime().ToString('o'); scope = ''; floatAi = [ordered]@{ behind = 0 }; tools = @(); skills = @('own-one') })
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 7 @('Escape', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $right = (@($run.Text -split "`n" | ForEach-Object { ($_ -split [char] 0x2502)[1] }) -join ' ') -replace '\s+', ' '
    $right | Should -Match 'KIT Draws a thing .*Version: 1\.0\.0'
    $right | Should -Match 'DEMO .*It is not selected in float-ai'
    $right | Should -Match 'GIT Runs my-git-server\. It is yours.*It cannot be updated from here'
    $run.Text | Should -Match "own-one\s+$([char] 0x2605)"
  }

  It 'turns a mod and a skill off and on again, both still installed' {
    $sb = New-PiecesSandbox 'switch'
    $settingsFile = Join-Path $sb.Home 'settings.json'
    Write-TestJson $settingsFile ([ordered]@{ mine = 'kept'; skillOverrides = [ordered]@{ 'hand-made' = 'name-only' } })
    # kit: Leave it, Update, Turn off, Uninstall. own-one: Leave it, Turn off, Uninstall.
    $kit = @{ FLOAT_KEYS = (Join-PageKeys 3 @('Enter', 'Down', 2, 'Enter', 'Enter', 'Escape')) }
    $skill = @{ FLOAT_KEYS = (Join-PageKeys 5 @('Enter', 'Down', 'Enter', 'Enter', 'Escape')) }
    $run = Invoke-Float $sb -Environment ($size + $kit)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'kit@market is off'
    Get-Content $sb.Log | Should -Contain 'plugin disable kit@market --scope user'
    @((Read-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json'))['plugins'].Keys) | Should -Contain 'kit@market'
    $run = Invoke-Float $sb -Environment ($size + $skill)
    $run.Text | Should -Match 'own-one is off'
    $settings = Read-TestJson $settingsFile
    $settings['mine'] | Should -Be 'kept'
    $settings['skillOverrides']['own-one'] | Should -Be 'off'
    $settings['skillOverrides']['hand-made'] | Should -Be 'name-only'
    Join-Path $sb.Home 'skills/own-one/SKILL.md' | Should -Exist
    @(Get-ChildItem -Recurse -Force -File (Join-Path $sb.Home 'backups') -Filter 'settings*.json').Count | Should -BeGreaterThan 0
    # Every listing says so.
    (Invoke-Float $sb @('commands')).Text | Should -Match '/own-one .*\(off\)'
    (Invoke-Float $sb @('commands')).Text | Should -Not -Match '/hand-made .*\(off\)'
    $list = (Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 0 @('Escape', 'Escape')) })).Text
    $list | Should -Match 'kit\s+off'
    $list | Should -Match 'own-one\s+off'
    (Invoke-Float $sb -Environment ($size + $kit)).Text | Should -Match 'kit@market is on'
    (Invoke-Float $sb -Environment ($size + $skill)).Text | Should -Match 'own-one is on'
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins']['kit@market'] | Should -BeTrue
    @($settings['skillOverrides'].Keys) | Should -Be @('hand-made')
    # An install leaves off what was off.
    $settings['enabledPlugins']['kit@market'] = $false
    $settings['skillOverrides']['own-one'] = 'off'
    Write-TestJson $settingsFile $settings
    (Invoke-Float $sb @('install')).ExitCode | Should -Be 0
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins']['kit@market'] | Should -BeFalse
    $settings['skillOverrides']['own-one'] | Should -Be 'off'
  }

  It 'turns several at once, changing only the ones whose mark changed, and counts one that fails' {
    $sb = New-PiecesSandbox 'several'
    $settingsFile = Join-Path $sb.Home 'settings.json'
    $installed = Read-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json')
    $installed['plugins']['stuck@market'] = @([ordered]@{ scope = 'user'; installPath = $sb.Root; version = '1.0.0' })
    Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') $installed
    Write-TestJson $settingsFile ([ordered]@{ skillOverrides = [ordered]@{ 'hand-made' = 'off' } })
    # The marks: kit, mine, stuck, own-one, hand-made. No MCP server is among them.
    $keys = Join-PageKeys 1 @('Enter', 'Space', 'Down', 2, 'Space', 'Down', 2, 'Space', 'Enter', 'Enter', 'Escape')
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = $keys })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match '4 of 5 marked'
    $run.Text | Should -Match 'stuck@market could not be turned off'
    $run.Text | Should -Match '1 could not be changed'
    $settings = Read-TestJson $settingsFile
    @($settings['enabledPlugins'].Keys) | Should -Be @('kit@market')
    $settings['enabledPlugins']['kit@market'] | Should -BeFalse
    $settings.Contains('skillOverrides') | Should -BeFalse
    # Nothing marked differently: back to the list, without a run.
    $before = [IO.File]::ReadAllText($settingsFile)
    $same = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 1 @('Enter', 'Enter', 'Escape', 'Escape')) })
    $same.ExitCode | Should -Be 0 -Because $same.Text
    [IO.File]::ReadAllText($settingsFile) | Should -Be $before
  }

  It 'turns nothing off with -DryRun, and an uninstalled skill leaves no switch behind' {
    $sb = New-PiecesSandbox 'switch-dry'
    $settingsFile = Join-Path $sb.Home 'settings.json'
    Write-TestJson $settingsFile ([ordered]@{ skillOverrides = [ordered]@{ 'own-one' = 'off' } })
    $before = [IO.File]::ReadAllText($settingsFile)
    foreach ($keys in (Join-PageKeys 3 @('Enter', 'Down', 2, 'Enter', 'Enter', 'Escape')), (Join-PageKeys 5 @('Enter', 'Down', 'Enter', 'Enter', 'Escape'))) {
      $run = Invoke-Float $sb @('-DryRun') -Environment ($size + @{ FLOAT_KEYS = $keys })
      $run.ExitCode | Should -Be 0 -Because $run.Text
      $run.Text | Should -Match 'Preview done: nothing was changed'
    }
    [IO.File]::ReadAllText($settingsFile) | Should -Be $before
    Get-Content $sb.Log -ErrorAction SilentlyContinue | Should -Not -Contain 'plugin disable kit@market --scope user'
    (Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 5 @('Enter', 'Down', 2, 'Enter', 'Enter', 'Escape')) })).ExitCode | Should -Be 0
    Join-Path $sb.Home 'skills/own-one' | Should -Not -Exist
    (Read-TestJson $settingsFile).Contains('skillOverrides') | Should -BeFalse
  }

  It "keeps a project's switch in its own local settings, also for a skill turned off everywhere" {
    $sb = New-PiecesSandbox 'switch-project'
    $project = Join-Path $sb.Root 'app'
    New-Item -ItemType Directory -Force -Path (Join-Path $project '.claude/skills/loose') | Out-Null
    Set-Content -LiteralPath (Join-Path $project '.claude/skills/loose/SKILL.md') -Value "---`nname: loose`n---"
    $global = Join-Path $sb.Home 'settings.json'
    Write-TestJson $global ([ordered]@{ skillOverrides = [ordered]@{ loose = 'off' } })
    $local = Join-Path $project '.claude/settings.local.json'
    # The page: Turn on or off, Uninstall several, then loose. loose: Leave it, Turn on, Uninstall.
    $keys = @{ FLOAT_KEYS = (Join-PageKeys 2 @('Enter', 'Down', 'Enter', 'Enter', 'Escape')) }
    $run = Invoke-Float $sb @('-Project', $project) -Environment ($size + $keys)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    (Read-TestJson $local)['skillOverrides']['loose'] | Should -Be 'on'
    (Invoke-Float $sb @('-Project', $project) -Environment ($size + $keys)).ExitCode | Should -Be 0
    (Read-TestJson $local)['skillOverrides']['loose'] | Should -Be 'off'
    (Read-TestJson $global)['skillOverrides']['loose'] | Should -Be 'off'
  }

  It "lists the agents with what uses each, and uninstalls a skill's agents with it" {
    $sb = New-AgentsSandbox 'agents'
    # The page: Update everything, Turn on or off, Uninstall several, kit, mine, judgment-day, own-one, hand-made, local, remote, then the agents.
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 15 @('Escape', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $right = (@($run.Text -split "`n" | ForEach-Object { ($_ -split [char] 0x2502)[1] }) -join ' ') -replace '\s+', ' '
    $right | Should -Match "VERIFIER .*It came with float-ai\..*Gentle AI's rules, which float-ai installs, use it"
    $right | Should -Match 'REVIEW JUDGE A .*The skill judgment-day uses it: uninstall that skill and it goes too\.'
    $right | Should -Match "RISK REVIEWER .*Gentle AI's automatic review uses it"
    $right | Should -Match 'TEAM/MINE-TOO Mine too It is yours'
    # One something uses offers nothing but leaving it.
    $kept = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 10 @('Enter', 'Down', 'Enter', 'Escape', 'Escape')) })
    $kept.ExitCode | Should -Be 0 -Because $kept.Text
    $kept.Text | Should -Not -Match 'Its file moves to the backups'
    Join-Path $sb.Home 'agents/gentle-ai-verify.md' | Should -Exist
    # judgment-day: Leave it, Turn off, Uninstall.
    $keys = @{ FLOAT_KEYS = (Join-PageKeys 5 @('Enter', 'Down', 2, 'Enter', 'Enter', 'Escape')) }
    $dry = Invoke-Float $sb @('-DryRun') -Environment ($size + $keys)
    $dry.Text | Should -Match 'would move agent jd-judge-a to the backups'
    Join-Path $sb.Home 'agents/jd-judge-a.md' | Should -Exist
    $gone = Invoke-Float $sb -Environment ($size + $keys)
    $gone.ExitCode | Should -Be 0 -Because $gone.Text
    $gone.Text | Should -Match 'The agents only it uses go too: Review judge A, Review judge B, Fixer\.'
    Join-Path $sb.Home 'skills/judgment-day' | Should -Not -Exist
    @(Get-ChildItem -Recurse -File -Name (Join-Path $sb.Home 'agents') | ForEach-Object { $_.Replace('\', '/') } | Sort-Object) | Should -Be @('gentle-ai-verify.md', 'review-risk.md', 'team/mine-too.md')
    @(Get-ChildItem -Recurse -Force -File (Join-Path $sb.Home 'backups') -Filter 'jd-*.md').Count | Should -Be 3
    (Read-TestJson (Join-Path $sb.Repo 'float.local.json'))['skills']['judgment-day'] | Should -BeFalse
    # Neither install nor the models page brings them back; the others come as before.
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    Join-Path $sb.Home 'agents/jd-judge-a.md' | Should -Not -Exist
    Join-Path $sb.Home 'agents/gentle-ai-worker.md' | Should -Exist
    (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Not -Match 'jd-'
    $models = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-Keys @('Down', 1, 'Enter', 'Escape', 'Escape')) })
    $models.Text | Should -Match 'Risk reviewer'
    $models.Text | Should -Not -Match 'Review judge|Fixer'
  }

  It "uninstalls an agent of the person's, and one whose skill is gone" {
    $sb = New-AgentsSandbox 'agents-own'
    Remove-Item -Recurse -LiteralPath (Join-Path $sb.Home 'skills/judgment-day')
    Write-TestJson (Join-Path $sb.Repo 'float.local.json') ([ordered]@{ skills = [ordered]@{ 'judgment-day' = $false } })
    # own-one, hand-made, local, remote, then the agents: verify, jd-judge-a, jd-judge-b, jd-fix-agent, review-risk, team/mine-too.
    foreach ($at in 10, 13) { (Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys $at @('Enter', 'Down', 'Enter', 'Enter', 'Escape')) })).ExitCode | Should -Be 0 }
    @(Get-ChildItem -Recurse -File -Name (Join-Path $sb.Home 'agents') | ForEach-Object { $_.Replace('\', '/') } | Sort-Object) | Should -Be @('gentle-ai-verify.md', 'jd-fix-agent.md', 'jd-judge-b.md', 'review-risk.md')
    @(Get-ChildItem -Recurse -Force -File (Join-Path $sb.Home 'backups') -Filter '*.md' | ForEach-Object Name | Sort-Object) | Should -Be @('jd-judge-a.md', 'mine-too.md')
    (Read-TestJson (Join-Path $sb.Repo 'float.local.json')).Contains('agents') | Should -BeFalse
  }

  It 'uninstalls several at once after a last question, and counts one that fails' {
    $sb = New-AgentsSandbox 'agents-several'
    $installed = Read-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json')
    $installed['plugins']['stuck@market'] = @([ordered]@{ scope = 'user'; installPath = $sb.Root; version = '1.0.0' })
    Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') $installed
    # The marks: kit, mine, stuck, judgment-day, own-one, hand-made, local, remote, team/mine-too. No agent something uses is among them.
    $marks = @('Enter', 'Space', 'Down', 2, 'Space', 'Down', 1, 'Space', 'Down', 2, 'Space', 'Down', 1, 'Space', 'Down', 2, 'Space', 'Enter')
    # Going back from the question, or out of the list, changes nothing.
    $back = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 2 ($marks + @('Enter', 'Escape', 'Escape', 'Escape'))) })
    $back.ExitCode | Should -Be 0 -Because $back.Text
    $back.Text | Should -Match '0 of 9 marked'
    $back.Text | Should -Match '6 of 9 marked'
    $back.Text | Should -Match '6 to uninstall: kit, stuck, judgment-day, hand-made, local, team/mine-too'
    $back.Text | Should -Match 'The agents only those use go too: Review judge A, Review judge B, Fixer\.'
    Join-Path $sb.Home 'skills/hand-made' | Should -Exist
    Join-Path $sb.Repo 'float.local.json' | Should -Not -Exist
    $dry = Invoke-Float $sb @('-DryRun') -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 2 ($marks + @('Down', 'Enter', 'Enter', 'Escape'))) })
    $dry.Text | Should -Match 'Preview done: nothing was changed'
    Join-Path $sb.Home 'skills/hand-made' | Should -Exist
    $run = Invoke-Float $sb -Environment ($size + @{ FLOAT_KEYS = (Join-PageKeys 2 ($marks + @('Down', 'Enter', 'Enter', 'Escape'))) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'plugin stuck@market is still here'
    $run.Text | Should -Match '1 could not be removed'
    @((Read-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json'))['plugins'].Keys | Sort-Object) | Should -Be @('mine@other', 'stuck@market')
    @(Get-ChildItem -Name (Join-Path $sb.Home 'skills') | Sort-Object) | Should -Be @('own-one')
    @(Get-ChildItem -Recurse -File -Name (Join-Path $sb.Home 'agents') | Sort-Object) | Should -Be @('gentle-ai-verify.md', 'review-risk.md')
    Get-Content $sb.Log | Should -Contain 'mcp remove local --scope user'
    Get-Content $sb.Log | Should -Not -Contain 'mcp remove remote --scope user'
    $local = Read-TestJson (Join-Path $sb.Repo 'float.local.json')
    $local['plugins']['kit@market'] | Should -BeFalse
    $local['skills']['judgment-day'] | Should -BeFalse
    @($local['skills'].Keys) | Should -Not -Contain 'hand-made'
    @($local['plugins'].Keys) | Should -Not -Contain 'stuck@market'
  }
}

Describe 'replace: float-ai in place of what was here' {
  BeforeAll {
    # A machine Gentle AI's own installer set up, with things of the person's beside it.
    function New-GentleMachine([string] $Name) {
      $sb = New-FloatSandbox (Join-Path $TestDrive "replace-$Name")
      $ai = Join-Path $sb.Root 'gentle/gentle-ai.ps1'
      New-GentleAiInstaller $ai
      $homeWas = $env:HOME
      try { $env:HOME = Split-Path -Parent $sb.Home; & (Get-Process -Id $PID).Path -NoProfile -File $ai install --agent claude-code --persona gentleman | Out-Null }
      finally { $env:HOME = $homeWas }
      Add-Content -LiteralPath (Join-Path $sb.Home 'CLAUDE.md') -Value "`n## Mine`n`nAlways write tests."
      foreach ($skill in 'sdd-apply', 'hand-made') { Set-TestText (Join-Path $sb.Home "skills/$skill/SKILL.md") "---`nname: $skill`n---" }
      Set-TestText (Join-Path $sb.Home 'agents/mine.md') 'My agent.'
      $file = Join-Path $sb.Home 'settings.json'
      $settings = Read-TestJson $file
      $settings['permissions'] = [ordered]@{ defaultMode = 'plan'; deny = @('Read(mine)') }
      $settings['hooks']['Stop'] = @($settings['hooks']['Stop']) + [ordered]@{ matcher = ''; hooks = @([ordered]@{ type = 'command'; command = '"C:/tools/gentle-ai.exe" my-own-check' }) }
      Write-TestJson $file $settings
      Write-TestJson (Join-Path $sb.Home '.claude.json') ([ordered]@{ mcpServers = [ordered]@{ local = [ordered]@{ command = 'runner' } } })
      return [pscustomobject]@{ Sb = $sb; With = @{ FLOAT_GENTLE_AI = $ai }; Settings = $file; Rules = Join-Path $sb.Home 'CLAUDE.md' }
    }
    function Set-TestText([string] $Path, [string] $Text) { New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null; Set-Content -LiteralPath $Path -Value $Text }
    function Get-AllCommands([string] $Path) { $hooks = (Read-TestJson $Path)['hooks']; return @(foreach ($event in $hooks.Keys) { $hooks[$event] | ForEach-Object { $_['hooks'] } | ForEach-Object { $_['command'] } }) }
    function Get-RulesCount([string] $Path) { return [regex]::Matches((Get-Content -Raw -LiteralPath $Path), '<!-- gentle-ai:orchestrator -->').Count }
  }

  It "takes out only what Gentle AI's installer left, and install pointed at the doubled rules" {
    $m = New-GentleMachine 'gentle'
    $run = Invoke-Float $m.Sb @('install', '-SkipPlugins') -Environment $m.With
    $run.Text | Should -Match "CLAUDE\.md also has the rules Gentle AI's own installer wrote"
    Get-RulesCount $m.Rules | Should -Be 2
    $list = (Invoke-Float $m.Sb @('replace') -Environment $m.With).Text
    foreach ($name in 'rules:gentle-ai', 'hooks:gentle-ai', 'skill:go-testing', 'skill:sdd-apply') { $list | Should -Match "Gentle AI $name " }
    foreach ($name in 'mcp:local', 'skill:hand-made', 'file:agents/mine\.md', 'hooks:yours', 'settings:yours', 'rules:yours') { $list | Should -Match "yours +$name " }
    $run = Invoke-Float $m.Sb @('replace', 'gentle', '-SkipPlugins') -Environment $m.With
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "'gentle-ai install' and 'gentle-ai sync' for Claude Code would bring its own files back"
    $run.Text | Should -Not -Match 'also has the rules'
    Get-RulesCount $m.Rules | Should -Be 1
    Get-Content -Raw -LiteralPath $m.Rules | Should -Match "(?s)<!-- float:end -->\s+## Mine\s+Always write tests\.\s*$"
    $commands = Get-AllCommands $m.Settings
    $commands | Should -Contain '"C:/tools/gentle-ai.exe" my-own-check'
    @($commands | Where-Object { $_ -match 'telemetry|^gentle-ai' }) | Should -HaveCount 0
    @($commands | Where-Object { $_ -match 'float-ai[\\/]bin[\\/]gentle-ai\.ps1" review stop-hook' }) | Should -HaveCount 2
    (Read-TestJson $m.Settings)['permissions']['deny'] | Should -Contain 'Read(mine)'
    foreach ($gone in 'skills/go-testing', 'skills/sdd-apply') { Join-Path $m.Sb.Home $gone | Should -Not -Exist }
    foreach ($kept in 'skills/hand-made/SKILL.md', 'agents/mine.md') { Join-Path $m.Sb.Home $kept | Should -Exist }
    @(Get-ChildItem -LiteralPath (Join-Path $m.Sb.Home 'backups') -Recurse -Force -Filter 'SKILL.md' | Where-Object { $_.Directory.Name -eq 'sdd-apply' }) | Should -HaveCount 1
    (Invoke-Float $m.Sb @('replace') -Environment $m.With).Text | Should -Not -Match 'Gentle AI [a-z]+:'
    (Invoke-Float $m.Sb @('doctor', '-Offline') -Environment $m.With).Text | Should -Not -Match 'also has the rules'
  }

  It 'leaves only float-ai with all, on a machine it was never installed on, and keeps every piece in the backups' {
    $m = New-GentleMachine 'all'
    $run = Invoke-Float $m.Sb @('replace', 'all', '-SkipPlugins') -Environment $m.With
    $run.ExitCode | Should -Be 0 -Because $run.Text
    (Invoke-Float $m.Sb @('replace') -Environment $m.With).Text | Should -Match 'everything here comes from float-ai'
    Get-RulesCount $m.Rules | Should -Be 1
    Get-Content -Raw -LiteralPath $m.Rules | Should -Not -Match 'Always write tests'
    $settings = Read-TestJson $m.Settings
    @($settings['permissions']['deny']) | Should -Not -Contain 'Read(mine)'
    $settings['permissions'].Contains('defaultMode') | Should -BeFalse
    Get-AllCommands $m.Settings | Should -Not -Contain '"C:/tools/gentle-ai.exe" my-own-check'
    @((Read-TestJson (Join-Path $m.Sb.Home '.claude.json'))['mcpServers'].Keys) | Should -Not -Contain 'local'
    $saved = @(Get-ChildItem -LiteralPath (Join-Path $m.Sb.Home 'backups') -Recurse -File -Force)
    @($saved | Where-Object { $_.Name -like 'CLAUDE*' -and (Get-Content -Raw -LiteralPath $_.FullName) -match 'Always write tests' }).Count | Should -BeGreaterThan 0
    @($saved | Where-Object { $_.Name -like 'settings*' -and (Get-Content -Raw -LiteralPath $_.FullName) -match 'Read\(mine\)' }).Count | Should -BeGreaterThan 0
    foreach ($name in 'mine.md', '.claude.json') { @($saved | Where-Object Name -eq $name).Count | Should -BeGreaterThan 0 -Because $name }
    @($saved | Where-Object { $_.Directory.Name -eq 'hand-made' }).Count | Should -Be 1
  }

  It 'changes nothing in a preview, with a name that is not in the list, or for a project' {
    $m = New-GentleMachine 'nothing'
    $state = { (Get-ChildItem -LiteralPath $m.Sb.Home -Recurse -File -Force | Sort-Object FullName | ForEach-Object { "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName).Hash)" }) -join "`n" }
    $before = & $state
    $run = Invoke-Float $m.Sb @('replace', 'all', '-SkipPlugins', '-DryRun') -Environment $m.With
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'would take out rules:gentle-ai'
    $run.Text | Should -Not -Match 'also has the rules'
    $run = Invoke-Float $m.Sb @('replace', 'gentle', 'skill:nope') -Environment $m.With
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'skill:nope is not in the list'
    (Invoke-Float $m.Sb @('replace', 'all', '-Project', $m.Sb.Work) -Environment $m.With).ExitCode | Should -Be 2
    & $state | Should -Be $before
  }

  It "keeps hooks, skills, agents and plugins of yours that only look like Gentle AI's" {
    $m = New-GentleMachine 'lookalike'
    $own = 'gentle-ai review assess --cwd . --json > review.log', 'gentle-ai review mode status', 'pwsh notify.ps1 "gentle-ai review done"', 'gentle-ai telemetry disable'
    $settings = Read-TestJson $m.Settings
    $settings['hooks']['Stop'] = @($settings['hooks']['Stop']) + [ordered]@{ matcher = ''; hooks = @($own | ForEach-Object { [ordered]@{ type = 'command'; command = $_ } }) }
    # The wrapper the real installer writes on Windows.
    $settings['hooks']['SessionStart'] = @($settings['hooks']['SessionStart']) + [ordered]@{ hooks = @([ordered]@{ type = 'command'; command = "powershell -NoProfile -Command 'gentle-ai skill-registry refresh --quiet; exit 0'" }) }
    Write-TestJson $m.Settings $settings
    Set-TestText (Join-Path $m.Sb.Home 'skills/sdd-notes/SKILL.md') 'Mine.'
    Set-TestText (Join-Path $m.Sb.Home 'agents/sdd-mine.md') 'Mine.'
    Set-TestText (Join-Path $m.Sb.Home 'agents/sdd-verify.md') "Gentle AI's."
    $plugins = Join-Path $m.Sb.Home 'plugins/installed_plugins.json'
    Write-TestJson $plugins ([ordered]@{ version = 2; plugins = [ordered]@{ 'engram@engram' = @([ordered]@{ scope = 'user'; installPath = 'x' }) } })
    $run = Invoke-Float $m.Sb @('replace', 'gentle', '-SkipPlugins') -Environment $m.With
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $commands = Get-AllCommands $m.Settings
    foreach ($command in $own) { $commands | Should -Contain $command }
    @($commands | Where-Object { $_ -match 'telemetry runtime|^powershell' }) | Should -HaveCount 0
    foreach ($kept in 'skills/sdd-notes/SKILL.md', 'agents/sdd-mine.md') { Join-Path $m.Sb.Home $kept | Should -Exist }
    Join-Path $m.Sb.Home 'agents/sdd-verify.md' | Should -Not -Exist
    @((Read-TestJson $plugins)['plugins'].Keys) | Should -Contain 'engram@engram'
  }

  It "says float-ai's marks are broken instead of that nothing is left, and changes nothing" {
    $m = New-GentleMachine 'broken'
    Set-Content -LiteralPath $m.Rules -Value "Mine`n<!-- float:start -->`nX`n<!-- gentle-ai:persona -->`nG`n<!-- /gentle-ai:persona -->"
    $before = (Get-FileHash -LiteralPath $m.Rules).Hash
    $settings = (Get-FileHash -LiteralPath $m.Settings).Hash
    (Invoke-Float $m.Sb @('replace') -Environment $m.With).Text | Should -Match 'section marks are broken'
    $run = Invoke-Float $m.Sb @('replace', 'gentle', '-SkipPlugins') -Environment $m.With
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'section marks are broken'
    (Get-FileHash -LiteralPath $m.Rules).Hash | Should -Be $before
    (Get-FileHash -LiteralPath $m.Settings).Hash | Should -Be $settings
  }

  It "leaves Gentle AI's rules and hooks in place when its installer cannot give float-ai's own" {
    $m = New-GentleMachine 'no-installer'
    $bad = Join-Path $m.Sb.Root 'gentle/failing.ps1'
    Set-TestText $bad "'it broke'; exit 3"
    $with = @{ FLOAT_GENTLE_AI = $bad }
    $before = (Get-FileHash -LiteralPath $m.Rules).Hash + (Get-FileHash -LiteralPath $m.Settings).Hash
    $run = Invoke-Float $m.Sb @('replace', 'gentle', '-SkipPlugins') -Environment $with
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'nothing to put in their place'
    (Get-FileHash -LiteralPath $m.Rules).Hash + (Get-FileHash -LiteralPath $m.Settings).Hash | Should -Be $before
    Join-Path $m.Sb.Home 'skills/sdd-apply' | Should -Exist
    # What does not depend on it still goes.
    $run = Invoke-Float $m.Sb @('replace', 'skill:hand-made', '-SkipPlugins') -Environment $with
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $m.Sb.Home 'skills/hand-made' | Should -Not -Exist
  }

  It 'keeps your text next to a section of Gentle AI that lost its closing mark, and its indentation' {
    $m = New-GentleMachine 'unclosed'
    Set-Content -LiteralPath $m.Rules -Value "<!-- gentle-ai:persona -->`nlost`n`nKeep me.`n`n<!-- gentle-ai:persona -->`nG`n<!-- /gentle-ai:persona -->`n`n    indented code"
    (Invoke-Float $m.Sb @('replace', 'gentle', '-SkipPlugins') -Environment $m.With).ExitCode | Should -Be 0
    $rules = Get-Content -Raw -LiteralPath $m.Rules
    $rules | Should -Match 'Keep me\.'
    $rules | Should -Match '(?m)^    indented code'
  }

  It 'takes your rules folder and status line with all, and leaves your model and environment variables' {
    $m = New-GentleMachine 'preferences'
    Set-TestText (Join-Path $m.Sb.Home 'rules/house.md') 'My rule.'
    $settings = Read-TestJson $m.Settings
    $settings['statusLine'] = [ordered]@{ type = 'command'; command = 'mine' }
    $settings['model'] = 'opus'
    $settings['env'] = [ordered]@{ HTTPS_PROXY = 'http://proxy' }
    Write-TestJson $m.Settings $settings
    $list = (Invoke-Float $m.Sb @('replace') -Environment $m.With).Text
    $list | Should -Match 'file:rules/house\.md'
    $run = Invoke-Float $m.Sb @('replace', 'all', '-SkipPlugins') -Environment $m.With
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $m.Sb.Home 'rules/house.md' | Should -Not -Exist
    $settings = Read-TestJson $m.Settings
    $settings.Contains('statusLine') | Should -BeFalse
    $settings['model'] | Should -Be 'opus'
    $settings['env']['HTTPS_PROXY'] | Should -Be 'http://proxy'
    (Invoke-Float $m.Sb @('replace') -Environment $m.With).Text | Should -Match 'everything here comes from float-ai.*model and environment variables'
  }

  It 'marks what Gentle AI left on the menu page, and takes out what is marked' {
    $m = New-GentleMachine 'menu'
    $size = @{ FLOAT_LINES = '50'; FLOAT_COLUMNS = '110' } + $m.With
    # The preview changes nothing.
    $run = Invoke-Float $m.Sb @('-SkipPlugins') -Environment ($size + @{ FLOAT_LANG = 'es'; FLOAT_KEYS = (Join-Keys @('Down', 11, 'Enter', 'Enter', 'Down', 'Enter', 'Enter', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'De Gentle AI'
    $run.Text | Should -Match 'Reemplazar ahora'
    Get-RulesCount $m.Rules | Should -Be 1
    Join-Path $m.Sb.Home 'skills/sdd-apply' | Should -Exist
    $run = Invoke-Float $m.Sb @('-SkipPlugins') -Environment ($size + @{ FLOAT_KEYS = (Join-Keys @('Down', 11, 'Enter', 'Enter', 'Down', 2, 'Enter', 'Enter', 'Escape')) })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $m.Sb.Home 'skills/sdd-apply' | Should -Not -Exist
    Join-Path $m.Sb.Home 'skills/hand-made' | Should -Exist
    Get-Content -Raw -LiteralPath $m.Rules | Should -Match '(?s)<!-- float:end -->\s+## Mine'
  }
}

Describe 'extras in a project' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'extras-project')
    $project = Join-Path $TestDrive 'extras-project/app'
    New-Item -ItemType Directory -Force -Path (Join-Path $project '.claude/skills/loose') | Out-Null
    Invoke-TestGit $project @('init', '-q') | Out-Null
    Set-Content -LiteralPath (Join-Path $project '.claude/skills/loose/SKILL.md') -Value "---`nname: loose`n---"
    Write-TestJson (Join-Path $project '.claude/settings.local.json') ([ordered]@{ enabledPlugins = [ordered]@{ 'loc@m' = $true } })
    Write-TestJson (Join-Path $project '.mcp.json') ([ordered]@{ mcpServers = [ordered]@{ 'proj-extra' = [ordered]@{ type = 'http'; url = 'https://example.com' } } })
    Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') ([ordered]@{
        version = 2
        plugins = [ordered]@{
          'loc@m' = @([ordered]@{ scope = 'local'; projectPath = $project })
          'elsewhere@m' = @([ordered]@{ scope = 'local'; projectPath = (Join-Path $TestDrive 'other') })
          'mine@m' = @([ordered]@{ scope = 'user' })
        }
      })
    # A skill of the global setup with the same name, which must stay.
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/loose') | Out-Null
    Set-Content -LiteralPath (Join-Path $sb.Home 'skills/loose/SKILL.md') -Value 'global'
  }

  It 'lists only what belongs to the project' {
    $run = Invoke-Float $sb @('extras', '-Project', $project)
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match 'plugin\s+loc@m'
    $run.Text | Should -Match 'mcp\s+proj-extra'
    $run.Text | Should -Match 'skill\s+loose'
    $run.Text | Should -Not -Match 'elsewhere@m'
    $run.Text | Should -Not -Match 'mine@m'
  }

  It 'removes them in the project scope and backs up every file it changes' {
    $run = Invoke-Float $sb @('extras', 'loc@m', 'proj-extra', 'loose', '-Project', $project)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Get-Content $sb.Log | Should -Contain 'plugin uninstall loc@m --scope local --keep-data'
    (Read-TestJson (Join-Path $project '.mcp.json'))['mcpServers'].Keys | Should -Not -Contain 'proj-extra'
    Join-Path $project '.claude/skills/loose' | Should -Not -Exist
    Join-Path $sb.Home 'skills/loose/SKILL.md' | Should -Exist
    $backups = @(Get-ChildItem -Recurse -Force -File (Join-Path $sb.Home 'backups') | ForEach-Object { $_.FullName.Replace('\', '/') })
    foreach ($file in 'app/.claude/settings.local.json', 'plugins/installed_plugins.json', 'app/.mcp.json', 'app/.claude/skills/loose/SKILL.md') {
      @($backups | Where-Object { $_.EndsWith($file) }).Count | Should -BeGreaterThan 0 -Because "$file must be backed up"
    }
  }

  It 'removes only the server typed exactly when two differ only in case' {
    $mcp = Join-Path $project '.mcp.json'
    # As text: a PowerShell hashtable literal cannot hold two keys that differ only in case.
    Set-Content -LiteralPath $mcp -Value '{"mcpServers":{"Gamma":{"type":"http","url":"https://example.com/G"},"gamma":{"type":"http","url":"https://example.com/g"}}}'
    $run = Invoke-Float $sb @('extras', 'gamma', '-Project', $project)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    @((Read-TestJson $mcp)['mcpServers'].Keys) | Should -Be @('Gamma')
  }
}

Describe 'what the repository dropped' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'dropped')
    $settingsFile = Join-Path $sb.Repo 'manifest/settings.json'
    $mcpFile = Join-Path $sb.Repo 'manifest/mcp.json'
    $claudeJson = Join-Path $sb.Home '.claude.json'
    $installedFile = Join-Path $sb.Home 'plugins/installed_plugins.json'
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins'] = [ordered]@{ 'keep@m' = $true; 'gone@m' = $true }
    $settings['extraKnownMarketplaces'] = [ordered]@{ m = [ordered]@{ source = [ordered]@{ source = 'github'; repo = 'someone/m' } } }
    Write-TestJson $settingsFile $settings
    # A plugin the user installed alone: float-ai never recorded it.
    Write-TestJson $installedFile ([ordered]@{ version = 2; plugins = [ordered]@{ 'mine@x' = @([ordered]@{ scope = 'user'; installPath = 'x' }) } })
    $first = Invoke-Float $sb @('install')
  }

  It 'records the plugins and MCP servers it installs' {
    $first.ExitCode | Should -Be 0 -Because $first.Text
    $installed = (Read-TestJson (Join-Path $sb.Repo 'float.local.json'))['installed']
    @($installed['plugins']) | Should -Be @('gone@m', 'keep@m')
    @($installed['mcp']) | Should -Contain 'codegraph'
    @($installed['mcp']) | Should -Contain 'engram'
  }

  It 'never records a plugin it did not install, once it keeps a record' {
    # mine@x was installed by hand; the repository now lists it, so install has nothing to do.
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins']['mine@x'] = $true
    Write-TestJson $settingsFile $settings
    (Invoke-Float $sb @('install')).ExitCode | Should -Be 0
    Get-Content $sb.Log | Should -Not -Contain 'plugin install mine@x'
    (Read-TestJson (Join-Path $sb.Repo 'float.local.json'))['installed']['plugins'] | Should -Not -Contain 'mine@x'
    # Dropped again, it is not float-ai's to point out.
    $settings['enabledPlugins'].Remove('mine@x')
    Write-TestJson $settingsFile $settings
    (Invoke-Float $sb @('install')).Text | Should -Not -Match 'plugin mine@x'
  }

  It 'survives a hand-broken record' {
    $local = Join-Path $sb.Repo 'float.local.json'
    $saved = Get-Content -Raw -LiteralPath $local
    foreach ($broken in @('"x"', '{"plugins":5,"mcp":"engram"}', '{"plugins":[{"a":1},"gone@m"]}')) {
      $json = Read-TestJson $local
      $json['installed'] = $broken | ConvertFrom-Json -AsHashtable
      Write-TestJson $local $json
      (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0 -Because $broken
    }
    Set-Content -LiteralPath $local -Value $saved -NoNewline
  }

  It 'points out what the repository dropped, and removes nothing without -Prune' {
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins'].Remove('gone@m')
    Write-TestJson $settingsFile $settings
    $mcp = Read-TestJson $mcpFile
    $mcp['mcpServers'].Remove('codegraph')
    Write-TestJson $mcpFile $mcp
    $run = Invoke-Float $sb @('install')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'no longer in the repository: plugin gone@m \(use -Prune to remove it\)'
    $run.Text | Should -Match 'no longer in the repository: mcp codegraph \(use -Prune to remove it\)'
    $run.Text | Should -Not -Match 'mine@x'
    (Read-TestJson $installedFile)['plugins'].Keys | Should -Contain 'gone@m'
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Contain 'codegraph'
  }

  It 'counts them as differences in doctor' {
    $doctor = Invoke-Float $sb @('doctor', '-Offline')
    $doctor.ExitCode | Should -Be 1
    $doctor.Text | Should -Match 'no longer in the repository: plugin gone@m'
    $doctor.Text | Should -Match 'no longer in the repository: mcp codegraph'
    $doctor.Text | Should -Match 'float-ai extras plugin:mine@x'
  }

  It 'removes nothing with -Prune -DryRun' {
    (Invoke-Float $sb @('install', '-Prune', '-DryRun')).ExitCode | Should -Be 0
    (Read-TestJson $installedFile)['plugins'].Keys | Should -Contain 'gone@m'
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Contain 'codegraph'
  }

  It 'removes them with -Prune, after a backup, and leaves the rest' {
    $run = Invoke-Float $sb @('install', '-Prune')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Get-Content $sb.Log | Should -Contain 'plugin uninstall gone@m --scope user --keep-data'
    $plugins = (Read-TestJson $installedFile)['plugins'].Keys
    $plugins | Should -Not -Contain 'gone@m'
    $plugins | Should -Contain 'keep@m'
    $plugins | Should -Contain 'mine@x'
    (Read-TestJson $claudeJson)['mcpServers'].Keys | Should -Not -Contain 'codegraph'
    $copies = @(Get-ChildItem -Recurse -Force -File (Join-Path $sb.Home 'backups') | Where-Object { $_.Name -match '^\.claude(-\d+)?\.json$' })
    @($copies | Where-Object { (Read-TestJson $_.FullName)['mcpServers'].Contains('codegraph') }).Count | Should -BeGreaterThan 0
    $installed = (Read-TestJson (Join-Path $sb.Repo 'float.local.json'))['installed']
    @($installed['plugins']) | Should -Be @('keep@m')
    @($installed['mcp']) | Should -Not -Contain 'codegraph'
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }

}

Describe 'skills made by hand and skills the repository dropped' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'own-skills')
    $local = Join-Path $sb.Repo 'float.local.json'
    function Add-File([string] $Relative, [string] $Text = 'mine') {
      $path = Join-Path $sb.Home $Relative
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path) | Out-Null
      Set-Content -LiteralPath $path -Value $Text
    }
    # A skill made by hand, and a folder under skills/ that is not a skill, both there before float-ai's first install.
    Add-File 'skills/mine/SKILL.md' "---`nname: mine`ndescription: Mine`n---"
    Add-File 'skills/notes/todo.md'
    $first = Invoke-Float $sb @('install')
  }

  It 'records the repository and catalog skills it installs, and never one made by hand' {
    $first.ExitCode | Should -Be 0 -Because $first.Text
    $skills = @((Read-TestJson $local)['installed']['skills'])
    foreach ($name in 'own-one', 'own-two', 'demo') { $skills | Should -Contain $name }
    $skills | Should -Not -Contain 'mine'
    $skills | Should -Not -Contain 'notes'
    $skills | Should -Not -Contain '_shared'
  }

  It 'leaves folders it does not manage out of install and doctor, even with -Prune' {
    $first.Text | Should -Not -Match 'only on this machine: skills/(mine|notes)/'
    $doctor = Invoke-Float $sb @('doctor', '-Offline')
    $doctor.Text | Should -Not -Match 'only on this machine: skills/(mine|notes)/'
    $doctor.Text | Should -Match 'skill\s+mine'
    $run = Invoke-Float $sb @('install', '-Prune')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $sb.Home 'skills/mine/SKILL.md' | Should -Exist
    Join-Path $sb.Home 'skills/notes/todo.md' | Should -Exist
    @((Read-TestJson $local)['installed']['skills']) | Should -Not -Contain 'mine'
  }

  It 'still points out and prunes a stray file among the files it manages' {
    Add-File 'agents/stray.md'
    Add-File 'skills/own-one/stray.md'
    $run = Invoke-Float $sb @('install')
    $run.Text | Should -Match 'only on this machine: agents/stray.md \(use -Prune to delete it\)'
    $run.Text | Should -Match 'only on this machine: skills/own-one/stray.md \(use -Prune to delete it\)'
    (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Match 'only on this machine: skills/own-one/stray.md'
    (Invoke-Float $sb @('install', '-Prune')).ExitCode | Should -Be 0
    Join-Path $sb.Home 'agents/stray.md' | Should -Not -Exist
    Join-Path $sb.Home 'skills/own-one/stray.md' | Should -Not -Exist
  }

  It 'records a skill the repository adds once a record exists' {
    $dir = Join-Path $sb.Repo 'claude/skills/added'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Set-Content -LiteralPath (Join-Path $dir 'SKILL.md') -Value "---`nname: added`ndescription: Added`n---"
    (Invoke-Float $sb @('install')).ExitCode | Should -Be 0
    @((Read-TestJson $local)['installed']['skills']) | Should -Contain 'added'
  }

  It 'points out the repository and catalog skills it installed that the repository dropped' {
    Remove-Item -Recurse -Force -LiteralPath (Join-Path $sb.Repo 'claude/skills/own-two')
    Write-TestJson (Join-Path $sb.Repo 'manifest/skills.json') ([ordered]@{ skills = @() })
    $run = Invoke-Float $sb @('install')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'no longer in the repository: skill own-two \(use -Prune to remove it\)'
    $run.Text | Should -Match 'no longer in the repository: skill demo \(use -Prune to remove it\)'
    $run.Text | Should -Not -Match 'only on this machine: skills/own-two/'
    $run.Text | Should -Not -Match 'no longer in the repository: skill mine'
    Join-Path $sb.Home 'skills/own-two/SKILL.md' | Should -Exist
    $doctor = Invoke-Float $sb @('doctor', '-Offline')
    $doctor.Text | Should -Match 'no longer in the repository: skill own-two'
    $doctor.ExitCode | Should -Not -Be 0
  }

  It 'moves them to the backups with -Prune, and leaves the skills made by hand' {
    $run = Invoke-Float $sb @('install', '-Prune')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    foreach ($name in 'own-two', 'demo') {
      Join-Path $sb.Home "skills/$name" | Should -Not -Exist
      @(Get-ChildItem -Recurse -Force -Filter 'SKILL.md' (Join-Path $sb.Home 'backups') | Where-Object { $_.Directory.Name -eq $name }) | Should -Not -BeNullOrEmpty
    }
    Join-Path $sb.Home 'skills/mine/SKILL.md' | Should -Exist
    $skills = @((Read-TestJson $local)['installed']['skills'])
    $skills | Should -Not -Contain 'own-two'
    $skills | Should -Not -Contain 'demo'
    $skills | Should -Contain 'own-one'
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }
}

Describe 'the skills record: installing, removing by name, and a move that fails' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'record-edges')
    $local = Join-Path $sb.Repo 'float.local.json'
    function Get-Recorded { return @((Read-TestJson $local)['installed']['skills']) }
    function Set-Recorded([string[]] $Names) {
      $json = Read-TestJson $local
      $json['installed']['skills'] = $Names
      Write-TestJson $local $json
    }
    $first = Invoke-Float $sb @('install', '-SkipPlugins')
  }

  It 'records a catalog skill as soon as install installs it' {
    $first.ExitCode | Should -Be 0 -Because $first.Text
    Set-Recorded @(Get-Recorded | Where-Object { $_ -ne 'demo' })
    Remove-Item -Recurse -Force -LiteralPath (Join-Path $sb.Home 'skills/demo')
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $sb.Home 'skills/demo/SKILL.md' | Should -Exist
    Get-Recorded | Should -Contain 'demo'
  }

  It 'forgets an extra removed by name, so a folder of yours made later with that name is never pruned' {
    Write-TestJson (Join-Path $sb.Repo 'manifest/skills.json') ([ordered]@{ skills = @() })
    $run = Invoke-Float $sb @('extras', 'skill:demo')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $sb.Home 'skills/demo' | Should -Not -Exist
    Get-Recorded | Should -Not -Contain 'demo'
    $mine = Join-Path $sb.Home 'skills/demo'
    New-Item -ItemType Directory -Force -Path $mine | Out-Null
    Set-Content -LiteralPath (Join-Path $mine 'SKILL.md') -Value "---`nname: demo`ndescription: Mine`n---"
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Prune')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Not -Match 'skill demo'
    Join-Path $mine 'SKILL.md' | Should -Exist
  }

  It 'reports a skill it cannot move to the backups, goes on to the next one, and exits 1' {
    foreach ($name in 'own-one', 'own-two') { Remove-Item -Recurse -Force -LiteralPath (Join-Path $sb.Repo "claude/skills/$name") }
    # A file where the backups' skills folder would go makes every move fail. The run's stamp
    # is not known in advance, so every second ahead is taken.
    $skills = Join-Path $sb.Home 'skills'
    $relative = [IO.Path]::GetRelativePath([Environment]::GetFolderPath('UserProfile'), $skills)
    if ([IO.Path]::IsPathRooted($relative) -or $relative.StartsWith('..')) {
      $relative = 'outside-home/' + ([IO.Path]::GetFullPath($skills).Replace(':', '').TrimStart('\', '/'))
    }
    $start = Get-Date
    foreach ($second in 0..60) {
      $blocker = Join-Path $sb.Home "backups/float-$($start.AddSeconds($second).ToString('yyyyMMdd-HHmmss'))/$relative"
      # An earlier step in the same second may have backed up a skill there already.
      if (Test-Path -LiteralPath $blocker -PathType Container) { Remove-Item -Recurse -Force -LiteralPath $blocker }
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $blocker) | Out-Null
      Set-Content -LiteralPath $blocker -Value 'not a folder'
    }
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Prune')
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match 'could not move skill own-one to the backups'
    $run.Text | Should -Match 'could not move skill own-two to the backups'
    # Said once each, and still recorded, so the next install -Prune tries again.
    $run.Text | Should -Not -Match 'is still here'
    $run.Text | Should -Not -Match 'removed skill'
    foreach ($name in 'own-one', 'own-two') {
      Join-Path $sb.Home "skills/$name/SKILL.md" | Should -Exist
      Get-Recorded | Should -Contain $name
    }
    Join-Path $sb.Home 'skills/demo/SKILL.md' | Should -Exist
  }
}

Describe 'plugins turned off in Claude Code' {
  BeforeAll {
    # Three the manifest turns on: one the person turned off, one left on, and one turned off
    # in the settings but not installed. mine@x is the person's own.
    function New-OffSandbox([string] $Name) {
      $sb = New-FloatSandbox (Join-Path $TestDrive "off-$Name")
      $file = Join-Path $sb.Repo 'manifest/settings.json'
      $settings = Read-TestJson $file
      $settings['enabledPlugins'] = [ordered]@{ 'off@m' = $true; 'on@m' = $true; 'gone@m' = $true }
      Write-TestJson $file $settings
      Write-TestJson (Join-Path $sb.Home 'plugins/installed_plugins.json') ([ordered]@{ version = 2; plugins = [ordered]@{
            'off@m' = @([ordered]@{ scope = 'user'; installPath = 'x' })
            'on@m' = @([ordered]@{ scope = 'user'; installPath = 'x' })
          } })
      Write-TestJson (Join-Path $sb.Home 'settings.json') ([ordered]@{ enabledPlugins = [ordered]@{ 'off@m' = $false; 'on@m' = $true; 'gone@m' = $false; 'mine@x' = $false } })
      return $sb
    }
  }

  It 'stay off after an install, which says so, and are no difference for doctor' {
    $sb = New-OffSandbox 'keep'
    $run = Invoke-Float $sb @('install')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'left off, as you have it in Claude Code: off@m'
    $on = (Read-TestJson (Join-Path $sb.Home 'settings.json'))['enabledPlugins']
    $on['off@m'] | Should -BeFalse
    $on['on@m'] | Should -BeTrue
    $on['mine@x'] | Should -BeFalse
    # Not installed: choosing it in float-ai installs it, turned on.
    $on['gone@m'] | Should -BeTrue
    Get-Content $sb.Log | Should -Contain 'plugin install gone@m'
    Get-Content $sb.Log | Should -Not -Contain 'plugin install off@m'
    (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Not -Match 'settings\.enabledPlugins differs'
  }

  It 'stay off in a project, in the file where they were turned off' {
    $sb = New-OffSandbox 'project'
    $project = Join-Path $sb.Root 'app'
    Write-TestJson (Join-Path $project '.claude/settings.json') ([ordered]@{ enabledPlugins = [ordered]@{ 'off@m' = $false } })
    $run = Invoke-Float $sb @('install', '-Project', $project)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $on = (Read-TestJson (Join-Path $project '.claude/settings.json'))['enabledPlugins']
    $on['off@m'] | Should -BeFalse
    $on['on@m'] | Should -BeTrue
  }
}

Describe 'the install record' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'record')
    $settingsFile = Join-Path $sb.Repo 'manifest/settings.json'
    $installedFile = Join-Path $sb.Home 'plugins/installed_plugins.json'
    $localFile = Join-Path $sb.Repo 'float.local.json'
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins'] = [ordered]@{ 'old@m' = $true; 'stuck@m' = $true }
    Write-TestJson $settingsFile $settings
    # Both installed by a float-ai that kept no record yet.
    Write-TestJson $installedFile ([ordered]@{ version = 2; plugins = [ordered]@{
          'old@m' = @([ordered]@{ scope = 'user'; installPath = 'x' })
          'stuck@m' = @([ordered]@{ scope = 'user'; installPath = 'x' })
        } })
  }

  It 'leaves the plugins unrecorded with -SkipPlugins, and records them on the next full install' {
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $record = (Read-TestJson $localFile)['installed']
    $record.Contains('plugins') | Should -BeFalse
    @($record['mcp']) | Should -Contain 'engram'
    (Invoke-Float $sb @('install')).ExitCode | Should -Be 0
    @((Read-TestJson $localFile)['installed']['plugins']) | Should -Be @('old@m', 'stuck@m')
  }

  It 'records a plugin as soon as install installs it' {
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins']['new@m'] = $true
    Write-TestJson $settingsFile $settings
    (Invoke-Float $sb @('install')).ExitCode | Should -Be 0
    Get-Content $sb.Log | Should -Contain 'plugin install new@m'
    @((Read-TestJson $localFile)['installed']['plugins']) | Should -Contain 'new@m'
  }

  It 'exits 1 when -Prune cannot remove what the repository dropped' {
    $settings = Read-TestJson $settingsFile
    $settings['enabledPlugins'].Remove('stuck@m')
    $settings['enabledPlugins'].Remove('old@m')
    Write-TestJson $settingsFile $settings
    $run = Invoke-Float $sb @('install', '-Prune')
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match 'stuck@m is still here'
    (Read-TestJson $installedFile)['plugins'].Keys | Should -Not -Contain 'old@m'
  }

  It 'records in a project only what is installed for the project' {
    $project = Join-Path $TestDrive 'record/app'
    New-Item -ItemType Directory -Force -Path $project | Out-Null
    (Invoke-Float $sb @('install', '-Project', $project)).ExitCode | Should -Be 0
    # new@m is installed for the user, not for the project.
    @((Read-TestJson (Join-Path $project '.claude/float.local.json'))['installed']['plugins']) | Should -Not -Contain 'new@m'
  }

  It 'records a server it adds to a project once .mcp.json holds it' {
    $project = Join-Path $TestDrive 'record/app'
    $mcpFile = Join-Path $sb.Repo 'manifest/mcp.json'
    $mcp = Read-TestJson $mcpFile
    $mcp['mcpServers']['later'] = [ordered]@{ type = 'http'; url = 'https://example.com/later' }
    Write-TestJson $mcpFile $mcp
    (Invoke-Float $sb @('install', '-SkipPlugins', '-Project', $project)).ExitCode | Should -Be 0
    (Read-TestJson (Join-Path $project '.mcp.json'))['mcpServers'].Keys | Should -Contain 'later'
    @((Read-TestJson (Join-Path $project '.claude/float.local.json'))['installed']['mcp']) | Should -Contain 'later'
  }

  It 'keeps the record an upgrade wrote when the models menu saves in the same menu session' {
    $sb2 = New-FloatSandbox (Join-Path $TestDrive 'record-upgrade')
    # The sandbox's repository as a clone, so upgrade can pull (nothing new) and install.
    $remote = Join-Path $TestDrive 'record-upgrade/remote.git'
    Invoke-TestGit $sb2.Repo @('init', '-q') | Out-Null
    Invoke-TestGit $sb2.Repo @('add', '-A') | Out-Null
    Invoke-TestGit $sb2.Repo @('commit', '-q', '-m', 'sandbox') | Out-Null
    Invoke-TestGit $TestDrive @('clone', '-q', '--bare', $sb2.Repo, $remote) | Out-Null
    Invoke-TestGit $sb2.Repo @('remote', 'add', 'origin', $remote) | Out-Null
    Invoke-TestGit $sb2.Repo @('fetch', '-q', 'origin') | Out-Null
    $branch = "$(Invoke-TestGit $sb2.Repo @('rev-parse', '--abbrev-ref', 'HEAD'))".Trim()
    Invoke-TestGit $sb2.Repo @('branch', '-q', '-u', "origin/$branch") | Out-Null
    # Main menu: Update float-ai, back to the menu, then Subagent models, keep the preset, back, quit.
    $keys = Join-Keys @('Down', 2, 'Enter', 'Enter', 'Down', 'Enter', 'Enter', 'Enter', 'Escape')
    $run = Invoke-Float $sb2 -Environment @{ FLOAT_KEYS = $keys; FLOAT_LINES = '40'; FLOAT_COLUMNS = '100' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'Restart Claude Code so it reads the new models'
    $saved = Read-TestJson (Join-Path $sb2.Repo 'float.local.json')
    $saved.Contains('installed') | Should -BeTrue -Because $run.Text
    @($saved['installed']['mcp']) | Should -Contain 'engram'
  }
}

Describe 'update float-ai' {
  It 'says the branch follows no remote branch, instead of blaming local changes' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'upgrade-no-upstream')
    Invoke-TestGit $sb.Repo @('init', '-q') | Out-Null
    Invoke-TestGit $sb.Repo @('add', '-A') | Out-Null
    Invoke-TestGit $sb.Repo @('commit', '-q', '-m', 'sandbox') | Out-Null
    Invoke-TestGit $sb.Repo @('switch', '-q', '-c', 'feat/local-only') | Out-Null
    $run = Invoke-Float $sb @('upgrade')
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match "on branch feat/local-only, which follows no remote branch"
    $run.Text | Should -Match 'git -C .+ switch main'
    $run.Text | Should -Not -Match 'commit or stash'
    $run.Text | Should -Not -Match 'There is no tracking information'
  }

  It 'points at git''s own message when a pull with an upstream fails' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'upgrade-diverged')
    $remote = Join-Path $TestDrive 'upgrade-diverged/remote.git'
    Invoke-TestGit $sb.Repo @('init', '-q') | Out-Null
    Invoke-TestGit $sb.Repo @('add', '-A') | Out-Null
    Invoke-TestGit $sb.Repo @('commit', '-q', '-m', 'sandbox') | Out-Null
    Invoke-TestGit $TestDrive @('clone', '-q', '--bare', $sb.Repo, $remote) | Out-Null
    Invoke-TestGit $sb.Repo @('remote', 'add', 'origin', $remote) | Out-Null
    Invoke-TestGit $sb.Repo @('fetch', '-q', 'origin') | Out-Null
    $branch = "$(Invoke-TestGit $sb.Repo @('rev-parse', '--abbrev-ref', 'HEAD'))".Trim()
    Invoke-TestGit $sb.Repo @('branch', '-q', '-u', "origin/$branch") | Out-Null
    # The remote moves on, and so does the local branch: no fast-forward is possible.
    $other = Join-Path $TestDrive 'upgrade-diverged/other'
    Invoke-TestGit $TestDrive @('clone', '-q', $remote, $other) | Out-Null
    Set-Content (Join-Path $other 'remote.txt') 'r'
    Invoke-TestGit $other @('add', '-A') | Out-Null
    Invoke-TestGit $other @('commit', '-q', '-m', 'remote') | Out-Null
    Invoke-TestGit $other @('push', '-q') | Out-Null
    Set-Content (Join-Path $sb.Repo 'local.txt') 'l'
    Invoke-TestGit $sb.Repo @('add', '-A') | Out-Null
    Invoke-TestGit $sb.Repo @('commit', '-q', '-m', 'local') | Out-Null
    $run = Invoke-Float $sb @('upgrade')
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match "could not pull origin/$branch without a merge: local changes or local commits are in the way"
  }
}

Describe 'a copy that ships with an app: FLOAT_STATE_DIR and FLOAT_BUNDLED' {
  It 'keeps the choices and the update check in the state folder, creating it, and never in its own folder' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'state-dir')
    $state = Join-Path $TestDrive 'state-dir/app-data/kit'
    $vars = @{ FLOAT_STATE_DIR = $state }
    $choices = (Invoke-Float $sb @('api', 'state') -Environment $vars).Text | ConvertFrom-Json -AsHashtable
    $state | Should -Exist
    $wanted = $choices['choices']
    $wanted['persona'] = 'neutral'
    $file = Join-Path $TestDrive 'state-dir/choices.json'
    Write-TestJson $file $wanted
    $run = Invoke-Float $sb @('api', 'save', $file) -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    ($run.Text | ConvertFrom-Json -AsHashtable)['path'] | Should -Be (Join-Path $state 'float.local.json')
    (Read-TestJson (Join-Path $state 'float.local.json'))['persona'] | Should -Be 'neutral'
    ((Invoke-Float $sb @('api', 'state') -Environment $vars).Text | ConvertFrom-Json -AsHashtable)['choices']['persona'] | Should -Be 'neutral'
    $run = Invoke-Float $sb @('check-updates', '-Offline') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $state 'float.cache.json' | Should -Exist
    Join-Path $sb.Repo 'float.local.json' | Should -Not -Exist
    Join-Path $sb.Repo 'float.cache.json' | Should -Not -Exist
  }

  It 'starts from the choices in its own folder until the state folder has some, and never writes them' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'state-seed')
    $state = Join-Path $TestDrive 'state-seed/app-data/kit'
    $seed = Join-Path $sb.Repo 'float.local.json'
    Write-TestJson $seed ([ordered]@{ language = 'en'; persona = 'neutral' })
    $before = [IO.File]::ReadAllText($seed)
    $vars = @{ FLOAT_STATE_DIR = $state }
    $choices = (Invoke-Float $sb @('api', 'state') -Environment $vars).Text | ConvertFrom-Json -AsHashtable
    $choices['choices']['persona'] | Should -Be 'neutral'
    $file = Join-Path $TestDrive 'state-seed/choices.json'
    Write-TestJson $file $choices['choices']
    (Invoke-Float $sb @('api', 'save', $file) -Environment $vars).ExitCode | Should -Be 0
    $saved = Read-TestJson (Join-Path $state 'float.local.json')
    $saved['persona'] | Should -Be 'neutral'
    $saved['language'] | Should -Be 'en'
    [IO.File]::ReadAllText($seed) | Should -Be $before
  }

  It 'refuses to pull the folder of a bundled copy, and its update check never fetches it' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'bundled')
    $remote = Join-Path $TestDrive 'bundled/remote.git'
    Invoke-TestGit $sb.Repo @('init', '-q') | Out-Null
    Invoke-TestGit $sb.Repo @('add', '-A') | Out-Null
    Invoke-TestGit $sb.Repo @('commit', '-q', '-m', 'sandbox') | Out-Null
    Invoke-TestGit $TestDrive @('clone', '-q', '--bare', $sb.Repo, $remote) | Out-Null
    Invoke-TestGit $sb.Repo @('remote', 'add', 'origin', $remote) | Out-Null
    Invoke-TestGit $sb.Repo @('fetch', '-q', 'origin') | Out-Null
    $branch = "$(Invoke-TestGit $sb.Repo @('rev-parse', '--abbrev-ref', 'HEAD'))".Trim()
    Invoke-TestGit $sb.Repo @('branch', '-q', '-u', "origin/$branch") | Out-Null
    # The remote moves on: a pull or a fetch would bring that commit.
    $other = Join-Path $TestDrive 'bundled/other'
    Invoke-TestGit $TestDrive @('clone', '-q', $remote, $other) | Out-Null
    Set-Content (Join-Path $other 'remote.txt') 'r'
    Invoke-TestGit $other @('add', '-A') | Out-Null
    Invoke-TestGit $other @('commit', '-q', '-m', 'remote') | Out-Null
    Invoke-TestGit $other @('push', '-q') | Out-Null
    $head = "$(Invoke-TestGit $sb.Repo @('rev-parse', 'HEAD'))".Trim()
    $tracked = "$(Invoke-TestGit $sb.Repo @('rev-parse', '@{u}'))".Trim()
    $state = Join-Path $TestDrive 'bundled/app-data/kit'
    $vars = @{ FLOAT_STATE_DIR = $state; FLOAT_BUNDLED = '1' }
    $run = Invoke-Float $sb @('upgrade') -Environment $vars
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match 'ships with the app and updates with it'
    $es = Invoke-Float $sb @('upgrade') -Environment ($vars + @{ FLOAT_LANG = 'es' })
    $es.Text | Should -Match 'se actualiza con ella'
    Write-TestJson (Join-Path $sb.Repo 'manifest/tools.json') ([ordered]@{ tools = @() })
    $run = Invoke-Float $sb @('check-updates') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    (Read-TestJson (Join-Path $state 'float.cache.json'))['floatAi']['behind'] | Should -BeNullOrEmpty
    "$(Invoke-TestGit $sb.Repo @('rev-parse', 'HEAD'))".Trim() | Should -Be $head
    "$(Invoke-TestGit $sb.Repo @('rev-parse', '@{u}'))".Trim() | Should -Be $tracked
  }
}

Describe 'old backups' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'old-backups')
    Invoke-Float $sb @('install', '-SkipPlugins') | Out-Null
    $backups = Join-Path $sb.Home 'backups'
  }

  It 'keeps the 10 newest float-ai backups and the first one once a run writes one, and leaves other folders alone' {
    Remove-Item -Recurse -Force $backups -ErrorAction SilentlyContinue
    # The three oldest were written while the kit was called poly, as poly-<time>: they count as float-ai's.
    foreach ($day in 1..12) {
      $prefix = if ($day -le 3) { 'poly' } else { 'float' }
      New-Item -ItemType Directory -Force -Path (Join-Path $backups ('{0}-202001{1:00}-120000' -f $prefix, $day)) | Out-Null
    }
    # Look-alikes that are not float-ai's backup folders.
    foreach ($other in 'manual-20200101', 'float-20200101-120000-old', 'Poly-20000101-000000') { New-Item -ItemType Directory -Force -Path (Join-Path $backups $other) | Out-Null }
    Set-Content -LiteralPath (Join-Path $backups 'float-19990101-000000') -Value 'a file'
    Edit-FloatSection (Join-Path $sb.Home 'CLAUDE.md') 'edited by hand'
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'removed 2 old backups'
    $left = @(Get-ChildItem -Directory $backups | ForEach-Object Name)
    @($left | Where-Object { $_ -cmatch '^(float|poly)-\d{8}-\d{6}$' }).Count | Should -Be 11
    foreach ($other in 'manual-20200101', 'float-20200101-120000-old', 'Poly-20000101-000000') { $left | Should -Contain $other }
    Join-Path $backups 'float-19990101-000000' | Should -Exist
    # The first one is float-ai's first run, with the files that run changed.
    $left | Should -Contain 'poly-20200101-120000'
    $left | Should -Not -Contain 'poly-20200102-120000'
    $left | Should -Not -Contain 'poly-20200103-120000'
    $left | Should -Contain 'float-20200104-120000'
    $left | Should -Contain 'float-20200112-120000'
  }

  It 'never removes the backup the run just wrote' {
    # Folders stamped later than now (a clock moved back) push this run's folder out of the newest.
    foreach ($n in 1..11) { New-Item -ItemType Directory -Force -Path (Join-Path $backups ('float-209901{0:00}-120000' -f $n)) | Out-Null }
    Edit-FloatSection (Join-Path $sb.Home 'CLAUDE.md') 'edited once more'
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $written = [regex]::Match($run.Text, 'Backups go to .*?(float-\d{8}-\d{6})').Groups[1].Value
    $written | Should -Not -BeNullOrEmpty
    Join-Path $backups $written | Should -Exist
  }

  It 'removes none when the run wrote no backup' {
    foreach ($day in 1..5) { New-Item -ItemType Directory -Force -Path (Join-Path $backups ('float-201901{0:00}-120000' -f $day)) | Out-Null }
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
    @(Get-ChildItem -Directory $backups | Where-Object Name -like 'float-2019*').Count | Should -Be 5
  }

  It 'removes none when an earlier run in the same second made the folder' {
    # Folders named for the next seconds, as a run that just ended would leave its own.
    $now = Get-Date
    foreach ($s in 0..20) { New-Item -ItemType Directory -Force -Path (Join-Path $backups ('float-' + $now.AddSeconds($s).ToString('yyyyMMdd-HHmmss'))) | Out-Null }
    $count = @(Get-ChildItem -Directory $backups).Count
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
    @(Get-ChildItem -Directory $backups).Count | Should -Be $count
  }

  It 'removes none with -DryRun' {
    Edit-FloatSection (Join-Path $sb.Home 'CLAUDE.md') 'edited again'
    (Invoke-Float $sb @('install', '-SkipPlugins', '-DryRun')).ExitCode | Should -Be 0
    @(Get-ChildItem -Directory $backups | Where-Object Name -like 'float-2019*').Count | Should -Be 5
  }
}

Describe 'list: the hint to choose' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'list-hint')
    $local = Join-Path $sb.Repo 'float.local.json'
    $hint = 'everything in the repository is selected'
  }

  It 'shows it without float.local.json' {
    (Invoke-Float $sb @('list', '-Offline')).Text | Should -Match "$hint\. Run float-ai setup to choose\."
  }

  It 'still shows it when float.local.json holds only a skill update and the language' {
    Write-TestJson $local ([ordered]@{ language = 'en'; skillRefs = [ordered]@{ demo = [ordered]@{ ref = $sb.Refs[2]; base = $sb.Refs[0] } } })
    (Invoke-Float $sb @('list', '-Offline')).Text | Should -Match $hint
  }

  It 'leaves it out once something is chosen' {
    Write-TestJson $local ([ordered]@{ skills = [ordered]@{ demo = $false } })
    (Invoke-Float $sb @('list', '-Offline')).Text | Should -Not -Match $hint
  }
}

Describe 'backups: the .md files float-ai saved' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'list-backups')
    $backups = Join-Path $sb.Home 'backups'
    function Add-Backup([string] $Relative) {
      $path = Join-Path $backups $Relative
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path) | Out-Null
      Set-Content -LiteralPath $path -Value 'saved'
      return (Resolve-Path -LiteralPath $path).Path
    }
  }

  It 'says there are none yet' {
    $run = Invoke-Float $sb @('backups')
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match 'none yet'
  }

  It 'lists each float-ai backup, newest first, with the full path of every .md file in it' {
    $first = Add-Backup 'float-20200101-120000/.claude/CLAUDE.md'
    $agent = Add-Backup 'float-20200101-120000/.claude/agents/gentle-ai-worker.md'
    $style = Add-Backup 'float-20200105-090000/.claude/output-styles/gentleman.md'
    Add-Backup 'float-20200105-090000/.claude/settings.json' | Out-Null
    Add-Backup 'float-20200103-120000/.claude/settings.json' | Out-Null
    Add-Backup 'manual-20200101/notes.md' | Out-Null
    $run = Invoke-Float $sb @('backups')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    foreach ($path in $first, $agent, $style) { $run.Text | Should -Match ([regex]::Escape($path)) }
    $run.Text | Should -Not -Match 'settings\.json|notes\.md'
    $run.Text | Should -Match '2020-01-01 12:00:00 +\(float-ai.s first run, always kept\)'
    $run.Text | Should -Match '2020-01-03 12:00:00\s+no \.md files'
    $run.Text.IndexOf('2020-01-05 09:00:00') | Should -BeLessThan $run.Text.IndexOf('2020-01-03 12:00:00')
    $run.Text.IndexOf('2020-01-03 12:00:00') | Should -BeLessThan $run.Text.IndexOf('2020-01-01 12:00:00')
  }

  It 'marks the first one even with no .md files, and names a folder whose date is impossible' {
    New-Item -ItemType Directory -Force -Path (Join-Path $backups 'float-20191231-000000') | Out-Null
    $odd = Add-Backup 'float-20201340-000000/.claude/CLAUDE.md'
    $run = Invoke-Float $sb @('backups')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match '2019-12-31 00:00:00 +\(float-ai.s first run, always kept\) +no \.md files'
    $run.Text | Should -Match 'float-20201340-000000'
    $run.Text | Should -Match ([regex]::Escape($odd))
  }

  It 'is in the menu' {
    (Invoke-Float $sb -Environment @{ FLOAT_KEYS = 'Escape' }).Text | Should -Match 'CLAUDE.md and backups'
  }
}

Describe 'optimize: your part of CLAUDE.md, with Claude' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'optimize')
    $file = Join-Path $sb.Home 'CLAUDE.md'
    $prompt = Join-Path $sb.Root 'prompt.txt'
    Invoke-Float $sb @('install', '-SkipPlugins') | Out-Null
    $reply = '{"text":"# My rules\n- Use tabs.","conflicts":["Always commit after each change vs Never commit unless the user asks: they disagree on committing."]}'
    function Invoke-Optimize([string] $Keys, [hashtable] $More = @{}) {
      $environment = @{ FLOAT_TEST_CLAUDE_REPLY = $reply; FLOAT_TEST_CLAUDE_PROMPT = $prompt; FLOAT_KEYS = $Keys }
      foreach ($key in $More.Keys) { $environment[$key] = $More[$key] }
      return Invoke-Float $sb @('optimize') -Environment $environment
    }
  }

  It 'has nothing to do while your part is empty, and calls no Claude' {
    $run = Invoke-Optimize ''
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match 'nothing of yours to optimize'
    (Get-Content $sb.Log) -join "`n" | Should -Not -Match '(?m)^-p '
  }

  It "says it uses your Claude account's usage, and -DryRun calls no Claude and changes nothing" {
    Add-Content -LiteralPath $file -Value "# My rules`nAlways use tabs.`nPlease, always use tabs.`nAlways commit after each change."
    $before = Get-Content -Raw $file
    $run = Invoke-Float $sb @('optimize', '-DryRun')
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match "uses your Claude account's usage"
    (Get-Content $sb.Log) -join "`n" | Should -Not -Match '(?m)^-p '
    Get-Content -Raw $file | Should -BeExactly $before
  }

  It 'shows the changes and the clashes with float-ai, and keeps your file when you say no' {
    $before = Get-Content -Raw $file
    $run = Invoke-Optimize 'Enter'
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "uses your Claude account's usage"
    (Get-Content $sb.Log) -join "`n" | Should -Match '(?m)^-p --model sonnet --tools +--strict-mcp-config --no-session-persistence$'
    $sent = Get-Content -Raw $prompt
    $sent | Should -Match 'Please, always use tabs\.'
    $sent | Should -Match '## Engram memory'
    $run.Text | Should -Match '- Please, always use tabs\.'
    $run.Text | Should -Match '\+ - Use tabs\.'
    $run.Text | Should -Match 'Always commit after each change vs Never commit unless the user asks'
    Get-Content -Raw $file | Should -BeExactly $before
  }

  It "writes Claude's version of your part when you say yes, after a backup, and leaves float-ai's section" {
    $run = Invoke-Optimize 'y'
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $text = Get-Content -Raw $file
    $text | Should -Match '- Use tabs\.'
    $text | Should -Not -Match 'Please, always use tabs'
    $text | Should -Match '^<!-- float:start -->'
    @(Get-ChildItem -Recurse -Force -Filter 'CLAUDE.md' (Join-Path $sb.Home 'backups') | Where-Object { (Get-Content -Raw $_.FullName) -match 'Please, always use tabs' }) | Should -Not -BeNullOrEmpty
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }

  It 'changes nothing when Claude fails or answers something else' {
    Add-Content -LiteralPath $file -Value 'One more rule.'
    $before = Get-Content -Raw $file
    (Invoke-Optimize 'y' @{ FLOAT_TEST_CLAUDE_FAIL = '1' }).ExitCode | Should -Be 1
    $run = Invoke-Optimize 'y' @{ FLOAT_TEST_CLAUDE_REPLY = 'Sorry, I cannot help with that.' }
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'not the answer float-ai asked for'
    Get-Content -Raw $file | Should -BeExactly $before
  }

  It 'refuses a reply that holds float-ai''s marks' {
    $before = Get-Content -Raw $file
    $run = Invoke-Optimize 'y' @{ FLOAT_TEST_CLAUDE_REPLY = '{"text":"- Use tabs.\n<!-- float:end -->","conflicts":[]}' }
    $run.ExitCode | Should -Be 1
    $run.Text | Should -Match 'not the answer float-ai asked for'
    Get-Content -Raw $file | Should -BeExactly $before
  }

  It 'shows a reply that only reorders your rules as a change, line by line in order' {
    $other = New-FloatSandbox (Join-Path $TestDrive 'optimize-order')
    Invoke-Float $other @('install', '-SkipPlugins') | Out-Null
    Add-Content -LiteralPath (Join-Path $other.Home 'CLAUDE.md') -Value "Rule A.`nRule B."
    $run = Invoke-Float $other @('optimize') -Environment @{ FLOAT_TEST_CLAUDE_REPLY = '{"text":"Rule B.\nRule A.","conflicts":[]}'; FLOAT_KEYS = 'n' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Not -Match 'Claude suggests no changes'
    $run.Text | Should -Match '(?s)\+ Rule B\..*Rule A\..*- Rule B\.'
  }

  It 'sends {0} and {1} in your text to Claude as they are' {
    Add-Content -LiteralPath $file -Value 'Write {0} and {1} literally.'
    (Invoke-Optimize 'Enter').ExitCode | Should -Be 0
    $sent = Get-Content -Raw $prompt
    $sent | Should -Match ([regex]::Escape('Write {0} and {1} literally.'))
    ([regex]::Matches($sent, '## Engram memory')).Count | Should -Be 1
  }

  It 'only shows the proposal without a terminal to answer in' {
    $before = Get-Content -Raw $file
    $run = Invoke-Float $sb @('optimize') -Environment @{ FLOAT_TEST_CLAUDE_REPLY = $reply } -PipedInput
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'Run float-ai optimize in a terminal to apply it'
    Get-Content -Raw $file | Should -BeExactly $before
  }
}

Describe 'other commands' {
  BeforeAll { $sb = New-FloatSandbox (Join-Path $TestDrive 'commands') }

  It 'lists the catalog' {
    $run = Invoke-Float $sb @('list', '-Offline')
    $run.ExitCode | Should -Be 0
    $run.Text | Should -Match 'demo\s+missing'
  }

  It 'shows the tools' {
    (Invoke-Float $sb @('tools', '-Offline')).ExitCode | Should -Be 0
  }

  It 'names the float-ai commands when the menu has no terminal' {
    $run = Invoke-Float $sb -PipedInput
    $run.ExitCode | Should -Be 2
    $run.Text | Should -Match 'The menu needs a terminal\. Run float-ai install, doctor, export or list instead\.'
  }

  It 'rejects an unknown command' {
    (Invoke-Float $sb @('nope')).ExitCode | Should -Not -Be 0
  }

  It 'writes the float-ai command, and exits 3 when its folder is not on PATH' {
    (Invoke-Float $sb @('link')).ExitCode | Should -Be 3
    $name = if ($IsWindows) { 'float-ai.cmd' } else { 'float-ai' }
    Join-Path $sb.Bin $name | Should -Exist
  }
}

Describe 'Gentle Shell: the same skills and agents for both engines' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle')
    $package = Join-Path $TestDrive 'gentle/gentle-pi'
    New-GentlePackage $package
    $gentle = Join-Path $TestDrive 'gentle/gentle-home'
    # A context7 server set up in Gentle Shell by hand: install leaves it as it is.
    Write-TestJson (Join-Path $gentle 'mcp.json') ([ordered]@{ mcpServers = [ordered]@{ context7 = [ordered]@{ command = 'npx'; args = @('mine') } } })
    $vars = @{ FLOAT_GENTLE_PACKAGE = $package; FLOAT_GENTLE_DIR = $gentle }
    $local = Join-Path $sb.Repo 'float.local.json'
    $install = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
  }

  It 'installs without errors' {
    $install.ExitCode | Should -Be 0 -Because $install.Text
  }

  It "copies Gentle Shell's version of its skills into the Claude Code folder, each named as its folder, with what they link" {
    foreach ($name in 'branch-pr', 'chained-pr', 'cognitive-doc-design', 'comment-writer', 'issue-creation', 'judgment-day', 'skill-creator', 'skill-improver', 'work-unit-commits') {
      $text = Get-Content -Raw (Join-Path $sb.Home "skills/$name/SKILL.md")
      $text | Should -Match "(?m)^name: $name$"
      $text | Should -Match "Gentle Shell's $name\."
    }
    Get-Content -Raw (Join-Path $sb.Home 'skills/judgment-day/references/prompts-and-formats.md') | Should -Match 'Prompts'
    Get-Content -Raw (Join-Path $sb.Home 'docs/skill-style-guide.md') | Should -Match 'Style guide'
    Join-Path $sb.Home 'skills/skill-registry' | Should -Not -Exist
    @((Read-TestJson $local)['installed']['skills']) | Should -Contain 'judgment-day'
  }

  It "turns Gentle Shell's Judgment Day agents into Claude Code agents, with Claude Code's tool names and this machine's model" {
    $judge = Get-Content -Raw (Join-Path $sb.Home 'agents/jd-judge-a.md')
    $judge | Should -Match '(?m)^name: jd-judge-a$'
    $judge | Should -Match '(?m)^tools: Read, Grep, Glob, Bash$'
    $judge | Should -Match '(?m)^model: opus$'
    $judge | Should -Match '(?m)^effort: high$'
    $judge | Should -Match 'You are jd-judge-a for Gentle AI\.'
    $judge | Should -Not -Match '\*'
    $fix = Get-Content -Raw (Join-Path $sb.Home 'agents/jd-fix-agent.md')
    $fix | Should -Match '(?m)^tools: Read, Grep, Glob, Edit, Write, Bash$'
    $fix | Should -Match '(?m)^model: sonnet$'
    $fix | Should -Match '(?m)^effort: medium$'
  }

  It "puts the catalog skills in Gentle Shell's skills folder too, with their source marker" {
    (Read-TestJson (Join-Path $gentle 'skills/demo/.float-source.json'))['ref'] | Should -Be $sb.Refs[0]
    Get-Content -Raw (Join-Path $gentle 'skills/demo/SKILL.md') | Should -Match 'Version A'
  }

  It "adds the MCP servers to Gentle Shell's mcp.json without Claude Code's own keys, leaves one it already lists, and skips engram, which Gentle Shell brings" {
    $servers = (Read-TestJson (Join-Path $gentle 'mcp.json'))['mcpServers']
    $servers['context7']['args'] | Should -Be @('mine')
    $servers['codegraph']['command'] | Should -Be 'codegraph'
    $servers['codegraph']['args'] | Should -Be @('serve', '--mcp')
    $servers['codegraph'].Contains('alwaysLoad') | Should -BeFalse
    $servers.Contains('engram') | Should -BeFalse
  }

  It 'names the copied skills as the Claude Code folder does inside them too' {
    $text = Get-Content -Raw (Join-Path $sb.Home 'skills/skill-improver/SKILL.md')
    $text | Should -Match 'go through skill-creator\.'
    $text | Should -Not -Match 'gentle-ai-'
  }

  It 'leaves out the design skills the package still ships, which need the Polymate app' {
    foreach ($name in 'design', 'gentle-ui-design', 'tui-design') {
      Join-Path $sb.Home "skills/$name" | Should -Not -Exist
      $install.Text | Should -Not -Match "skills/$name\b"
    }
    @((Read-TestJson $local)['installed']['skills']) | Should -Not -Contain 'design'
  }

  It 'leaves nothing for doctor to report, and changes nothing when it runs again' {
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment $vars
    $doctor.ExitCode | Should -Be 0 -Because $doctor.Text
    $again = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $again.ExitCode | Should -Be 0
    $again.Text | Should -Not -Match ([regex]::Escape($Arrow))
  }

  It 'makes doctor report a copied skill edited by hand, and install put it back with a backup' {
    Add-Content -LiteralPath (Join-Path $sb.Home 'skills/judgment-day/SKILL.md') -Value 'edited by hand'
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment $vars
    $doctor.ExitCode | Should -Be 1
    $doctor.Text | Should -Match 'differs: skills/judgment-day'
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars).ExitCode | Should -Be 0
    Get-Content -Raw (Join-Path $sb.Home 'skills/judgment-day/SKILL.md') | Should -Not -Match 'edited by hand'
    @(Get-ChildItem -Recurse -Force -Filter 'SKILL.md' (Join-Path $sb.Home 'backups') | Where-Object { (Get-Content -Raw $_.FullName) -match 'edited by hand' }) | Should -Not -BeNullOrEmpty
  }

  It 'never reports the copied skills and agents as only on this machine, even with -Prune' {
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Prune') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Not -Match 'only on this machine|no longer in the repository'
    Join-Path $sb.Home 'skills/judgment-day/SKILL.md' | Should -Exist
    Join-Path $sb.Home 'agents/jd-judge-a.md' | Should -Exist
  }

  It 'lists the skills it takes from Gentle Shell among the ones to choose, described by Gentle Shell' {
    $state = (Invoke-Float $sb @('api', 'state') -Environment $vars).Text | ConvertFrom-Json -AsHashtable
    $skill = @($state['options']['skills'] | Where-Object { $_['name'] -eq 'judgment-day' })
    $skill.Count | Should -Be 1
    $skill[0]['description'] | Should -Match "Gentle Shell's judgment-day"
  }

  It 'says where each skill is installed: in the Claude Code folder, and in Gentle Shell or with it' {
    $installed = {
      $state = (Invoke-Float $sb @('api', 'state') -Environment $vars).Text | ConvertFrom-Json -AsHashtable
      $byName = @{}
      foreach ($skill in $state['options']['skills']) { $byName[$skill['name']] = $skill['installed'] }
      return $byName
    }
    $now = & $installed
    $now['demo']['claude'] | Should -Be 'ok'
    $now['demo']['gentle'] | Should -Be 'ok'
    $now['judgment-day']['claude'] | Should -Be 'ok'
    $now['judgment-day']['gentle'] | Should -Be 'builtin'
    Add-Content -LiteralPath (Join-Path $sb.Home 'skills/judgment-day/SKILL.md') -Value 'edited by hand'
    (& $installed)['judgment-day']['claude'] | Should -Be 'outdated'
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars).ExitCode | Should -Be 0
    (& $installed)['judgment-day']['claude'] | Should -Be 'ok'
  }

  It 'gives the agents the model preset chosen later' {
    $choices = ((Invoke-Float $sb @('api', 'state') -Environment $vars).Text | ConvertFrom-Json -AsHashtable)['choices']
    $choices['modelPreset'] = 'performance'
    $file = Join-Path $TestDrive 'gentle/choices.json'
    Write-TestJson $file $choices
    $save = Invoke-Float $sb @('api', 'save', $file) -Environment $vars
    $save.ExitCode | Should -Be 0 -Because $save.Text
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars).ExitCode | Should -Be 0
    $fix = Get-Content -Raw (Join-Path $sb.Home 'agents/jd-fix-agent.md')
    $fix | Should -Match '(?m)^model: opus$'
    $fix | Should -Match '(?m)^effort: high$'
  }

  It 'names a design skill an earlier install copied as no longer in the repository, and removes it only with -Prune' {
    $design = Join-Path $sb.Home 'skills/design'
    New-Item -ItemType Directory -Force -Path $design | Out-Null
    [IO.File]::WriteAllText((Join-Path $design 'SKILL.md'), "---`nname: design`n---`nAn earlier copy.`n")
    $record = Read-TestJson $local
    $record['installed']['skills'] = @(@($record['installed']['skills']) + 'design')
    Write-TestJson $local $record
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'no longer in the repository: skill design \(use -Prune to remove it\)'
    Join-Path $design 'SKILL.md' | Should -Exist
    $prune = Invoke-Float $sb @('install', '-SkipPlugins', '-Prune') -Environment $vars
    $prune.ExitCode | Should -Be 0 -Because $prune.Text
    $design | Should -Not -Exist
    @((Read-TestJson $local)['installed']['skills']) | Should -Not -Contain 'design'
  }
}

Describe "Gentle Shell: its workflow agents in place of float-ai's own" {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-flow')
    $agents = Join-Path $sb.Home 'agents'
    New-Item -ItemType Directory -Force -Path $agents | Out-Null
    # What an older float-ai installed: its own explorer, worker and verifier.
    foreach ($name in 'odd-explorer', 'odd-worker', 'odd-verify') { Set-Content -LiteralPath (Join-Path $agents "$name.md") -Value "---`nname: $name`n---`nOld $name." }
    # A variable of the user's own in Claude Code's settings.
    Write-TestJson (Join-Path $sb.Home 'settings.json') ([ordered]@{ env = [ordered]@{ MINE = 'kept' } })
    # Gentle Shell as it ships, with Gentle AI's installer.
    $installer = Join-Path $TestDrive 'gentle-flow/installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    $install = Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }
    function Get-Env { return (Read-TestJson (Join-Path $sb.Home 'settings.json'))['env'] }
    $preparer = [IO.Path]::GetFullPath((Join-Path $sb.GentlePackage 'scripts/prepare-verifier.mjs'))
    $runner = [IO.Path]::GetFullPath((Join-Path $sb.GentlePackage 'scripts/run-probe.mjs'))
    function Get-Agent([string] $Name) { return [IO.File]::ReadAllText((Join-Path $agents "$Name.md")) }
  }

  It 'installs without warnings' {
    $install.ExitCode | Should -Be 0 -Because $install.Text
    $install.Text | Should -Not -Match ([regex]::Escape([string] [char] 0x25B2))
  }

  It "copies Gentle Shell's explorer, verifier and worker with Claude Code's tool names" {
    Get-Agent 'gentle-ai-explore' | Should -Match '(?m)^tools: Read, Grep, Glob, WebSearch, WebFetch, '
    Get-Agent 'gentle-ai-verify' | Should -Match '(?m)^tools: Read, Grep, Glob, Bash, '
    Get-Agent 'gentle-ai-worker' | Should -Match '(?m)^tools: Read, Grep, Glob, Edit, Write, Bash, mcp__engram__mem_save, '
  }

  It "adds the tools of the MCP servers float-ai installs that float-ai's own agents had" {
    Get-Agent 'gentle-ai-explore' | Should -Match '(?m)^tools: [^\n]*, mcp__codegraph__codegraph_explore, mcp__engram__mem_search, mcp__engram__mem_get_observation$'
    Get-Agent 'gentle-ai-worker' | Should -Match '(?m)^tools: [^\n]*, mcp__codegraph__codegraph_explore, mcp__engram__mem_search, mcp__engram__mem_get_observation$'
    Get-Agent 'gentle-ai-verify' | Should -Match '(?m)^tools: Read, Grep, Glob, Bash, mcp__codegraph__codegraph_explore, TaskStop$'
  }

  It "says Claude Code's way to run something in the background and to stop it" {
    $text = Get-Agent 'gentle-ai-verify'
    $text | Should -Match 'Start a server with `Bash` \(`run_in_background`\) only from your copy\.'
    $text | Should -Match 'Stop every job you started with `TaskStop`\.'
    $text | Should -Not -Match 'bash_background|job_stop'
  }

  It "points Claude Code at the helpers Gentle Shell's verifier runs, and keeps your own variables" {
    $env = Get-Env
    $env['GENTLE_PI_VERIFIER_PREPARER'] | Should -Be $preparer
    $env['GENTLE_PI_VERIFIER_PROBE_RUNNER'] | Should -Be $runner
    $env['MINE'] | Should -Be 'kept'
  }

  It 'checks those variables in doctor' {
    $settings = Read-TestJson (Join-Path $sb.Home 'settings.json')
    $settings['env']['GENTLE_PI_VERIFIER_PREPARER'] = 'elsewhere.mjs'
    Write-TestJson (Join-Path $sb.Home 'settings.json') $settings
    $doctor = Invoke-Float $sb @('doctor', '-Offline')
    $doctor.Text | Should -Match 'settings\.env\.GENTLE_PI_VERIFIER_PREPARER differs'
    $doctor.Text | Should -Not -Match 'GENTLE_PI_VERIFIER_PROBE_RUNNER differs'
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    (Get-Env)['GENTLE_PI_VERIFIER_PREPARER'] | Should -Be $preparer
  }

  It 'leaves those variables as they are where Gentle Shell is not given' {
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_PACKAGE = $null }).ExitCode | Should -Be 0
    (Get-Env)['GENTLE_PI_VERIFIER_PREPARER'] | Should -Be $preparer
  }

  It 'checks in doctor, even without Gentle Shell, that those variables name files that are there' {
    $moved = New-FloatSandbox (Join-Path $TestDrive 'gentle-flow-moved')
    (Invoke-Float $moved @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $ok = Invoke-Float $moved @('doctor', '-Offline') -Environment @{ FLOAT_GENTLE_PACKAGE = $null }
    $ok.Text | Should -Match 'settings\.env\.GENTLE_PI_VERIFIER_PREPARER'
    $ok.Text | Should -Not -Match 'not there'
    # The package moved, as after a change of Node version.
    $gone = Join-Path $TestDrive 'gentle-flow-moved/gentle-pi-old'
    Rename-Item -LiteralPath $moved.GentlePackage -NewName 'gentle-pi-old'
    $doctor = Invoke-Float $moved @('doctor', '-Offline') -Environment @{ FLOAT_GENTLE_PACKAGE = $null }
    $doctor.Text | Should -Match ([regex]::Escape('settings.env.GENTLE_PI_VERIFIER_PREPARER names a file that is not there: ' + [IO.Path]::GetFullPath((Join-Path $moved.GentlePackage 'scripts/prepare-verifier.mjs')) + ' (the next install fixes it)'))
    $doctor.Text | Should -Match 'settings\.env\.GENTLE_PI_VERIFIER_PROBE_RUNNER names a file that is not there'
  }

  It "says in doctor when Gentle Shell's package lacks a helper of its verifier" {
    $lack = New-FloatSandbox (Join-Path $TestDrive 'gentle-flow-lack')
    Remove-Item -LiteralPath (Join-Path $lack.GentlePackage 'scripts/run-probe.mjs')
    $run = Invoke-Float $lack @('install', '-SkipPlugins')
    $run.Text | Should -Match 'Gentle Shell has no scripts/run-probe\.mjs that Claude Code can use'
    $doctor = Invoke-Float $lack @('doctor', '-Offline')
    $doctor.Text | Should -Match 'Gentle Shell has no scripts/run-probe\.mjs that Claude Code can use'
  }

  It 'takes those variables out when the workflow is not chosen' {
    $off = New-FloatSandbox (Join-Path $TestDrive 'gentle-flow-off')
    (Invoke-Float $off @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    Write-TestJson (Join-Path $off.Repo 'float.local.json') ([ordered]@{ components = [ordered]@{ workflow = $false } })
    (Invoke-Float $off @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    (Read-TestJson (Join-Path $off.Home 'settings.json')).Contains('env') | Should -BeFalse
  }

  It "puts them in a project's settings.local.json, not in its shared settings.json" {
    $proj = New-FloatSandbox (Join-Path $TestDrive 'gentle-flow-project')
    $project = Join-Path $TestDrive 'gentle-flow-project/app'
    New-Item -ItemType Directory -Force -Path $project | Out-Null
    $run = Invoke-Float $proj @('install', '-SkipPlugins', '-Project', $project)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    (Read-TestJson (Join-Path $project '.claude/settings.local.json'))['env']['GENTLE_PI_VERIFIER_PROBE_RUNNER'] | Should -Be ([IO.Path]::GetFullPath((Join-Path $proj.GentlePackage 'scripts/run-probe.mjs')))
    (Read-TestJson (Join-Path $project '.claude/settings.json')).Contains('env') | Should -BeFalse
  }

  It 'names those tools the same way in what each agent says' {
    $explore = Get-Agent 'gentle-ai-explore'
    $explore | Should -Match 'use `Read`, `Grep`, and `Glob`\.'
    $explore | Should -Match 'search and fetch\. Cite the URLs\.'
    $explore | Should -Not -Match 'web_enable'
    Get-Agent 'gentle-ai-verify' | Should -Match 'dedicated `Grep`/`Glob` tools over raw `Bash` grep'
    $worker = Get-Agent 'gentle-ai-worker'
    $worker | Should -Match 'Never delegate or invoke `Agent` tools\.'
    $worker | Should -Match '(?m)^- Use `Glob` for scoped file discovery\.$'
    $worker | Should -Match 'one `Edit` call'
    $worker | Should -Match 'Use `mcp__engram__mem_save` only'
    $worker | Should -Match 'Never run `git add` or any `Agent` tool\.'
  }

  It 'gives them the models of the chosen preset' {
    Get-Agent 'gentle-ai-explore' | Should -Match '(?m)^model: sonnet\neffort: medium$'
    Get-Agent 'gentle-ai-worker' | Should -Match '(?m)^model: opus\neffort: high$'
    Get-Agent 'gentle-ai-verify' | Should -Match '(?m)^model: sonnet\neffort: low$'
  }

  It "removes float-ai's old agents that Gentle Shell's replace, after a backup" {
    foreach ($pair in @(@('odd-explorer', 'gentle-ai-explore'), @('odd-worker', 'gentle-ai-worker'), @('odd-verify', 'gentle-ai-verify'))) {
      Join-Path $agents "$($pair[0]).md" | Should -Not -Exist
      $install.Text | Should -Match ([regex]::Escape("delete agents/$($pair[0]).md ($($pair[1]) replaces it)"))
      $install.Text | Should -Not -Match "only on this machine: agents/$($pair[0])"
    }
    $backup = Get-ChildItem -LiteralPath (Join-Path $sb.Home '..') -Recurse -Filter 'odd-worker.md' -File -Force | Where-Object { $_.FullName -match 'float-\d{8}-\d{6}' }
    $backup | Should -Not -BeNullOrEmpty
    Get-Content -Raw $backup[0].FullName | Should -Match 'Old odd-worker\.'
  }

  It 'says in doctor that an install from the app removes an old agent left behind' {
    $left = New-FloatSandbox (Join-Path $TestDrive 'gentle-flow-left')
    (Invoke-Float $left @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    Set-Content -LiteralPath (Join-Path $left.Home 'agents/odd-worker.md') -Value 'Old odd-worker.'
    $doctor = Invoke-Float $left @('doctor', '-Offline')
    $doctor.Text | Should -Match ([regex]::Escape('agents/odd-worker.md is still here, replaced by gentle-ai-worker (the next install removes it)'))
  }

  It 'finds nothing to report in doctor' {
    $doctor = Invoke-Float $sb @('doctor')
    $doctor.Text | Should -Not -Match 'gentle-ai-(explore|verify|worker)[^\n]*(differs|missing|lacks)'
    $doctor.Text | Should -Not -Match 'odd-'
  }

  It 'keeps a model chosen for an old agent as the choice for the agent that replaces it' {
    $own = New-FloatSandbox (Join-Path $TestDrive 'gentle-flow-own')
    Write-TestJson (Join-Path $own.Repo 'float.local.json') ([ordered]@{ modelPreset = 'custom'; models = [ordered]@{ 'odd-worker' = [ordered]@{ model = 'haiku'; effort = '' }; 'jd-fix-agent' = [ordered]@{ model = 'opus'; effort = 'max' } } })
    $run = Invoke-Float $own @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $worker = [IO.File]::ReadAllText((Join-Path $own.Home 'agents/gentle-ai-worker.md'))
    $worker | Should -Match '(?m)^model: haiku$'
    $worker | Should -Not -Match '(?m)^effort:'
    $models = ((Invoke-Float $own @('api', 'state')).Text | ConvertFrom-Json -AsHashtable)['choices']['models']
    $models.Keys | Should -Contain 'gentle-ai-worker'
    $models.Keys | Should -Not -Contain 'odd-worker'
    $models['jd-fix-agent']['effort'] | Should -Be 'max'
  }

  It 'warns when an agent still names a tool Claude Code lacks' {
    $gap = New-FloatSandbox (Join-Path $TestDrive 'gentle-flow-gap')
    Add-Content -LiteralPath (Join-Path $gap.GentlePackage 'assets/agents/gentle-ai-verify.md') -Value 'Batch reads with `codemode`.'
    $run = Invoke-Float $gap @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'agents/gentle-ai-verify\.md names codemode, a Gentle Shell tool Claude Code lacks'
    (Invoke-Float $gap @('doctor')).Text | Should -Match 'agents/gentle-ai-verify\.md names codemode, a Gentle Shell tool Claude Code lacks'
  }

  It "keeps float-ai's old agents where Gentle Shell is not installed" {
    $none = New-FloatSandbox (Join-Path $TestDrive 'gentle-flow-none')
    New-Item -ItemType Directory -Force -Path (Join-Path $none.Home 'agents') | Out-Null
    Set-Content -LiteralPath (Join-Path $none.Home 'agents/odd-worker.md') -Value 'Old odd-worker.'
    $run = Invoke-Float $none @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_PACKAGE = $null }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $none.Home 'agents/odd-worker.md' | Should -Exist
    $run.Text | Should -Not -Match 'only on this machine: agents/odd-worker'
  }
}

Describe 'Gentle Shell: a copied skill keeps what is yours' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-yours')
    $gentle = Join-Path $TestDrive 'gentle-yours/gentle-home'
    $vars = @{ FLOAT_GENTLE_DIR = $gentle }
    $skill = Join-Path $sb.Home 'skills/judgment-day'
    $install = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
  }

  It 'copies empty files too' {
    $install.ExitCode | Should -Be 0 -Because $install.Text
    (Get-Item -LiteralPath (Join-Path $skill 'references/empty.md')).Length | Should -Be 0
    (Get-Item -LiteralPath (Join-Path $skill 'assets/.keep') -Force).Length | Should -Be 0
    (Invoke-Float $sb @('doctor', '-Offline') -Environment $vars).ExitCode | Should -Be 0
  }

  It 'names a file of yours inside a copied skill without touching it, and ignores .DS_Store' {
    Set-Content -LiteralPath (Join-Path $skill 'mine.md') -Value 'my notes'
    Set-Content -LiteralPath (Join-Path $skill '.DS_Store') -Value 'finder'
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'only on this machine: skills/judgment-day/mine\.md \(use -Prune to delete it\)'
    $run.Text | Should -Not -Match '\.DS_Store'
    $run.Text | Should -Not -Match ([regex]::Escape($Arrow))
    Join-Path $skill 'mine.md' | Should -Exist
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment $vars
    $doctor.ExitCode | Should -Be 1
    $doctor.Text | Should -Match 'only on this machine: skills/judgment-day/mine\.md'
    $doctor.Text | Should -Not -Match 'differs: skills/judgment-day|\.DS_Store'
  }

  It 'puts back an edited file of the skill and keeps the files of yours beside it' {
    Add-Content -LiteralPath (Join-Path $skill 'SKILL.md') -Value 'edited by hand'
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Get-Content -Raw (Join-Path $skill 'SKILL.md') | Should -Not -Match 'edited by hand'
    Get-Content -Raw (Join-Path $skill 'mine.md') | Should -Match 'my notes'
    Join-Path $skill '.DS_Store' | Should -Exist
  }

  It 'deletes a file of yours only with -Prune, after a backup' {
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Prune') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'delete skills/judgment-day/mine\.md'
    Join-Path $skill 'mine.md' | Should -Not -Exist
    Join-Path $skill 'SKILL.md' | Should -Exist
    @(Get-ChildItem -Recurse -Force -Filter 'mine.md' (Join-Path $sb.Home 'backups')) | Should -Not -BeNullOrEmpty
    (Invoke-Float $sb @('doctor', '-Offline') -Environment $vars).ExitCode | Should -Be 0
  }

  It "updates a catalog skill in Gentle Shell's folder too" {
    (Read-TestJson (Join-Path $gentle 'skills/demo/.float-source.json'))['ref'] | Should -Be $sb.Refs[0]
    $run = Invoke-Float $sb @('skills', 'demo') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    (Read-TestJson (Join-Path $sb.Home 'skills/demo/.float-source.json'))['ref'] | Should -Be $sb.Refs[2]
    (Read-TestJson (Join-Path $gentle 'skills/demo/.float-source.json'))['ref'] | Should -Be $sb.Refs[2]
  }

  It "keeps the permissions of Gentle Shell's mcp.json" -Skip:$IsWindows {
    $file = Join-Path $gentle 'mcp.json'
    Write-TestJson $file ([ordered]@{ mcpServers = [ordered]@{} })
    [IO.File]::SetUnixFileMode($file, [IO.UnixFileMode] 'UserRead, UserWrite')
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars).ExitCode | Should -Be 0
    (Read-TestJson $file)['mcpServers'].Contains('codegraph') | Should -BeTrue
    [IO.File]::GetUnixFileMode($file) | Should -Be ([IO.UnixFileMode] 'UserRead, UserWrite')
  }
}

Describe 'Gentle Shell: what the repository dropped' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-dropped')
    $gentle = Join-Path $TestDrive 'gentle-dropped/gentle-home'
    $mcpFile = Join-Path $gentle 'mcp.json'
    # Servers set up in Gentle Shell by hand: context7 with other arguments than the
    # repository's, and one the repository never lists. Neither is float-ai's to remove.
    Write-TestJson $mcpFile ([ordered]@{ mcpServers = [ordered]@{ context7 = [ordered]@{ command = 'npx'; args = @('mine') }; mine = [ordered]@{ command = 'mine' } } })
    # A skill folder made by hand.
    New-Item -ItemType Directory -Force -Path (Join-Path $gentle 'skills/own') | Out-Null
    Set-Content -LiteralPath (Join-Path $gentle 'skills/own/SKILL.md') -Value "---`nname: own`n---`nmine"
    $vars = @{ FLOAT_GENTLE_DIR = $gentle }
    $local = Join-Path $sb.Repo 'float.local.json'
    $first = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
  }

  It "records the catalog skills and MCP servers it puts in Gentle Shell's folder, and none set up by hand" {
    $first.ExitCode | Should -Be 0 -Because $first.Text
    $installed = (Read-TestJson $local)['installed']
    @($installed['gentleSkills']) | Should -Contain 'demo'
    @($installed['gentleSkills']) | Should -Not -Contain 'own'
    @($installed['gentleMcp']) | Should -Contain 'codegraph'
    @($installed['gentleMcp']) | Should -Not -Contain 'context7'
    @($installed['gentleMcp']) | Should -Not -Contain 'mine'
  }

  It 'points out what the repository dropped from Gentle Shell, and removes nothing without -Prune' {
    $skills = Join-Path $sb.Repo 'manifest/skills.json'
    $manifest = Read-TestJson $skills
    $manifest['skills'] = @()
    Write-TestJson $skills $manifest
    $repoMcp = Join-Path $sb.Repo 'manifest/mcp.json'
    $mcp = Read-TestJson $repoMcp
    $mcp['mcpServers'].Remove('codegraph')
    $mcp['mcpServers'].Remove('context7')
    Write-TestJson $repoMcp $mcp
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'no longer in the repository: skill demo in Gentle Shell \(use -Prune to remove it\)'
    $run.Text | Should -Match 'no longer in the repository: mcp codegraph in Gentle Shell \(use -Prune to remove it\)'
    $run.Text | Should -Not -Match '(context7|mine|own) in Gentle Shell'
    Join-Path $gentle 'skills/demo/SKILL.md' | Should -Exist
    (Read-TestJson $mcpFile)['mcpServers'].Contains('codegraph') | Should -BeTrue
  }

  It 'counts them as differences in doctor' {
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment $vars
    $doctor.ExitCode | Should -Be 1
    $doctor.Text | Should -Match 'no longer in the repository: skill demo in Gentle Shell \(float-ai install -Prune removes it\)'
    $doctor.Text | Should -Match 'no longer in the repository: mcp codegraph in Gentle Shell'
  }

  It 'removes nothing with -Prune -DryRun' {
    (Invoke-Float $sb @('install', '-SkipPlugins', '-Prune', '-DryRun') -Environment $vars).ExitCode | Should -Be 0
    Join-Path $gentle 'skills/demo/SKILL.md' | Should -Exist
    (Read-TestJson $mcpFile)['mcpServers'].Contains('codegraph') | Should -BeTrue
  }

  It 'removes them with -Prune, after a backup, and leaves what was set up by hand' {
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Prune') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'removed skill demo from Gentle Shell'
    $run.Text | Should -Match 'removed mcp codegraph from Gentle Shell'
    Join-Path $gentle 'skills/demo' | Should -Not -Exist
    Join-Path $gentle 'skills/own/SKILL.md' | Should -Exist
    $servers = (Read-TestJson $mcpFile)['mcpServers']
    $servers.Contains('codegraph') | Should -BeFalse
    $servers['context7']['args'] | Should -Be @('mine')
    $servers.Contains('mine') | Should -BeTrue
    $backups = Join-Path $sb.Home 'backups'
    @(Get-ChildItem -Recurse -Force -Filter 'SKILL.md' $backups | Where-Object { $_.FullName -match 'gentle-home' -and $_.FullName -match 'demo' }) | Should -Not -BeNullOrEmpty
    @(Get-ChildItem -Recurse -Force -Filter 'mcp*.json' $backups | Where-Object { (Read-TestJson $_.FullName)['mcpServers'].Contains('codegraph') }) | Should -Not -BeNullOrEmpty
    $installed = (Read-TestJson $local)['installed']
    @($installed['gentleSkills']) | Should -Not -Contain 'demo'
    @($installed['gentleMcp']) | Should -Not -Contain 'codegraph'
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment $vars
    $doctor.ExitCode | Should -Be 0 -Because $doctor.Text
  }
}

Describe "Gentle AI's installer: its Claude Code edition, with float-ai's own on top" {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai')
    $installer = Join-Path $TestDrive 'gentle-ai/installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    $log = Join-Path $TestDrive 'gentle-ai/installer.log'
    $vars = @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_LOG = $log }
    $install = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $claudeMd = Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md')
    $settings = Read-TestJson (Join-Path $sb.Home 'settings.json')
    $doctor = Invoke-Float $sb @('doctor') -Environment $vars
    # The copy of the installer install keeps in the profile, for the hooks to call.
    $copy = [IO.Path]::GetFullPath((Join-Path $sb.Home 'float-ai/bin/gentle-ai.ps1'))
  }

  It 'installs without errors' {
    $install.ExitCode | Should -Be 0 -Because $install.Text
  }

  It "runs the installer for Claude Code's persona and skills in a staging folder, with no telemetry and no self-update" {
    $lines = Get-Content -LiteralPath $log
    $lines | Should -Contain 'args=install --agent claude-code --components persona,skills --persona gentleman'
    $lines | Should -Contain 'DO_NOT_TRACK=1'
    $lines | Should -Contain 'GENTLE_AI_NO_SELF_UPDATE=1'
    # The install's run (doctor runs it again, into a folder of its own).
    $first = { param($Name) $lines | Where-Object { $_.StartsWith("$Name=") } | Select-Object -First 1 }
    $stageHome = (& $first 'HOME') -replace '^HOME=', ''
    $stageHome | Should -Not -BeNullOrEmpty
    & $first 'USERPROFILE' | Should -Be "USERPROFILE=$stageHome"
    & $first 'CLAUDE_CONFIG_DIR' | Should -Be "CLAUDE_CONFIG_DIR=$(Join-Path $stageHome '.claude')"
    $stageHome | Should -Not -Be (Split-Path -Parent $sb.Home)
    Split-Path -Leaf $stageHome | Should -Match '^float-gentle-ai-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' -Because 'each run gets a folder no one can guess'
    Test-Path -LiteralPath $stageHome | Should -BeFalse -Because 'the staging folder is removed when float-ai ends'
  }

  It "calls a copy of the gentle-ai it ran, kept in the profile, in the hooks it takes" {
    $gentle = @($settings['hooks'].Values | ForEach-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] } | Where-Object { $_ -match 'gentle-ai' })
    $gentle.Count | Should -BeGreaterThan 0
    foreach ($command in $gentle) { $command.StartsWith("`"$copy`" ") | Should -BeTrue -Because $command }
    $copy | Should -Exist
    (Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash | Should -Be (Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash
  }

  It 'does not write the copy again when install runs with the same installer' {
    $old = [datetime]::new(2001, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
    [IO.File]::SetLastWriteTimeUtc($copy, $old)
    $again = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $again.ExitCode | Should -Be 0 -Because $again.Text
    [IO.File]::GetLastWriteTimeUtc($copy) | Should -Be $old
    $again.Text | Should -Not -Match 'float-ai[\\/]bin[\\/]gentle-ai'
  }

  It 'says what it would copy on -DryRun, and copies nothing' {
    $dry = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-dry')
    $run = Invoke-Float $dry @('install', '-SkipPlugins', '-DryRun') -Environment @{ FLOAT_GENTLE_AI = $installer }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'copy \S*gentle-ai\.ps1 to \S*float-ai[\\/]bin[\\/]gentle-ai\.ps1'
    Join-Path $dry.Home 'float-ai/bin/gentle-ai.ps1' | Should -Not -Exist
  }

  It "calls the installer itself in the hooks when its first copy cannot be written" {
    $blocked = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-blocked-copy')
    # A file where the copy's folder goes: the copy cannot be written.
    New-Item -ItemType Directory -Path (Join-Path $blocked.Home 'float-ai') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $blocked.Home 'float-ai/bin') -Value 'not a folder'
    $run = Invoke-Float $blocked @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "could not copy .*: Gentle AI's hooks run \S*gentle-ai\.ps1 until a copy can be written"
    $run.Text | Should -Not -Match 'keep the copy that is there'
    $hooks = (Read-TestJson (Join-Path $blocked.Home 'settings.json'))['hooks']
    $gentle = @($hooks.Values | ForEach-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] } | Where-Object { $_ -match 'gentle-ai' })
    $gentle.Count | Should -BeGreaterThan 0
    $quoted = '"' + [IO.Path]::GetFullPath($installer) + '" '
    foreach ($command in $gentle) { $command.StartsWith($quoted) | Should -BeTrue -Because $command }
  }

  It "names its copy plain gentle-ai when the installer's extension is not only letters and digits" {
    $odd = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-odd-ext')
    # A release name whose last dot is not an extension Windows runs a program by.
    $named = Join-Path $TestDrive 'gentle-ai-odd-ext/installer/gentle-ai_1.2.3_linux_amd64'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $named) | Out-Null
    if ($IsWindows) {
      # Windows runs a program under any name; .NET Framework's compiler makes one that runs the fake installer.
      $csc = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
      if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) { Set-ItResult -Skipped -Because 'no C# compiler to build a program with that name'; return }
      $source = Join-Path $TestDrive 'gentle-ai-odd-ext/stub.cs'
      $exe = Join-Path $TestDrive 'gentle-ai-odd-ext/stub.exe'
      # pwsh by name: a Store install's own path cannot be run from another program.
      Set-Content -LiteralPath $source -Value ('class P { static int Main(string[] a) { var i = new System.Diagnostics.ProcessStartInfo("pwsh", "-NoProfile -NonInteractive -File \"' + $installer.Replace('\', '\\') + '\" " + string.Join(" ", a)); i.UseShellExecute = false; var p = System.Diagnostics.Process.Start(i); p.WaitForExit(); return p.ExitCode; } }')
      & $csc /nologo "/out:$exe" $source | Out-Null
      Move-Item -LiteralPath $exe -Destination $named
    } else {
      Set-Content -LiteralPath $named -Value "#!/bin/sh`nexec pwsh -NoProfile -NonInteractive -File '$installer' `"`$@`""
      [IO.File]::SetUnixFileMode($named, [IO.UnixFileMode] 'UserRead, UserWrite, UserExecute')
    }
    $run = Invoke-Float $odd @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $named }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $oddCopy = [IO.Path]::GetFullPath((Join-Path $odd.Home 'float-ai/bin/gentle-ai'))
    @(Get-ChildItem -LiteralPath (Join-Path $odd.Home 'float-ai/bin') -Force | ForEach-Object Name) | Should -Be @('gentle-ai')
    $hooks = (Read-TestJson (Join-Path $odd.Home 'settings.json'))['hooks']
    $gentle = @($hooks.Values | ForEach-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] } | Where-Object { $_ -match 'gentle-ai' })
    $gentle.Count | Should -BeGreaterThan 0
    foreach ($command in $gentle) { $command.StartsWith("`"$oddCopy`" ") | Should -BeTrue -Because $command }
    $export = Invoke-Float $odd @('export') -Environment @{ FLOAT_GENTLE_AI = $named }
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $text = Get-Content -Raw (Join-Path $odd.Repo 'manifest/settings.json')
    $text | Should -Not -Match 'float-ai[\\/]+bin'
    $text.Contains((Split-Path -Parent $odd.Home).Replace('\', '\\')) | Should -BeFalse
  }

  It "keeps the installer's path out of the repository's settings when the hooks call it, whatever its name" {
    $renamedBox = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-renamed')
    $renamed = Join-Path $TestDrive 'gentle-ai-renamed/installer/Gentle-AI-dev.ps1'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $renamed) | Out-Null
    Copy-Item -LiteralPath $installer -Destination $renamed
    # A file where the copy's folder goes: the hooks call the installer itself.
    New-Item -ItemType Directory -Path (Join-Path $renamedBox.Home 'float-ai') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $renamedBox.Home 'float-ai/bin') -Value 'not a folder'
    $renamedVars = @{ FLOAT_GENTLE_AI = $renamed }
    $run = Invoke-Float $renamedBox @('install', '-SkipPlugins') -Environment $renamedVars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $hooks = (Read-TestJson (Join-Path $renamedBox.Home 'settings.json'))['hooks']
    $commands = @($hooks.Values | ForEach-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] })
    @($commands | Where-Object { $_.StartsWith('"' + [IO.Path]::GetFullPath($renamed) + '" ') }).Count | Should -BeGreaterThan 0
    $export = Invoke-Float $renamedBox @('export') -Environment $renamedVars
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $text = Get-Content -Raw (Join-Path $renamedBox.Repo 'manifest/settings.json')
    $text | Should -Not -Match 'Gentle-AI-dev'
    $text.Contains((Split-Path -Parent $renamedBox.Home).Replace('\', '\\')) | Should -BeFalse
    $text.Contains($TestDrive.Replace('\', '\\')) | Should -BeFalse
    $doctor = Invoke-Float $renamedBox @('doctor', '-Offline') -Environment $renamedVars
    $doctor.Text | Should -Not -Match 'Gentle-AI-dev\.ps1, which is not there'
  }

  It "keeps a renamed installer the hooks call out of export and names it on doctor once it is gone, without FLOAT_GENTLE_AI" {
    $gaiBox = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-gai')
    $gai = Join-Path $TestDrive 'gentle-ai-gai/installer/gai.ps1'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $gai) | Out-Null
    Copy-Item -LiteralPath $installer -Destination $gai
    # A file where the copy's folder goes: the hooks call the installer itself.
    New-Item -ItemType Directory -Path (Join-Path $gaiBox.Home 'float-ai') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $gaiBox.Home 'float-ai/bin') -Value 'not a folder'
    $run = Invoke-Float $gaiBox @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $gai }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $hooks = (Read-TestJson (Join-Path $gaiBox.Home 'settings.json'))['hooks']
    $commands = @($hooks.Values | ForEach-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] })
    @($commands | Where-Object { $_.StartsWith('"' + [IO.Path]::GetFullPath($gai) + '" ') }).Count | Should -BeGreaterThan 0
    # The app never sets FLOAT_GENTLE_AI: export and doctor run without it.
    $export = Invoke-Float $gaiBox @('export')
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $text = Get-Content -Raw (Join-Path $gaiBox.Repo 'manifest/settings.json')
    $text | Should -Not -Match 'gai\.ps1'
    $text | Should -Not -Match 'gentleAiPrograms'
    $text.Contains((Split-Path -Parent $gaiBox.Home).Replace('\', '\\')) | Should -BeFalse
    $text.Contains($TestDrive.Replace('\', '\\')) | Should -BeFalse
    Remove-Item -LiteralPath $gai -Force
    $doctor = Invoke-Float $gaiBox @('doctor', '-Offline')
    $doctor.Text | Should -Match "Gentle AI's hooks run \S*gai\.ps1, which is not there"
  }

  It "calls the copy in the hooks once a later install in the same run writes it" {
    $later = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-later-copy')
    $blocker = Join-Path $later.Home 'float-ai/bin'
    New-Item -ItemType Directory -Path (Join-Path $later.Home 'float-ai') -Force | Out-Null
    Set-Content -LiteralPath $blocker -Value 'not a folder'
    # The first install's MCP step clears the way, so the second install in the same run can write the copy.
    $shim = Join-Path $later.Shim 'claude.ps1'
    Set-Content -LiteralPath $shim -Value ("if (`$args[0] -eq 'mcp' -and (Test-Path -LiteralPath '$blocker' -PathType Leaf)) { Remove-Item -LiteralPath '$blocker' -Force }`n" + (Get-Content -Raw -LiteralPath $shim))
    $laterLog = Join-Path $TestDrive 'gentle-ai-later-copy/installer.log'
    # Setup and install, back to the menu, setup with the same choices and install, quit.
    $keys = Join-Keys @('Enter', 2, 'Enter', 'Enter', 9, 'Enter', 'Enter', 7, 'Escape')
    $run = Invoke-Float $later -Environment @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_LOG = $laterLog; FLOAT_KEYS = $keys; FLOAT_LINES = '40'; FLOAT_COLUMNS = '100' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    @(Get-Content -LiteralPath $laterLog | Where-Object { $_.StartsWith('args=') }) | Should -HaveCount 1 -Because 'both installs use the same run'
    $laterCopy = [IO.Path]::GetFullPath((Join-Path $later.Home 'float-ai/bin/gentle-ai.ps1'))
    $laterCopy | Should -Exist
    $hooks = (Read-TestJson (Join-Path $later.Home 'settings.json'))['hooks']
    $gentle = @($hooks.Values | ForEach-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] } | Where-Object { $_ -match 'gentle-ai' })
    $gentle.Count | Should -BeGreaterThan 0
    foreach ($command in $gentle) { $command.StartsWith("`"$laterCopy`" ") | Should -BeTrue -Because $command }
  }

  It "finds no hooks drift on doctor while its first copy cannot be written, and says why the hooks run the installer" {
    $still = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-still-blocked')
    New-Item -ItemType Directory -Path (Join-Path $still.Home 'float-ai') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $still.Home 'float-ai/bin') -Value 'not a folder'
    (Invoke-Float $still @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }).ExitCode | Should -Be 0
    $check = Invoke-Float $still @('doctor', '-Offline') -Environment @{ FLOAT_GENTLE_AI = $installer }
    $check.Text | Should -Not -Match 'settings\.hooks differs'
    @([regex]::Matches($check.Text, "Gentle AI's hooks run its installer \S*gentle-ai\.ps1 because its copy \S*float-ai[\\/]bin[\\/]gentle-ai\.ps1 is not there \(the next install writes it\)")) | Should -HaveCount 1
  }

  It "keeps a .cmd installer's extension in its copy" -Skip:(-not $IsWindows) {
    $cmdbox = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-cmd')
    $wrapper = Join-Path $TestDrive 'gentle-ai-cmd/installer/gentle-ai.cmd'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $wrapper) | Out-Null
    # pwsh by name: a Store install's own path cannot be run from cmd.
    Set-Content -LiteralPath $wrapper -Value "@pwsh -NoProfile -NonInteractive -File `"$installer`" %*"
    $run = Invoke-Float $cmdbox @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $wrapper }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $cmdCopy = [IO.Path]::GetFullPath((Join-Path $cmdbox.Home 'float-ai/bin/gentle-ai.cmd'))
    $cmdCopy | Should -Exist
    Join-Path $cmdbox.Home 'float-ai/bin/gentle-ai' | Should -Not -Exist
    $hooks = (Read-TestJson (Join-Path $cmdbox.Home 'settings.json'))['hooks']
    $gentle = @($hooks.Values | ForEach-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] } | Where-Object { $_ -match 'gentle-ai' })
    $gentle.Count | Should -BeGreaterThan 0
    foreach ($command in $gentle) { $command.StartsWith("`"$cmdCopy`" ") | Should -BeTrue -Because $command }
    $doctor = Invoke-Float $cmdbox @('doctor') -Environment @{ FLOAT_GENTLE_AI = $wrapper }
    $doctor.Text | Should -Not -Match 'gentle-ai\.cmd.*(missing|not there|not found)'
  }

  It 'replaces the copy whole when the installer changes, and leaves no temporary file' {
    $swap = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-swap')
    (Invoke-Float $swap @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }).ExitCode | Should -Be 0
    $newer = Join-Path $TestDrive 'gentle-ai-swap/newer/gentle-ai.ps1'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $newer) | Out-Null
    Set-Content -LiteralPath $newer -Value ((Get-Content -Raw -LiteralPath $installer) + "`n# a newer build`n")
    $run = Invoke-Float $swap @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $newer }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $swapCopy = Join-Path $swap.Home 'float-ai/bin/gentle-ai.ps1'
    (Get-FileHash -LiteralPath $swapCopy -Algorithm SHA256).Hash | Should -Be (Get-FileHash -LiteralPath $newer -Algorithm SHA256).Hash
    @(Get-ChildItem -LiteralPath (Join-Path $swap.Home 'float-ai/bin') -Force | ForEach-Object Name) | Should -Be @('gentle-ai.ps1')
  }

  It 'keeps the old copy whole and leaves no temporary file when the copy is in use' -Skip:(-not $IsWindows) {
    $busy = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-busy')
    (Invoke-Float $busy @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }).ExitCode | Should -Be 0
    $busyCopy = Join-Path $busy.Home 'float-ai/bin/gentle-ai.ps1'
    $before = (Get-FileHash -LiteralPath $busyCopy -Algorithm SHA256).Hash
    $newer = Join-Path $TestDrive 'gentle-ai-busy/newer/gentle-ai.ps1'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $newer) | Out-Null
    Set-Content -LiteralPath $newer -Value ((Get-Content -Raw -LiteralPath $installer) + "`n# a newer build`n")
    # Held open as Windows holds a running program: readable, not replaceable.
    $held = [IO.File]::Open($busyCopy, 'Open', 'Read', 'Read')
    try { $run = Invoke-Float $busy @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $newer } }
    finally { $held.Dispose() }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "keep the copy that is there"
    (Get-FileHash -LiteralPath $busyCopy -Algorithm SHA256).Hash | Should -Be $before
    @(Get-ChildItem -LiteralPath (Join-Path $busy.Home 'float-ai/bin') -Force | ForEach-Object Name) | Should -Be @('gentle-ai.ps1')
  }

  It "keeps the user's own hooks that call gentle-ai by name on export" {
    $own = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-export-own')
    (Invoke-Float $own @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }).ExitCode | Should -Be 0
    $path = Join-Path $own.Home 'settings.json'
    $settings = Read-TestJson $path
    $settings['hooks']['SessionEnd'] = @([ordered]@{ hooks = @([ordered]@{ type = 'command'; command = 'gentle-ai sdd-status --quiet' }) })
    Write-TestJson $path $settings
    $export = Invoke-Float $own @('export')
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $text = Get-Content -Raw (Join-Path $own.Repo 'manifest/settings.json')
    $text | Should -Match 'gentle-ai sdd-status --quiet'
    $text | Should -Not -Match 'float-ai[\\/]+bin'
    $text.Contains((Split-Path -Parent $own.Home).Replace('\', '\\')) | Should -BeFalse
  }

  It 'replaces a read-only copy when the installer changes' -Skip:(-not $IsWindows) {
    $ro = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-read-only')
    (Invoke-Float $ro @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }).ExitCode | Should -Be 0
    $roCopy = Join-Path $ro.Home 'float-ai/bin/gentle-ai.ps1'
    Set-ItemProperty -LiteralPath $roCopy -Name IsReadOnly -Value $true
    $newer = Join-Path $TestDrive 'gentle-ai-read-only/newer/gentle-ai.ps1'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $newer) | Out-Null
    Set-Content -LiteralPath $newer -Value ((Get-Content -Raw -LiteralPath $installer) + "`n# a newer build`n")
    Set-ItemProperty -LiteralPath $newer -Name IsReadOnly -Value $true
    $run = Invoke-Float $ro @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $newer }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Not -Match 'could not copy'
    (Get-FileHash -LiteralPath $roCopy -Algorithm SHA256).Hash | Should -Be (Get-FileHash -LiteralPath $newer -Algorithm SHA256).Hash
    (Get-Item -LiteralPath $roCopy).IsReadOnly | Should -BeFalse -Because 'the next update must be able to replace it'
  }

  It "drops a repository hook that calls gentle-ai by name for what Gentle AI's own hook already runs" {
    $dup = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-duplicate-hook')
    $manifest = Join-Path $dup.Repo 'manifest/settings.json'
    $repo = Read-TestJson $manifest
    if (-not $repo.Contains('hooks')) { $repo['hooks'] = [ordered]@{} }
    $repo['hooks']['Stop'] = @(@($repo['hooks']['Stop'] | Where-Object { $null -ne $_ }) + [ordered]@{ matcher = ''; hooks = @([ordered]@{ type = 'command'; command = 'gentle-ai review stop-hook --agent claude-code'; timeout = 60 }) })
    $repo['hooks']['SessionEnd'] = @([ordered]@{ hooks = @([ordered]@{ type = 'command'; command = 'gentle-ai sdd-status --quiet' }) })
    Write-TestJson $manifest $repo
    $run = Invoke-Float $dup @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $hooks = (Read-TestJson (Join-Path $dup.Home 'settings.json'))['hooks']
    $stop = @($hooks['Stop'] | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] } | Where-Object { $_ -match 'review stop-hook' })
    $stop.Count | Should -Be 1 -Because ($stop -join ' | ')
    $stop[0].StartsWith('"') | Should -BeTrue -Because "Gentle AI's own hook, by its path, is the one kept"
    @($hooks['SessionEnd'] | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] }) | Should -Contain 'gentle-ai sdd-status --quiet'
  }

  It "names only the missing copy on doctor when the copy install wrote is gone" {
    $gone = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-copy-gone')
    (Invoke-Float $gone @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }).ExitCode | Should -Be 0
    $goneCopy = Join-Path $gone.Home 'float-ai/bin/gentle-ai.ps1'
    Remove-Item -LiteralPath $goneCopy
    $doctor = Invoke-Float $gone @('doctor') -Environment @{ FLOAT_GENTLE_AI = $installer }
    $doctor.Text | Should -Match "Gentle AI's hooks run \S*gentle-ai\.ps1, which is not there"
    $doctor.Text | Should -Not -Match 'hooks differs'
    $doctor.Text | Should -Not -Match 'hooks run its installer'
  }

  It "keeps Gentle AI's hooks and this machine's paths out of the repository's settings on export" {
    $ex = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-export-hooks')
    (Invoke-Float $ex @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }).ExitCode | Should -Be 0
    $local = Join-Path $ex.Home 'float.local.json'
    if (Test-Path -LiteralPath $local) { (Read-TestJson $local).Contains('mcp') | Should -BeFalse }
    $export = Invoke-Float $ex @('export')
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $text = Get-Content -Raw (Join-Path $ex.Repo 'manifest/settings.json')
    $text | Should -Not -Match 'gentle-ai'
    $text | Should -Not -Match 'float-ai[\\/]+bin'
    $homeDir = Split-Path -Parent $ex.Home
    $text.Contains($homeDir) | Should -BeFalse
    $text.Contains($homeDir.Replace('\', '\\')) | Should -BeFalse
    $text.Contains($homeDir.Replace('\', '/')) | Should -BeFalse
    $hooks = (Read-TestJson (Join-Path $ex.Repo 'manifest/settings.json'))['hooks']
    $commands = @($hooks.Values | ForEach-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { [string] $_['command'] })
    @($commands | Where-Object { $_ -match 'codegraph' }).Count | Should -BeGreaterThan 0 -Because "float-ai's own hooks stay"
  }

  It "turns off Gentle AI's telemetry and self-update in the profile's env" {
    $settings['env']['DO_NOT_TRACK'] | Should -Be '1'
    $settings['env']['GENTLE_AI_NO_SELF_UPDATE'] | Should -Be '1'
  }

  It "runs the installer again with the persona chosen in the menu's second setup" {
    $menu = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-menu')
    $menuLog = Join-Path $TestDrive 'gentle-ai-menu/installer.log'
    # Setup with the Neutral persona and install, back to the menu, setup with Gentleman and install, quit.
    $keys = Join-Keys @('Enter', 2, 'Down', 'Enter', 'Enter', 9, 'Up', 'Enter', 'Enter', 7, 'Escape')
    $run = Invoke-Float $menu -Environment @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_LOG = $menuLog; FLOAT_KEYS = $keys; FLOAT_LINES = '40'; FLOAT_COLUMNS = '100' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $runs = @(Get-Content -LiteralPath $menuLog | Where-Object { $_.StartsWith('args=') })
    $runs | Should -Contain 'args=install --agent claude-code --components persona,skills --persona neutral'
    $runs[-1] | Should -Be 'args=install --agent claude-code --components persona,skills --persona gentleman'
    Get-Content -Raw (Join-Path $menu.Home 'CLAUDE.md') | Should -Match "Gentle AI's gentleman rules\."
  }

  It "keeps Gentle AI's rules out of the repository on export, so the next install has them once" {
    $ex = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-export')
    $exVars = @{ FLOAT_GENTLE_AI = $installer }
    (Invoke-Float $ex @('install', '-SkipPlugins') -Environment $exVars).ExitCode | Should -Be 0
    $export = Invoke-Float $ex @('export')
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $repoMd = Get-Content -Raw (Join-Path $ex.Repo 'claude/CLAUDE.md')
    $repoMd | Should -Not -Match 'gentle-ai:'
    $repoMd | Should -CMatch '^# float-ai'
    $again = Invoke-Float $ex @('install', '-SkipPlugins') -Environment $exVars
    $again.ExitCode | Should -Be 0 -Because $again.Text
    ([regex]::Matches((Get-Content -Raw (Join-Path $ex.Home 'CLAUDE.md')), '<!-- gentle-ai:persona -->')).Count | Should -Be 1
  }

  It "keeps Gentle AI's unmarked text above float-ai's heading out of the repository on export" {
    $ex = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-export-unmarked')
    $exVars = @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_UNMARKED = '1' }
    (Invoke-Float $ex @('install', '-SkipPlugins') -Environment $exVars).ExitCode | Should -Be 0
    $homeMd = Join-Path $ex.Home 'CLAUDE.md'
    $text = [IO.File]::ReadAllText($homeMd)
    $text | Should -Match "Gentle AI's unmarked preface\."
    # A rule added to float-ai's own part, so export takes the section back.
    [IO.File]::WriteAllText($homeMd, $text.Replace('<!-- float:end -->', "A rule of mine for the repository.`n<!-- float:end -->"))
    $export = Invoke-Float $ex @('export') -Environment $exVars
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $repoMd = Get-Content -Raw (Join-Path $ex.Repo 'claude/CLAUDE.md')
    $repoMd | Should -Match 'A rule of mine for the repository\.'
    $repoMd | Should -Not -Match 'unmarked preface|gentle-ai:|# Gentle AI'
    $repoMd | Should -CMatch '^# float-ai'
  }

  It "puts Gentle AI's rules in float-ai's section of CLAUDE.md, then float-ai's own" {
    $claudeMd | Should -Match "(?s)<!-- float:start -->.*<!-- gentle-ai:persona -->.*Gentle AI's gentleman rules\..*Run gentle-ai review assess\..*# float-ai.*## CodeGraph.*<!-- float:end -->"
    $claudeMd | Should -Not -Match "`r"
    $claudeMd | Should -Not -Match '## Organic Driven Development'
  }

  It "takes the installer's skills, shared files and agents as it wrote them" {
    Get-Content -Raw (Join-Path $sb.Home 'skills/judgment-day/SKILL.md') | Should -Match "Gentle AI's Claude Code judgment-day\."
    Join-Path $sb.Home 'skills/go-testing' | Should -Not -Exist -Because 'the installer writes it, but float-ai no longer takes it'
    Get-Content -Raw (Join-Path $sb.Home 'skills/_shared/skill-resolver.md') | Should -Match "Gentle AI's skill resolver\."
    foreach ($lens in 'review-risk', 'review-resilience', 'review-readability', 'review-reliability', 'review-refuter') {
      Get-Content -Raw (Join-Path $sb.Home "agents/$lens.md") | Should -Match "Gentle AI's $lens\."
    }
    $install.Text | Should -Not -Match ([regex]::Escape([string] [char] 0x25B2)) -Because 'nothing is missing'
    $judge = Get-Content -Raw (Join-Path $sb.Home 'agents/jd-judge-a.md')
    $judge | Should -Match "Gentle AI's judge A for Claude Code\."
    $judge | Should -Match '(?m)^tools: Read, Glob, Grep$'
    $judge | Should -Match '(?m)^model: opus$' -Because "this machine's model choice still applies"
    $lens = Get-Content -Raw (Join-Path $sb.Home 'agents/review-risk.md')
    $lens | Should -Match '(?m)^model: sonnet$'
    $lens | Should -Match '(?m)^effort: medium$' -Because "the preset chooses the review lenses' model too"
    Get-Content -Raw (Join-Path $sb.Home 'agents/review-refuter.md') | Should -Match '(?m)^model: opus$'
  }

  It 'keeps taking from the package what the installer does not write' {
    Get-Content -Raw (Join-Path $sb.Home 'skills/branch-pr/SKILL.md') | Should -Match "Gentle Shell's branch-pr\."
    Get-Content -Raw (Join-Path $sb.Home 'agents/gentle-ai-explore.md') | Should -Match '(?m)^name: gentle-ai-explore$'
  }

  It "keeps float-ai's output style and settings, and adds the installer's hooks but the telemetry ones" {
    Get-Content -Raw (Join-Path $sb.Home 'output-styles/gentleman.md') | Should -Not -Match "Gentle AI's output style"
    $commands = @($settings['hooks'].Values | ForEach-Object { $_ } | ForEach-Object { $_['hooks'] } | ForEach-Object { $_['command'] })
    $commands | Should -Contain "`"$copy`" review stop-hook --agent claude-code"
    $prompt = @($settings['hooks']['UserPromptSubmit'] | ForEach-Object { $_['hooks'] } | ForEach-Object { $_['command'] })
    $prompt | Should -Contain "`"$copy`" skill-registry refresh --quiet"
    @($prompt | Where-Object { $_ -match 'codegraph' }).Count | Should -BeGreaterThan 0 -Because "float-ai's own prompt hook comes first and stays"
    @($commands | Where-Object { $_ -match 'telemetry' }) | Should -HaveCount 0
    $settings['hooks'].Contains('SubagentStop') | Should -BeFalse
    @($settings['hooks']['Stop']) | Should -HaveCount 1
    @($commands | Where-Object { $_ -match 'codegraph' }).Count | Should -BeGreaterThan 0 -Because "float-ai's own hooks stay"
  }

  It "keeps this machine's permission mode and output style over the installer's" {
    $repo = Read-TestJson (Join-Path $sb.Repo 'manifest/settings.json')
    "$($settings['permissions']['defaultMode'])" | Should -Be "$($repo['permissions']['defaultMode'])"
    $settings['outputStyle'] | Should -Be 'Gentleman'
  }

  It 'adds nothing twice when install runs again' {
    $again = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $again.ExitCode | Should -Be 0 -Because $again.Text
    $twice = Read-TestJson (Join-Path $sb.Home 'settings.json')
    @($twice['hooks']['Stop']) | Should -HaveCount 1
    @($twice['hooks']['SessionStart']) | Should -HaveCount 1
    ([regex]::Matches((Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md')), '<!-- gentle-ai:persona -->')).Count | Should -Be 1
  }

  It 'runs no installer for a project, and gives it neither its rules nor /rdd' {
    $project = Join-Path $TestDrive 'gentle-ai/project'
    New-Item -ItemType Directory -Force -Path $project | Out-Null
    $projectLog = Join-Path $TestDrive 'gentle-ai/project.log'
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Project', $project) -Environment @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_LOG = $projectLog }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Test-Path -LiteralPath $projectLog | Should -BeFalse
    $run.Text | Should -Not -Match "Gentle AI's installer"
    Join-Path $project '.claude/commands/rdd.md' | Should -Not -Exist
    Get-Content -Raw (Join-Path $project '.claude/CLAUDE.md') | Should -Not -Match 'gentle-ai:persona'
  }

  It 'installs the /rdd command' {
    Get-Content -Raw (Join-Path $sb.Home 'commands/rdd.md') | Should -Match 'gentle-ai review mode \$ARGUMENTS'
  }

  It 'finds nothing to change on doctor right after' {
    $doctor.ExitCode | Should -Be 0 -Because $doctor.Text
  }

  # Last: it deletes the copy.
  It "says on doctor that a Gentle AI hook's program is gone when its copy is deleted" {
    Remove-Item -LiteralPath $copy -Force
    $gone = Invoke-Float $sb @('doctor', '-Offline') -Environment $vars
    $gone.ExitCode | Should -Be 1 -Because $gone.Text
    @([regex]::Matches($gone.Text, "Gentle AI's hooks run \S*float-ai[\\/]bin[\\/]gentle-ai\.ps1, which is not there")) | Should -HaveCount 1
  }
}

Describe "Gentle AI's long rules: files Claude reads when they apply" {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'rules')
    $installer = Join-Path $TestDrive 'rules/installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    $vars = @{ FLOAT_GENTLE_AI = $installer }
    $onDemand = @((Read-TestJson (Join-Path $sb.Repo 'manifest/gentle.json'))['installer']['onDemand'])
    $install = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $claudeMd = Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md')
    $rules = Join-Path $sb.Home 'float-ai/rules'
  }

  It 'keeps every listed section out of CLAUDE.md, whole and in one file only' {
    $install.ExitCode | Should -Be 0 -Because $install.Text
    $texts = @{}
    foreach ($entry in $onDemand) { $texts[$entry['file']] = Get-Content -Raw (Join-Path $rules $entry['file']) }
    foreach ($entry in $onDemand) {
      foreach ($heading in $entry['sections']) {
        $claudeMd.Contains("The text of [$heading].") | Should -BeFalse -Because "$heading is read on demand"
        foreach ($file in $texts.Keys) { $texts[$file].Contains("$heading`n`nThe text of [$heading].") | Should -Be ($file -eq $entry['file']) -Because "$heading in $file" }
      }
    }
  }

  It "keeps what is not listed in CLAUDE.md, with Gentle AI's marks in pairs" {
    $claudeMd | Should -Match 'Run gentle-ai review assess\.'
    $claudeMd | Should -Match "Gentle AI's gentleman rules\."
    foreach ($part in 'persona', 'orchestrator') {
      [regex]::Matches($claudeMd, "<!-- gentle-ai:$part -->").Count | Should -Be 1
      [regex]::Matches($claudeMd, "<!-- /gentle-ai:$part -->").Count | Should -Be 1
    }
  }

  It 'does not take a line of a fenced block for a heading' {
    $last = $onDemand[-1]['file']
    Get-Content -Raw (Join-Path $rules $last) | Should -Match '# not a heading'
    $claudeMd | Should -Not -Match '# not a heading'
  }

  It 'says in CLAUDE.md when to read each file, by its full path, above its own rules' {
    foreach ($entry in $onDemand) {
      $path = [IO.Path]::GetFullPath((Join-Path $rules $entry['file'])).Replace('\', '/')
      $row = "| $($entry['when']) | ``$path`` |"
      $claudeMd.Contains($row) | Should -BeTrue -Because $row
      $claudeMd.IndexOf($row) | Should -BeLessThan $claudeMd.IndexOf("`n# float-ai")
    }
  }

  It 'lets Claude read them without asking, in the Claude Code folder this machine uses' {
    # As Claude Code writes a path: ~/ for the home folder, // for the root of the disk.
    $full = [IO.Path]::GetFullPath($rules).Replace('\', '/')
    $userHome = [IO.Path]::GetFullPath([Environment]::GetFolderPath('UserProfile')).Replace('\', '/')
    $wanted = if ($full.StartsWith("$userHome/")) { '~' + $full.Substring($userHome.Length) } else { '/' + ($full -replace '^([A-Za-z]):', { '/' + $_.Groups[1].Value.ToLowerInvariant() }) }
    (Read-TestJson (Join-Path $sb.Home 'settings.json'))['permissions']['allow'] | Should -Contain "Read($wanted/**)"
  }

  It 'keeps when to delegate and the review trigger in CLAUDE.md, and loads test-first for any change' {
    foreach ($heading in '### Delegation Triggers', '## Entry rule', '### Task Size') { @($onDemand | ForEach-Object { $_['sections'] }) | Should -Not -Contain $heading }
    ($onDemand | Where-Object { $_['sections'] -contains '### Organic Driven Development' })['when'] | Should -Match "whatever the task's size"
  }

  It 'takes neither the table nor the permission into the repository on export' {
    $copy = New-FloatSandbox (Join-Path $TestDrive 'rules-export')
    [void] (Invoke-Float $copy @('install', '-SkipPlugins') -Environment $vars)
    $file = Join-Path $copy.Home 'CLAUDE.md'
    # Without float-ai's heading, export finds Gentle AI's parts by their marks.
    [IO.File]::WriteAllText($file, ([IO.File]::ReadAllText($file) -replace '(?m)^# float-ai\r?$', '# mine'))
    $run = Invoke-Float $copy @('export') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $taken = Get-Content -Raw (Join-Path $copy.Repo 'claude/CLAUDE.md')
    $taken | Should -Match '# mine'
    $taken | Should -Not -Match 'float-ai/rules|kept in files'
    Get-Content -Raw (Join-Path $copy.Repo 'manifest/settings.json') | Should -Not -Match 'float-ai/rules'
  }

  It 'gives a project neither the files nor the permission' {
    $project = Join-Path $TestDrive 'rules-project'
    New-Item -ItemType Directory -Path $project -Force | Out-Null
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Project', $project) -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $project '.claude/float-ai/rules' | Should -Not -Exist
    Get-Content -Raw (Join-Path $project '.claude/settings.json') | Should -Not -Match 'float-ai/rules'
  }

  It 'changes nothing on a second install, and doctor finds nothing to say about them' {
    $again = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $again.Text | Should -Not -Match 'float-ai/rules|copy CLAUDE\.md|no longer have these sections'
    (Invoke-Float $sb @('doctor') -Environment $vars).Text | Should -Not -Match 'float-ai/rules|: CLAUDE\.md|no longer have these sections'
  }

  It 'names a file that is missing, changed or no longer used in doctor, and install fixes them, the last one with -Prune' {
    $files = @($onDemand | ForEach-Object { $_['file'] })
    Remove-Item -LiteralPath (Join-Path $rules $files[0])
    Add-Content -LiteralPath (Join-Path $rules $files[1]) -Value 'edited'
    Set-Content -LiteralPath (Join-Path $rules 'old.md') -Value 'old'
    $doctor = Invoke-Float $sb @('doctor') -Environment $vars
    $doctor.ExitCode | Should -Be 1
    $doctor.Text | Should -Match "missing on this machine: float-ai/rules/$([regex]::Escape($files[0]))"
    $doctor.Text | Should -Match "differs: float-ai/rules/$([regex]::Escape($files[1]))"
    $doctor.Text | Should -Match 'only on this machine: float-ai/rules/old\.md'
    $dry = Invoke-Float $sb @('install', '-SkipPlugins', '-DryRun', '-Prune') -Environment $vars
    $dry.Text | Should -Match 'delete float-ai/rules/old\.md'
    Join-Path $rules 'old.md' | Should -Exist
    Join-Path $rules $files[0] | Should -Not -Exist
    $plain = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $plain.Text | Should -Match 'only on this machine: float-ai/rules/old\.md \(use -Prune to delete it\)'
    Join-Path $rules 'old.md' | Should -Exist
    [void] (Invoke-Float $sb @('install', '-SkipPlugins', '-Prune') -Environment $vars)
    Join-Path $rules $files[0] | Should -Exist
    Get-Content -Raw (Join-Path $rules $files[1]) | Should -Not -Match 'edited'
    Join-Path $rules 'old.md' | Should -Not -Exist
  }

  It 'keeps a section Gentle AI renamed in CLAUDE.md, and install and doctor name it' {
    $heading = $onDemand[0]['sections'][0]
    $other = New-FloatSandbox (Join-Path $TestDrive 'rules-renamed')
    $renamed = @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_RENAMED = $heading }
    $run = Invoke-Float $other @('install', '-SkipPlugins') -Environment $renamed
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $name = [regex]::Escape(($heading -replace '^#+ ', ''))
    $run.Text | Should -Match "no longer have these sections, which float-ai keeps out of CLAUDE\.md: $name\. "
    (Get-Content -Raw (Join-Path $other.Home 'CLAUDE.md')).Contains("The text of [$heading].") | Should -BeTrue
    (Invoke-Float $other @('doctor') -Environment $renamed).Text | Should -Match "no longer have these sections, which float-ai keeps out of CLAUDE\.md: $name\. "
  }

  It 'leaves the files alone while Gentle AI''s installer fails' {
    $before = @(Get-ChildItem -LiteralPath $rules | ForEach-Object Name)
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_FAIL = '1' }
    $run.Text | Should -Not -Match 'float-ai/rules'
    @(Get-ChildItem -LiteralPath $rules | ForEach-Object Name) | Should -Be $before
  }
}

Describe "Gentle AI's installer missing or failing" {
  It "installs float-ai's rules alone and says why, when the package has no installer" {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'no-installer')
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "Gentle AI's installer \(gentle-ai\) was not found"
    $text = Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md')
    $text | Should -Match '(?s)<!-- float:start -->.*# float-ai.*<!-- float:end -->'
    $text | Should -Not -Match 'gentle-ai:persona'
    $text | Should -Match '(?s)# float-ai.*## Safety.*Never commit unless the user asks.*### Remote operations.*<!-- float:end -->' -Because "float-ai's safety rules do not depend on the installer"
    $text | Should -Match 'AI attribution'
    $text | Should -Match '(?s)## Prototypes.*`design/<topic>/`.*built-in browser.*Design artifact.*<!-- float:end -->' -Because "float-ai's prototype rule does not depend on the installer"
    $env = (Read-TestJson (Join-Path $sb.Home 'settings.json'))['env']
    $env.Contains('DO_NOT_TRACK') | Should -BeFalse -Because 'without the installer there is nothing of it to turn off'
    $env.Contains('GENTLE_AI_NO_SELF_UPDATE') | Should -BeFalse
    Join-Path $sb.Home 'skills/skill-registry' | Should -Not -Exist
    $run.Text | Should -Not -Match 'Gentle Shell has no skills/skill-registry'
    Get-Content -Raw (Join-Path $sb.Home 'skills/judgment-day/SKILL.md') | Should -Match "Gentle Shell's judgment-day\." -Because 'the package still gives its own'
  }

  It "says the installer failed, with its last line, and keeps going without it" {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'failing-installer')
    $installer = Join-Path $TestDrive 'failing-installer/installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_FAIL = '1' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "Gentle AI's installer .*gentle-ai\.ps1 failed \(exit 3: install failed: boom\)"
    Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md') | Should -Not -Match 'gentle-ai:persona'
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_FAIL = '1' }
    $doctor.Text | Should -Match "Gentle AI's installer .*gentle-ai\.ps1 failed \(exit 3: install failed: boom\)"
  }

  It 'says the installer failed when there is no Gentle Shell package too' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'failing-no-package')
    $installer = Join-Path $TestDrive 'failing-no-package/installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    # A first install with everything there, so nothing from the package is missing afterwards.
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer }).ExitCode | Should -Be 0
    $vars = @{ FLOAT_GENTLE_PACKAGE = $null; FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_FAIL = '1' }
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "Gentle AI's installer .*gentle-ai\.ps1 failed \(exit 3: install failed: boom\)"
    (Invoke-Float $sb @('doctor', '-Offline') -Environment $vars).Text | Should -Match "Gentle AI's installer .*gentle-ai\.ps1 failed"
  }

  It 'warns and finishes when the installer writes a settings.json that is not JSON' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'bad-settings-installer')
    $installer = Join-Path $TestDrive 'bad-settings-installer/installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_BAD_SETTINGS = '1' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "Gentle AI's installer .*gentle-ai\.ps1 could not be used \(.*settings\.json"
    Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md') | Should -Not -Match 'gentle-ai:persona'
    Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md') | Should -Match '# float-ai'
  }

  It 'stops an installer that does not finish in time, warns and finishes' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'hanging-installer')
    $installer = Join-Path $TestDrive 'hanging-installer/installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_HANG = '1'; FLOAT_GENTLE_AI_TIMEOUT = '3' }
    $watch.Stop()
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "Gentle AI's installer .*gentle-ai\.ps1 did not finish in 3 s and was stopped"
    $watch.Elapsed.TotalSeconds | Should -BeLessThan 120
    Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md') | Should -Match '# float-ai'
  }

  It 'names an agent the installer was expected to write and did not' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'partial-installer')
    $installer = Join-Path $TestDrive 'partial-installer/installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_AI = $installer; FLOAT_TEST_GENTLE_AI_SKIP = 'review-refuter' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'Gentle Shell has no agents/review-refuter\.md that Claude Code can use'
    Join-Path $sb.Home 'agents/review-risk.md' | Should -Exist
  }

  It 'finds the newest installer the package carries' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'packaged-installer')
    $name = if ($IsWindows) { 'gentle-ai.exe' } else { 'gentle-ai' }
    foreach ($version in 'v5.1.0', 'v5.10.0', 'v5.9.2') {
      $dir = Join-Path $sb.GentlePackage ".gentle-ai/$version"
      New-Item -ItemType Directory -Force -Path $dir | Out-Null
      Set-Content -LiteralPath (Join-Path $dir $name) -Value ''
    }
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-DryRun')
    # An empty file is no program: the run says the newest one failed.
    $run.Text | Should -Match "Gentle AI's installer \S*v5\.10\.0\S* failed"
    $run.Text | Should -Not -Match 'was not found'
  }
}

Describe 'Gentle Shell found without FLOAT_GENTLE_PACKAGE' {
  It 'takes the gentle-pi package npm installed for the whole machine' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'npm-found')
    New-GentlePackage (Join-Path $sb.NpmRoot 'gentle-pi')
    $vars = @{ FLOAT_GENTLE_PACKAGE = $null }
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    foreach ($file in 'skills/judgment-day/SKILL.md', 'skills/work-unit-commits/SKILL.md', 'agents/jd-judge-a.md', 'agents/jd-judge-b.md', 'agents/jd-fix-agent.md', 'agents/gentle-ai-worker.md') {
      Join-Path $sb.Home $file | Should -Exist
    }
    $run.Text | Should -Not -Match 'Gentle Shell was not found|npm install -g gentle-pi'
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment $vars
    $doctor.Text | Should -Not -Match 'Gentle Shell was not found|npm install -g gentle-pi|missing on this machine'
  }

  It 'leaves out a gentle-pi folder whose package.json names another package' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'npm-other')
    $other = Join-Path $sb.NpmRoot 'gentle-pi'
    New-GentlePackage $other
    Write-TestJson (Join-Path $other 'package.json') ([ordered]@{ name = 'not-gentle'; version = '1.0.0' })
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_PACKAGE = $null }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $sb.Home 'agents/jd-judge-a.md' | Should -Not -Exist
    $run.Text | Should -Match 'npm install -g gentle-pi'
  }

  It 'takes the package FLOAT_GENTLE_PACKAGE names over the one npm installed' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'npm-override')
    $npm = Join-Path $sb.NpmRoot 'gentle-pi'
    New-GentlePackage $npm
    [IO.File]::WriteAllText((Join-Path $npm 'skills/work-unit-commits/SKILL.md'), "---`nname: gentle-ai-work-unit-commits`ndescription: `"Trigger: commits.`"`n---`n`nnpm's own work-unit-commits.`n")
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $skill = Get-Content -Raw (Join-Path $sb.Home 'skills/work-unit-commits/SKILL.md')
    $skill | Should -Match "Gentle Shell's work-unit-commits"
    $skill | Should -Not -Match "npm's own"
  }

  It 'runs a gentle-ai on PATH without a package, and the one FLOAT_GENTLE_AI names over it' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-ai-path')
    $onPath = Join-Path $TestDrive 'gentle-ai-path/path-bin/gentle-ai.ps1'
    New-GentleAiInstaller $onPath
    $sep = [IO.Path]::PathSeparator
    $vars = @{ FLOAT_GENTLE_PACKAGE = $null; PATH = (Split-Path -Parent $onPath) + $sep + $sb.Shim + $sep + $script:TestPath }
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    # Its rules and hooks are installed; its skills and agents, as with FLOAT_GENTLE_AI, only with the package.
    Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md') | Should -Match "Gentle AI's (neutral|gentleman) rules"
    # It may be a launcher that needs the files beside it: the hooks call it where it is.
    Join-Path $sb.Home 'float-ai/bin/gentle-ai.ps1' | Should -Not -Exist
    Get-Content -Raw (Join-Path $sb.Home 'settings.json') | Should -Match 'path-bin[\\/]+gentle-ai\.ps1'
    (Invoke-Float $sb @('doctor', '-Offline') -Environment $vars).Text | Should -Not -Match "Gentle AI's hooks run its installer"
    $run.Text | Should -Not -Match 'npm install -g gentle-pi'
    $run.Text | Should -Match 'Gentle Shell was not found, so these were not installed'
    $override = Join-Path $TestDrive 'gentle-ai-path/override/gentle-ai.ps1'
    New-GentleAiInstaller $override
    Add-Content -LiteralPath $override -Value '# the override'
    $vars['FLOAT_GENTLE_AI'] = $override
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars).ExitCode | Should -Be 0
    Get-Content -Raw (Join-Path $sb.Home 'float-ai/bin/gentle-ai.ps1') | Should -Match '# the override'
  }

  It 'says in one line how to get Gentle Shell when neither its package nor gentle-ai is found, and installs the rest' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-none')
    $vars = @{ FLOAT_GENTLE_PACKAGE = $null }
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $hint = "Gentle Shell (npm package gentle-pi) was not found, so Gentle AI's review, Judgment Day and agents are not installed: get it with npm install -g gentle-pi"
    ([regex]::Matches($run.Text, [regex]::Escape($hint))).Count | Should -Be 1 -Because $run.Text
    $run.Text | Should -Not -Match "Gentle AI's installer \(gentle-ai\) was not found"
    Get-Content -Raw (Join-Path $sb.Home 'CLAUDE.md') | Should -Match '# float-ai'
    Join-Path $sb.Home 'skills/demo/SKILL.md' | Should -Exist
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment $vars
    ([regex]::Matches($doctor.Text, [regex]::Escape($hint))).Count | Should -Be 1 -Because $doctor.Text
  }
}

Describe 'Gentle Shell missing or out of scope' {
  It 'copies nothing without a package, names what is missing, and keeps what an earlier install copied' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'no-gentle')
    New-Item -ItemType Directory -Force -Path (Join-Path $sb.Home 'skills/judgment-day') | Out-Null
    Set-Content -LiteralPath (Join-Path $sb.Home 'skills/judgment-day/SKILL.md') -Value "---`nname: judgment-day`n---`nan earlier copy"
    $none = @{ FLOAT_GENTLE_PACKAGE = $null }
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Prune') -Environment $none
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'Gentle Shell was not found, so these were not installed: [^\n]*skills/chained-pr, '
    $run.Text | Should -Match 'not installed: [^\n]*skills/work-unit-commits'
    $run.Text | Should -Match 'agents/jd-fix-agent\.md'
    $run.Text | Should -Not -Match 'not installed: [^\n]*skills/judgment-day'
    $run.Text | Should -Not -Match 'only on this machine: skills/judgment-day'
    Get-Content -Raw (Join-Path $sb.Home 'skills/judgment-day/SKILL.md') | Should -Match 'an earlier copy'
    Join-Path $sb.Home 'agents/jd-judge-a.md' | Should -Not -Exist
    (Invoke-Float $sb @('doctor', '-Offline') -Environment $none).Text | Should -Match 'Gentle Shell was not found, so these were not installed'
  }

  It "leaves a Gentle Shell mcp.json that is not valid JSON alone, with a warning, in install and doctor" {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-bad-mcp')
    $gentle = Join-Path $TestDrive 'gentle-bad-mcp/gentle-home'
    New-Item -ItemType Directory -Force -Path $gentle | Out-Null
    Set-Content -LiteralPath (Join-Path $gentle 'mcp.json') -Value '{ bad' -NoNewline
    $vars = @{ FLOAT_GENTLE_DIR = $gentle }
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'mcp\.json is not valid: its MCP servers were left as they are'
    Get-Content -Raw (Join-Path $gentle 'mcp.json') | Should -Be '{ bad'
    $doctor = Invoke-Float $sb @('doctor', '-Offline') -Environment $vars
    $doctor.Text | Should -Match 'mcp\.json is not valid'
  }

  It 'converts an agent whatever the shape of its tools list, and leaves out one with no tool Claude Code knows' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-agents')
    $agents = Join-Path $sb.GentlePackage 'assets/agents'
    # A list at column 0 with CRLF line endings, no tools key (every tool), and only unknown tools.
    [IO.File]::WriteAllText((Join-Path $agents 'jd-judge-a.md'), "---`r`nname: jd-judge-a`r`ndescription: Judge.`r`ntools:`r`n- read`r`n- bash`r`n---`r`n`r`nBody.`r`n")
    [IO.File]::WriteAllText((Join-Path $agents 'jd-judge-b.md'), "---`nname: jd-judge-b`ndescription: Judge.`n---`n`nBody.`n")
    [IO.File]::WriteAllText((Join-Path $agents 'jd-fix-agent.md'), "---`nname: jd-fix-agent`ndescription: Fixer.`ntools: [codemode]`n---`n`nBody.`n")
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $a = [IO.File]::ReadAllText((Join-Path $sb.Home 'agents/jd-judge-a.md'))
    $a | Should -Match '(?m)^tools: Read, Bash$'
    $a | Should -Not -Match '(?m)^- '
    $a.Contains("`r") | Should -BeFalse
    $b = [IO.File]::ReadAllText((Join-Path $sb.Home 'agents/jd-judge-b.md'))
    $b | Should -Not -Match '(?m)^tools:'
    $b | Should -Match '(?m)^model: sonnet$'
    Join-Path $sb.Home 'agents/jd-fix-agent.md' | Should -Not -Exist
    $run.Text | Should -Match 'Gentle Shell has no agents/jd-fix-agent\.md that Claude Code can use'
  }

  It 'warns when the package it was given is not there' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-gone')
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment @{ FLOAT_GENTLE_PACKAGE = (Join-Path $TestDrive 'gentle-gone/nowhere') }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'Gentle Shell was not found at'
    Join-Path $sb.Home 'agents/jd-judge-a.md' | Should -Not -Exist
  }

  It "leaves Gentle Shell's folder alone for a project" {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-project')
    $project = Join-Path $TestDrive 'gentle-project/app'
    $gentle = Join-Path $TestDrive 'gentle-project/gentle-home'
    New-Item -ItemType Directory -Force -Path $project, $gentle | Out-Null
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Project', $project) -Environment @{ FLOAT_GENTLE_DIR = $gentle }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $gentle 'skills' | Should -Not -Exist
    Join-Path $gentle 'mcp.json' | Should -Not -Exist
  }
}

Describe 'commands of your own' {
  It 'leaves a command float-ai does not ship alone: no warning, -Prune keeps it, export does not take it' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'own-command')
    $own = Join-Path $sb.Home 'commands/own.md'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $own) | Out-Null
    Set-Content -LiteralPath $own -Value 'My own command.'
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-Prune')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Not -Match 'commands/own\.md'
    $own | Should -Exist
    Join-Path $sb.Home 'commands/rdd.md' | Should -Exist
    (Invoke-Float $sb @('doctor', '-Offline')).Text | Should -Not -Match 'commands/own\.md'
    (Invoke-Float $sb @('export')).ExitCode | Should -Be 0
    Join-Path $sb.Repo 'claude/commands/own.md' | Should -Not -Exist
    Join-Path $sb.Repo 'claude/commands/rdd.md' | Should -Exist
  }

  It "keeps a repository command float-ai does not ship on export, without calling it gone" {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'repo-command')
    $deploy = Join-Path $sb.Repo 'claude/commands/deploy.md'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $deploy) | Out-Null
    Set-Content -LiteralPath $deploy -Value 'The repository deploy command.'
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $export = Invoke-Float $sb @('export')
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $export.Text | Should -Not -Match 'commands/deploy\.md'
    Get-Content -Raw $deploy | Should -Match 'The repository deploy command\.'
    Join-Path $sb.Repo 'claude/commands/rdd.md' | Should -Exist
  }
}

Describe 'after the renames from batrix and poly' {
  It 'takes over the CLAUDE.md section a batrix install marked and keeps your own text' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'renamed-section')
    $claudeMd = Join-Path $sb.Home 'CLAUDE.md'
    $note = '<!-- batrix manages this section and replaces it on install. Write your own rules outside it. -->'
    [IO.File]::WriteAllText($claudeMd, "# My rules`n`nAlways be kind.`n`n<!-- float:start -->`n$note`n# batrix-ai`nold rules`n<!-- float:end -->`n")
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $text = [IO.File]::ReadAllText($claudeMd)
    $text | Should -Match 'Always be kind'
    $text | Should -Not -Match 'batrix|old rules'
    ([regex]::Matches($text, '<!-- float:start -->')).Count | Should -Be 1
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }

  It 'takes over the CLAUDE.md section a poly install marked poly: and writes it as float:' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'renamed-poly-section')
    $claudeMd = Join-Path $sb.Home 'CLAUDE.md'
    $note = '<!-- poly manages this section and replaces it on install. Write your own rules outside it. -->'
    [IO.File]::WriteAllText($claudeMd, "# My rules`n`nAlways be kind.`n`n<!-- poly:start -->`n$note`n# Polymate`nold rules`n<!-- poly:end -->`n")
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $text = [IO.File]::ReadAllText($claudeMd)
    $text | Should -Match 'Always be kind'
    $text | Should -Not -Match 'poly:|poly manages|Polymate|old rules'
    ([regex]::Matches($text, '<!-- float:start -->')).Count | Should -Be 1
    ([regex]::Matches($text, '<!-- float:end -->')).Count | Should -Be 1
    (Invoke-Float $sb @('doctor', '-Offline')).ExitCode | Should -Be 0
  }

  It 'reads the choices a poly install saved in poly.local.json and saves them in float.local.json, never in poly.local.json' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'renamed-choices')
    $state = Join-Path $TestDrive 'renamed-choices/app-data/kit'
    New-Item -ItemType Directory -Force -Path $state | Out-Null
    $former = Join-Path $state 'poly.local.json'
    Write-TestJson $former ([ordered]@{ language = 'en'; persona = 'neutral' })
    $before = [IO.File]::ReadAllText($former)
    $vars = @{ FLOAT_STATE_DIR = $state }
    $choices = ((Invoke-Float $sb @('api', 'state') -Environment $vars).Text | ConvertFrom-Json -AsHashtable)['choices']
    $choices['persona'] | Should -Be 'neutral'
    Join-Path $state 'float.local.json' | Should -Not -Exist
    $file = Join-Path $TestDrive 'renamed-choices/choices.json'
    Write-TestJson $file $choices
    $run = Invoke-Float $sb @('api', 'save', $file) -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    (Read-TestJson (Join-Path $state 'float.local.json'))['persona'] | Should -Be 'neutral'
    [IO.File]::ReadAllText($former) | Should -Be $before
  }

  It 'reads the newer of float.local.json and poly.local.json: float-ai was the name before poly too' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'renamed-choices-both')
    Write-TestJson (Join-Path $sb.Repo 'poly.local.json') ([ordered]@{ language = 'en'; persona = 'neutral' })
    Write-TestJson (Join-Path $sb.Repo 'float.local.json') ([ordered]@{ language = 'en'; persona = 'gentleman' })
    $old = [datetime]::new(2001, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
    [IO.File]::SetLastWriteTimeUtc((Join-Path $sb.Repo 'poly.local.json'), $old)
    $choices = ((Invoke-Float $sb @('api', 'state')).Text | ConvertFrom-Json -AsHashtable)['choices']
    $choices['persona'] | Should -Be 'gentleman'
    # Left from before the kit was called poly.
    [IO.File]::SetLastWriteTimeUtc((Join-Path $sb.Repo 'float.local.json'), $old.AddYears(-1))
    $choices = ((Invoke-Float $sb @('api', 'state')).Text | ConvertFrom-Json -AsHashtable)['choices']
    $choices['persona'] | Should -Be 'neutral'
  }

  It 'counts a skill whose source marker has the name poly gave it as installed by float-ai' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'renamed-marker')
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $skill = Join-Path $sb.Home 'skills/demo'
    Move-Item -LiteralPath (Join-Path $skill '.float-source.json') -Destination (Join-Path $skill '.poly-source.json')
    $doctor = Invoke-Float $sb @('doctor', '-Offline')
    $doctor.ExitCode | Should -Be 0 -Because $doctor.Text
  }

  It 'removes the <Name> command an earlier install wrote once its <Name>.ps1 is gone, and leaves one that is not its own' -ForEach @(@{ Name = 'batrix' }, @{ Name = 'poly' }) {
    $sb = New-FloatSandbox (Join-Path $TestDrive "renamed-command-$Name")
    $former = Join-Path $sb.Bin $(if ($IsWindows) { "$Name.cmd" } else { $Name })
    [IO.File]::WriteAllText($former, "@echo off`r`npwsh -NoProfile -File `"C:\old\kit\$Name.ps1`" %*`r`n")
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $former | Should -Not -Exist
    # One that names this kit's own former script goes even while that file is still there.
    $own = Join-Path $sb.Repo "$Name.ps1"
    [IO.File]::WriteAllText($own, '')
    [IO.File]::WriteAllText($former, "#!/bin/sh`nexec pwsh -NoProfile -File '$($own.Replace("'", "'\''"))' `"`$@`"`n")
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $former | Should -Not -Exist
    Remove-Item -LiteralPath $own
    [IO.File]::WriteAllText($former, "#!/bin/sh`necho someone else's $Name`n")
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $former | Should -Exist
  }

  It 'keeps a <Name> command that runs a <Name>.ps1 still there elsewhere' -ForEach @(@{ Name = 'batrix' }, @{ Name = 'poly' }) {
    $sb = New-FloatSandbox (Join-Path $TestDrive "renamed-command-elsewhere-$Name")
    $former = Join-Path $sb.Bin $(if ($IsWindows) { "$Name.cmd" } else { $Name })
    # A percent sign cmd.exe doubles and a quote sh escapes, both read back.
    $elsewhere = Join-Path $TestDrive "renamed-command-elsewhere-$Name/other 50% kit's/$Name.ps1"
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $elsewhere) | Out-Null
    [IO.File]::WriteAllText($elsewhere, "Write-Output 'another $Name'`n")
    [IO.File]::WriteAllText($former, "@echo off`r`npwsh -NoProfile -File `"$($elsewhere.Replace('%', '%%'))`" %*`r`n")
    $run = Invoke-Float $sb @('install', '-SkipPlugins')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $former | Should -Exist
    $quoted = $elsewhere.Replace("'", "'\''")
    [IO.File]::WriteAllText($former, "#!/bin/sh`nexec pwsh -NoProfile -File '$quoted' `"`$@`"`n")
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $former | Should -Exist
    Remove-Item -LiteralPath $elsewhere
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $former | Should -Not -Exist
  }

  It 'gives export the content of a CLAUDE.md a poly install wrote whole, with its poly: marks as float:' {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'renamed-old-kind')
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    [IO.File]::WriteAllText((Join-Path $sb.Home 'CLAUDE.md'), "# Polymate`n`nold rules`n`n<!-- poly:verbosity -->`nsay little`n<!-- /poly:verbosity -->`n")
    $export = Invoke-Float $sb @('export')
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $repoMd = Get-Content -Raw (Join-Path $sb.Repo 'claude/CLAUDE.md')
    $repoMd | Should -Not -Match 'poly:'
    $repoMd | Should -Match '(?s)<!-- float:verbosity -->.*<!-- /float:verbosity -->'
  }

  It "keeps Gentle AI's text above the <Heading> heading an earlier install wrote out of the repository on export" -ForEach @(@{ Heading = '# Polymate' }, @{ Heading = '# batrix-ai' }) {
    $sb = New-FloatSandbox (Join-Path $TestDrive "renamed-heading-$($Heading.Substring(2))")
    (Invoke-Float $sb @('install', '-SkipPlugins')).ExitCode | Should -Be 0
    $note = '<!-- poly manages this section and replaces it on install. Write your own rules outside it. -->'
    [IO.File]::WriteAllText((Join-Path $sb.Home 'CLAUDE.md'), "<!-- poly:start -->`n$note`n# Gentle AI`n`nGentle AI's unmarked preface.`n`n$Heading`n`nA rule kept from before.`n<!-- poly:end -->`n")
    $export = Invoke-Float $sb @('export')
    $export.ExitCode | Should -Be 0 -Because $export.Text
    $repoMd = Get-Content -Raw (Join-Path $sb.Repo 'claude/CLAUDE.md')
    $repoMd | Should -CMatch ('^' + [regex]::Escape($Heading))
    $repoMd | Should -Match 'A rule kept from before\.'
    $repoMd | Should -Not -Match 'unmarked preface|poly manages|poly:'
  }
}

Describe 'The bootstrap installer' {
  BeforeAll {
    $origin = Join-Path $TestDrive 'bootstrap/origin'
    New-Item -ItemType Directory -Force -Path $origin | Out-Null
    Invoke-TestGit $origin @('init', '-q') | Out-Null
    [IO.File]::WriteAllText((Join-Path $origin 'float.ps1'), "exit 0`n")
    Invoke-TestGit $origin @('add', 'float.ps1') | Out-Null
    Invoke-TestGit $origin @('commit', '-q', '-m', 'float') | Out-Null
    # Runs install.ps1 as a file with only the FLOAT_AI_* variables of $Vars set. An installer
    # that does not read FLOAT_AI_HOME would clone into the real home folder: it is not run.
    function Invoke-Bootstrap([hashtable] $Vars) {
      if ((Get-Content -Raw (Join-Path $RepoRoot 'install.ps1')) -notmatch '\$env:FLOAT_AI_HOME\b') { throw 'install.ps1 does not read FLOAT_AI_HOME, so it was not run' }
      $names = @('FLOAT_AI_HOME', 'FLOAT_AI_REPO', 'FLOAT_AI_YES', 'FLOAT_AI_SKIP_RUN')
      $saved = @{}
      foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name); [Environment]::SetEnvironmentVariable($name, $Vars[$name]) }
      try {
        $out = & pwsh -NoProfile -NonInteractive -File (Join-Path $RepoRoot 'install.ps1') 2>&1 | ForEach-Object { "$_" }
        $code = $LASTEXITCODE
      }
      finally { foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) } }
      return [pscustomobject]@{ ExitCode = $code; Text = (@($out) -join "`n") }
    }
  }

  It 'clones the repository FLOAT_AI_REPO names into FLOAT_AI_HOME, and stops there with FLOAT_AI_SKIP_RUN=1' {
    $dir = Join-Path $TestDrive 'bootstrap/clone'
    $run = Invoke-Bootstrap @{ FLOAT_AI_HOME = $dir; FLOAT_AI_REPO = $origin; FLOAT_AI_SKIP_RUN = '1' }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Join-Path $dir 'float.ps1' | Should -Exist
    $run.Text | Should -Match 'float\.ps1 \(FLOAT_AI_SKIP_RUN=1\)'
  }

  It 'names FLOAT_AI_HOME when that folder already holds something else' {
    $dir = Join-Path $TestDrive 'bootstrap/taken'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Set-Content -LiteralPath (Join-Path $dir 'mine.txt') -Value 'mine'
    $run = Invoke-Bootstrap @{ FLOAT_AI_HOME = $dir; FLOAT_AI_REPO = $origin; FLOAT_AI_SKIP_RUN = '1' }
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match 'choose another folder with FLOAT_AI_HOME'
    Get-Content -Raw (Join-Path $dir 'mine.txt') | Should -Match 'mine'
  }

  It 'names only the FLOAT_AI_* variables in the installers and the READMEs' {
    foreach ($file in 'install.ps1', 'install.sh', 'install.cmd', 'README.md', 'README.es.md') {
      Get-Content -Raw (Join-Path $RepoRoot $file) | Should -Not -Match '\bFLOAT_(HOME|REPO|YES|SKIP_RUN)\b' -Because $file
    }
    $sh = Get-Content -Raw (Join-Path $RepoRoot 'install.sh')
    $sh | Should -Match '\$\{FLOAT_AI_HOME:-'
    $sh | Should -Match '\$\{FLOAT_AI_REPO:-'
    $sh | Should -Match '\$\{FLOAT_AI_SKIP_RUN:-'
  }
}

Describe 'upgrade brings a newer Gentle Shell' {
  BeforeAll {
    # Follows a remote with nothing new, so the pull always goes through.
    function New-UpgradeSandbox([string] $Name) {
      $up = New-FloatSandbox (Join-Path $TestDrive $Name)
      # The package as npm installs it, and npm itself: it says 5.4.0 is the newest and
      # installs it, unless FLOAT_TEST_NPM_FAIL is set.
      New-GentlePackage (Join-Path $up.NpmRoot 'gentle-pi')
      Set-Content -LiteralPath (Join-Path $up.Shim 'npm.ps1') -Value @'
Add-Content -LiteralPath $env:FLOAT_TEST_NPM_LOG -Value ($args -join ' ')
if ($args[0] -eq 'view') { Write-Output '5.4.0'; exit 0 }
if ($env:FLOAT_TEST_NPM_FAIL) { exit 1 }
$file = Join-Path $env:FLOAT_NPM_ROOT 'gentle-pi/package.json'
[IO.File]::WriteAllText($file, '{ "name": "gentle-pi", "version": "5.4.0" }')
[IO.File]::WriteAllText((Join-Path $env:FLOAT_NPM_ROOT 'gentle-pi/skills/chained-pr/SKILL.md'), "---`nname: gentle-ai-chained-pr`ndescription: x`n---`n`nThe 5.4.0 text.`n")
exit 0
'@
      $tools = Read-TestJson (Join-Path $RepoRoot 'manifest/tools.json')
      $tools['tools'] = @($tools['tools'] | Where-Object { $_['name'] -eq 'gentle-pi' })
      Write-TestJson (Join-Path $up.Repo 'manifest/tools.json') $tools
      $remote = Join-Path $TestDrive "$Name/remote.git"
      Invoke-TestGit $up.Repo @('init', '-q') | Out-Null
      Invoke-TestGit $up.Repo @('add', '-A') | Out-Null
      Invoke-TestGit $up.Repo @('commit', '-q', '-m', 'sandbox') | Out-Null
      Invoke-TestGit $TestDrive @('clone', '-q', '--bare', $up.Repo, $remote) | Out-Null
      Invoke-TestGit $up.Repo @('remote', 'add', 'origin', $remote) | Out-Null
      Invoke-TestGit $up.Repo @('fetch', '-q', 'origin') | Out-Null
      $branch = "$(Invoke-TestGit $up.Repo @('rev-parse', '--abbrev-ref', 'HEAD'))".Trim()
      Invoke-TestGit $up.Repo @('branch', '-q', '-u', "origin/$branch") | Out-Null
      return $up
    }
    function Get-NpmLog($Sandbox) { $file = Join-Path $Sandbox.Root 'npm.log'; return $(if (Test-Path -LiteralPath $file) { Get-Content -Raw -LiteralPath $file } else { '' }) }
    function Get-GentleVersion($Sandbox) { return (Read-TestJson (Join-Path $Sandbox.NpmRoot 'gentle-pi/package.json'))['version'] }
    function Get-Vars($Sandbox) { return @{ FLOAT_GENTLE_PACKAGE = $null; FLOAT_TEST_NPM_LOG = (Join-Path $Sandbox.Root 'npm.log'); FLOAT_TEST_NPM_FAIL = $null } }
    $sb = New-UpgradeSandbox 'gentle-upgrade'
    $skill = Join-Path $sb.Home 'skills/chained-pr/SKILL.md'
  }

  It 'only shows the update with -DryRun' {
    $run = Invoke-Float $sb @('upgrade', '-DryRun', '-SkipPlugins') -Environment (Get-Vars $sb)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'npm install -g gentle-pi@latest'
    Get-GentleVersion $sb | Should -Be '5.1.0'
  }

  It 'leaves it alone with -Offline or a package FLOAT_GENTLE_PACKAGE names' {
    $offline = Invoke-Float $sb @('upgrade', '-Offline', '-SkipPlugins') -Environment (Get-Vars $sb)
    $offline.ExitCode | Should -Be 0 -Because $offline.Text
    $named = Invoke-Float $sb @('upgrade', '-SkipPlugins') -Environment ((Get-Vars $sb) | ForEach-Object { $_['FLOAT_GENTLE_PACKAGE'] = $sb.GentlePackage; $_ })
    $named.ExitCode | Should -Be 0 -Because $named.Text
    Get-GentleVersion $sb | Should -Be '5.1.0'
  }

  It 'stars Update float-ai in the menu when only Gentle Shell is newer' {
    $cache = Join-Path $sb.Repo 'float.cache.json'
    Write-TestJson $cache ([ordered]@{ checked = (Get-Date).ToUniversalTime().ToString('o'); scope = ''; floatAi = [ordered]@{ behind = 0 }; tools = @('gentle-pi'); skills = @() })
    $run = Invoke-Float $sb -Environment ((Get-Vars $sb) + @{ FLOAT_KEYS = 'Escape'; FLOAT_LINES = '33'; FLOAT_COLUMNS = '110' })
    $run.Text | Should -Match "Update float-ai\s+$([char] 0x2605) new Gentle Shell"
  }

  It 'ends as failed when npm cannot update it, and still installs what is here' {
    $run = Invoke-Float $sb @('upgrade', '-SkipPlugins') -Environment ((Get-Vars $sb) | ForEach-Object { $_['FLOAT_TEST_NPM_FAIL'] = '1'; $_ })
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match 'Gentle Shell was not updated'
    Get-Content -Raw -LiteralPath $skill | Should -Match "Gentle Shell's chained-pr"
  }

  It 'updates it before the install, which brings the new one to Claude Code' {
    $run = Invoke-Float $sb @('upgrade', '-SkipPlugins') -Environment (Get-Vars $sb)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "gentle-pi 5\.1\.0 $([char] 0x2192) 5\.4\.0"
    $run.Text | Should -Not -Match 'Bring it to Claude Code with'
    Get-Content -Raw -LiteralPath $skill | Should -Match 'The 5\.4\.0 text'
  }

  It 'does not install the version npm already gave' {
    Clear-Content -LiteralPath (Join-Path $sb.Root 'npm.log')
    $run = Invoke-Float $sb @('upgrade', '-SkipPlugins') -Environment (Get-Vars $sb)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Get-NpmLog $sb | Should -Not -Match 'install'
  }

  It 'tools gentle-pi updates it and says how to bring it to Claude Code' {
    Write-TestJson (Join-Path $sb.NpmRoot 'gentle-pi/package.json') ([ordered]@{ name = 'gentle-pi'; version = '5.1.0' })
    $run = Invoke-Float $sb @('tools', 'gentle-pi') -Environment (Get-Vars $sb)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'Bring it to Claude Code with: float-ai install'
    Get-GentleVersion $sb | Should -Be '5.4.0'
  }

  It 'without the package installs nothing, and doctor does not count it as a missing tool' {
    $none = New-UpgradeSandbox 'gentle-upgrade-none'
    Rename-Item -LiteralPath (Join-Path $none.NpmRoot 'gentle-pi') -NewName 'other'
    $run = Invoke-Float $none @('upgrade', '-SkipPlugins') -Environment (Get-Vars $none)
    $run.ExitCode | Should -Be 0 -Because $run.Text
    Get-NpmLog $none | Should -Not -Match 'install'
    (Invoke-Float $none @('doctor', '-Offline') -Environment (Get-Vars $none)).Text | Should -Not -Match 'missing gentle-pi'
  }
}

Describe 'engram updates through gentle-ai' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'engram-update')
    $version = Join-Path $sb.Root 'engram.version'
    $log = Join-Path $sb.Root 'upgrade.log'
    # engram says the version kept in a file, npm that 3.8.0 is the newest, and gentle-ai writes it.
    Set-Content -LiteralPath (Join-Path $sb.Shim 'engram.ps1') -Value "'engram ' + [IO.File]::ReadAllText('$version').Trim()"
    Set-Content -LiteralPath (Join-Path $sb.Shim 'npm.ps1') -Value "Write-Output '3.8.0'; exit 0"
    $program = Join-Path $sb.Root 'upgrader/gentle-ai.ps1'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $program) | Out-Null
    Set-Content -LiteralPath $program -Value @"
Add-Content -LiteralPath '$log' -Value "`$(`$args -join ' ') track=`$env:DO_NOT_TRACK self=`$env:GENTLE_AI_NO_SELF_UPDATE"
if (`$env:FLOAT_TEST_UPGRADE_FAIL) { exit 1 }
[IO.File]::WriteAllText('$version', '3.8.0')
exit 0
"@
    # float-ai's own entry, but for where its newest version is read and the program it closes.
    function Set-Engram([string] $Closes) {
      $engram = @((Read-TestJson (Join-Path $RepoRoot 'manifest/tools.json'))['tools'] | Where-Object { $_['name'] -eq 'engram' })[0]
      $engram['latest'] = [ordered]@{ npm = 'engram' }
      $engram['closesOnWindows'] = $Closes
      Write-TestJson (Join-Path $sb.Repo 'manifest/tools.json') ([ordered]@{ tools = @($engram) })
    }
    $vars = @{ FLOAT_GENTLE_AI = $program }
    $menu = @{ FLOAT_LINES = '40'; FLOAT_COLUMNS = '100' }
  }
  BeforeEach {
    [IO.File]::WriteAllText($version, '3.7.2')
    if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log }
    Set-Engram 'float-no-such-program'
  }

  It 'updates it, sending no telemetry and leaving gentle-ai itself alone' {
    $run = Invoke-Float $sb @('tools', 'engram') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "engram 3\.7\.2 $([char] 0x2192) 3\.8\.0"
    $run.Text | Should -Not -Match 'this closes engram'
    (Get-Content -Raw -LiteralPath $log).Trim() | Should -Be 'upgrade engram track=1 self=1'
  }

  It 'says so when gentle-ai cannot update it' {
    $run = Invoke-Float $sb @('tools', 'engram') -Environment ($vars + @{ FLOAT_TEST_UPGRADE_FAIL = '1' })
    $run.ExitCode | Should -Not -Be 0
    $run.Text | Should -Match 'engram update failed \(exit 1\)'
  }

  It 'says where to download it when there is no gentle-ai' {
    $run = Invoke-Float $sb @('tools', 'engram') -Environment @{ FLOAT_GENTLE_AI = (Join-Path $sb.Root 'none.ps1') }
    $run.Text | Should -Match 'engram has no update command here: download the new release'
    $log | Should -Not -Exist
  }

  It 'marks it in the menu when nothing has it open' {
    $run = Invoke-Float $sb -Environment ($vars + $menu + @{ FLOAT_KEYS = 'Down,Down,Down,Enter,Enter,Enter,Escape' })
    $run.Text | Should -Match '1 of 1 marked'
    $log | Should -Exist
  }

  It 'warns, and leaves it unmarked, when updating closes programs that are running' -Skip:(-not $IsWindows) {
    # This test's own PowerShell is the program that is open.
    Set-Engram 'pwsh'
    $run = Invoke-Float $sb -Environment ($vars + $menu + @{ FLOAT_KEYS = 'Down,Down,Down,Enter,Enter,Enter,Escape' })
    $run.Text | Should -Match '0 of 1 marked'
    ($run.Text -replace '\s*\u2502?\s*\n\s*\u2502?\s*', ' ') | Should -Match 'It closes engram in every program that has it open'
    $log | Should -Not -Exist
    $named = Invoke-Float $sb @('tools', 'engram', '-DryRun') -Environment $vars
    $named.Text | Should -Match 'this closes engram in every program that has it open'
    $log | Should -Not -Exist
  }
}

Describe "Gentle AI's record of the version it set up here" {
  BeforeAll {
    # A machine where an earlier Gentle Shell left its record.
    function New-RecordMachine([string] $Name, [string] $Digest = 'sha256:old') {
      $sb = New-FloatSandbox (Join-Path $TestDrive "record-$Name")
      $installer = Join-Path $sb.Root 'installer/gentle-ai.ps1'
      New-GentleAiInstaller $installer
      $file = Join-Path $sb.GentleAiHome 'state.json'
      $state = [ordered]@{ installed_agents = @('pi') }
      if ($Digest) { $state['managed_asset_digest'] = $Digest }
      $state['persona'] = 'gentleman'
      $state['last_update_check'] = '2026-12-07T20:56:29.786069-03:00'
      Write-TestJson $file $state
      return [pscustomobject]@{ Sb = $sb; File = $file; Installer = $installer; Vars = @{ FLOAT_GENTLE_AI = $installer } }
    }
  }

  It 'is brought up to date by install, after a backup, and doctor says when it is behind' {
    $m = New-RecordMachine 'old'
    $before = (Get-FileHash -LiteralPath $m.File).Hash
    $run = Invoke-Float $m.Sb @('install', '-SkipPlugins', '-DryRun') -Environment $m.Vars
    $run.Text | Should -Match "bring Gentle AI's record up to date"
    (Get-FileHash -LiteralPath $m.File).Hash | Should -Be $before
    (Invoke-Float $m.Sb @('doctor', '-Offline') -Environment $m.Vars).Text | Should -Match "is from another version, so Gentle AI's review does not start"
    $run = Invoke-Float $m.Sb @('install', '-SkipPlugins') -Environment $m.Vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $state = Read-TestJson $m.File
    $state['managed_asset_digest'] | Should -Be 'sha256:new'
    # The rest is as it was.
    @($state.Keys) | Should -Be @('installed_agents', 'managed_asset_digest', 'persona', 'last_update_check')
    @($state['installed_agents']) | Should -Be @('pi')
    Get-Content -Raw -LiteralPath $m.File | Should -Match '2026-12-07T20:56:29\.786069-03:00'
    $saved = @(Get-ChildItem -LiteralPath (Join-Path $m.Sb.Home 'backups') -Recurse -Force -File -Filter 'state.json')
    $saved | Should -HaveCount 1
    (Get-FileHash -LiteralPath $saved[0].FullName).Hash | Should -Be $before
    (Invoke-Float $m.Sb @('doctor', '-Offline') -Environment $m.Vars).Text | Should -Not -Match 'is from another version'
    (Invoke-Float $m.Sb @('install', '-SkipPlugins') -Environment $m.Vars).Text | Should -Not -Match "Gentle AI's record"
  }

  It 'is left alone when it is not there, names no version, or a gentle-ai of yours runs the review' {
    $m = New-RecordMachine 'none'
    Remove-Item -LiteralPath $m.File
    (Invoke-Float $m.Sb @('install', '-SkipPlugins') -Environment $m.Vars).ExitCode | Should -Be 0
    $m.File | Should -Not -Exist
    Write-TestJson $m.File ([ordered]@{ installed_agents = @('pi') })
    $before = (Get-FileHash -LiteralPath $m.File).Hash
    (Invoke-Float $m.Sb @('install', '-SkipPlugins') -Environment $m.Vars).ExitCode | Should -Be 0
    (Get-FileHash -LiteralPath $m.File).Hash | Should -Be $before
    $m = New-RecordMachine 'own'
    Set-Content -LiteralPath (Join-Path $m.Sb.Shim 'gentle-ai.ps1') -Value 'exit 0'
    (Invoke-Float $m.Sb @('install', '-SkipPlugins') -Environment $m.Vars).ExitCode | Should -Be 0
    (Read-TestJson $m.File)['managed_asset_digest'] | Should -Be 'sha256:old'
  }

  It 'does not stop install when it cannot be read' {
    $m = New-RecordMachine 'broken'
    Set-Content -LiteralPath $m.File -Value '{ "managed_asset_digest": '
    $run = Invoke-Float $m.Sb @('install', '-SkipPlugins') -Environment $m.Vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "could not read Gentle AI's record"
    Get-Content -Raw -LiteralPath $m.File | Should -Match '^\{ "managed_asset_digest": \s*$'
    Join-Path $m.Sb.Home 'settings.json' | Should -Exist
  }
}

# The mark to skip goes on each test: run.ps1 picks a Describe by its line, which overrides its own.
Describe 'a stray quote in the PATH' {
  It 'is pointed out by doctor with its folder, and a pair of quotes is not' -Skip:(-not $IsWindows) {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'path-quote')
    $clean = $sb.Shim + ';' + $script:TestPath
    $broken = Invoke-Float $sb @('doctor', '-Offline') -Environment @{ PATH = "$clean;C:\Some tool`";C:\After" }
    $broken.Text | Should -Match ([regex]::Escape('your PATH has a stray quote in C:\Some tool"'))
    $paired = Invoke-Float $sb @('doctor', '-Offline') -Environment @{ PATH = "$clean;`"C:\Some tool`";C:\After" }
    $paired.Text | Should -Not -Match 'stray quote'
    # It is this machine's, not a difference with float-ai: the exit code stays the same.
    $broken.ExitCode | Should -Be $paired.ExitCode
  }

  It 'names the folder with the stray quote, not a well quoted one: <rest>' -Skip:(-not $IsWindows) -TestCases @(
    @{ rest = 'C:\bad";C:\a;"C:\good dir";C:\b' }
    @{ rest = '"C:\good dir";C:\a;C:\bad";C:\b' }
    @{ rest = 'C:\bad";C:\a;C:\worse"' }
  ) {
    $sb = New-FloatSandbox (Join-Path $TestDrive "path-quote-$([guid]::NewGuid().ToString('N').Substring(0, 6))")
    $run = Invoke-Float $sb @('doctor', '-Offline') -Environment @{ PATH = "$($sb.Shim);$($script:TestPath);$rest" }
    $run.Text | Should -Match ([regex]::Escape('stray quote in C:\bad":'))
  }
}

Describe "the gentle-ai command Gentle AI's rules call by name" {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'gentle-command')
    $installer = Join-Path $sb.Root 'installer/gentle-ai.ps1'
    New-GentleAiInstaller $installer
    $vars = @{ FLOAT_GENTLE_AI = $installer }
    $command = Join-Path $sb.Bin 'gentle-ai.ps1'
  }

  It 'is only announced on -DryRun, and doctor says when it is missing' {
    $run = Invoke-Float $sb @('install', '-SkipPlugins', '-DryRun') -Environment $vars
    $run.Text | Should -Match 'add the gentle-ai command'
    $command | Should -Not -Exist
    (Invoke-Float $sb @('doctor', '-Offline') -Environment $vars).Text | Should -Match 'gentle-ai is not on your PATH'
  }

  It 'is added next to float-ai, follows a newer installer, and doctor is then quiet' {
    (Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars).ExitCode | Should -Be 0
    (Get-FileHash -LiteralPath $command).Hash | Should -Be (Get-FileHash -LiteralPath $installer).Hash
    Add-Content -LiteralPath $installer -Value '# newer'
    $path = $sb.Shim + [IO.Path]::PathSeparator + $sb.Bin + [IO.Path]::PathSeparator + $script:TestPath
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment ($vars + @{ PATH = $path })
    $run.ExitCode | Should -Be 0 -Because $run.Text
    (Get-FileHash -LiteralPath $command).Hash | Should -Be (Get-FileHash -LiteralPath $installer).Hash
    (Invoke-Float $sb @('doctor', '-Offline') -Environment ($vars + @{ PATH = $path })).Text | Should -Not -Match 'gentle-ai is not on your PATH'
  }

  It 'does not write over the one there once it is no longer the file it wrote' {
    Set-Content -LiteralPath $command -Value 'a newer build of the user'
    Add-Content -LiteralPath $installer -Value '# newer still'
    $run = Invoke-Float $sb @('install', '-SkipPlugins') -Environment $vars
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match 'is not the one float-ai wrote'
    Get-Content -Raw -LiteralPath $command | Should -Match 'a newer build of the user'
  }

  It "leaves the user's own gentle-ai alone, in that folder or elsewhere on the PATH" {
    $own = New-FloatSandbox (Join-Path $TestDrive 'gentle-command-own')
    Set-Content -LiteralPath (Join-Path $own.Bin 'gentle-ai.ps1') -Value 'mine'
    (Invoke-Float $own @('install', '-SkipPlugins') -Environment $vars).ExitCode | Should -Be 0
    Get-Content -Raw -LiteralPath (Join-Path $own.Bin 'gentle-ai.ps1') | Should -Match 'mine'
    $other = New-FloatSandbox (Join-Path $TestDrive 'gentle-command-other')
    Set-Content -LiteralPath (Join-Path $other.Shim 'gentle-ai.ps1') -Value 'exit 0'
    (Invoke-Float $other @('install', '-SkipPlugins') -Environment $vars).ExitCode | Should -Be 0
    Join-Path $other.Bin 'gentle-ai.ps1' | Should -Not -Exist
  }
}

Describe 'help: every command, with what it does' {
  BeforeAll {
    $sb = New-FloatSandbox (Join-Path $TestDrive 'help')
    # The commands float.ps1 runs: the cases of its main switch.
    $code = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot 'float.ps1')
    $main = $code.Substring($code.IndexOf('switch ($Command) {'))
    $commands = @([regex]::Matches($main, "(?m)^    '([a-z-]+)' \{") | ForEach-Object { $_.Groups[1].Value })
    # The files under the sandbox's Claude folder, to see that nothing was installed.
    function Get-Installed { return @(Get-ChildItem -LiteralPath $sb.Home -Recurse -File -Force | ForEach-Object FullName) }
  }

  It 'names every command float.ps1 runs, and no other, in help, in tab completion and in both READMEs' {
    $commands.Count | Should -BeGreaterThan 15
    $run = Invoke-Float $sb @('help')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $named = @([regex]::Matches($run.Text, '(?m)^    ([a-z][a-z-]+)  ') | ForEach-Object { $_.Groups[1].Value })
    @($named | Sort-Object) | Should -Be @($commands | Sort-Object)
    $completed = @([regex]::Matches([regex]::Match($code, 'ArgumentCompletions\((.*?)\)\]').Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
    @($completed | Sort-Object) | Should -Be @(@($commands) + 'help' | Sort-Object)
    foreach ($readme in 'README.md', 'README.es.md') {
      $rows = @((Get-Content -LiteralPath (Join-Path $RepoRoot $readme)) -match '^\| `') -join "`n"
      foreach ($command in @($commands) + 'help') { $rows | Should -Match "(?m)^\| [^|]*(float-ai|float\.ps1) $command[ ``]" -Because $readme }
    }
  }

  It 'explains one command, with examples: every command there is' {
    foreach ($command in $commands) {
      $run = Invoke-Float $sb @('help', $command)
      $run.ExitCode | Should -Be 0 -Because $run.Text
      $run.Text | Should -Match "(?m)^    float-ai $command\b" -Because $command
    }
    $replace = (Invoke-Float $sb @('help', 'replace')).Text
    $replace | Should -Match 'replace gentle'
    $replace | Should -Match 'replace all'
    $replace | Should -Match '-DryRun'
    $replace | Should -Match 'Replace what is here'
  }

  It 'answers <typed>, and does not run the command' -TestCases @(
    @{ typed = '--help'; words = @('--help'); shows = 'upgrade' }
    @{ typed = '-h'; words = @('-h'); shows = 'upgrade' }
    @{ typed = 'install --help'; words = @('install', '--help'); shows = '-SkipPlugins' }
    @{ typed = 'install -h'; words = @('install', '-h'); shows = '-SkipPlugins' }
    @{ typed = '--help install'; words = @('--help', 'install'); shows = '-SkipPlugins' }
  ) {
    $before = Get-Installed
    $run = Invoke-Float $sb $words
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match $shows
    Get-Installed | Should -Be $before
  }

  It 'speaks Spanish with FLOAT_LANG=es' {
    $es = @{ FLOAT_LANG = 'es' }
    (Invoke-Float $sb @('help') -Environment $es).Text | Should -Match '(?m)^    replace +deja float-ai'
    $install = (Invoke-Float $sb @('help', 'install') -Environment $es).Text
    $install | Should -Match 'Ejemplos'
    $install | Should -Not -Match 'Examples|changes nothing'
    # No row says the same in both languages: each text of help has its Spanish.
    foreach ($topic in @('') + $commands) {
      $rows = foreach ($language in 'en', 'es') { , @((Invoke-Float $sb @(@('help', $topic) -ne '') -Environment @{ FLOAT_LANG = $language }).Text -split "`n" | ForEach-Object { ($_.Trim() -split '  +', 2)[-1] } | Where-Object { $_ -match ' .* ' -and $_ -notmatch "$([char] 0x25C6)" }) }
      $rows[0].Count | Should -BeGreaterThan 1
      @($rows[0] | Where-Object { $rows[1] -ccontains $_ }) | Should -BeNullOrEmpty -Because "help $topic"
    }
  }

  It 'says a command does not exist, runs nothing and names the closest one: <typed>' -TestCases @(
    @{ typed = 'instal'; closest = 'install' }
    @{ typed = 'repalce'; closest = 'replace' }
    @{ typed = 'upg'; closest = 'upgrade' }
    @{ typed = 'uninstall'; closest = '' }
    @{ typed = 'nope'; closest = '' }
  ) {
    foreach ($words in @($typed), @('help', $typed)) {
      $before = Get-Installed
      $run = Invoke-Float $sb $words
      $run.ExitCode | Should -Be 1 -Because $run.Text
      $run.Text | Should -Match "$typed is not a float-ai command"
      if ($closest) { $run.Text | Should -Match "Did you mean float-ai $closest\?" } else { $run.Text | Should -Not -Match 'Did you mean' }
      $run.Text | Should -Match 'float-ai help'
      $run.Text | Should -Not -Match 'ValidateSet|ParameterBinding'
      Get-Installed | Should -Be $before
    }
  }

  It 'refuses an option that does not exist, runs nothing and names the closest one: <typed>' -TestCases @(
    @{ typed = 'install --dry-run'; words = @('install', '--dry-run'); closest = '-DryRun' }
    @{ typed = 'install -DryRum'; words = @('install', '-DryRum'); closest = '-DryRun' }
    @{ typed = 'replace all --preview'; words = @('replace', 'all', '--preview'); closest = '' }
    @{ typed = '--dry-run, with no command'; words = @('--dry-run'); closest = '-DryRun' }
    @{ typed = 'help --version'; words = @('help', '--version'); closest = '' }
  ) {
    $before = Get-Installed
    $run = Invoke-Float $sb $words -Environment @{ FLOAT_KEYS = 'Escape' }
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match "$($words[-1]) is not an option of float-ai"
    if ($closest) { $run.Text | Should -Match "Did you mean $closest\?" } else { $run.Text | Should -Not -Match 'Did you mean' }
    Get-Installed | Should -Be $before
  }

  It 'does not name an option the command does not take, and says -DryRun would be ignored: <_>' -ForEach 'setup', 'models', 'export', 'check-updates' {
    $state = { @(Get-ChildItem -LiteralPath $sb.Repo -Recurse -File -Force | Get-FileHash | ForEach-Object { "$($_.Path) $($_.Hash)" }) }
    $before = & $state
    (Invoke-Float $sb @('help', $_)).Text | Should -Not -Match '-DryRun'
    $typo = Invoke-Float $sb @($_, '--dry-run') -Environment @{ FLOAT_KEYS = 'Enter,Enter' }
    $typo.ExitCode | Should -Be 1 -Because $typo.Text
    $typo.Text | Should -Not -Match 'Did you mean'
    $real = Invoke-Float $sb @($_, '-DryRun') -Environment @{ FLOAT_KEYS = 'Enter,Enter' }
    $real.ExitCode | Should -Be 1 -Because $real.Text
    $real.Text | Should -Match "$_ has no preview: it does not take -DryRun, and nothing was run"
    & $state | Should -Be $before
  }

  It 'refuses names where the command takes none, and runs nothing: <_>' -ForEach 'setup', 'models', 'install', 'upgrade', 'doctor', 'list', 'commands', 'backups', 'optimize', 'link', 'check-updates', 'export' {
    $before = Get-Installed
    $run = Invoke-Float $sb @($_, 'archify') -Environment @{ FLOAT_KEYS = 'Escape' }
    $run.ExitCode | Should -Be 1 -Because $run.Text
    $run.Text | Should -Match "$_ takes no names, and got archify: nothing was run"
    $run.Text | Should -Match "float-ai help $_"
    Get-Installed | Should -Be $before
  }

  It 'leaves alone what a program asks: a file whose name starts with a dash' {
    Set-Content -LiteralPath (Join-Path $sb.Work '-c.json') -Value '{}'
    $run = Invoke-Float $sb @('api', 'save', '-c.json')
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match '"saved":\s*true'
  }

  It 'opens the same list from the menu, after the commands of Claude' {
    $run = Invoke-Float $sb -Environment @{ FLOAT_LINES = '50'; FLOAT_COLUMNS = '110'; FLOAT_KEYS = (Join-Keys @('Down', 9, 'Enter', 'Down', 'Escape', 'Escape')) }
    $run.ExitCode | Should -Be 0 -Because $run.Text
    $run.Text | Should -Match "float-ai's commands"
    $run.Text | Should -Match 'float-ai models'
    ((Get-MenuFrames $run.Text)[-1] -join "`n") | Should -Match 'What do you want to do'
  }
}
