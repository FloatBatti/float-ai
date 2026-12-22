# ------------------------------------------------------------------ Copilot
# GitHub Copilot reads skills written as Claude Code's from a folder of its own. With the Copilot
# component chosen, install copies there the skills of the Claude Code folder that work outside
# it (manifest/copilot.json says which do not), records them, and takes them out when the
# component or the skill is no longer chosen. A skill of yours with the same name is left alone.
$CopilotDir = if ($env:FLOAT_COPILOT_DIR) { $env:FLOAT_COPILOT_DIR } else { Join-Path $HomeDir '.copilot' }
$CopilotSkip = (Read-Json (Join-Path $Root 'manifest/copilot.json'))['skip']

function Test-CopilotWanted { return -not $script:ProjectDir -and (Test-Chosen 'components' 'copilot' $false) }

# The names of the skills Copilot gets: float-ai's, chosen here and in the Claude Code folder.
function Get-CopilotSkillNames {
  if (-not (Test-CopilotWanted)) { return @() }
  $names = @(@(Get-RepoSkillNames | Where-Object { Test-Chosen 'skills' $_ }) + @($Catalog | Where-Object { Test-SkillWanted $_ } | ForEach-Object name) + @($GentleSkills))
  return @($names | Sort-Object -Unique | Where-Object { -not $CopilotSkip.Contains($_) -and (Test-Path -LiteralPath (Join-Path $ClaudeDir "skills/$_/SKILL.md") -PathType Leaf) })
}

# The skill $Name for Copilot: its Files, where they go (Target), how that differs (Diff), and
# whether what is there is Yours: a folder float-ai did not put there, with something else in it.
function Get-CopilotSkill([string] $Name) {
  $target = Join-Path $CopilotDir "skills/$Name"
  $files = Get-FolderFiles (Join-Path $ClaudeDir "skills/$Name")
  $diff = Get-FolderDiff $target $files
  $yours = (Get-InstalledRecord 'copilotSkills') -cnotcontains $Name -and (Test-Path -LiteralPath $target) -and ($diff.Changed.Count + $diff.Extra.Count) -gt 0
  return [pscustomobject]@{ Name = $Name; Label = "Copilot: $Name"; Files = $files; Target = $target; Diff = $diff; Yours = $yours }
}

function Install-ForCopilot {
  if ($script:ProjectDir) { return }
  $names = @(Get-CopilotSkillNames)
  $gone = @(Get-InstalledRecord 'copilotSkills' | Where-Object { $names -cnotcontains $_ })
  if ($names.Count + $gone.Count -eq 0) { return }
  Section 'Copilot'
  $ours = [System.Collections.Generic.List[string]]::new()
  foreach ($name in $names) {
    $item = Get-CopilotSkill $name
    if ($item.Yours) { Warn (T 'Copilot already has a skill of yours named {0}: left as it is' @($name)); continue }
    $ours.Add($name)
    if ($item.Diff.Changed.Count -eq 0) { Ok $name } else {
      Step (T 'copy skill {0} to {1}' @($name, (Format-Home (Join-Path $CopilotDir 'skills'))))
      if (-not $DryRun) { Write-GentleSkill $item }
    }
    Resolve-GentleExtras $item
  }
  foreach ($name in $gone) { if (-not (Remove-CopilotSkill $name)) { $ours.Add($name) } }
  if (-not $DryRun) { Write-InstalledRecord 'copilotSkills' $ours.ToArray() }
}

# Moves a skill float-ai put in Copilot's folder to the backups. $false when it is still there.
function Remove-CopilotSkill([string] $Name) {
  $source = Join-Path $CopilotDir "skills/$Name"
  if (-not (Test-Path -LiteralPath $source)) { return $true }
  Step (T 'move skill {0} to the backups' @("$Name (Copilot)"))
  if ($DryRun) { return $true }
  $target = (Get-BackupCopies (Get-BackupPath $source) -Folder).Next
  try {
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    Move-Item -LiteralPath $source -Destination $target -Force
    return $true
  }
  catch { Warn (T 'could not move skill {0} to the backups: {1}' @("$Name (Copilot)", $_.Exception.Message)); return $false }
}

# Doctor's part.
function Test-ForCopilot {
  $names = @(Get-CopilotSkillNames)
  if ($names.Count -eq 0) { return }
  Section 'Copilot'
  foreach ($name in $names) {
    $item = Get-CopilotSkill $name
    if ($item.Yours) { Ok (T '{0} (yours)' @($name)) }
    elseif ($item.Diff.Changed.Count -gt 0) { Drift-Note (T 'skill {0}: {1}' @($name, (T $(if (Test-Path -LiteralPath $item.Target) { 'differs' } else { 'missing' })))) }
    else { Ok $name }
  }
}
