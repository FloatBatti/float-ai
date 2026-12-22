# ------------------------------------------------------------------ tools
# manifest/tools.json lists the programs the setup uses, how to read their version,
# where their newest version is published and how to update them.

# One that only plugins need (plugins) is there while one of them is selected.
function Get-Tools {
  $listed = (Get-RepoSettings)['enabledPlugins']
  return @((Read-Json (Join-Path $Root 'manifest/tools.json'))['tools'] | Where-Object { -not $_.Contains('plugins') -or @($_.plugins | Where-Object { Test-Chosen 'plugins' $_ ([bool] $listed[$_]) }).Count -gt 0 })
}

# -1, 0 or 1, comparing dotted version numbers part by part.
function Compare-Version([string] $A, [string] $B) {
  $left = @($A.Split('.') | ForEach-Object { [long] $_ })
  $right = @($B.Split('.') | ForEach-Object { [long] $_ })
  for ($i = 0; $i -lt [Math]::Max($left.Count, $right.Count); $i++) {
    $x = if ($i -lt $left.Count) { $left[$i] } else { 0 }
    $y = if ($i -lt $right.Count) { $right[$i] } else { 0 }
    if ($x -ne $y) { return [Math]::Sign($x - $y) }
  }
  return 0
}

# The folder of a tool that is an npm package without a command (package): the one npm
# installed for the whole machine, or $null.
function Get-ToolPackage($Tool) {
  $root = Get-NpmRoot
  if (-not $root) { return $null }
  $folder = Join-Path $root $Tool.package
  if (Test-Path -LiteralPath (Join-Path $folder 'package.json') -PathType Leaf) { return $folder }
  return $null
}

function Test-ToolHere($Tool) {
  if ($Tool.Contains('package')) { return $null -ne (Get-ToolPackage $Tool) }
  return Test-Tool $Tool.name
}

function Get-ToolVersion($Tool) {
  if ($Tool.Contains('package')) {
    $folder = Get-ToolPackage $Tool
    if (-not $folder) { return $null }
    $version = try { [string] (Read-Json (Join-Path $folder 'package.json'))['version'] } catch { '' }
    return $(if ($version -match '^\d+(\.\d+)+$') { $version } else { $null })
  }
  if (-not (Test-Tool $Tool.name) -or -not $Tool.Contains('version')) { return $null }
  $argv = @($Tool.version)
  $rest = @($argv | Select-Object -Skip 1)
  $out = @(& $argv[0] @rest 2>$null) -join ' '
  $match = [regex]::Match($out, '\d+(\.\d+)+')
  if ($match.Success) { return $match.Value } else { return $null }
}

# The newest published version, or $null when it is not known, cannot be reached or -Offline.
$script:ToolLatest = @{}
function Get-ToolLatest($Tool) {
  if ($Offline -or -not $Tool.Contains('latest')) { return $null }
  if ($script:ToolLatest.ContainsKey($Tool.name)) { return $script:ToolLatest[$Tool.name] }
  $source = $Tool.latest
  $latest = $null
  if ($source.Contains('npm') -and (Test-Tool 'npm')) {
    $out = @(npm view $source.npm version 2>$null)
    if ($LASTEXITCODE -eq 0 -and $out.Count -gt 0) { $latest = "$($out[-1])".Trim() }
  } elseif ($source.Contains('github') -and (Test-Tool 'git')) {
    $tags = @(git ls-remote --tags --refs "https://github.com/$($source.github).git" 2>$null)
    foreach ($line in $tags) {
      $match = [regex]::Match($line, 'refs/tags/v?(\d+(\.\d+)+)$')
      if ($match.Success -and (-not $latest -or (Compare-Version $match.Groups[1].Value $latest) -gt 0)) { $latest = $match.Groups[1].Value }
    }
  }
  if ($latest -and $latest -notmatch '^\d+(\.\d+)+$') { $latest = $null }
  $script:ToolLatest[$Tool.name] = $latest
  return $latest
}

# The update command for this platform, or $null when the tool is updated by hand.
function Get-ToolUpdate($Tool) {
  if (-not $Tool.Contains('update')) { return $null }
  $key = if ($IsWindows) { 'windows' } else { 'other' }
  if (-not $Tool.update.Contains($key)) { return $null }
  $command = [string[]] @($Tool.update[$key])
  # gentle-ai is a program install brings: before its first run it is called where it is.
  if ($command[0] -eq 'gentle-ai' -and ($env:FLOAT_GENTLE_AI -or -not (Test-Tool 'gentle-ai'))) {
    $program = Find-GentleAi
    if (-not $program) { return $null }
    $command[0] = $program
  }
  return , $command
}

