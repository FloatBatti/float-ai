# ------------------------------------------------------------------ Gentle Shell
# Gentle Shell's own version of some skills and of the workflow and Judgment Day agents
# (manifest/gentle.json) comes from its gentle-pi package (Get-GentlePackage) into the Claude
# Code folder, so Claude Code runs the same ones; the catalog skills and the MCP servers go to
# Gentle Shell's agent folder (FLOAT_GENTLE_DIR) too, when it is given.

function Test-GentlePackage { return [bool] (Get-GentlePackage) -and (Test-Path -LiteralPath (Join-Path (Get-GentlePackage) 'package.json')) }

# Gentle AI ships its own Claude Code edition: the rules of CLAUDE.md, skills, agents and
# hooks, its receipt-driven review among them. Install runs its installer, gentle-ai, into a
# staging folder with a HOME of its own, never into the Claude Code folder, and takes from
# there Gentle AI's part of CLAUDE.md, the installer's skills and agents, and its hooks but
# the telemetry ones; float-ai's own rules and files go on top. The run sends no telemetry
# (DO_NOT_TRACK) and does not update itself. Only for the whole machine, not a project.

# The gentle-ai installer: FLOAT_GENTLE_AI, else the newest one in the gentle-pi package
# (.gentle-ai/v<version>/), else a gentle-ai on PATH; $null when there is none.
function Find-GentleAi {
  if ($env:FLOAT_GENTLE_AI) { return $(if (Test-Path -LiteralPath $env:FLOAT_GENTLE_AI -PathType Leaf) { $env:FLOAT_GENTLE_AI }) }
  if (Test-GentlePackage) {
    $base = Join-Path (Get-GentlePackage) '.gentle-ai'
    $name = if ($IsWindows) { 'gentle-ai.exe' } else { 'gentle-ai' }
    $found = @(if (Test-Path -LiteralPath $base -PathType Container) {
        Get-ChildItem -LiteralPath $base -Directory | ForEach-Object {
          $number = [regex]::Match($_.Name, '^v(\d+(?:\.\d+){1,3})$').Groups[1].Value
          $path = Join-Path $_.FullName $name
          if ($number -and (Test-Path -LiteralPath $path -PathType Leaf)) { [pscustomobject]@{ Version = [version] $number; Path = $path } }
        } | Sort-Object Version -Descending
      })
    if ($found.Count -gt 0) { return $found[0].Path }
  }
  $onPath = Get-Command 'gentle-ai' -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($onPath) { return $onPath.Source }
  return $null
}

# One line on how to get Gentle Shell, said when neither its package nor Gentle AI's installer
# is found (Test-GentleNone).
$GentleHint = "Gentle Shell (npm package gentle-pi) was not found, so Gentle AI's review, Judgment Day and agents are not installed: get it with npm install -g gentle-pi"
function Test-GentleNone { return -not (Get-GentlePackage) -and -not (Find-GentleAi) }

# The persona Gentle AI's installer gets for this machine's.
function Get-GentleAiPersona { return $(if ((Get-Persona) -eq 'gentleman') { 'gentleman' } else { 'neutral' }) }

# How long the installer may run before it is stopped: FLOAT_GENTLE_AI_TIMEOUT seconds, else 120.
$GentleAiTimeout = if ("$env:FLOAT_GENTLE_AI_TIMEOUT" -match '^\d{1,6}$' -and [int] $env:FLOAT_GENTLE_AI_TIMEOUT -gt 0) { [int] $env:FLOAT_GENTLE_AI_TIMEOUT } else { 120 }

# The Claude Code folder Gentle AI's installer wrote in its staging folder; $null when it is not
# wanted here, not found, failed, did not finish in time, or its staging folder or output
# could not be used (Warning says why). A run stands for what decided it (the scope, the
# workflow choice, the installer and the persona): when one of those changes, as after the
# menu's setup, the old staging folder goes and the installer runs again.
$script:GentleAiRun = $null
function Get-GentleAiOutput {
  $wanted = -not $script:ProjectDir -and (Test-Chosen 'components' 'workflow')
  $bin = if ($wanted) { Find-GentleAi } else { $null }
  $persona = Get-GentleAiPersona
  $key = "$wanted|$($script:ProjectDir)|$bin|$persona"
  if ($null -ne $script:GentleAiRun -and $script:GentleAiRun.Key -ceq $key) { return $script:GentleAiRun.Dir }
  Remove-GentleAiStage
  $script:GentleAiRun = [pscustomobject]@{ Key = $key; Dir = $null; Stage = $null; Hooks = [ordered]@{}; Warning = $null; Bin = $null }
  if (-not $wanted) { return $null }
  if (-not $bin) {
    $script:GentleAiRun.Warning = if (-not (Get-GentlePackage)) { T $GentleHint }
      else { T "Gentle AI's installer (gentle-ai) was not found in Gentle Shell's package or on PATH: CLAUDE.md gets only float-ai's rules, and Gentle AI's review, skills and agents are not installed" }
    return $null
  }
  $bin = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($bin)
  try {
    # A new folder for each run, under a name no one can guess before it is made.
    $stage = Join-Path ([IO.Path]::GetTempPath()) "float-gentle-ai-$(New-Guid)"
    $script:GentleAiRun.Stage = $stage
    New-Item -ItemType Directory -Path $stage | Out-Null
    $vars = [ordered]@{
      HOME = $stage
      USERPROFILE = $stage
      CLAUDE_CONFIG_DIR = Join-Path $stage '.claude'
      GENTLE_AI_HOME = Join-Path $stage 'state'
      GENTLE_AI_PI_CONFIG_DIR = Join-Path $stage 'pi'
      GENTLE_PI_CONFIG_HOME = Join-Path $stage 'pi'
      DO_NOT_TRACK = '1'
      GENTLE_AI_NO_SELF_UPDATE = '1'
    }
    $components = if ($GentleInstaller.Contains('components')) { [string] $GentleInstaller['components'] } else { 'persona,skills' }
    $arguments = @('install', '--agent', 'claude-code', '--components', $components, '--persona', $persona)
    $result = Invoke-GentleAi $bin $arguments $vars
    if ($result.TimedOut) {
      $script:GentleAiRun.Warning = T "Gentle AI's installer {0} did not finish in {1} s and was stopped: CLAUDE.md gets only float-ai's rules, and Gentle AI's review, skills and agents are not installed" @((Format-Home $bin), $GentleAiTimeout)
      return $null
    }
    $dir = Join-Path $stage '.claude'
    if ($result.Code -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $dir 'CLAUDE.md') -PathType Leaf)) {
      $last = @($result.Output | Where-Object { $_.Trim() -ne '' } | Select-Object -Last 1)
      $script:GentleAiRun.Warning = T "Gentle AI's installer {0} failed (exit {1}: {2}): CLAUDE.md gets only float-ai's rules, and Gentle AI's review, skills and agents are not installed" @((Format-Home $bin), $result.Code, "$last".Trim())
      return $null
    }
    $script:GentleAiRun.Hooks = Read-GentleAiHooks $dir (Get-GentleAiHookTarget $bin)
    $script:GentleAiRun.Bin = $bin
    $script:GentleAiRun.Dir = $dir
    return $dir
  }
  catch {
    $script:GentleAiRun.Hooks = [ordered]@{}
    $script:GentleAiRun.Warning = T "Gentle AI's installer {0} could not be used ({1}): CLAUDE.md gets only float-ai's rules, and Gentle AI's review, skills and agents are not installed" @((Format-Home $bin), $_.Exception.Message)
    return $null
  }
}

# Runs Gentle AI's installer $Bin with $Arguments and the variables $Vars on top of this
# process's, its input empty, for at most $GentleAiTimeout seconds (then it is stopped, with
# the programs it started). Code, Output (its lines) and TimedOut. A .ps1 runs under this
# PowerShell. A program that cannot start gives Code -1 and the reason as Output.
function Invoke-GentleAi([string] $Bin, [string[]] $Arguments, $Vars) {
  $info = [Diagnostics.ProcessStartInfo]::new()
  if ($Bin -match '\.ps1$') {
    $info.FileName = [Environment]::ProcessPath
    foreach ($argument in @('-NoProfile', '-NonInteractive', '-File', $Bin)) { $info.ArgumentList.Add($argument) }
  } else { $info.FileName = $Bin }
  foreach ($argument in $Arguments) { $info.ArgumentList.Add($argument) }
  foreach ($key in @($Vars.Keys)) { $info.Environment[$key] = [string] $Vars[$key] }
  $info.UseShellExecute = $false
  $info.CreateNoWindow = $true
  $info.RedirectStandardInput = $true
  $info.RedirectStandardOutput = $true
  $info.RedirectStandardError = $true
  $info.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
  $info.StandardErrorEncoding = [Text.UTF8Encoding]::new($false)
  try { $process = [Diagnostics.Process]::Start($info) }
  catch { return [pscustomobject]@{ Code = -1; Output = @($_.Exception.Message); TimedOut = $false } }
  try {
    $process.StandardInput.Close()
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($GentleAiTimeout * 1000)) {
      try { $process.Kill($true) } catch { }
      return [pscustomobject]@{ Code = -1; Output = @(); TimedOut = $true }
    }
    $process.WaitForExit()
    $text = $stdout.GetAwaiter().GetResult() + "`n" + $stderr.GetAwaiter().GetResult()
    return [pscustomobject]@{ Code = $process.ExitCode; Output = @($text -split '\r?\n'); TimedOut = $false }
  }
  finally { $process.Dispose() }
}

