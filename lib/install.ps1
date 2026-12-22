# ------------------------------------------------------------------ install

function Install-Files([string] $Only = '') {
  Section 'Files'
  $all = Get-ManagedFiles $RepoClaude
  $repoFiles = @($all | Where-Object { $_.StartsWith($Only) })
  if ($repoFiles -contains 'CLAUDE.md' -and (Test-ClaudeMdBroken)) { Warn $BrokenSection }
  if ($repoFiles -contains 'CLAUDE.md') { Install-GentleRules }
  $recorded = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  foreach ($relative in $repoFiles) {
    if (Test-FileMatches $relative) { continue }
    $target = Join-Path $ClaudeDir $relative
    Step (T 'copy {0}' @($relative))
    if ($relative -eq 'CLAUDE.md' -and (Test-Path -LiteralPath $target) -and (Split-ClaudeMd (Read-Text $target)).Kind -eq 'old') {
      # The copy Backup keeps: an identical earlier one in this run's backups, or the one it is about to make.
      $copies = Get-BackupCopies (Get-BackupPath $target)
      $copy = if ($null -ne $copies.Last -and (Get-Hash $copies.Last) -eq (Get-Hash $target)) { $copies.Last } else { $copies.Next }
      Warn (T "CLAUDE.md was written whole by an older float-ai: install replaces it with float-ai's section. If you added rules to it, the backup at {0} keeps them; copy them below the section to keep them." @(Format-Home $copy))
    }
    if ($DryRun) { continue }
    Backup $target
    $wanted = Get-WantedText $relative
    if ($null -ne $wanted) { Write-Text $target $wanted }
    else {
      New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
      Copy-Item -LiteralPath (Join-Path $RepoClaude $relative) -Destination $target -Force
    }
    $parts = $relative.Split('/')
    if ($parts[0] -eq 'skills' -and $parts.Count -ge 3 -and $parts[1] -ne '_shared' -and $recorded.Add($parts[1])) { Add-InstalledRecord 'skills' $parts[1] }
  }
  if ($repoFiles -contains 'CLAUDE.md') { Show-GentleTwice }
  $onMachine = Get-MachineFiles
  foreach ($relative in @($onMachine | Where-Object { $_.StartsWith($Only) })) {
    if ($repoFiles -contains $relative) { continue }
    if (-not $Prune) { Warn (T 'only on this machine: {0} (use -Prune to delete it)' @($relative)); continue }
    Step (T 'delete {0}' @($relative))
    if ($DryRun) { continue }
    Backup (Join-Path $ClaudeDir $relative)
    Remove-Item -LiteralPath (Join-Path $ClaudeDir $relative) -Force
  }
}

# The files CLAUDE.md sends Claude to (Get-GentleRuleFiles), written before the CLAUDE.md that
# names them. One it no longer names is said, and deleted with -Prune.
function Install-GentleRules {
  $files = Get-GentleRuleFiles
  foreach ($relative in @($files.Keys)) {
    $target = Join-Path $ClaudeDir $relative
    if ((Test-Path -LiteralPath $target -PathType Leaf) -and (Read-Text $target) -ceq $files[$relative]) { continue }
    Step (T 'copy {0}' @($relative))
    if ($DryRun) { continue }
    Backup $target
    Write-Text $target $files[$relative]
  }
  foreach ($relative in (Get-StaleRuleFiles $files)) {
    if (-not $Prune) { Warn (T 'only on this machine: {0} (use -Prune to delete it)' @($relative)); continue }
    Step (T 'delete {0}' @($relative))
    if ($DryRun) { continue }
    Backup (Join-Path $ClaudeDir $relative)
    Remove-Item -LiteralPath (Join-Path $ClaudeDir $relative) -Force
  }
  Show-GentleRulesMissing
}

# Only the subagents, after their models changed.
function Install-Agents {
  if (-not $DryRun) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)) }
  Install-Files 'agents/'
  Install-FromGentle -AgentsOnly
  Done 'Done. Restart Claude Code so it reads the new models.'
}

