# ------------------------------------------------------------------ upgrade and link

# Pulls the latest float-ai, then installs it with a fresh process, so the new script runs.
# Returns the exit code: 1 when the pull fails, otherwise the install's.
# Whether an upgrade may update Gentle Shell: only the package npm installed for the whole
# machine, never a folder FLOAT_GENTLE_PACKAGE names, nor for one project.
function Test-GentleUpgradable { return -not $env:FLOAT_GENTLE_PACKAGE -and -not $script:ProjectDir }

# Updates Gentle Shell when it is installed and npm has a newer one. Returns whether that went
# well; without the package, a newer version or an answer from npm there is nothing to do.
function Update-GentleShell {
  if ($Offline -or -not (Test-GentleUpgradable)) { return $true }
  $tool = @(Get-Tools | Where-Object { $_.name -eq 'gentle-pi' }) | Select-Object -First 1
  if (-not $tool -or (Get-ToolState $tool).Status -ne 'update') { return $true }
  return (Update-Tools @('gentle-pi') -Upgrading) -eq 0
}

function Invoke-Upgrade {
  $live = -not $Bundled -and -not $DryRun -and (Test-LiveWanted)
  if ($live) { Start-Live (T 'Update float-ai') @('float-ai', 'gentle-pi') -Task; Enter-LiveItem 'float-ai' } else { Section 'Update float-ai' }
  # The copy that ships with an app is never pulled: the app's own update replaces it.
  if ($Bundled) { Warn (T 'this float-ai ships with the app and updates with it: update the app to get a newer float-ai'); return 1 }
  Step (T '{0} in {1}' @('git pull --ff-only', (Format-Home $Root)))
  if (-not $DryRun) {
    # A local branch with no remote branch to follow has nothing to pull: say so, instead of git's advice.
    $upstream = "$(git -C $Root rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null)".Trim()
    if ($LASTEXITCODE -ne 0 -or $upstream -eq '') {
      $branch = "$(git -C $Root rev-parse --abbrev-ref HEAD 2>$null)".Trim()
      Warn (T 'the float-ai folder is on branch {0}, which follows no remote branch: run git -C "{1}" switch main, then try again' @($branch, $Root))
      if ($live) { Stop-Live (T 'float-ai was not updated.') -Failed }
      return 1
    }
    $code = @(Invoke-Program @('git', '-C', $Root, 'pull', '--ff-only'))[-1]
    if ($code -ne 0) { Warn (T 'could not pull {0} without a merge: local changes or local commits are in the way (see git''s message above)' @($upstream)); if ($live) { Stop-Live (T 'float-ai was not updated.') -Failed }; return 1 }
    # The checkout is now at its upstream, whatever the install after it does: the saved check is stale.
    Clear-UpdateCache
  }
  # Before the install, which copies what the package holds. When it cannot be updated, the
  # install goes on with the version that is here, and the upgrade still ends as failed.
  $gentle = Update-GentleShell
  $gentleText = T 'Gentle Shell was not updated: close it and try again, or run {0} in a terminal with permission to write there' @('npm install -g gentle-pi@latest')
  if (-not $gentle) { Warn $gentleText }
  # The install draws a screen of its own.
  if ($live) { Exit-Live }
  $arguments = @('-NoProfile', '-File', (Join-Path $Root 'float.ps1'), 'install')
  if ($script:ProjectDir) { $arguments += @('-Project', $script:ProjectDir) }
  if ($Prune) { $arguments += '-Prune' }
  if ($SkipPlugins) { $arguments += '-SkipPlugins' }
  if ($DryRun) { $arguments += '-DryRun' }
  if ($script:Scripted -or [Console]::IsOutputRedirected) {
    & (Get-Process -Id $PID).Path @arguments | Out-Host
    $code = [int] $LASTEXITCODE
  } else {
    # On the terminal itself, so the install draws its live screen.
    $start = [Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
    foreach ($argument in $arguments) { $start.ArgumentList.Add($argument) }
    $start.UseShellExecute = $false
    $process = [Diagnostics.Process]::Start($start)
    $process.WaitForExit()
    $code = $process.ExitCode
  }
  # The install wrote float.local.json (its record of what it installed): a menu that stays
  # open must save its next choices over that file, not over what it read before.
  $script:Local = Read-Local $script:LocalPath
  # Said again below the install's screen, which took the place of the first one.
  if ($live -and -not $gentle) { Warn $gentleText }
  if ($code -eq 0 -and -not $gentle) { return 1 }
  return $code
}

# A float-ai command on the PATH that opens this checkout's menu from any folder.
# Exit codes: 0 written and on PATH, 3 written but the folder is not on PATH (the line to add is printed).
# Where the float-ai command goes and what it holds.
function Get-LinkTarget {
  $script = Join-Path $Root 'float.ps1'
  $bin = if ($env:FLOAT_AI_BIN) { $env:FLOAT_AI_BIN }
    elseif ($IsWindows) { Join-Path $env:LOCALAPPDATA 'float-ai/bin' }
    else { Join-Path $HomeDir '.local/bin' }
  $file = Join-Path $bin $(if ($IsWindows) { 'float-ai.cmd' } else { 'float-ai' })
  # Quotes and percent signs in the path would otherwise end the string or expand as variables.
  $text = if ($IsWindows) { "@echo off`r`npwsh -NoProfile -File `"$($script.Replace('%', '%%'))`" %*`r`n" }
    else { "#!/bin/sh`nexec pwsh -NoProfile -File '$($script.Replace("'", "'\''"))' `"`$@`"`n" }
  return [pscustomobject]@{ Bin = $bin; File = $file; Text = $text }
}

# The <Name>.ps1 that a former <Name> command Install-Link wrote runs: the path after -File,
# quoted for cmd.exe or for sh. $null for any other file.
function Get-FormerLinkScript([string] $Text, [string] $Name) {
  $match = [regex]::Match($Text, @'
pwsh -NoProfile -File (?:"([^"\r\n]+)"|'((?:[^'\r\n]|'\\'')+)')
'@)
  if (-not $match.Success) { return $null }
  $path = if ($match.Groups[1].Success) { $match.Groups[1].Value.Replace('%%', '%') }
    else { $match.Groups[2].Value.Replace("'\''", "'") }
  # Either separator: a command written on Windows names a Windows path wherever it is read.
  if (($path -split '[\\/]')[-1] -ne "$Name.ps1") { return $null }
  return $path
}

# Under its earlier names the command was batrix, then poly, written next to where float-ai
# goes (on Windows in its own batrix/bin or poly/bin folder). Each ran batrix.ps1 or poly.ps1:
# remove it when that script is gone or is this kit's own former one, and keep one that runs
# a script of that name still there elsewhere (another checkout that still uses the name).
function Remove-FormerLink {
  foreach ($name in @('batrix', 'poly')) {
    $bin = if ($env:FLOAT_AI_BIN) { $env:FLOAT_AI_BIN }
      elseif ($IsWindows) { Join-Path $env:LOCALAPPDATA "$name/bin" }
      else { Join-Path $HomeDir '.local/bin' }
    $file = Join-Path $bin $(if ($IsWindows) { "$name.cmd" } else { $name })
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
    $script = Get-FormerLinkScript ([IO.File]::ReadAllText($file)) $name
    if (-not $script) { continue }
    $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    $own = try { [string]::Equals([IO.Path]::GetFullPath($script), [IO.Path]::GetFullPath((Join-Path $Root "$name.ps1")), $comparison) } catch { $false }
    if (-not $own -and (Test-Path -LiteralPath $script -PathType Leaf)) { continue }
    Step (T 'remove the former command {0}' @($file))
    if ($DryRun) { continue }
    Remove-Item -LiteralPath $file -Force
    # Its own folder goes too once empty; an empty folder left on the PATH does no harm.
    if ($IsWindows -and -not $env:FLOAT_AI_BIN) {
      foreach ($dir in @($bin, (Split-Path -Parent $bin))) {
        if ((Test-Path -LiteralPath $dir) -and -not (Get-ChildItem -LiteralPath $dir -Force)) { Remove-Item -LiteralPath $dir -Force }
      }
    }
  }
}

# Every install adds the float-ai command when it is missing, so it does not depend on the installer.
function Install-LinkIfMissing {
  if ($script:ProjectDir) { return }
  Remove-FormerLink
  $target = Get-LinkTarget
  if ((Test-Tool 'float-ai') -or ((Test-Path -LiteralPath $target.File) -and [IO.File]::ReadAllText($target.File) -eq $target.Text)) { return }
  Section 'float-ai command'
  [void] (Install-Link)
}

function Install-Link {
  $script = Join-Path $Root 'float.ps1'
  $onWindows = $IsWindows
  $target = Get-LinkTarget
  $bin = $target.Bin
  $file = $target.File
  $text = $target.Text
  Step (T 'write {0}' @($file))
  if ($DryRun) { return 0 }
  New-Item -ItemType Directory -Path $bin -Force | Out-Null
  [IO.File]::WriteAllText($file, $text, [Text.UTF8Encoding]::new($false))
  if (-not $onWindows) { chmod +x $file }
  Remove-FormerLink
  $separator = [IO.Path]::PathSeparator
  if ($onWindows -and -not $env:FLOAT_AI_BIN) {
    # Read the user PATH as stored (unexpanded, same value kind) so %VARS% in it survive.
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try {
      $raw = [string] $key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
      $kind = try { $key.GetValueKind('Path') } catch { [Microsoft.Win32.RegistryValueKind]::ExpandString }
      $parts = @($raw -split [regex]::Escape($separator) | Where-Object { $_ })
      $present = @($parts | Where-Object { $_.TrimEnd('\') -ieq $bin.TrimEnd('\') -or [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -ieq $bin.TrimEnd('\') }).Count -gt 0
      if (-not $present) {
        Step (T 'add {0} to your PATH' @($bin))
        $key.SetValue('Path', ((@($parts) + $bin) -join $separator), $kind)
        # Setting and removing a temporary variable broadcasts the change to running programs.
        [Environment]::SetEnvironmentVariable('FLOAT_AI_PATH_REFRESH', '1', 'User')
        [Environment]::SetEnvironmentVariable('FLOAT_AI_PATH_REFRESH', $null, 'User')
      }
    }
    finally { $key.Dispose() }
    if (@($env:Path -split [regex]::Escape($separator)) -notcontains $bin) { $env:Path = "$env:Path$separator$bin" }
  } elseif (@($env:PATH -split [regex]::Escape($separator)) -notcontains $bin) {
    Warn (T '{0} is not on your PATH.' @($bin))
    if ($onWindows) { Note (T 'Add {0} to your PATH, or run {1} directly.' @($bin, $script)) }
    else {
      $folder = if ($bin -eq (Join-Path $HomeDir '.local/bin')) { '$HOME/.local/bin' } else { $bin }
      Note 'Add this line to ~/.zshrc or ~/.bashrc, then open a new terminal:'
      Note "  export PATH=`"${folder}:`$PATH`""
    }
    return 3
  }
  # Inside a live install, the line joins install's summary box: Done there would close the screen early.
  $next = 'Open a new terminal and run float-ai from any folder (float-ai setup -Project . for one project).'
  if ($script:Live) { Note $next } else { Done (T 'Done. {0}' @(T $next)) }
  return 0
}
