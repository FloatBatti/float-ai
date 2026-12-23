# ------------------------------------------------------------------ json

function Read-Json([string] $Path) {
  if (-not (Test-Path -LiteralPath $Path)) { return [ordered]@{} }
  $text = Get-Content -LiteralPath $Path -Raw
  if ([string]::IsNullOrWhiteSpace($text)) { return [ordered]@{} }
  # DateKind String keeps date-like text as written instead of turning it into a DateTime.
  return ConvertFrom-Json -InputObject $text -AsHashtable -DateKind String -Depth 100
}

function ConvertTo-JsonText($Value, [switch] $Compress) {
  return ConvertTo-Json -InputObject $Value -Depth 100 -Compress:$Compress
}

function Write-Json([string] $Path, $Value) {
  $dir = Split-Path -Parent $Path
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  $tmp = "$Path.tmp"
  # LF on every platform, so the files read the same in git wherever they were written.
  [IO.File]::WriteAllText($tmp, ((ConvertTo-JsonText $Value) -replace "`r`n", "`n") + "`n", [Text.UTF8Encoding]::new($false))
  # A file it replaces keeps its permissions on Linux and macOS: one that holds a secret may be private.
  if (-not $IsWindows -and (Test-Path -LiteralPath $Path -PathType Leaf)) { [IO.File]::SetUnixFileMode($tmp, [IO.File]::GetUnixFileMode($Path)) }
  Move-Item -LiteralPath $tmp -Destination $Path -Force
}

# Key order does not matter: Claude Code rewrites its files in its own order.
function Sort-Keys($Node) {
  if ($Node -is [System.Collections.IDictionary]) {
    $out = [ordered]@{}
    foreach ($key in @($Node.Keys | Sort-Object)) { $out[$key] = Sort-Keys $Node[$key] }
    return $out
  }
  if ($Node -is [System.Collections.IList] -and $Node -isnot [string]) {
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($item in $Node) { $list.Add((Sort-Keys $item)) }
    return , $list.ToArray()
  }
  return $Node
}

# Writes $Value only when it differs from what $Path holds, so a no-op export leaves no diff.
function Write-JsonIfChanged([string] $Path, $Value) {
  if ((Test-Path -LiteralPath $Path) -and (Same (Read-Json $Path) $Value)) { return $false }
  Write-Json $Path $Value
  return $true
}

function Same($A, $B) { return (ConvertTo-JsonText (Sort-Keys $A) -Compress) -ceq (ConvertTo-JsonText (Sort-Keys $B) -Compress) }

function Copy-Dict($Dict) {
  $out = [ordered]@{}
  if ($null -ne $Dict) { foreach ($key in @($Dict.Keys)) { $out[$key] = $Dict[$key] } }
  return $out
}

# ------------------------------------------------------------------ path tokens
# Paths are stored as {{HOME}}/... or {{WORKSPACE}}/... so the repository works under any user name.