# Whether updating $Tool now closes programs that are running: on Windows gentle-ai stops every engram,
# the ones other Claude sessions and apps are using too, before it replaces the file.
function Get-ToolClosing($Tool) {
  if (-not $IsWindows -or -not $Tool.Contains('closesOnWindows')) { return $false }
  return $null -ne (Get-Process -Name $Tool.closesOnWindows -ErrorAction SilentlyContinue | Select-Object -First 1)
}

function Get-ToolState($Tool) {
  $installed = Get-ToolVersion $Tool
  $found = Test-ToolHere $Tool
  $latest = if ($found) { Get-ToolLatest $Tool } else { $null }
  $status = if (-not $found) { 'missing' }
    elseif ($installed -and $latest -and (Compare-Version $latest $installed) -gt 0) { 'update' }
    elseif ($installed -and $latest) { 'latest' }
    else { 'unknown' }
  return [pscustomobject]@{ Tool = $Tool; Name = $Tool.name; Installed = $installed; Latest = $latest; Status = $status; Command = (Get-ToolUpdate $Tool); Closing = (Get-ToolClosing $Tool) }
}

function Format-ToolState($State) {
  switch ($State.Status) {
    'missing' { return T 'missing: install with {0}' @($State.Tool.install) }
    'update' { return T '{0} -> {1} available' @($State.Installed, $State.Latest) }
    'latest' { return T '{0}, the latest' @($State.Installed) }
    default { return "$(if ($State.Installed) { $State.Installed } else { T 'installed' })$(if ($Offline) { '' } else { T ', newest version not checked' })" }
  }
}

function Show-Tools {
  Section 'Tools (manifest/tools.json)'
  foreach ($tool in Get-Tools) {
    $state = Get-ToolState $tool
    $line = "  {0,-12} {1}" -f $state.Name, (Format-ToolState $state)
    if ($state.Status -eq 'update') { Say (Paint ok $line) } else { Say $line }
  }
  Say (T 'Update one with: {0}' @('float-ai tools <name>'))
}

# Runs each named tool's update command. Returns how many failed.
function Update-Tools([string[]] $Only, [switch] $Upgrading) {
  $failed = 0
  # Whatever happens, an attempted update makes the saved check stale: the menu drops its star.
  try {
    foreach ($tool in Get-Tools) {
      if ($Only -notcontains $tool.name) { continue }
      Enter-LiveItem $tool.name
      $command = Get-ToolUpdate $tool
      if (-not (Test-ToolHere $tool)) { Warn (T '{0} is not installed: {1}' @($tool.name, $tool.install)); $failed++; continue }
      if ($null -eq $command) {
        $hint = if ($tool.Contains('updateHint')) { $tool.updateHint } else { 'update it by hand' }
        Warn (T '{0} has no update command here: {1}' @($tool.name, (T $hint)))
        continue
      }
      $before = Get-ToolVersion $tool
      Step ($command -join ' ')
      if (Get-ToolClosing $tool) { Warn (T 'this closes {0} in every program that has it open: restart Claude Code and those programs afterwards' @($tool.name)) }
      if ($DryRun) { continue }
      $saved = @{}
      foreach ($name in @($GentleAiEnv.Keys)) { $saved[$name] = [Environment]::GetEnvironmentVariable($name); [Environment]::SetEnvironmentVariable($name, $GentleAiEnv[$name]) }
      try { $code = @(Invoke-Program $command)[-1] }
      finally { foreach ($name in @($saved.Keys)) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) } }
      if ($code -ne 0) { Warn (T '{0} update failed (exit {1})' @($tool.name, $code)); $failed++; continue }
      $after = Get-ToolVersion $tool
      $latest = Get-ToolLatest $tool
      # An updater can exit 0 without updating the copy on the PATH: say so instead of ok.
      if ($after -and $latest -and (Compare-Version $latest $after) -gt 0) { Warn (T '{0} is still at {1} after the update (newest: {2})' @($tool.name, $after, $latest)); $failed++; continue }
      if ($after -and $after -ne $before) { Ok "$($tool.name) $before $([char] 0x2192) $after" } else { Ok "$($tool.name) $after" }
      # What Claude Code has of Gentle Shell is a copy: only an install brings the new one.
      if ($tool.name -eq 'gentle-pi' -and -not $Upgrading) { Say (T 'Bring it to Claude Code with: {0}' @('float-ai install')) }
    }
    foreach ($name in @($Only)) { if (-not (@(Get-Tools) | Where-Object { $_.name -eq $name })) { Warn (T 'unknown tool: {0}' @($name)); $failed++ } }
  }
  finally { if (@($Only).Count -gt 0) { Clear-UpdateCache } }
  return $failed
}
