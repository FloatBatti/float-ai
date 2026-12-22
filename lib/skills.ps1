# ------------------------------------------------------------------ catalog skills

# $Base: the skills folder it goes to, the Claude Code folder's unless given.
function Get-SkillState($Skill, [string] $Base = (Join-Path $ClaudeDir 'skills')) {
  $dir = Join-Path $Base $Skill.name
  if (-not (Test-Path -LiteralPath $dir)) { return 'missing' }
  $marker = Read-SourceMarker $dir
  if ($marker.Count -eq 0) { return 'untracked' }
  if ($marker['repo'] -ne $Skill.repo -or $marker['path'] -ne $Skill.path -or $marker['ref'] -ne $Skill.ref) { return 'outdated' }
  return 'ok'
}

# A checkout of $Repo at $Ref, cached for this run.
$script:Checkouts = @{}
function Get-Checkout([string] $Repo, [string] $Ref) {
  $key = "$Repo@$Ref"
  if ($script:Checkouts.ContainsKey($key)) { return $script:Checkouts[$key] }
  $dir = Join-Path ([IO.Path]::GetTempPath()) "float-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
  # Under the live screen, git's lines go to its log instead of over the screen.
  $git = { param([string[]] $Arguments) if ($script:Live -or $script:Events) { Invoke-LiveNative 'git' $Arguments } else { git @Arguments | Out-Host; $LASTEXITCODE } }
  if ((& $git -Arguments @('init', '-q', $dir)) -ne 0) { Warn (T 'could not create {0}' @($dir)); return $null }
  if ((& $git -Arguments @('-C', $dir, 'fetch', '-q', '--depth', '1', $Repo, $Ref)) -ne 0) { Warn (T 'could not fetch {0} at {1}' @($Repo, $Ref)); return $null }
  if ((& $git -Arguments @('-C', $dir, '-c', 'advice.detachedHead=false', 'checkout', '-q', 'FETCH_HEAD')) -ne 0) { Warn (T 'could not check out {0} at {1}' @($Repo, $Ref)); return $null }
  $script:Checkouts[$key] = $dir
  return $dir
}

# The marker tells tools (and the inventory mod) where a skill came from and which
# float-ai checkout installed it, so they can run its update.
function Write-Marker([string] $Dir, $Skill) {
  Write-Json (Join-Path $Dir $SourceMarker) ([ordered]@{ repo = $Skill.repo; path = $Skill.path; ref = $Skill.ref; workspace = $Root.Replace('\', '/') })
}

# The newest commit on the default branch of $Repo, or $null when it cannot be reached.
$script:Latest = @{}
function Get-LatestRef([string] $Repo) {
  if ($script:Latest.ContainsKey($Repo)) { return $script:Latest[$Repo] }
  $out = @(git ls-remote $Repo HEAD 2>$null)
  $ref = if ($LASTEXITCODE -eq 0 -and $out.Count -gt 0) { ($out[0] -split '\s+')[0] } else { $null }
  $script:Latest[$Repo] = $ref
  return $ref
}

# Into the skills folder $Base, the Claude Code folder's unless given; only that one is
# recorded as installed (the install record describes the Claude Code folder).
function Install-Skill($Skill, [string] $Base = '') {
  $own = -not $Base
  if ($own) { $Base = Join-Path $ClaudeDir 'skills' }
  $target = Join-Path $Base $Skill.name
  if ($own) { Step (T 'install skill {0} from {1} at {2}' @($Skill.name, $Skill.repo, $Skill.ref.Substring(0, 7))) }
  else { Step (T 'install skill {0} from {1} at {2} into {3}' @($Skill.name, $Skill.repo, $Skill.ref.Substring(0, 7), (Format-Home $Base))) }
  if ($DryRun) { return }
  $checkout = Get-Checkout $Skill.repo $Skill.ref
  if ($null -eq $checkout) { return }
  $source = if ($Skill.path) { Join-Path $checkout $Skill.path } else { $checkout }
  if (-not (Test-Path -LiteralPath (Join-Path $source 'SKILL.md'))) { Warn (T 'no SKILL.md at {0} in {1}' @($Skill.path, $Skill.repo)); return }
  if (Test-Path -LiteralPath $target) {
    # A copy already in the backups (an earlier replacement, or a run in the same second) keeps its place.
    $backup = (Get-BackupCopies (Get-BackupPath $target) -Folder).Next
    New-Item -ItemType Directory -Path (Split-Path -Parent $backup) -Force | Out-Null
    Move-Item -LiteralPath $target -Destination $backup -Force
  }
  New-Item -ItemType Directory -Path $target -Force | Out-Null
  Get-ChildItem -LiteralPath $source -Force | Where-Object { $_.Name -ne '.git' } |
    Copy-Item -Destination $target -Recurse -Force
  Write-Marker $target $Skill
  if ($own) { Add-InstalledRecord 'skills' $Skill.name }
}

function Install-Skills {
  Section 'Skills from their repositories'
  foreach ($entry in $Catalog) {
    $skill = Resolve-Skill $entry
    if (-not (Test-SkillWanted $skill)) { continue }
    if ((Get-SkillState $skill) -eq 'ok') {
      $dir = Join-Path $ClaudeDir "skills/$($skill.name)"
      $marker = Read-SourceMarker $dir
      if ($marker['workspace'] -ne $Root.Replace('\', '/') -and -not $DryRun) { Write-Marker $dir $skill }
      Ok $skill.name
      continue
    }
    Install-Skill $skill
  }
}