# Removes the staging folder of the last run, if any.
function Remove-GentleAiStage {
  if ($null -ne $script:GentleAiRun -and $script:GentleAiRun.Stage) { Remove-Item -LiteralPath $script:GentleAiRun.Stage -Recurse -Force -ErrorAction SilentlyContinue }
}

# Says why Gentle AI's part was left out, once a run tried its installer.
function Show-GentleAiWarning {
  [void] (Get-GentleAiOutput)
  if ($script:GentleAiRun.Warning) { Warn $script:GentleAiRun.Warning }
}

# Without the package: the one line on how to get Gentle Shell when Gentle AI's installer is
# not found either (it says what Gentle AI's warning would), else that warning.
function Show-GentleMissing {
  if (Test-GentleNone) { Warn (T $GentleHint); return }
  Show-GentleAiWarning
}

# Whether the installer's run has something to say (Show-GentleAiWarning).
function Test-GentleAiWarning {
  [void] (Get-GentleAiOutput)
  return [bool] $script:GentleAiRun.Warning
}

# Where Gentle AI's long rules go, relative to the Claude Code folder: not rules/, which Claude
# Code loads whole in every session.
$GentleRulesDir = 'float-ai/rules'

# Gentle AI's rules, as its installer wrote CLAUDE.md (line endings LF), split so a session loads
# only what it always needs; $null without them. Text is CLAUDE.md's part: every section but the
# ones manifest/gentle.json lists (installer.onDemand), then a table that says when to read each
# file, marked as Gentle AI's parts are so export leaves it out (Remove-GentleAiRules). Files holds those files (relative path -> text), and Missing the listed headings Gentle AI
# no longer writes. A section runs from its heading to the next one, of any level; a line that
# opens or closes one of Gentle AI's marked parts always stays in CLAUDE.md.
function Get-GentleAiRules {
  $dir = Get-GentleAiOutput
  if (-not $dir) { return $null }
  $text = ((Read-Text (Join-Path $dir 'CLAUDE.md')) -replace "\r\n", "`n").Trim()
  $owner = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::Ordinal)
  $parts = @(for ($i = 0; $i -lt $GentleOnDemand.Count; $i++) {
      foreach ($heading in $GentleOnDemand[$i]['sections']) { $owner[$heading] = $i }
      , [System.Collections.Generic.List[string]]::new()
    })
  $kept = [System.Collections.Generic.List[string]]::new()
  $found = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  $into = $kept
  $fence = $null
  foreach ($line in $text.Split("`n")) {
    if ($line -match '^\s*(`{3,}|~{3,})') {
      if ($null -eq $fence) { $fence = $Matches[1] }
      elseif ($line.Trim().StartsWith($fence)) { $fence = $null }
    }
    elseif ($null -eq $fence -and $line -match '^#{1,6} ') {
      $heading = $line.TrimEnd()
      $into = $kept
      if ($owner.ContainsKey($heading)) { [void] $found.Add($heading); $into = $parts[$owner[$heading]] }
    }
    elseif ($null -eq $fence -and $line -match '^<!-- /?gentle-ai:[\w-]+ -->\s*$') { $into = $kept }
    $into.Add($line)
  }
  $files = [ordered]@{}
  $rows = [System.Collections.Generic.List[string]]::new()
  for ($i = 0; $i -lt $parts.Count; $i++) {
    if ($parts[$i].Count -eq 0) { continue }
    $relative = "$GentleRulesDir/$($GentleOnDemand[$i]['file'])"
    $files[$relative] = "<!-- float-ai writes this file on install, from Gentle AI's CLAUDE.md. -->`n`n" + ($parts[$i] -join "`n").Trim() + "`n"
    $path = [IO.Path]::GetFullPath((Join-Path $ClaudeDir $relative)).Replace('\', '/')
    $rows.Add("| $($GentleOnDemand[$i]['when']) | ``$path`` |")
  }
  $body = [regex]::Replace(($kept -join "`n"), '\n{3,}', "`n`n").Trim()
  if ($rows.Count -gt 0) {
    $body += "`n`n<!-- gentle-ai:rules-in-files -->`n## Gentle AI's rules kept in files (MANDATORY)`n`nThese files hold the rest of the rules above, as binding as the ones here. A section named above that is not in this file is in one of them. When a row applies, read its file whole with the Read tool before going on, once per session and again after the conversation is compacted; never work from memory of it.`n`n| When | Read |`n| --- | --- |`n" + ($rows -join "`n") + "`n<!-- /gentle-ai:rules-in-files -->"
  }
  $missing = @($GentleOnDemand | ForEach-Object { $_['sections'] } | Where-Object { -not $found.Contains($_) })
  return [pscustomobject]@{ Text = $body; Files = $files; Missing = $missing }
}

# Gentle AI's part of CLAUDE.md, or $null.
function Get-GentleAiClaudeMd {
  $rules = Get-GentleAiRules
  return $(if ($rules) { $rules.Text })
}

# The files CLAUDE.md sends Claude to, as this machine should have them (relative path -> text):
# only with float-ai's CLAUDE.md, and none while Gentle AI's rules cannot be read.
function Get-GentleRuleFiles {
  if (-not (Test-Selected 'CLAUDE.md')) { return [ordered]@{} }
  $rules = Get-GentleAiRules
  return $(if ($rules) { $rules.Files } else { [ordered]@{} })
}