function Install-Settings {
  Section 'Settings'
  # Before the hooks that call it.
  Install-GentleAiCopy
  Install-GentleAiCommand
  Update-GentleAiRecord
  foreach ($target in (Get-SettingsTargets)) {
    $path = Join-Path $ClaudeDir $target.File
    $machine = Read-Json $path
    $merged = Merge-Settings $machine $target
    $kept = @(Get-KeptSettings $merged $target)
    if ($target.Contains('Env')) {
      $merged = Set-GentleEnv $merged $target.Env
      if ($null -ne $target.Env -and (Test-Chosen 'components' 'workflow')) { foreach ($name in @($target.Env.Keys)) { if ($null -eq $target.Env[$name]) { Warn (T 'Gentle Shell has no {0} that Claude Code can use' @($GentleEnv[$name])) } } }
    }
    foreach ($id in $target.LeftOff) { Ok (T 'left off, as you have it in Claude Code: {0}' @($id)) }
    if ($kept.Count -gt 0) { Ok (T 'left as you have it in Claude Code: {0}' @($kept -join ', ')) }
    if (Same $machine $merged) { Ok $target.File; Save-SettingsRecord $target; continue }
    Step (T 'update {0}' @($target.File))
    if ($DryRun) { continue }
    Backup $path
    Write-Json $path $merged
    Save-SettingsRecord $target
  }
  Save-GentleAiHookPrograms
  # What was chosen in the menu is applied now: a change made in Claude Code from here on stays.
  if (-not $DryRun -and (Test-InstalledRecord 'chosen')) { Write-InstalledRecord 'chosen' @() }
}

# The project's local files hold personal choices: make sure git ignores them, through the
# repository's own info/exclude (the project's .gitignore is never edited).
function Protect-LocalFiles {
  if (-not $script:ProjectDir -or -not (Test-Tool 'git')) { return }
  $inside = (& git -C $script:ProjectDir rev-parse --is-inside-work-tree 2>$null)
  if ($LASTEXITCODE -ne 0 -or "$inside".Trim() -ne 'true') { return }
  $exclude = (& git -C $script:ProjectDir rev-parse --git-path info/exclude 2>$null)
  if ($LASTEXITCODE -ne 0 -or -not $exclude) { return }
  $exclude = [IO.Path]::GetFullPath("$exclude".Trim(), $script:ProjectDir)
  # The project may be a subfolder of the repository: patterns in info/exclude start at its root.
  $prefix = "$(& git -C $script:ProjectDir rev-parse --show-prefix 2>$null)".Trim()
  $existing = if (Test-Path -LiteralPath $exclude) { [IO.File]::ReadAllText($exclude) } else { '' }
  $lines = @($existing -split "`r?`n")
  foreach ($relative in @('.claude/settings.local.json', '.claude/float.local.json')) {
    $pattern = "/$prefix$relative"
    # --no-index also answers for files git already tracks.
    & git -C $script:ProjectDir check-ignore -q --no-index $relative 2>$null
    if ($LASTEXITCODE -eq 0 -or $lines -contains $pattern) { continue }
    Step (T 'ignore {0} in .git/info/exclude' @("$prefix$relative"))
    if ($DryRun) { continue }
    New-Item -ItemType Directory -Path (Split-Path -Parent $exclude) -Force | Out-Null
    $newline = if ($existing -and -not $existing.EndsWith("`n")) { "`n" } else { '' }
    [IO.File]::AppendAllText($exclude, "$newline$pattern`n")
    $existing = [IO.File]::ReadAllText($exclude)
    $lines += $pattern
  }
}

function Install-Mcp {
  Section 'MCP servers'
  $repo = Get-WantedMcp
  $machine = Get-MachineMcp
  $file = Get-McpFile
  if (-not $DryRun) { Backup $file }
  $project = if ($script:ProjectDir) { Read-Json $file } else { $null }
  $added = [System.Collections.Generic.List[string]]::new()
  foreach ($name in @($repo.Keys)) {
    $current = if ($machine.Contains($name)) { $machine[$name] } else { $null }
    $wanted = Resolve-Mcp $name $repo[$name] $current
    if ($null -eq $wanted) { continue }
    if ($null -ne $current -and (Same (Complete-McpType $current) (Complete-McpType $wanted))) { Ok $name; continue }
    if ($null -ne $project) {
      # A project's servers are a plain file Claude Code asks about on first use.
      Step (T 'add {0} to .mcp.json' @($name))
      if (-not $project.Contains('mcpServers')) { $project['mcpServers'] = [ordered]@{} }
      $project['mcpServers'][$name] = $wanted
      $added.Add($name)
      continue
    }
    if ($null -ne $current) { Invoke-Claude @('mcp', 'remove', $name, '--scope', 'user') }
    Invoke-Claude @('mcp', 'add-json', $name, (ConvertTo-JsonText $wanted -Compress), '--scope', 'user')
    Add-InstalledRecord 'mcp' $name
  }
  if ($null -ne $project -and -not $DryRun -and -not (Same (Read-Json $file) $project)) { Write-Json $file $project }
  # A project's servers are recorded once .mcp.json holds them.
  foreach ($name in $added) { Add-InstalledRecord 'mcp' $name }
}