function Get-PathBases {
  return @(
    [pscustomobject]@{ Token = '{{WORKSPACE}}'; Path = $Root.TrimEnd('\', '/') }
    [pscustomobject]@{ Token = '{{HOME}}'; Path = $HomeDir.TrimEnd('\', '/') }
  )
}

function ConvertTo-TokenPath([string] $Text) {
  foreach ($base in Get-PathBases) {
    foreach ($form in @($base.Path, $base.Path.Replace('\', '/'))) {
      if (-not $Text.StartsWith($form, [StringComparison]::OrdinalIgnoreCase)) { continue }
      $rest = $Text.Substring($form.Length)
      if ($rest -ne '' -and $rest[0] -ne '\' -and $rest[0] -ne '/') { continue }
      return $base.Token + $rest.Replace('\', '/')
    }
  }
  return $Text
}

function ConvertFrom-TokenPath([string] $Text) {
  foreach ($base in Get-PathBases) {
    if (-not $Text.StartsWith($base.Token, [StringComparison]::Ordinal)) { continue }
    return $base.Path + $Text.Substring($base.Token.Length).Replace('/', [IO.Path]::DirectorySeparatorChar)
  }
  return $Text
}

# Applies $Map to every string inside a JSON value.
function Convert-Strings($Node, [scriptblock] $Map) {
  if ($Node -is [string]) { return & $Map $Node }
  if ($Node -is [System.Collections.IDictionary]) {
    $out = [ordered]@{}
    foreach ($key in @($Node.Keys)) { $out[$key] = Convert-Strings $Node[$key] $Map }
    return $out
  }
  if ($Node -is [System.Collections.IList]) {
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($item in $Node) { $list.Add((Convert-Strings $item $Map)) }
    return , $list.ToArray()
  }
  return $Node
}

function Expand-Tokens($Node) { return Convert-Strings $Node { param($s) ConvertFrom-TokenPath $s } }
function Compress-Tokens($Node) { return Convert-Strings $Node { param($s) ConvertTo-TokenPath $s } }

# ------------------------------------------------------------------ config

$Config = Read-Json (Join-Path $Root 'float.json')

$Catalog = @((Read-Json (Join-Path $Root 'manifest/skills.json'))['skills'])
$SourceMarker = '.float-source.json'
# The marker's name while the kit was called poly: skills installed then still count as float-ai's.
$FormerSourceMarker = '.poly-source.json'

# The source marker in a skill's folder $Dir, under its current or its former name; empty without one.
function Read-SourceMarker([string] $Dir) {
  foreach ($name in @($SourceMarker, $FormerSourceMarker)) {
    $path = Join-Path $Dir $name
    if (Test-Path -LiteralPath $path -PathType Leaf) { return Read-Json $path }
  }
  return Read-Json (Join-Path $Dir $SourceMarker)
}

# Gentle Shell: what install takes from it (manifest/gentle.json), the gentle-pi package it
# takes it from (Get-GentlePackage) and Gentle Shell's agent folder (FLOAT_GENTLE_DIR,
# optional), which gets the catalog skills and the MCP servers too.
$GentleManifest = Read-Json (Join-Path $Root 'manifest/gentle.json')
$GentleSkills = @(if ($GentleManifest.Contains('skills')) { $GentleManifest['skills'] })
$GentleAgents = @(if ($GentleManifest.Contains('agents')) { $GentleManifest['agents'] })
# The agents only one skill uses (skill -> agents): they come and go with it.
$GentleSkillAgents = if ($GentleManifest.Contains('skillAgents')) { $GentleManifest['skillAgents'] } else { [ordered]@{} }
$GentleDocs = @(if ($GentleManifest.Contains('docs')) { $GentleManifest['docs'] })
$GentleTools = if ($GentleManifest.Contains('tools')) { $GentleManifest['tools'] } else { [ordered]@{} }
$GentleAgentText = if ($GentleManifest.Contains('agentText')) { $GentleManifest['agentText'] } else { [ordered]@{} }
$GentleClaudeTools = if ($GentleManifest.Contains('claudeTools')) { $GentleManifest['claudeTools'] } else { [ordered]@{} }
$GentleEnv = if ($GentleManifest.Contains('env')) { $GentleManifest['env'] } else { [ordered]@{} }
$GentleReplaces = if ($GentleManifest.Contains('replaces')) { $GentleManifest['replaces'] } else { [ordered]@{} }
$GentleMcpSkip = @(if ($GentleManifest.Contains('mcpSkip')) { $GentleManifest['mcpSkip'] })
# Gentle AI's installer (gentle-ai) writes its own Claude Code edition; installer names the
# components install asks it for and the skills and agents that come from it rather than from
# the package. Those join the lists above, so they are managed as Gentle Shell's.
$GentleInstaller = if ($GentleManifest.Contains('installer')) { $GentleManifest['installer'] } else { [ordered]@{} }
$GentleInstallerSkills = @(if ($GentleInstaller.Contains('skills')) { $GentleInstaller['skills'] })
$GentleInstallerAgents = @(if ($GentleInstaller.Contains('agents')) { $GentleInstaller['agents'] })
$GentleOnDemand = @(if ($GentleInstaller.Contains('onDemand')) { $GentleInstaller['onDemand'] })
$GentleSkills = @(@($GentleSkills) + @($GentleInstallerSkills | Where-Object { $GentleSkills -notcontains $_ }))
$GentleAgents = @(@($GentleAgents) + @($GentleInstallerAgents | Where-Object { $GentleAgents -notcontains $_ }))

# npm's folder for packages installed with -g: FLOAT_NPM_ROOT, else what npm root -g says;
# $null without npm or an answer.
function Get-NpmRoot {
  if ($env:FLOAT_NPM_ROOT) { return $env:FLOAT_NPM_ROOT }
  $npm = Get-Command 'npm' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $npm) { return $null }
  try { $root = "$(& $npm.Source root -g 2>$null)".Trim() } catch { return $null }
  if ($LASTEXITCODE -ne 0 -or -not $root) { return $null }
  return $root
}

# The gentle-pi package npm installed for the whole machine: <npm root -g>/gentle-pi, when its
# package.json names gentle-pi; $null otherwise.
function Find-GlobalGentlePackage {
  $root = Get-NpmRoot
  if (-not $root) { return $null }
  $package = Join-Path $root 'gentle-pi'
  $manifest = Join-Path $package 'package.json'
  if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) { return $null }
  $name = try { [string] (Read-Json $manifest)['name'] } catch { '' }
  if ($name -cne 'gentle-pi') { return $null }
  return [IO.Path]::GetFullPath($package)
}

# The gentle-pi package install takes Gentle Shell's part from: FLOAT_GENTLE_PACKAGE when set
# (even a folder that is not there, which install and doctor then name), else the one npm
# installed (Find-GlobalGentlePackage), looked up once per run; $null without one.
$script:GentlePackageLookup = $null
function Get-GentlePackage {
  if ($env:FLOAT_GENTLE_PACKAGE) { return $env:FLOAT_GENTLE_PACKAGE }
  if ($null -eq $script:GentlePackageLookup) { $script:GentlePackageLookup = [pscustomobject]@{ Path = Find-GlobalGentlePackage } }
  return $script:GentlePackageLookup.Path
}
$GentleDir = if ($env:FLOAT_GENTLE_DIR) { $env:FLOAT_GENTLE_DIR } else { $null }

# ------------------------------------------------------------------ language
# The menus speak English or Spanish. The language is this machine's, kept in the
# repository's float.local.json whatever the scope; FLOAT_LANG overrides it.

$GlobalLocalPath = Join-Path $StateDir 'float.local.json'
# With FLOAT_STATE_DIR set, the choices kept in $Root before are where it starts from.
$SeedLocalPath = Join-Path $Root 'float.local.json'

# This machine's choices at $Path. The global ones come from $Root's float.local.json while
# the state folder has none yet; that file is only read, the next save goes to the state folder.
# While the kit was called poly the choices were kept in poly.local.json next to it: read, never
# written. The kit was float-ai before poly too, so a float.local.json older than it holds the
# choices from before that: the newer of the two counts.
function Read-Local([string] $Path) {
  $files = @($Path)
  if ($Path -eq $GlobalLocalPath -and $GlobalLocalPath -ne $SeedLocalPath) { $files += $SeedLocalPath }
  foreach ($file in $files) {
    $former = Join-Path (Split-Path -Parent $file) 'poly.local.json'
    $here = Test-Path -LiteralPath $file -PathType Leaf
    if ((Test-Path -LiteralPath $former -PathType Leaf) -and (-not $here -or [IO.File]::GetLastWriteTimeUtc($former) -gt [IO.File]::GetLastWriteTimeUtc($file))) { return Rename-ReplacedModels (Read-Json $former) }
    if ($here) { return Rename-ReplacedModels (Read-Json $file) }
  }
  return Rename-ReplacedModels (Read-Json $Path)
}

# $Local with a model chosen for one of float-ai's old agents (manifest/gentle.json replaces)
# kept as the choice for Gentle Shell's agent that replaces it, unless that one has its own.
function Rename-ReplacedModels($Local) {
  if (-not $Local.Contains('models') -or $Local['models'] -isnot [System.Collections.IDictionary]) { return $Local }
  $own = $Local['models']
  $models = [ordered]@{}
  foreach ($name in @($own.Keys)) { if (-not $GentleReplaces.Contains($name)) { $models[$name] = $own[$name] } }
  foreach ($name in @($own.Keys)) { if ($GentleReplaces.Contains($name) -and -not $models.Contains($GentleReplaces[$name])) { $models[$GentleReplaces[$name]] = $own[$name] } }
  $Local['models'] = $models
  return $Local
}

function Get-SavedLanguage {
  $saved = Read-Local $GlobalLocalPath
  if ($saved.Contains('language')) { return [string] $saved['language'] }
  return $null
}

function Get-DefaultLanguage { if ((Get-Culture).TwoLetterISOLanguageName -eq 'es') { return 'es' } else { return 'en' } }

function Set-Language([string] $Language) {
  $script:Language = $Language
  $script:Strings = @{}
  $script:SkillText = @{}
  $file = Join-Path $Root "locales/$Language.json"
  if ($Language -eq 'en' -or -not (Test-Path -LiteralPath $file)) { return }
  $locale = Read-Json $file
  if ($locale.Contains('strings')) { $script:Strings = $locale['strings'] }
  if ($locale.Contains('skills')) { $script:SkillText = $locale['skills'] }
}

function Save-Language([string] $Language) {
  $saved = Read-Local $GlobalLocalPath
  $saved['language'] = $Language
  Write-Json $GlobalLocalPath $saved
  if ($GlobalLocalPath -eq $LocalPath) { $script:Local = Read-Local $LocalPath }
  Set-Language $Language
}

# $Text in the menu language, with {0}, {1}... filled from $Values. English is the key.
function T([string] $Text, [object[]] $Values) {
  $out = if ($script:Strings.Contains($Text)) { [string] $script:Strings[$Text] } else { $Text }
  if ($PSBoundParameters.ContainsKey('Values')) { return $out -f $Values }
  return $out
}

Set-Language $(if ($env:FLOAT_LANG) { $env:FLOAT_LANG } elseif (Get-SavedLanguage) { Get-SavedLanguage } else { Get-DefaultLanguage })