# The permission that lets Claude read those files, which are outside any project, without asking.
# This machine's, so it is added on install and left out of what export takes. Claude Code reads
# ~/ as the home folder and // as the root of the disk, with C:\ written //c/.
function Get-GentleRulesPermission {
  $dir = [IO.Path]::GetFullPath((Join-Path $ClaudeDir $GentleRulesDir)).Replace('\', '/')
  $base = [IO.Path]::GetFullPath($HomeDir).Replace('\', '/').TrimEnd('/')
  $comparison = if ($IsLinux) { [StringComparison]::Ordinal } else { [StringComparison]::OrdinalIgnoreCase }
  if ($dir.StartsWith("$base/", $comparison)) { return "Read(~$($dir.Substring($base.Length))/**)" }
  $dir = [regex]::Replace($dir, '^([A-Za-z]):', { param($m) '/' + $m.Groups[1].Value.ToLowerInvariant() })
  return "Read(/$dir/**)"
}

# The files in that folder on this machine that no rule names any more: install -Prune
# deletes them. None while Gentle AI's rules cannot be read: CLAUDE.md may still name them.
function Get-StaleRuleFiles($Files) {
  $dir = Join-Path $ClaudeDir $GentleRulesDir
  if ($Files.Count -eq 0 -or -not (Test-Path -LiteralPath $dir -PathType Container)) { return @() }
  return @(Get-ChildItem -LiteralPath $dir -File -Force | ForEach-Object { "$GentleRulesDir/$($_.Name)" } | Where-Object { @($Files.Keys) -notcontains $_ })
}

# Names the sections Gentle AI renamed or dropped: they load in every session again, or are gone.
function Show-GentleRulesMissing {
  if (-not (Test-Selected 'CLAUDE.md')) { return }
  $rules = Get-GentleAiRules
  if ($rules -and $rules.Missing.Count -gt 0) {
    Warn (T "Gentle AI's rules no longer have these sections, which float-ai keeps out of CLAUDE.md: {0}. If they were renamed, they load in every session until float-ai is updated" @(($rules.Missing | ForEach-Object { $_ -replace '^#+ ', '' }) -join ', '))
  }
}

# The hooks Gentle AI's installer wrote (event -> groups), without its telemetry ones; read
# when it ran (Read-GentleAiHooks).
function Get-GentleAiHooks {
  if (-not (Get-GentleAiOutput)) { return [ordered]@{} }
  return $script:GentleAiRun.Hooks
}

# Where install keeps a copy of the gentle-ai that ran $Bin, for Gentle AI's hooks to call:
# <Claude Code folder>/float-ai/bin/gentle-ai, with $Bin's extension, lowercased, when it is only
# letters and digits (.exe, .cmd, .ps1 and so on; Windows runs a program by it), else none (a
# release name such as gentle-ai_1.2.3_linux_amd64). Gentle Shell replaces its
# package's .gentle-ai/v<version>/ folder when it updates, and hooks that named the program
# there would fail until the next install.
function Get-GentleAiCopyPath([string] $Bin) {
  $extension = [IO.Path]::GetExtension($Bin)
  $name = 'gentle-ai' + $(if ($extension -match '^\.[A-Za-z0-9]+$') { $extension.ToLowerInvariant() } else { '' })
  return [IO.Path]::GetFullPath((Join-Path $ClaudeDir 'float-ai' 'bin' $name))
}

# Whether $Bin is a gentle-ai the user installed, found on the PATH (Find-GentleAi's last
# resort). It is called where it is, never copied: it may be a package manager's launcher,
# which finds the real program through the files beside it.
function Test-GentleAiOnPath([string] $Bin) {
  if ($env:FLOAT_GENTLE_AI) { return $false }
  $onPath = Get-Command 'gentle-ai' -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $onPath) { return $false }
  $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
  return [string]::Equals([IO.Path]::GetFullPath($onPath.Source), [IO.Path]::GetFullPath($Bin), $comparison)
}

# The program Gentle AI's hooks call for the installer $Bin: install's copy (Get-GentleAiCopyPath),
# or $Bin itself while there is no copy and the last install recorded that its hooks call $Bin
# (it could not write the copy; Get-GentleAiRecordedPrograms). A copy that went missing after
# install wrote it stays the target: doctor names it, and the next install writes it again.
function Get-GentleAiHookTarget([string] $Bin) {
  if (Test-GentleAiOnPath $Bin) { return $Bin }
  $copy = Get-GentleAiCopyPath $Bin
  if (Test-Path -LiteralPath $copy -PathType Leaf) { return $copy }
  $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
  try { $full = [IO.Path]::GetFullPath($Bin) } catch { return $copy }
  foreach ($program in @(Get-GentleAiRecordedPrograms)) {
    try { if ([string]::Equals([IO.Path]::GetFullPath($program), $full, $comparison)) { return $Bin } } catch { }
  }
  return $copy
}

# Copies the program $Bin to $Copy whole: to a temporary file beside it, then renamed over it,
# so nobody runs half a copy. Executable on Linux and macOS. Throws when it cannot be written.
function Copy-Program([string] $Bin, [string] $Copy) {
  $temp = $null
  try {
    New-Item -ItemType Directory -Path (Split-Path -Parent $copy) -Force | Out-Null
    $temp = Join-Path (Split-Path -Parent $copy) ('.gentle-ai-' + [guid]::NewGuid().ToString('N') + '.tmp')
    Copy-Item -LiteralPath $bin -Destination $temp
    if ($IsWindows) {
      # Read-only (copied from the installer, or set by hand) would block this and every later update.
      [IO.File]::SetAttributes($temp, [IO.File]::GetAttributes($temp) -band -bnot [IO.FileAttributes]::ReadOnly)
      if (Test-Path -LiteralPath $copy -PathType Leaf) { [IO.File]::SetAttributes($copy, [IO.File]::GetAttributes($copy) -band -bnot [IO.FileAttributes]::ReadOnly) }
    }
    if (-not $IsWindows) { [IO.File]::SetUnixFileMode($temp, [IO.File]::GetUnixFileMode($bin) -bor [IO.UnixFileMode] 'UserRead, UserWrite, UserExecute') }
    [IO.File]::Move($temp, $copy, $true)
  }
  finally {
    if ($temp -and (Test-Path -LiteralPath $temp)) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
  }
}

function Test-SameProgram([string] $A, [string] $B) {
  return (Test-Path -LiteralPath $A -PathType Leaf) -and (Get-Item -LiteralPath $A).Length -eq (Get-Item -LiteralPath $B).Length -and (Get-Hash $A) -eq (Get-Hash $B)
}

# The gentle-ai command, next to float-ai's (Get-LinkTarget): Gentle AI's rules and /rdd call it
# by name, so without it on the PATH its review never starts. A gentle-ai of the user's own,
# elsewhere on the PATH or in that folder, is left alone: install writes over only the very
# file it wrote, whose SHA-256 it recorded (installed.gentleAiCommand), and names any other.
function Install-GentleAiCommand {
  if ($script:ProjectDir -or -not (Get-GentleAiOutput)) { return }
  $bin = $script:GentleAiRun.Bin
  if (Test-GentleAiOnPath $bin) { return }
  $file = Join-Path (Get-LinkTarget).Bin (Split-Path -Leaf (Get-GentleAiCopyPath $bin))
  if (Test-SameProgram $file $bin) { return }
  if (Test-Path -LiteralPath $file -PathType Leaf) {
    if (@(Get-InstalledRecord 'gentleAiCommand') -notcontains (Get-Hash $file)) {
      Note (T '{0} is not the one float-ai wrote, so it stays as it is: delete it and install again to have float-ai keep it up to date' @(Format-Home $file))
      return
    }
  }
  elseif (Get-Command 'gentle-ai' -CommandType Application, ExternalScript -ErrorAction SilentlyContinue) { return }
  Step (T 'add the gentle-ai command: {0}' @(Format-Home $file))
  if ($DryRun) { return }
  try {
    Copy-Program $bin $file
    Write-InstalledRecord 'gentleAiCommand' @(Get-Hash $file)
  }
  catch { Warn (T 'could not write the gentle-ai command {0}: {1}' @((Format-Home $file), $_.Exception.Message)) }
}

# Gentle AI's record of what it set up on this machine (state.json in its own folder) when it
# names another version than the one float-ai installs: File, State and Digest, this version's.
# Its review then does not start and asks for 'gentle-ai sync', which would write its own files
# beside float-ai's. $null when there is nothing to bring up to date: no record, one that names
# no version, or a gentle-ai of the user's own that runs the review. Throws when it cannot be read.
function Get-GentleAiOldRecord {
  $stage = Get-GentleAiOutput
  if ($script:ProjectDir -or -not $stage) { return $null }
  $file = Join-Path $(if ($env:GENTLE_AI_HOME) { $env:GENTLE_AI_HOME } else { Join-Path $HomeDir '.gentle-ai' }) 'state.json'
  if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return $null }
  $called = Get-Command 'gentle-ai' -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($called -and -not (Test-SameProgram $called.Source $script:GentleAiRun.Bin)) { return $null }
  $digest = [string] (Read-Json (Join-Path (Split-Path -Parent $stage) 'state/state.json'))['managed_asset_digest']
  $state = Read-Json $file
  if (-not $digest -or -not $state['managed_asset_digest'] -or $state['managed_asset_digest'] -ceq $digest) { return $null }
  return [pscustomobject]@{ File = $file; State = $state; Digest = $digest }
}

# Brings that record up to date, after a backup: only the version, the rest is Gentle AI's.
function Update-GentleAiRecord {
  try {
    $old = Get-GentleAiOldRecord
    if (-not $old) { return }
    Step (T "bring Gentle AI's record up to date, so its review starts: {0}" @(Format-Home $old.File))
    if ($DryRun) { return }
    Backup $old.File
    $old.State['managed_asset_digest'] = $old.Digest
    Write-Json $old.File $old.State
  }
  catch { Warn (T "could not read Gentle AI's record or bring it up to date, so its review may not start: {0}" @($_.Exception.Message)) }
}

# Install's copy of the gentle-ai that ran (Get-GentleAiCopyPath), written only when its size
# or SHA-256 differ from the installer's, executable on Linux and macOS, and written whole: to a
# temporary file beside it, then renamed over it, so a hook never runs half a copy. A copy that
# cannot be written (Windows keeps a running program locked) is named: the hooks keep an older
# copy, or, with none there, call the installer itself until a later install writes one. The
# hooks name the copy whenever it is there or written, and on -DryRun, as a real install would.
function Install-GentleAiCopy {
  if (-not (Get-GentleAiOutput)) { return }
  $bin = $script:GentleAiRun.Bin
  if (Test-GentleAiOnPath $bin) { $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $bin; return }
  $copy = Get-GentleAiCopyPath $bin
  if (Test-SameProgram $copy $bin) {
    $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $copy
    return
  }
  Step (T 'copy {0} to {1}' @((Format-Home $bin), (Format-Home $copy)))
  if ($DryRun) { $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $copy; return }
  try {
    Copy-Program $bin $copy
    $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $copy
  }
  catch {
    if (Test-Path -LiteralPath $copy -PathType Leaf) {
      $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $copy
      Warn (T 'could not copy {0} to {1} ({2}): Gentle AI''s hooks keep the copy that is there' @((Format-Home $bin), (Format-Home $copy), $_.Exception.Message))
      return
    }
    # No copy to call: the hooks name the installer that ran.
    $script:GentleAiRun.Hooks = Read-GentleAiHooks $script:GentleAiRun.Dir $bin
    Warn (T 'could not copy {0} to {1} ({2}): Gentle AI''s hooks run {0} until a copy can be written' @((Format-Home $bin), (Format-Home $copy), $_.Exception.Message))
  }
}

# The hooks in the settings.json Gentle AI's installer wrote in $Dir, without its telemetry
# ones, each that runs gentle-ai calling $Bin (install's copy of the installer that ran,
# Get-GentleAiCopyPath, or the installer itself when that copy cannot be written) by its quoted
# full path: a Claude Code session may not have gentle-ai on its PATH. Throws when the file is not what Claude Code
# reads (Get-GentleAiOutput says so).
function Read-GentleAiHooks([string] $Dir, [string] $Bin) {
  $out = [ordered]@{}
  $path = Join-Path $Dir 'settings.json'
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $out }
  try { $settings = Read-Json $path } catch { throw "settings.json is not valid JSON: $($_.Exception.Message)" }
  if ($settings -isnot [System.Collections.IDictionary] -or -not $settings.Contains('hooks')) { return $out }
  if ($settings['hooks'] -isnot [System.Collections.IDictionary]) { throw 'settings.json: hooks is not an object' }
  $quoted = '"' + $Bin + '"'
  foreach ($event in @($settings['hooks'].Keys)) {
    $groups = [System.Collections.Generic.List[object]]::new()
    foreach ($group in @($settings['hooks'][$event])) {
      if ($group -isnot [System.Collections.IDictionary]) { throw "settings.json: a $event hook group is not an object" }
      # A group without hooks runs nothing: it is left out.
      $kept = @(foreach ($hook in @(@($group['hooks']) | Where-Object { $null -ne $_ })) {
          if ($hook -isnot [System.Collections.IDictionary]) { throw "settings.json: a $event hook is not an object" }
          $command = [string] $hook['command']
          if ($command -match '\bgentle-ai(\.exe)?"?\s+telemetry\b') { continue }
          $copy = Copy-Dict $hook
          if ($hook.Contains('command')) { $copy['command'] = [regex]::Replace($command, '^\s*(?:"[^"]*gentle-ai(?:\.exe)?"|[^\s"]*gentle-ai(?:\.exe)?)(?=\s|$)', { param($m) $quoted }) }
          $copy
        })
      if ($kept.Count -eq 0) { continue }
      $copy = Copy-Dict $group
      $copy['hooks'] = $kept
      $groups.Add($copy)
    }
    if ($groups.Count -gt 0) { $out[$event] = $groups.ToArray() }
  }
  return $out
}