function Install-Clones {
  Section 'Local marketplaces'
  $base = Join-Path $GlobalClaudeDir 'local-marketplaces'
  $markets = (Get-WantedSettings)['extraKnownMarketplaces']
  $paths = @(foreach ($name in @($markets.Keys)) {
      $source = $markets[$name]['source']
      if ($source.Contains('path')) { [string] $source['path'] }
    })
  foreach ($clone in (Read-Json (Join-Path $Root 'manifest/clones.json'))['clones']) {
    $dir = Join-Path $base $clone.dir
    # Only the clones a selected plugin's marketplace lives in.
    if (-not ($paths | Where-Object { $_.StartsWith($dir, [StringComparison]::OrdinalIgnoreCase) })) { continue }
    if (-not (Test-Path -LiteralPath $dir)) {
      Step (T 'clone {0}' @($clone.repo))
      if (-not $DryRun) {
        $code = if ($script:Live -or $script:Events) { Invoke-LiveNative 'git' @('clone', '--depth', '1', $clone.repo, $dir) } else { git clone --depth 1 $clone.repo $dir | Out-Host; $LASTEXITCODE }
        if ($code -ne 0) { Warn (T 'could not clone {0}' @($clone.repo)); continue }
      }
    }
    if (-not $clone.Contains('marketplacePatch')) { Ok $clone.dir; continue }
    $file = Join-Path $dir '.claude-plugin/marketplace.json'
    $current = Read-Json $file
    $patched = Copy-Dict $current
    foreach ($key in @($clone.marketplacePatch.Keys)) { $patched[$key] = $clone.marketplacePatch[$key] }
    if (Same $current $patched) { Ok $clone.dir; continue }
    Step (T 'patch {0}' @("$($clone.dir)/.claude-plugin/marketplace.json"))
    if (-not $DryRun) { Write-Json $file $patched }
  }
}

function Install-Plugins {
  Section 'Marketplaces and plugins'
  $settings = Get-WantedSettings
  $known = Read-Json (Join-Path $PluginsDir 'known_marketplaces.json')
  # Project scope records the plugins in the project's settings, which install already wrote.
  # Local-folder marketplaces (and their plugins) are machine-specific: they go to settings.local.json.
  function Get-PluginScope([string] $Market) {
    if (-not $script:ProjectDir) { return @() }
    $entry = if ($settings.extraKnownMarketplaces.Contains($Market)) { $settings.extraKnownMarketplaces[$Market] } else { $null }
    return @('--scope', $(if (Test-DirectoryMarket $entry) { 'local' } else { 'project' }))
  }
  foreach ($name in @($settings.extraKnownMarketplaces.Keys)) {
    if ($known.Contains($name)) { continue }
    $scope = Get-PluginScope $name
    $source = $settings.extraKnownMarketplaces[$name].source
    $where = switch ($source.source) {
      'github' { $source.repo }
      'directory' { $source.path }
      'git' { $source.url }
      'url' { $source.url }
      default { $null }
    }
    if ($null -eq $where) { Warn (T "marketplace '{0}' has a source this script does not know: add it by hand" @($name)); continue }
    # sparsePaths: only those folders of a large repository are downloaded.
    $sparse = @(if ($source.Contains('sparsePaths')) { '--sparse'; $source['sparsePaths'] })
    Invoke-Claude (@('plugin', 'marketplace', 'add', $where) + $scope + $sparse)
  }
  foreach ($id in @($settings.enabledPlugins.Keys)) {
    if ((Test-PluginInstalled $id) -or -not $settings.enabledPlugins[$id]) { continue }
    Invoke-Claude (@('plugin', 'install', $id) + (Get-PluginScope $id.Split('@')[-1]))
    Add-InstalledRecord 'plugins' $id
  }
}