# A hook command that runs Gentle AI's program: by a quoted path ending in gentle-ai, with or
# without an extension, in any case (install's copy, Get-GentleAiCopyPath, among them), or as a
# bare gentle-ai.
$GentleAiCommand = '^\s*(?:"(?<path>(?:[^"]*[\\/])?(?i:gentle-ai)(?:\.[A-Za-z0-9]+)?)"|gentle-ai(?:\.exe)?)(?=\s|$)'

# The full path of the program a hook command runs when it is one of Gentle AI's that name this
# machine's path to it: a quoted full path ending in gentle-ai ($GentleAiCommand), or, whatever
# its name (the hooks call the installer while install's copy cannot be written), the quoted
# path of a program the last install recorded (Get-GentleAiRecordedPrograms) or of the installer
# Find-GentleAi names now. $null for any other command, a bare gentle-ai among them (the user's own).
function Get-GentleAiHookProgram([string] $Command) {
  $match = [regex]::Match($Command, $GentleAiCommand)
  if ($match.Success -and $match.Groups['path'].Success -and [IO.Path]::IsPathRooted($match.Groups['path'].Value)) { return $match.Groups['path'].Value }
  $quoted = [regex]::Match($Command, '^\s*"(?<path>[^"]+)"(?=\s|$)')
  if (-not $quoted.Success -or -not [IO.Path]::IsPathRooted($quoted.Groups['path'].Value)) { return $null }
  try { $path = [IO.Path]::GetFullPath($quoted.Groups['path'].Value) } catch { return $null }
  $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
  foreach ($program in @(Get-GentleAiRecordedPrograms)) {
    try { $recorded = [IO.Path]::GetFullPath($program) } catch { continue }
    if ([IO.Path]::IsPathRooted($program) -and [string]::Equals($path, $recorded, $comparison)) { return $quoted.Groups['path'].Value }
  }
  $bin = Find-GentleAi
  if (-not $bin) { return $null }
  try { $bin = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($bin)) }
  catch { return $null }
  if ([string]::Equals($path, $bin, $comparison)) { return $quoted.Groups['path'].Value }
  return $null
}

# The full paths of the programs Gentle AI's hooks call, as the last whole-machine install
# recorded them in this machine's float.local.json (installed.gentleAiPrograms; Save-GentleAiHookPrograms):
# export and doctor know those hooks by them, also when Find-GentleAi names another installer or none.
function Get-GentleAiRecordedPrograms {
  $local = if ($LocalPath -eq $GlobalLocalPath) { $script:Local } else { Read-Local $GlobalLocalPath }
  if (-not $local.Contains('installed') -or $local['installed'] -isnot [System.Collections.IDictionary] -or -not $local['installed'].Contains('gentleAiPrograms')) { return @() }
  return @($local['installed']['gentleAiPrograms'] | Where-Object { $_ -is [string] })
}

# Install's record of the programs Gentle AI's hooks it wrote call (install's copy, or the
# installer itself while no copy can be written), replaced each whole-machine install: one whose
# Gentle AI run gave no hooks clears it.
function Save-GentleAiHookPrograms {
  if ($DryRun -or $script:ProjectDir) { return }
  $programs = @(Get-GentleAiHookPrograms (Get-GentleAiHooks))
  if ($programs.Count -eq 0 -and -not (Test-InstalledRecord 'gentleAiPrograms')) { return }
  Write-InstalledRecord 'gentleAiPrograms' $programs
}

# The hook commands of a settings value's hooks (event -> groups -> hooks), whatever their shape.
function Get-HookCommands($Hooks) {
  if ($Hooks -isnot [System.Collections.IDictionary]) { return @() }
  return @(foreach ($event in @($Hooks.Keys)) {
      foreach ($group in @($Hooks[$event])) {
        if ($group -isnot [System.Collections.IDictionary]) { continue }
        foreach ($hook in @($group['hooks'])) { if ($hook -is [System.Collections.IDictionary] -and $hook.Contains('command')) { [string] $hook['command'] } }
      }
    })
}

# The full paths of the programs Gentle AI's hooks in $Hooks run, each once.
function Get-GentleAiHookPrograms($Hooks) {
  $out = [System.Collections.Generic.List[string]]::new()
  foreach ($command in (Get-HookCommands $Hooks)) {
    $path = Get-GentleAiHookProgram $command
    if ($path -and -not $out.Contains($path)) { $out.Add($path) }
  }
  return , $out.ToArray()
}

# Whether a hook command runs Gentle AI's program by a full path on this machine
# (Get-GentleAiHookProgram), as install writes Gentle AI's hooks.
function Test-GentleAiPathCommand([string] $Command) {
  return [bool] (Get-GentleAiHookProgram $Command)
}

# $Hooks without the hooks that run Gentle AI's program by this machine's full path to it
# (Test-GentleAiPathCommand), and without the groups and events left with none: what the
# repository may keep of this machine's hooks. A hook that calls gentle-ai by name is the
# user's own, and stays.
function Remove-GentleAiHooks($Hooks) {
  if ($Hooks -isnot [System.Collections.IDictionary]) { return $Hooks }
  $out = [ordered]@{}
  foreach ($event in @($Hooks.Keys)) {
    $groups = [System.Collections.Generic.List[object]]::new()
    foreach ($group in @($Hooks[$event])) {
      if ($group -isnot [System.Collections.IDictionary] -or -not $group.Contains('hooks')) { $groups.Add($group); continue }
      $all = @(@($group['hooks']) | Where-Object { $null -ne $_ })
      $kept = @($all | Where-Object { -not ($_ -is [System.Collections.IDictionary] -and (Test-GentleAiPathCommand ([string] $_['command']))) })
      if ($kept.Count -eq $all.Count) { $groups.Add($group); continue }
      if ($kept.Count -eq 0) { continue }
      $copy = Copy-Dict $group
      $copy['hooks'] = $kept
      $groups.Add($copy)
    }
    if ($groups.Count -gt 0) { $out[$event] = $groups.ToArray() }
  }
  return $out
}

# What a hook command runs after its program (quoted or not), trimmed.
function Get-HookArguments([string] $Command) {
  return [regex]::Match($Command, '^\s*(?:"[^"]*"|\S+)(?<rest>.*)$').Groups['rest'].Value.Trim()
}

# $Hooks without the hooks that call gentle-ai by name to run what one of Gentle AI's own hooks
# in $Gentle (by its path) already runs for the same event, and without the groups and events
# left with none: both would run, twice each time.
function Remove-GentleAiDuplicates($Hooks, $Gentle) {
  $out = [ordered]@{}
  foreach ($event in @($Hooks.Keys)) {
    $runs = @(if ($Gentle.Contains($event)) { Get-HookCommands ([ordered]@{ $event = $Gentle[$event] }) | ForEach-Object { Get-HookArguments $_ } })
    if ($runs.Count -eq 0) { $out[$event] = $Hooks[$event]; continue }
    $groups = [System.Collections.Generic.List[object]]::new()
    foreach ($group in @($Hooks[$event])) {
      if ($group -isnot [System.Collections.IDictionary] -or -not $group.Contains('hooks')) { $groups.Add($group); continue }
      $all = @(@($group['hooks']) | Where-Object { $null -ne $_ })
      $kept = @($all | Where-Object { -not ($_ -is [System.Collections.IDictionary] -and [string] $_['command'] -match '^\s*gentle-ai(?:\.exe)?(?=\s|$)' -and $runs -contains (Get-HookArguments ([string] $_['command']))) })
      if ($kept.Count -eq $all.Count) { $groups.Add($group); continue }
      if ($kept.Count -eq 0) { continue }
      $copy = Copy-Dict $group
      $copy['hooks'] = $kept
      $groups.Add($copy)
    }
    if ($groups.Count -gt 0) { $out[$event] = $groups.ToArray() }
  }
  return $out
}

# $Hooks with the groups of $More added, each event's after its own; a group whose commands
# $Hooks already runs for that event is left out.
function Join-Hooks($Hooks, $More) {
  $out = [ordered]@{}
  foreach ($event in @($Hooks.Keys)) { $out[$event] = @($Hooks[$event]) }
  foreach ($event in @($More.Keys)) {
    $groups = [System.Collections.Generic.List[object]]::new()
    if ($out.Contains($event)) { foreach ($group in $out[$event]) { $groups.Add($group) } }
    $have = @($groups | ForEach-Object { @($_['hooks']) } | ForEach-Object { [string] $_['command'] })
    foreach ($group in $More[$event]) {
      if (@($group['hooks'] | Where-Object { $have -notcontains [string] $_['command'] }).Count -eq 0) { continue }
      $groups.Add($group)
    }
    $out[$event] = $groups.ToArray()
  }
  return $out
}

# The folder Gentle AI's installer wrote for skill $Name, or $null.
function Get-GentleAiSkillDir([string] $Name) {
  $dir = Get-GentleAiOutput
  if (-not $dir) { return $null }
  $skill = Join-Path $dir "skills/$Name"
  if ($Name -eq '_shared') { return $(if (Test-Path -LiteralPath $skill -PathType Container) { $skill }) }
  return $(if (Test-Path -LiteralPath (Join-Path $skill 'SKILL.md') -PathType Leaf) { $skill })
}