# Installed for every project, or for this project when the scope is one.
function Test-PluginInstalled([string] $Id) {
  $installed = Read-Json (Join-Path $PluginsDir 'installed_plugins.json')
  if (-not $installed.Contains('plugins') -or -not $installed['plugins'].Contains($Id)) { return $false }
  foreach ($entry in @($installed['plugins'][$Id])) {
    if ($entry -isnot [System.Collections.IDictionary]) { return $true }
    $scope = if ($entry.Contains('scope')) { $entry['scope'] } else { 'user' }
    if ($scope -eq 'user') { return $true }
    if ($script:ProjectDir -and $entry.Contains('projectPath') -and
      $entry['projectPath'].TrimEnd('\', '/') -eq $script:ProjectDir) { return $true }
  }
  return $false
}

# ------------------------------------------------------------------ export

function Export-All {
  if ($script:ProjectDir) { Warn 'export reads the global setup only: run it without -Project'; return }
  Section 'Files'
  $machineFiles = Get-ManagedFiles $ClaudeDir
  # Every file under claude/, excluded ones too, so a newly excluded path leaves the repo.
  $repoFiles = @(Get-ChildItem -LiteralPath $RepoClaude -Recurse -File -Force |
      ForEach-Object { [IO.Path]::GetRelativePath($RepoClaude, $_.FullName).Replace('\', '/') })
  if ($machineFiles -contains 'CLAUDE.md' -and (Test-ClaudeMdBroken)) { Warn $BrokenSection }
  foreach ($relative in $machineFiles) {
    $source = Join-Path $ClaudeDir $relative
    $target = Join-Path $RepoClaude $relative
    if ((Test-Path -LiteralPath $target) -and (Test-FileMatches $relative)) { continue }
    if ($relative -eq 'CLAUDE.md') {
      # Only float-ai's section goes back; the user's own text around it stays on this machine.
      $content = Get-SectionContent (Read-Text $source)
      if ($null -eq $content) { Warn "CLAUDE.md here has no float-ai section to take: the repository keeps its copy"; continue }
      # Gentle AI's rules come from its installer on every install: only float-ai's own go back.
      $content = Remove-GentleAiRules $content
      Step (T 'take {0}' @($relative))
      # The machine's response length is a personal choice: the repository keeps the default.
      Write-Text $target (Set-VerbosityBlock $content $Config.verbosity.default)
      continue
    }
    Step (T 'take {0}' @($relative))
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    Copy-Item -LiteralPath $source -Destination $target -Force
  }
  foreach ($relative in $repoFiles) {
    if ($machineFiles -contains $relative) { continue }
    # A file outside every claudeFiles entry is not float-ai's to manage: it stays.
    if (-not (Test-InClaudeFiles $relative)) { continue }
    # A file this machine did not select is not on it by choice: keep it in the repository.
    if (-not (Test-Excluded $relative) -and -not (Test-Selected $relative)) { continue }
    Step (T 'drop {0} (gone from this machine)' @($relative))
    Remove-Item -LiteralPath (Join-Path $RepoClaude $relative) -Force
  }
  Get-ChildItem -LiteralPath $RepoClaude -Recurse -Directory | Sort-Object { $_.FullName.Length } -Descending |
    Where-Object { -not (Get-ChildItem -LiteralPath $_.FullName -Force) } | Remove-Item -Force

  Section 'Models'
  Export-Models
  # Agent files taken from the machine carry its models; the repository keeps the default preset.
  Sync-Models

  Section 'Settings'
  [void] (Write-JsonIfChanged (Join-Path $Root 'manifest/settings.json') (Export-Settings (Read-Json (Join-Path $ClaudeDir 'settings.json')) (Expand-Tokens (Get-RepoSettings))))
  Ok 'manifest/settings.json'

  Section 'MCP servers'
  $servers = Export-Mcp (Get-MachineMcp)
  # Servers this machine did not select keep the repository's entry.
  $repoMcp = Get-RepoMcp
  foreach ($name in @($repoMcp.Keys)) { if (-not (Test-Chosen 'mcp' $name)) { $servers[$name] = $repoMcp[$name] } }
  [void] (Write-JsonIfChanged (Join-Path $Root 'manifest/mcp.json') ([ordered]@{ mcpServers = $servers }))
  Ok 'manifest/mcp.json'
  Done 'Review the change with git diff before you commit it.'
}