# The files of a folder (relative path -> bytes), junk left out.
function Get-FolderFiles([string] $Source) {
  $files = [ordered]@{}
  foreach ($file in Get-ChildItem -LiteralPath $Source -Recurse -File -Force | Sort-Object FullName) {
    $relative = [IO.Path]::GetRelativePath($Source, $file.FullName).Replace('\', '/')
    if (Test-JunkPath $relative) { continue }
    $files[$relative] = [IO.File]::ReadAllBytes($file.FullName)
  }
  return $files
}

# Gentle AI's agent $Name as its installer wrote it, with this machine's model, or $null.
function Get-GentleAiAgent([string] $Name) {
  $dir = Get-GentleAiOutput
  if (-not $dir) { return $null }
  $path = Join-Path $dir "agents/$Name.md"
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
  $text = (Read-Text $path) -replace "\r\n", "`n"
  $models = Get-WantedModels
  if ($models.Contains($Name) -and (Test-ModelChoice $Name $models[$Name])) { $text = Format-AgentFrontmatter $text $models[$Name].model (Get-Effort $models[$Name]) }
  return $text
}

# $Text with its frontmatter's name set to $Name: Gentle Shell calls its skills
# gentle-ai-<name>, and in the Claude Code folder each keeps the name of its folder.
function Set-SkillName([string] $Text, [string] $Name) {
  $match = [regex]::Match($Text, $FrontmatterPattern)
  if (-not $match.Success) { return $Text }
  $front = $match.Groups[1]
  $renamed = [regex]::Replace($front.Value, '(?m)^name:[^\r\n]*', "name: $Name")
  return $Text.Substring(0, $front.Index) + $renamed + $Text.Substring($front.Index + $front.Length)
}

# $Text with Gentle Shell's names of the copied skills (gentle-ai-<name>) replaced by the
# names they get in the Claude Code folder, so a skill that sends to another still finds it.
function Set-GentleSkillNames([string] $Text) {
  foreach ($name in $GentleSkills) { $Text = [regex]::Replace($Text, "\bgentle-ai-$([regex]::Escape($name))\b", $name) }
  return $Text
}

# $Text with the replacements of $Map (Gentle Shell's text -> Claude Code's, from
# manifest/gentle.json), the longest first so a sentence goes before the names in it.
function Set-GentleText([string] $Text, $Map) {
  foreach ($from in @($Map.Keys | Sort-Object { $_.Length } -Descending)) { $Text = $Text.Replace($from, [string] $Map[$from]) }
  return $Text
}

# The files Gentle Shell's skill $Name should have in a skills folder (relative path ->
# bytes), or $null when the package has no such skill. Its Markdown files name the copied
# skills as the Claude Code folder does.
function Get-GentleSkillFiles([string] $Name) {
  # Gentle AI's installer writes its skills for Claude Code already: they are taken as they are.
  $installed = Get-GentleAiSkillDir $Name
  if ($installed) { return Get-FolderFiles $installed }
  if ($GentleInstallerSkills -contains $Name -and $GentleManifest['skills'] -notcontains $Name) { return $null }
  if (-not (Test-GentlePackage)) { return $null }
  $source = Join-Path (Get-GentlePackage) "skills/$Name"
  if (-not (Test-Path -LiteralPath (Join-Path $source 'SKILL.md') -PathType Leaf)) { return $null }
  $files = [ordered]@{}
  $utf8 = [Text.UTF8Encoding]::new($false)
  foreach ($file in Get-ChildItem -LiteralPath $source -Recurse -File -Force | Sort-Object FullName) {
    $relative = [IO.Path]::GetRelativePath($source, $file.FullName).Replace('\', '/')
    if (Test-JunkPath $relative) { continue }
    # Assigned inside each branch: an if used as a value would unroll the bytes, and an empty file would become $null.
    if ($relative -eq 'SKILL.md') { $bytes = $utf8.GetBytes((Set-GentleSkillNames (Set-SkillName (Read-Text $file.FullName) $Name))) }
    elseif ($relative.EndsWith('.md')) { $bytes = $utf8.GetBytes((Set-GentleSkillNames (Read-Text $file.FullName))) }
    else { $bytes = [IO.File]::ReadAllBytes($file.FullName) }
    $files[$relative] = $bytes
  }
  return $files
}

# Whether the relative path $Relative is one no skill ships (manifest excludeSegments,
# such as .DS_Store or node_modules).
function Test-JunkPath([string] $Relative) {
  return @($Relative.Split('/') | Where-Object { $Config.excludeSegments -contains $_ }).Count -gt 0
}

# How the folder $Dir differs from $Files (relative path -> bytes): Changed, the files
# missing there or different; Extra, the files only there. Junk (Test-JunkPath) counts in
# neither.
function Get-FolderDiff([string] $Dir, $Files) {
  $changed = [System.Collections.Generic.List[string]]::new()
  $extra = [System.Collections.Generic.List[string]]::new()
  foreach ($relative in @($Files.Keys)) {
    $path = Join-Path $Dir $relative
    if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or -not [Linq.Enumerable]::SequenceEqual([byte[]] [IO.File]::ReadAllBytes($path), [byte[]] $Files[$relative])) { $changed.Add($relative) }
  }
  if (Test-Path -LiteralPath $Dir -PathType Container) {
    foreach ($file in Get-ChildItem -LiteralPath $Dir -Recurse -File -Force | Sort-Object FullName) {
      $relative = [IO.Path]::GetRelativePath($Dir, $file.FullName).Replace('\', '/')
      if (-not (Test-JunkPath $relative) -and -not $Files.Contains($relative)) { $extra.Add($relative) }
    }
  }
  return [pscustomobject]@{ Changed = $changed.ToArray(); Extra = $extra.ToArray() }
}

# Writes the files of $Item (a Gentle Shell skill) that are missing or differ, each after a
# backup. Files only on this machine stay; -Prune deletes them, after a backup.
function Write-GentleSkill($Item) {
  foreach ($relative in $Item.Diff.Changed) {
    $path = Join-Path $Item.Target $relative
    Backup $path
    New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
    [IO.File]::WriteAllBytes($path, [byte[]] $Item.Files[$relative])
  }
}

# Install's part for the files of yours in a copied skill: named, or deleted with -Prune.
function Resolve-GentleExtras($Item) {
  foreach ($relative in $Item.Diff.Extra) {
    $label = "$($Item.Label)/$relative"
    if (-not $Prune) { Warn (T 'only on this machine: {0} (use -Prune to delete it)' @($label)); continue }
    Step (T 'delete {0}' @($label))
    if ($DryRun) { continue }
    $path = Join-Path $Item.Target $relative
    Backup $path
    Remove-Item -LiteralPath $path -Force
  }
}

# Gentle Shell's agent $Name as a Claude Code agent: Text, or $null when the package has
# none or none of its tools has a Claude Code name, and Lacks, the tools it lists that
# Claude Code lacks but its text still names. Its tools take Claude Code's names
# (manifest/gentle.json), in its frontmatter and where its text names one in backticks
# (`read` -> `Read`), after the agentText replacements; a tool with no such name is left
# out, and an agent that lists no tools keeps every tool, as in Gentle Shell; claudeTools
# adds the tools of the MCP servers float-ai installs. It gets the
# model and effort this machine chose for it (manifest/models.json, setup). Line endings
# become LF.
function Get-GentleAgent([string] $Name) {
  $none = [pscustomobject]@{ Text = $null; Lacks = @() }
  # Gentle AI's installer writes its agents for Claude Code already.
  $installed = Get-GentleAiAgent $Name
  if ($null -ne $installed) { return [pscustomobject]@{ Text = $installed; Lacks = @() } }
  $path = Join-Path (Get-GentlePackage) "assets/agents/$Name.md"
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $none }
  $text = (Read-Text $path) -replace "\r\n", "`n"
  $match = [regex]::Match($text, $FrontmatterPattern)
  if (-not $match.Success) { return $none }
  $lines = [System.Collections.Generic.List[string]]::new()
  $tools = [System.Collections.Generic.List[string]]::new()
  $dropped = [System.Collections.Generic.List[string]]::new()
  $add = {
    param([string] $Item)
    $Item = $Item.Trim().Trim('"', "'")
    if ($GentleTools.Contains($Item)) { if ($tools -notcontains $GentleTools[$Item]) { $tools.Add($GentleTools[$Item]) } }
    elseif ($Item -match '^[A-Za-z_][\w-]*$') { $dropped.Add($Item) }
  }
  $inTools = $false
  $listed = $false
  foreach ($line in $match.Groups[1].Value -split '\n') {
    if ($inTools -and $line -match '^\s*-\s*(.*)$') { & $add $Matches[1]; continue }
    $inTools = $false
    if ($line -match '^tools:\s*(.*)$') {
      $listed = $true
      $inline = $Matches[1].Trim()
      if ($inline) { foreach ($item in ($inline.Trim('[', ']') -split ',')) { & $add $item } } else { $inTools = $true }
      continue
    }
    if ($line -match '^(model|effort):') { continue }
    $lines.Add($line)
  }
  if ($listed -and $tools.Count -eq 0) { return $none }
  if ($listed -and $GentleClaudeTools.Contains($Name)) { foreach ($tool in $GentleClaudeTools[$Name]) { if ($tools -notcontains $tool) { $tools.Add($tool) } } }
  if ($listed) { $lines.Add("tools: $($tools -join ', ')") }
  $body = $text.Substring($match.Length)
  $body = Set-GentleText $body $GentleAgentText
  foreach ($tool in @($GentleTools.Keys)) { $body = $body.Replace("``$tool``", "``$($GentleTools[$tool])``") }
  $lacks = @($dropped | Where-Object { $body.Contains("``$_``") })
  $converted = "---`n" + ($lines -join "`n") + "`n---" + $body
  $models = Get-WantedModels
  if ($models.Contains($Name) -and (Test-ModelChoice $Name $models[$Name])) { $converted = Format-AgentFrontmatter $converted $models[$Name].model (Get-Effort $models[$Name]) }
  return [pscustomobject]@{ Text = $converted; Lacks = $lacks }
}

# The warning for an agent whose text names $Tool, which Claude Code lacks.
function Get-LacksWarning([string] $Label, [string] $Tool) { return T '{0} names {1}, a Gentle Shell tool Claude Code lacks: what it says of it does not apply there' @($Label, $Tool) }

# float-ai's own agents that Gentle Shell's replace (manifest/gentle.json replaces) and are
# still in the Claude Code folder, once $Items has their replacement: each one's label and
# the replacement's name.
function Get-ReplacedAgents($Items) {
  $out = [System.Collections.Generic.List[object]]::new()
  if (-not (Test-Chosen 'components' 'workflow')) { return , $out.ToArray() }
  foreach ($old in @($GentleReplaces.Keys)) {
    $new = $GentleReplaces[$old]
    $target = Join-Path $ClaudeDir "agents/$old.md"
    if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { continue }
    if (-not @($Items | Where-Object { $_.Kind -eq 'agent' -and $_.Name -eq $new -and (Test-GentleFound $_) })) { continue }
    $out.Add([pscustomobject]@{ Label = "agents/$old.md"; Target = $target; New = $new })
  }
  return , $out.ToArray()
}

# What Gentle Shell brings to the Claude Code folder: each item's label, its target and
# whether the target already matches; Text, Files or Source is what goes there. $null
# when the package was not given or not found.
function Get-GentleItems([switch] $AgentsOnly) {
  if (-not (Test-GentlePackage)) { return $null }
  $items = [System.Collections.Generic.List[object]]::new()
  if (-not $AgentsOnly) {
    foreach ($name in $GentleSkills) {
      if (-not (Test-Chosen 'skills' $name)) { continue }
      $target = Join-Path $ClaudeDir "skills/$name"
      $files = Get-GentleSkillFiles $name
      # One only Gentle AI's installer brings is not looked for elsewhere: when the installer did
      # not run, Show-GentleAiWarning says why it is missing; when it ran without it, it is named.
      if ($null -eq $files -and (Test-InstallerOnly $name 'skills') -and -not (Get-GentleAiOutput)) { continue }
      $diff = if ($null -ne $files) { Get-FolderDiff $target $files } else { $null }
      $items.Add([pscustomobject]@{ Kind = 'skill'; Name = $name; Label = "skills/$name"; Target = $target; Files = $files; Diff = $diff; Text = $null; Source = $null; Lacks = @(); Ok = $null -ne $diff -and $diff.Changed.Count -eq 0 })
    }
    $shared = Get-GentleAiSkillDir '_shared'
    if ($shared) {
      $target = Join-Path $ClaudeDir 'skills/_shared'
      $files = Get-FolderFiles $shared
      $diff = Get-FolderDiff $target $files
      $items.Add([pscustomobject]@{ Kind = 'skill'; Name = '_shared'; Label = 'skills/_shared'; Target = $target; Files = $files; Diff = $diff; Text = $null; Source = $null; Lacks = @(); Ok = $diff.Changed.Count -eq 0 })
    }
    foreach ($doc in $GentleDocs) {
      $source = Join-Path (Get-GentlePackage) $doc
      $target = Join-Path $ClaudeDir $doc
      $found = Test-Path -LiteralPath $source -PathType Leaf
      $items.Add([pscustomobject]@{ Kind = 'doc'; Name = $doc; Label = $doc; Target = $target; Files = $null; Diff = $null; Text = $null; Source = $(if ($found) { $source }); Lacks = @(); Ok = $found -and (Test-Path -LiteralPath $target -PathType Leaf) -and (Get-Hash $source) -eq (Get-Hash $target) })
    }
  }
  # The agents belong to the workflow, as float-ai's own do.
  if (Test-Chosen 'components' 'workflow') {
    foreach ($name in $GentleAgents) {
      if (-not (Test-AgentWanted $name)) { continue }
      $target = Join-Path $ClaudeDir "agents/$name.md"
      $agent = Get-GentleAgent $name
      $text = $agent.Text
      if ($null -eq $text -and (Test-InstallerOnly $name 'agents') -and -not (Get-GentleAiOutput)) { continue }
      $items.Add([pscustomobject]@{ Kind = 'agent'; Name = $name; Label = "agents/$name.md"; Target = $target; Files = $null; Diff = $null; Text = $text; Source = $null; Lacks = $agent.Lacks; Ok = $null -ne $text -and (Test-Path -LiteralPath $target -PathType Leaf) -and (Read-Text $target) -ceq $text })
    }
  }
  return , $items.ToArray()
}

# Whether the agent $Name is installed: one that only a skill uses, when that skill is selected.
function Test-AgentWanted([string] $Name) {
  $skill = Get-AgentSkill $Name
  return -not $skill -or (Test-Chosen 'skills' $skill)
}

# Whether $Name (of manifest/gentle.json's $Group, skills or agents) comes only from Gentle AI's installer.
function Test-InstallerOnly([string] $Name, [string] $Group) {
  $listed = @(if ($GentleManifest.Contains($Group)) { $GentleManifest[$Group] })
  $installer = if ($Group -eq 'skills') { $GentleInstallerSkills } else { $GentleInstallerAgents }
  return $installer -contains $Name -and $listed -notcontains $Name
}

# Whether $Item was found in the package.
function Test-GentleFound($Item) { return $null -ne $Item.Files -or $null -ne $Item.Text -or $null -ne $Item.Source }

# What install takes from Gentle Shell and the Claude Code folder lacks: their labels.
function Get-GentleMissing([switch] $AgentsOnly) {
  $labels = [System.Collections.Generic.List[string]]::new()
  if (-not $AgentsOnly) {
    foreach ($name in $GentleSkills) {
      if (Test-InstallerOnly $name 'skills') { continue }
      if ((Test-Chosen 'skills' $name) -and -not (Test-Path -LiteralPath (Join-Path $ClaudeDir "skills/$name/SKILL.md"))) { $labels.Add("skills/$name") }
    }
  }
  if (Test-Chosen 'components' 'workflow') {
    foreach ($name in $GentleAgents) {
      if ((Test-InstallerOnly $name 'agents') -or -not (Test-AgentWanted $name)) { continue }
      if (-not (Test-Path -LiteralPath (Join-Path $ClaudeDir "agents/$name.md"))) { $labels.Add("agents/$name.md") }
    }
  }
  return , $labels.ToArray()
}

# Without the gentle-pi package (no Gentle Shell here) there is nothing to copy: what an
# earlier install copied stays, and what is missing is pointed out. Without Gentle AI's
# installer either, one line says how to get both (Show-GentleMissing).
function Install-FromGentle([switch] $AgentsOnly) {
  if (-not (Get-GentlePackage)) {
    $missing = Get-GentleMissing -AgentsOnly:$AgentsOnly
    if ($missing.Count -eq 0 -and -not (Test-GentleAiWarning) -and -not (Test-GentleNone)) { return }
    Section 'From Gentle Shell'
    Show-GentleMissing
    if ($missing.Count -gt 0) { Warn (T 'Gentle Shell was not found, so these were not installed: {0}' @($missing -join ', ')) }
    return
  }
  Section 'From Gentle Shell'
  $items = Get-GentleItems -AgentsOnly:$AgentsOnly
  Show-GentleAiWarning
  if ($null -eq $items) { Warn (T 'Gentle Shell was not found at {0}: its skills ({1}) and agents were not installed' @((Get-GentlePackage), ($GentleSkills -join ', '))); return }
  foreach ($item in $items) {
    if (-not (Test-GentleFound $item)) { Warn (T 'Gentle Shell has no {0} that Claude Code can use' @($item.Label)); continue }
    if ($item.Ok) { Ok $item.Label }
    else {
      Step (T 'copy {0} from Gentle Shell' @($item.Label))
      if (-not $DryRun) {
        switch ($item.Kind) {
          'skill' { Write-GentleSkill $item; if ($item.Name -ne '_shared') { Add-InstalledRecord 'skills' $item.Name } }
          'doc' { Backup $item.Target; New-Item -ItemType Directory -Path (Split-Path -Parent $item.Target) -Force | Out-Null; Copy-Item -LiteralPath $item.Source -Destination $item.Target -Force }
          'agent' { Backup $item.Target; Write-Text $item.Target $item.Text }
        }
      }
    }
    foreach ($tool in $item.Lacks) { Warn (Get-LacksWarning $item.Label $tool) }
    if ($item.Kind -eq 'skill') { Resolve-GentleExtras $item }
  }
  foreach ($old in (Get-ReplacedAgents $items)) {
    Step (T 'delete {0} ({1} replaces it)' @($old.Label, $old.New))
    if ($DryRun) { continue }
    Backup $old.Target
    Remove-Item -LiteralPath $old.Target -Force
  }
}

# A catalog skill just put in the Claude Code folder, into Gentle Shell's too, so both
# engines run the same commit. Only for the whole machine, not a project.
function Install-SkillForGentle($Skill) {
  if ($script:ProjectDir -or -not $GentleDir) { return }
  $base = Join-Path $GentleDir 'skills'
  if ((Get-SkillState $Skill $base) -ne 'ok') { Install-GentleSkill $Skill $base }
}

# A catalog skill into Gentle Shell's skills folder $Base, recorded once it is there.
function Install-GentleSkill($Skill, [string] $Base) {
  Install-Skill $Skill $Base
  if (Test-Path -LiteralPath (Join-Path $Base "$($Skill.name)/SKILL.md")) { Add-InstalledRecord 'gentleSkills' $Skill.name }
}

# The catalog skills and the MCP servers install puts in Gentle Shell's folder.
function Get-GentleWantedSkills { return @($Catalog | ForEach-Object { Resolve-Skill $_ } | Where-Object { Test-SkillWanted $_ } | ForEach-Object name) }
function Get-GentleWantedMcp { return @((Get-WantedMcp).Keys | Where-Object { $GentleMcpSkip -notcontains $_ }) }

# Gentle Shell's MCP servers (none when it has no mcp.json), or $null when its mcp.json is not valid.
function Get-GentleServers {
  $json = Read-GentleMcp (Join-Path $GentleDir 'mcp.json')
  if ($null -eq $json) { return $null }
  if ($json.Contains('mcpServers')) { return $json['mcpServers'] }
  return [ordered]@{}
}

# Whether $Server, in Gentle Shell's mcp.json, runs what the repository's $Wanted runs: the
# same command and arguments, or the same address. One set up by hand otherwise is not float-ai's.
function Test-GentleServerOurs($Server, $Wanted) {
  if ($Server -isnot [System.Collections.IDictionary] -or $Wanted -isnot [System.Collections.IDictionary]) { return $false }
  $Wanted = Expand-Tokens $Wanted
  foreach ($key in 'command', 'args', 'url') {
    $mine = if ($Server.Contains($key)) { $Server[$key] } else { $null }
    $theirs = if ($Wanted.Contains($key)) { $Wanted[$key] } else { $null }
    if ($null -eq $mine -and $null -eq $theirs) { continue }
    if ($null -eq $mine -or $null -eq $theirs -or -not (Same $mine $theirs)) { return $false }
  }
  return $true
}

# What install put in Gentle Shell's folder and the repository no longer asks for, by the
# install record (gentleSkills, gentleMcp), as far as it is still there.
function Get-GentleDropped {
  if ($script:ProjectDir -or -not $GentleDir) { return , @() }
  $base = Join-Path $GentleDir 'skills'
  $wantedSkills = @(Get-GentleWantedSkills)
  $skills = @(Get-InstalledRecord 'gentleSkills' | Where-Object { $wantedSkills -cnotcontains $_ -and (Test-Path -LiteralPath (Join-Path $base $_)) } |
      ForEach-Object { [pscustomobject]@{ Kind = 'skill'; Name = $_ } })
  $servers = Get-GentleServers
  $wantedMcp = @(Get-GentleWantedMcp)
  $mcp = @(Get-InstalledRecord 'gentleMcp' | Where-Object { $wantedMcp -cnotcontains $_ -and $null -ne $servers -and $servers.Contains($_) } |
      ForEach-Object { [pscustomobject]@{ Kind = 'mcp'; Name = $_ } })
  return , @(@($skills) + @($mcp))
}

# Install's part for Gentle Shell's folder: say what the repository dropped there, or remove it
# with -Prune, after a backup: a skill folder moved to the backups, a server taken out of mcp.json.
function Resolve-GentleDropped {
  $dropped = Get-GentleDropped
  if ($dropped.Count -eq 0) { return }
  if (-not $Prune) {
    foreach ($extra in $dropped) { Warn (T 'no longer in the repository: {0} {1} in Gentle Shell (use -Prune to remove it)' @($extra.Kind, $extra.Name)) }
    return
  }
  foreach ($extra in $dropped) {
    if ($extra.Kind -eq 'skill') {
      Step (T 'move skill {0} to the backups' @($extra.Name))
      if ($DryRun) { continue }
      $source = Join-Path $GentleDir "skills/$($extra.Name)"
      $target = (Get-BackupCopies (Get-BackupPath $source) -Folder).Next
      try {
        New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
        Move-Item -LiteralPath $source -Destination $target -Force
      }
      catch { Warn (T 'could not move skill {0} to the backups: {1}' @($extra.Name, $_.Exception.Message)); $script:PruneFailed++; continue }
      Remove-InstalledRecord 'gentleSkills' $extra.Name
    }
    else {
      $file = Join-Path $GentleDir 'mcp.json'
      Step (T 'remove MCP server {0} from {1}' @($extra.Name, (Format-Home $file)))
      if ($DryRun) { continue }
      Backup $file
      $json = Read-GentleMcp $file
      $json['mcpServers'].Remove($extra.Name)
      Write-Json $file $json
      Remove-InstalledRecord 'gentleMcp' $extra.Name
    }
    Ok (T 'removed {0} {1} from Gentle Shell' @($extra.Kind, $extra.Name))
  }
}

# A server as Gentle Shell's mcp.json takes it: Claude Code's own keys left out.
function ConvertTo-GentleMcp($Server) {
  $out = Copy-Dict $Server
  foreach ($key in 'alwaysLoad') { if ($out.Contains($key)) { $out.Remove($key) } }
  return $out
}

# Gentle Shell's mcp.json as a dictionary (empty when there is none), or $null when it is
# not a JSON object whose mcpServers, if any, is one: install and doctor leave it alone.
function Read-GentleMcp([string] $File) {
  try { $json = Read-Json $File } catch { return $null }
  if ($json -isnot [System.Collections.IDictionary]) { return $null }
  if ($json.Contains('mcpServers') -and $json['mcpServers'] -isnot [System.Collections.IDictionary]) { return $null }
  return $json
}

# The catalog skills and the MCP servers, for Gentle Shell: into its agent folder. A server
# Gentle Shell already lists is left as it is. Only for the whole machine, not a project.
function Install-ForGentle {
  if ($script:ProjectDir -or -not $GentleDir) { return }
  Section 'Gentle Shell'
  $base = Join-Path $GentleDir 'skills'
  foreach ($entry in $Catalog) {
    $skill = Resolve-Skill $entry
    if (-not (Test-SkillWanted $skill)) { continue }
    if ((Get-SkillState $skill $base) -eq 'ok') { Ok "skills/$($skill.name)"; continue }
    Install-GentleSkill $skill $base
  }
  $file = Join-Path $GentleDir 'mcp.json'
  $json = Read-GentleMcp $file
  if ($null -eq $json) { Warn (T '{0} is not valid: its MCP servers were left as they are' @(Format-Home $file)); return }
  $servers = if ($json.Contains('mcpServers')) { Copy-Dict $json['mcpServers'] } else { [ordered]@{} }
  $wanted = Get-WantedMcp
  $machine = Get-MachineMcp
  $added = @()
  foreach ($name in @($wanted.Keys)) {
    if ($GentleMcpSkip -contains $name) { continue }
    if ($servers.Contains($name)) { Ok (T 'MCP server {0}' @($name)); continue }
    # A secret Claude Code's copy holds fills Gentle Shell's too.
    $server = Resolve-Mcp $name $wanted[$name] $(if ($machine.Contains($name)) { $machine[$name] } else { $null })
    if ($null -eq $server) { continue }
    Step (T 'add MCP server {0} to {1}' @($name, (Format-Home $file)))
    $servers[$name] = ConvertTo-GentleMcp $server
    $added += $name
  }
  if ($added.Count -eq 0 -or $DryRun) { return }
  Backup $file
  $json['mcpServers'] = $servers
  Write-Json $file $json
  foreach ($name in $added) { Add-InstalledRecord 'gentleMcp' $name }
}

# Doctor's part: what differs from what install would bring from and to Gentle Shell.
function Test-Gentle {
  $items = Get-GentleItems
  if (-not (Get-GentlePackage)) {
    $missing = Get-GentleMissing
    if ($missing.Count -gt 0 -or (Test-GentleAiWarning) -or (Test-GentleNone)) {
      Section 'From Gentle Shell'
      Show-GentleMissing
      if ($missing.Count -gt 0) { Warn (T 'Gentle Shell was not found, so these were not installed: {0}' @($missing -join ', ')) }
    }
  } elseif ($null -eq $items) {
    Section 'From Gentle Shell'
    Show-GentleAiWarning
    Warn (T 'Gentle Shell was not found at {0}: its skills ({1}) and agents were not installed' @((Get-GentlePackage), ($GentleSkills -join ', ')))
  }
  if ($null -ne $items) {
    Section 'From Gentle Shell'
    Show-GentleAiWarning
    foreach ($item in $items) {
      if (-not (Test-GentleFound $item)) { Warn (T 'Gentle Shell has no {0} that Claude Code can use' @($item.Label)) }
      elseif (-not (Test-Path -LiteralPath $item.Target)) { Drift-Note (T 'missing on this machine: {0}' @($item.Label)) }
      elseif (-not $item.Ok) { Drift-Note (T 'differs: {0}' @($item.Label)) }
      else { Ok $item.Label }
      if ($null -ne $item.Diff) { foreach ($relative in $item.Diff.Extra) { Drift-Note (T 'only on this machine: {0}' @("$($item.Label)/$relative")) } }
      foreach ($tool in $item.Lacks) { Warn (Get-LacksWarning $item.Label $tool) }
    }
    foreach ($old in (Get-ReplacedAgents $items)) { Drift-Note (T '{0} is still here, replaced by {1} (the next install removes it)' @($old.Label, $old.New)) }
  }
  if ($script:ProjectDir -or -not $GentleDir) { return }
  Section 'Gentle Shell'
  $base = Join-Path $GentleDir 'skills'
  foreach ($entry in $Catalog) {
    $skill = Resolve-Skill $entry
    if (-not (Test-SkillWanted $skill)) { continue }
    $state = Get-SkillState $skill $base
    if ($state -ne 'ok') { Drift-Note (T 'skill {0}: {1}' @($skill.name, (T $state))) } else { Ok "skills/$($skill.name)" }
  }
  foreach ($extra in (Get-GentleDropped)) { Drift-Note (T 'no longer in the repository: {0} {1} in Gentle Shell ({2} removes it)' @($extra.Kind, $extra.Name, 'float-ai install -Prune')) }
  $file = Join-Path $GentleDir 'mcp.json'
  $json = Read-GentleMcp $file
  if ($null -eq $json) { Warn (T '{0} is not valid: its MCP servers were left as they are' @(Format-Home $file)); return }
  $servers = if ($json.Contains('mcpServers')) { $json['mcpServers'] } else { [ordered]@{} }
  foreach ($name in @((Get-WantedMcp).Keys)) {
    if ($GentleMcpSkip -contains $name) { continue }
    if ($servers.Contains($name)) { Ok (T 'MCP server {0}' @($name)) } else { Drift-Note (T 'missing MCP server: {0}' @($name)) }
  }
}

function Update-Skills {
  $path = Join-Path $Root 'manifest/skills.json'
  $manifest = Read-Json $path
  $changed = $false
  foreach ($skill in $manifest['skills']) {
    if ($Names -and $Names -notcontains $skill.name) { continue }
    $head = Get-LatestRef $skill.repo
    if (-not $head) { Warn (T 'could not reach {0}' @($skill.repo)); continue }
    if ($head -eq $skill.ref) { Ok (T '{0} is at the latest commit' @($skill.name)); continue }
    Step (T 'update {0}: {1} {2} {3}' @($skill.name, $skill.ref.Substring(0, 7), [char] 0x2192, $head.Substring(0, 7)))
    $skill.ref = $head
    $changed = $true
    if (Test-SkillWanted $skill) { Install-Skill $skill; Install-SkillForGentle $skill }
  }
  if ($changed -and -not $DryRun) {
    Write-Json $path $manifest
    Say 'manifest/skills.json updated. Review it with git diff before you commit it.'
  }
}

# Where a selected catalog skill stands on this machine: the commit installed, the newest
# one in its repository (not looked for with -Offline, unless -Ask), and whether this machine
# updated it past the repository's pin.
function Get-SkillUpdateState($Entry, [switch] $Ask) {
  $skill = Resolve-Skill $Entry
  $dir = Join-Path $ClaudeDir "skills/$($skill.name)"
  $marker = Read-SourceMarker $dir
  $installed = if ($marker.Contains('ref')) { [string] $marker['ref'] } else { $null }
  $latest = if ($Offline -and -not $Ask) { $null } else { Get-LatestRef $skill.repo }
  $status = if (-not (Test-Path -LiteralPath $dir)) { 'missing' }
    elseif (-not $installed) { 'untracked' }
    elseif (-not $latest) { 'unknown' }
    elseif ($latest -ne $installed) { 'update' }
    # The newest commit is installed, but this setup pins another one: install would replace it.
    elseif ($installed -ne $skill.ref) { 'replaced' }
    else { 'latest' }
  return [pscustomobject]@{ Skill = $skill; Name = $skill.name; Pinned = $Entry.ref; Local = ($skill.ref -ne $Entry.ref); Installed = $installed; Latest = $latest; Status = $status }
}

function Format-SkillUpdateState($State) {
  $short = { param($ref) if ($ref) { $ref.Substring(0, [Math]::Min(7, $ref.Length)) } else { '' } }
  $text = switch ($State.Status) {
    'missing' { T 'not installed' }
    'untracked' { T 'installed by hand, not by float-ai' }
    'update' { T '{0} -> {1} available' @((& $short $State.Installed), (& $short $State.Latest)) }
    'latest' { T '{0}, the latest' @(& $short $State.Installed) }
    'replaced' { T '{0}, the latest, but install would change it to {1}' @((& $short $State.Installed), (& $short $State.Skill.ref)) }
    default { "$(& $short $State.Installed)$(if ($Offline) { '' } else { T ', newest commit not checked' })" }
  }
  if ($State.Local) { $text += T ' (updated on this machine)' }
  return $text
}

# $Text as one argument to type in a shell, left bare when it holds only letters, digits and
# the punctuation names use. Double quotes, as -Project has, work in PowerShell, cmd and POSIX
# shells while the text holds nothing they expand or end on: $, `, ", \, ! (bash and zsh
# history) and the curly double quotes PowerShell reads as straight ones. Otherwise single
# quotes keep it literal in the shell float-ai runs from on this system (PowerShell on Windows,
# a POSIX shell elsewhere), with a quote inside written as that shell expects.
function Format-Argument([string] $Text) {
  if ($Text -match '^[\w.][\w@./:+-]*$') { return $Text }
  if ($Text -notmatch '[$`"\\!\u201C-\u201E]') { return "`"$Text`"" }
  # PowerShell ends a single-quoted string on the curly single quotes too; doubling escapes each.
  if ($IsWindows) { return "'" + ($Text -replace "(['\u2018-\u201B])", '$1$1') + "'" }
  return "'" + $Text.Replace("'", "'\''") + "'"
}

# The -Project argument that keeps a command printed as a hint in this scope ('' in global scope).
function Get-ProjectArgument {
  if (-not $script:ProjectDir) { return '' }
  return " -Project `"$($script:ProjectDir)`""
}

function Show-Skills {
  Section 'Skills from their repositories (manifest/skills.json)'
  foreach ($entry in $Catalog) {
    if (-not (Test-SkillWanted $entry)) { continue }
    $state = Get-SkillUpdateState $entry
    $line = "  {0,-16} {1}" -f $state.Name, (Format-SkillUpdateState $state)
    if ($state.Status -in @('update', 'replaced')) { Say (Paint ok $line) } else { Say $line }
  }
  Say (T 'Update one with: {0}' @("float-ai skills <name>$(Get-ProjectArgument)"))
}

# Installs each named catalog skill at its repository's newest commit, for this machine only:
# the commit goes to float.local.json (skillRefs), manifest/skills.json is left as it is.
# Returns how many could not be updated.
function Update-LocalSkills([string[]] $Only) {
  $failed = 0
  $backups = $false
  # Whatever happens, an attempted update makes the saved check stale: the menu drops its star.
  try {
    foreach ($name in $Only) {
      Enter-LiveItem $name
      $entry = $Catalog | Where-Object { $_.name -eq $name } | Select-Object -First 1
      if ($null -eq $entry) { Warn (T '{0} is not a skill in manifest/skills.json' @($name)); $failed++; continue }
      # The catalog's spelling: pins are looked up by it, and case counts there.
      $name = $entry.name
      if (-not (Test-SkillWanted $entry)) { Warn (T '{0} is not selected: choose it in setup first' @($name)); $failed++; continue }
      $state = Get-SkillUpdateState $entry
      if (-not $state.Latest -and $Offline) { Warn (T 'skill {0}: not updated, because -Offline does not look for its newest commit' @($name)); $failed++; continue }
      if (-not $state.Latest) { Warn (T 'skill {0}: could not reach {1}' @($name, $entry.repo)); $failed++; continue }
      if ($state.Status -eq 'latest') { Ok (T '{0} is at the latest commit' @($name)); continue }
      $target = Copy-Dict $entry
      $target['ref'] = $state.Latest
      # The newest commit may be installed already (this setup pinned another one): then only the choice is kept.
      if ($state.Installed -ne $state.Latest) {
        if (-not $DryRun -and -not $backups) { Say (T 'Backups go to {0}' @(Format-Home $BackupDir)); $backups = $true }
        Install-Skill $target
        Install-SkillForGentle $target
        if ($DryRun) { continue }
        if ((Get-SkillState $target) -ne 'ok') { Warn (T 'skill {0}: not updated' @($name)); $failed++; continue }
      } else {
        if ($DryRun) { Step (T 'keep skill {0} at {1}' @($name, $state.Latest.Substring(0, 7))) }
        Install-SkillForGentle $target
        if ($DryRun) { continue }
      }
      $local = Copy-Dict $script:Local
      $saved = Get-Choice 'skillRefs' $null
      $pins = [ordered]@{}
      # Pins the repository moved past are dropped; so is a value that is not a list of pins.
      if ($saved -is [System.Collections.IDictionary]) {
        foreach ($key in @($saved.Keys)) {
          $other = $Catalog | Where-Object { $_.name -ceq $key } | Select-Object -First 1
          if ($null -ne $other -and $saved[$key] -is [System.Collections.IDictionary] -and $saved[$key]['base'] -eq $other.ref) { $pins[$key] = $saved[$key] }
        }
      }
      # At the repository's own pin, nothing needs keeping.
      if ($state.Latest -eq $entry.ref) { $pins.Remove($name) } else { $pins[$name] = [ordered]@{ ref = $state.Latest; base = $entry.ref } }
      if ($pins.Count -gt 0 -or $local.Contains('skillRefs')) {
        if ($pins.Count -gt 0) { $local['skillRefs'] = $pins } else { $local.Remove('skillRefs') }
        Write-Json $LocalPath $local
        $script:Local = Read-Local $LocalPath
        # In a project, the choices file stays out of git, as install leaves it.
        Protect-LocalFiles
      }
      Ok (T '{0} updated to {1}' @($name, $state.Latest.Substring(0, 7)))
    }
  }
  finally { if (@($Only).Count -gt 0) { Clear-UpdateCache } }
  return $failed
}
