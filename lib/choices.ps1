# ------------------------------------------------------------------ selection
# float.local.json holds this machine's choices, written by setup and never committed.
# Without it everything in the repository is selected. Unselected items are left
# unmanaged: install does not touch them and doctor does not report them.

$LocalPath = $GlobalLocalPath
$script:Local = Read-Local $LocalPath

# Global scope installs into ~/.claude for every project. Project scope installs into
# <project>/.claude and <project>/.mcp.json, with its own choices next to them.
# The home folder (or any folder whose .claude is the global one) is never a project:
# a project setup there would overwrite the global setup.
function Test-HomeFolder([string] $Dir) {
  $full = [IO.Path]::GetFullPath($Dir).TrimEnd('\', '/')
  if ($full -eq [IO.Path]::GetFullPath($HomeDir).TrimEnd('\', '/')) { return $true }
  $claude = [IO.Path]::GetFullPath((Join-Path $full '.claude')).TrimEnd('\', '/')
  return $claude -eq [IO.Path]::GetFullPath($GlobalClaudeDir).TrimEnd('\', '/')
}

function Set-Scope([string] $Dir) {
  if ($Dir) {
    $resolved = (Resolve-Path -LiteralPath $Dir).Path
    if (Test-HomeFolder $resolved) { throw "$(Format-Home $resolved) is your home folder, not a project. Open float-ai inside a project folder, or use the global setup." }
    $script:ProjectDir = $resolved.TrimEnd('\', '/')
    $script:ClaudeDir = Join-Path $script:ProjectDir '.claude'
    $script:LocalPath = Join-Path $script:ClaudeDir 'float.local.json'
  } else {
    $script:ProjectDir = $null
    $script:ClaudeDir = $GlobalClaudeDir
    $script:LocalPath = $GlobalLocalPath
  }
  $script:Local = Read-Local $script:LocalPath
}

function Get-ScopeLabel {
  if ($script:ProjectDir) { return T 'project {0}' @(Format-Home $script:ProjectDir) }
  return T 'global (every project)'
}

function Get-Choice([string] $Key, $Default) {
  if ($script:Local.Contains($Key)) { return $script:Local[$Key] }
  return $Default
}

# Whether $Name in $Group (components, mcp, plugins, skills) is selected. Items the
# choices do not mention, such as ones added to the repository later, use $Default.
function Test-Chosen([string] $Group, [string] $Name, [bool] $Default = $true) {
  if (-not $script:Local.Contains($Group)) { return $Default }
  $map = $script:Local[$Group]
  if (-not $map.Contains($Name)) { return $Default }
  return [bool] $map[$Name]
}

# The components of this scope besides the MCP servers. Themes and Copilot's skills belong to
# the whole machine; Copilot's folder is another program's, so it is only used when asked.
function Get-ComponentNames { return @('workflow') + @(if (-not $script:ProjectDir) { 'themes', 'copilot' }) }
function Get-ComponentLabel([string] $Name) { switch ($Name) { 'workflow' { return T 'Workflow' } 'themes' { return T 'Themes' } 'copilot' { return T 'Skills for Copilot' } default { return $Name } } }

function Get-RepoMcp { return (Read-Json (Join-Path $Root 'manifest/mcp.json'))['mcpServers'] }

function Get-Persona {
  $default = switch ((Get-RepoSettings)['outputStyle']) { 'Gentleman' { 'gentleman' } 'Neutral' { 'neutral' } default { 'none' } }
  return Get-Choice 'persona' $default
}

function Get-PermissionMode {
  $permissions = (Get-RepoSettings)['permissions']
  $default = if ($null -ne $permissions -and $permissions['defaultMode'] -eq 'bypassPermissions') { 'bypass' } else { 'ask' }
  return Get-Choice 'permissions' $default
}

function Get-Verbosity {
  $verbosity = $Config.verbosity
  $choice = Get-Choice 'verbosity' $verbosity.default
  if (-not $verbosity.variants.Contains($choice)) { return $verbosity.default }
  return $choice
}

$VerbosityPattern = '(?s)<!-- float:verbosity -->\r?\n.*?<!-- /float:verbosity -->'

# $Text with the response-length block of CLAUDE.md set to $Name's variant.
function Set-VerbosityBlock([string] $Text, [string] $Name) {
  $body = ($Config.verbosity.variants[$Name].text -join "`n")
  $block = "<!-- float:verbosity -->`n$body`n<!-- /float:verbosity -->"
  return [regex]::Replace($Text, $VerbosityPattern, { param($m) $block })
}

# float-ai owns only the part of CLAUDE.md between these marks; the user's own text around
# them is never changed. claude/CLAUDE.md holds the section's content, without the marks.
$SectionStart = '<!-- float:start -->'
$SectionEnd = '<!-- float:end -->'
$SectionNote = '<!-- float-ai manages this section and replaces it on install. Write your own rules outside it. -->'
$BrokenSection = "CLAUDE.md: float-ai's section marks are broken (it needs one $SectionStart line, then one $SectionEnd line): fix them by hand, then run install again"

# $Text with the marks an install wrote while the kit was called poly, which said poly:, as
# float-ai's: they are float-ai's, and install rewrites them.
function Convert-FormerMarks([string] $Text) {
  return $Text.Replace('<!-- poly:', '<!-- float:').Replace('<!-- /poly:', '<!-- /float:')
}

# How a CLAUDE.md's text holds float-ai's section. Kind is 'section' (one start mark before one
# end mark: Inner is between them, Before and After are the user's text around them), 'old'
# (no marks but the response-length block, as an older float-ai wrote the whole file: all of it
# is float-ai's), 'own' (the user's own file) or 'broken' (marks that do not pair up).
function Split-ClaudeMd([string] $Text) {
  $Text = Convert-FormerMarks $Text
  $starts = [regex]::Matches($Text, [regex]::Escape($SectionStart)).Count
  $ends = [regex]::Matches($Text, [regex]::Escape($SectionEnd)).Count
  if ($starts -eq 0 -and $ends -eq 0) {
    if ($Text -match [regex]::Escape('<!-- float:verbosity -->')) { return @{ Kind = 'old' } }
    return @{ Kind = 'own' }
  }
  $start = $Text.IndexOf($SectionStart, [StringComparison]::Ordinal)
  $end = $Text.IndexOf($SectionEnd, [StringComparison]::Ordinal)
  if ($starts -ne 1 -or $ends -ne 1 -or $end -lt $start) { return @{ Kind = 'broken' } }
  return @{
    Kind = 'section'
    Before = $Text.Substring(0, $start)
    Inner = $Text.Substring($start + $SectionStart.Length, $end - $start - $SectionStart.Length)
    After = $Text.Substring($end + $SectionEnd.Length)
  }
}

# float-ai's section as this machine should have it, marks included: Gentle AI's rules, as its
# installer writes them (Get-GentleAiClaudeMd), then float-ai's own (claude/CLAUDE.md).
function Get-FloatSection {
  $body = (Set-VerbosityBlock (Read-Text (Join-Path $RepoClaude 'CLAUDE.md')) (Get-Verbosity)).TrimEnd()
  $gentle = Get-GentleAiClaudeMd
  if ($gentle) { $body = "$gentle`n`n$body" }
  return "$SectionStart`n$SectionNote`n$body`n$SectionEnd"
}

# The CLAUDE.md this machine should have: float-ai's section, with the user's text kept as it is.
# A file with broken marks is left as it is.
function Get-WantedClaudeMd {
  $target = Join-Path $ClaudeDir 'CLAUDE.md'
  $section = Get-FloatSection
  if (-not (Test-Path -LiteralPath $target)) { return "$section`n" }
  $text = Read-Text $target
  $parts = Split-ClaudeMd $text
  switch ($parts.Kind) {
    'section' { return $parts.Before + $section + $parts.After }
    'old' { return "$section`n" }
    'broken' { return $text }
  }
  if ($text.Trim() -eq '') { return "$section`n" }
  # The user's own CLAUDE.md, from before float-ai: it stays below the section.
  return "$section`n`n$text"
}

# optimize: asks Claude to say the user's own part of CLAUDE.md in fewer words and to name the
# rules in it that contradict float-ai's. It shows the changes and writes them only when the
# user says yes, after a backup. float-ai's section is never sent back changed.
$OptimizePrompt = @'
You tidy the personal rules a developer keeps in Claude Code's CLAUDE.md file.

1. Rewrite the text in <your_rules> so it says the same in fewer words: merge rules that repeat, drop filler, keep the meaning of every rule, keep its language and its Markdown. Add no rule. Copy nothing from <float_ai_rules>.
2. List each rule in <your_rules> that contradicts a rule in <float_ai_rules>, as "<your rule> vs <float-ai rule>: <why, in one sentence>".

Answer with one JSON object and nothing else: {"text": "<the rewritten rules>", "conflicts": ["..."]}

<your_rules>
{0}
</your_rules>

<float_ai_rules>
{1}
</float_ai_rules>
'@

# The lines of $Old and $New in order, each tagged ' ' (in both), '-' (only in $Old) or '+' (only in
# $New), from their longest common sequence of lines.
function Get-LineDiff([string[]] $Old, [string[]] $New) {
  $n = $Old.Count; $m = $New.Count
  $len = New-Object 'int[,]' ($n + 1), ($m + 1)
  for ($i = $n - 1; $i -ge 0; $i--) {
    for ($j = $m - 1; $j -ge 0; $j--) {
      $len[$i, $j] = if ($Old[$i] -ceq $New[$j]) { $len[($i + 1), ($j + 1)] + 1 } else { [Math]::Max($len[($i + 1), $j], $len[$i, ($j + 1)]) }
    }
  }
  $out = [System.Collections.Generic.List[object]]::new()
  $i = 0; $j = 0
  while ($i -lt $n -or $j -lt $m) {
    if ($i -lt $n -and $j -lt $m -and $Old[$i] -ceq $New[$j]) { $out.Add([pscustomobject]@{ Kind = ' '; Text = $Old[$i] }); $i++; $j++ }
    elseif ($j -lt $m -and ($i -ge $n -or $len[$i, ($j + 1)] -ge $len[($i + 1), $j])) { $out.Add([pscustomobject]@{ Kind = '+'; Text = $New[$j] }); $j++ }
    else { $out.Add([pscustomobject]@{ Kind = '-'; Text = $Old[$i] }); $i++ }
  }
  return , $out.ToArray()
}

# A yes/no question on the line below what was printed, so nothing on screen is redrawn. Only y
# (or s, for si) says yes.
function Read-YesNo([string] $Question) {
  [Console]::Out.Write("  $Question [y/N] ")
  # The menus hide the cursor; the answer is typed, so it shows.
  Show-Cursor
  $answer = if ($script:Scripted) { if ($script:KeyQueue.Count -gt 0) { $script:KeyQueue.Dequeue() } else { '' } } else { [Console]::ReadLine() }
  if ($script:Scripted) { [Console]::Out.WriteLine($answer) }
  return "$answer".Trim() -in @('y', 'yes', 's', 'si', 'sí')
}

function Invoke-Optimize {
  $target = Join-Path $ClaudeDir 'CLAUDE.md'
  Section (T 'Optimize your CLAUDE.md')
  if (-not (Test-Path -LiteralPath $target)) { Ok (T 'no CLAUDE.md here: nothing of yours to optimize'); return 0 }
  $text = Read-Text $target
  $parts = Split-ClaudeMd $text
  if ($parts.Kind -eq 'broken') { Warn $BrokenSection; return 1 }
  if ($parts.Kind -eq 'old') { Ok (T 'an older float-ai wrote this CLAUDE.md whole: run install first, then write your own rules outside its section'); return 0 }
  $own = switch ($parts.Kind) { 'section' { ($parts.Before.Trim() + "`n" + $parts.After.Trim()).Trim() } 'own' { $text.Trim() } default { '' } }
  if ($own -eq '') { Ok (T "nothing of yours to optimize: CLAUDE.md holds only float-ai's section"); return 0 }
  Warn (T "This asks Claude (claude -p) to rewrite your part of CLAUDE.md: it uses your Claude account's usage.")
  Step 'claude -p --model sonnet (no tools, no MCP servers)'
  if ($DryRun) { return 0 }
  if (-not (Test-Tool 'claude')) { Warn (T 'Claude Code (claude) is not installed: nothing was changed'); return 1 }
  $floatRules = Get-SectionContent (Get-FloatSection)
  # One pass, so a {0} or {1} inside the user's text stays as it is.
  $fill = @{ '{0}' = $own; '{1}' = $floatRules }
  $prompt = [regex]::Replace($OptimizePrompt, '\{[01]\}', { param($m) $fill[$m.Value] })
  # Only stdout holds the answer; claude's messages on stderr still reach the screen. Without
  # tools or MCP servers Claude can only answer: it cannot edit a file, whatever the permission mode.
  $answer = @($prompt | & claude -p --model sonnet --tools '' --strict-mcp-config --no-session-persistence | ForEach-Object { "$_" }) -join "`n"
  if ($LASTEXITCODE -ne 0) { Warn (T 'claude -p failed (exit {0}): nothing was changed' @($LASTEXITCODE)); return 1 }
  $proposal = $null
  $open = $answer.IndexOf('{'); $close = $answer.LastIndexOf('}')
  if ($open -ge 0 -and $close -gt $open) {
    try { $proposal = $answer.Substring($open, $close - $open + 1) | ConvertFrom-Json -AsHashtable } catch { $proposal = $null }
  }
  if ($proposal -isnot [System.Collections.IDictionary] -or $proposal['text'] -isnot [string] -or $proposal['text'].Trim() -eq '') {
    Warn (T "Claude's reply was not the answer float-ai asked for: nothing was changed"); return 1
  }
  $new = $proposal['text'].Trim()
  # float-ai's marks in your part would break its section, or make the file look float-ai's own.
  if ($new -match '<!-- /?(float|poly):') {
    Warn (T "Claude's reply was not the answer float-ai asked for: nothing was changed"); return 1
  }
  $conflicts = @($proposal['conflicts'] | Where-Object { $_ -is [string] -and $_.Trim() })
  if ($conflicts.Count -gt 0) {
    Section (T "Your rules that contradict float-ai's")
    foreach ($conflict in $conflicts) { Warn $conflict }
  }
  Section (T 'Proposed changes to your part')
  $diff = Get-LineDiff @($own -split '\r?\n') @($new -split '\r?\n')
  if (@($diff | Where-Object { $_.Kind -ne ' ' }).Count -eq 0) { Ok (T 'Claude suggests no changes'); return 0 }
  if ($parts.Kind -eq 'section' -and $parts.Before.Trim() -ne '') { Say (Paint muted (T "Your text above float-ai's section moves below it, where install puts your rules.")) }
  foreach ($line in $diff) {
    switch ($line.Kind) {
      '-' { Say (Paint muted "  - $($line.Text)") }
      '+' { Say "  + $($line.Text)" }
      default { Say (Paint muted "    $($line.Text)") }
    }
  }
  if ([Console]::IsInputRedirected -and -not $script:Scripted) { Say (T 'Run float-ai optimize in a terminal to apply it.'); return 0 }
  # A plain question below the proposal: a menu would draw over it.
  if (-not (Read-YesNo (T 'Replace your part of CLAUDE.md with this version?'))) { Say (T 'Nothing was changed.'); return 0 }
  Say (T 'Backups go to {0}' @(Format-Home $BackupDir))
  Backup $target
  # Your part goes below float-ai's section, where install puts it.
  $out = if ($parts.Kind -eq 'section') { $SectionStart + $parts.Inner + $SectionEnd + "`n`n$new`n" } else { "$new`n" }
  Write-Text $target $out
  Ok (T 'your part of CLAUDE.md was replaced')
  return 0
}

function Test-ClaudeMdBroken {
  $target = Join-Path $ClaudeDir 'CLAUDE.md'
  return (Test-Path -LiteralPath $target) -and (Split-ClaudeMd (Read-Text $target)).Kind -eq 'broken'
}

# $Content (float-ai's section) without Gentle AI's part, which install puts above float-ai's own
# rules: everything before the "# float-ai" heading ("# Polymate" or "# batrix-ai" as earlier
# names wrote it, in any case), or, without that heading, its marked sections (<!-- gentle-ai:name --> to
# <!-- /gentle-ai:name -->).
function Remove-GentleAiRules([string] $Content) {
  $heading = [regex]::Match($Content, '(?mi)^# (float-ai|polymate|batrix-ai)[ \t]*\r?$')
  if ($heading.Success) { return $Content.Substring($heading.Index) }
  return (Remove-GentleAiSections $Content).TrimStart()
}

# One of the sections Gentle AI's installer marks in a CLAUDE.md, from the last opening mark
# before the closing one, with the blank lines after it.
$GentleSection = '(?s)<!-- gentle-ai:([\w-]+) -->(?:(?!<!-- gentle-ai:\1 -->).)*?<!-- /gentle-ai:\1 -->(?:[ \t]*(?:\r?\n|\z))*'
function Remove-GentleAiSections([string] $Text) { return [regex]::Replace($Text, $GentleSection, '') }

# Says when CLAUDE.md also has, outside float-ai's section, the rules Gentle AI's own installer wrote.
function Show-GentleTwice {
  if ($script:ProjectDir -or $script:TakingRules) { return }
  $rest = Get-ClaudeMdRest
  if ($rest -and $rest.Section -and $rest.HasGentle) { Warn (T "CLAUDE.md also has the rules Gentle AI's own installer wrote, so Claude reads them twice: 'float-ai replace gentle' takes them out, after a backup") }
}

# The content of float-ai's section in $Text, as claude/CLAUDE.md holds it; $null without one.
function Get-SectionContent([string] $Text) {
  $parts = Split-ClaudeMd $Text
  if ($parts.Kind -eq 'old') { return Convert-FormerMarks $Text }
  if ($parts.Kind -ne 'section') { return $null }
  $inner = $parts.Inner -replace '^\r?\n', ''
  # The note an install under an earlier name wrote names poly or batrix instead.
  foreach ($note in @($SectionNote, $SectionNote.Replace('float-ai manages', 'poly manages'), $SectionNote.Replace('float-ai manages', 'batrix manages'))) {
    $inner = $inner -replace ('^' + [regex]::Escape($note) + '\r?\n'), ''
  }
  return $inner.TrimEnd() + "`n"
}

# The skills that come with float-ai rather than from a catalog repository: its own under
# claude/skills, and the ones it takes from Gentle Shell (manifest/gentle.json). The
# repository ships no claude/skills folder of its own: a missing one means none.
function Get-RepoSkillNames {
  $dir = Join-Path $RepoClaude 'skills'
  $own = @(if (Test-Path -LiteralPath $dir -PathType Container) {
      Get-ChildItem -LiteralPath $dir -Directory | Where-Object { $_.Name -ne '_shared' } | ForEach-Object Name
    })
  return @($own + @($GentleSkills | Where-Object { $own -notcontains $_ }))
}

# The skill whose agent $Name is (manifest/gentle.json skillAgents), or '' for one the workflow uses.
function Get-AgentSkill([string] $Name) {
  foreach ($skill in @($GentleSkillAgents.Keys)) { if ($GentleSkillAgents[$skill] -ccontains $Name) { return $skill } }
  return ''
}

# Those of the agents $Names that go with the skills $Skills: one that only another skill uses is left out.
function Select-AgentsOf([string[]] $Names, [string[]] $Skills) {
  return @($Names | Where-Object { $skill = Get-AgentSkill $_; -not $skill -or $Skills -ccontains $skill })
}

function Test-SkillWanted($Skill) { return (Test-Chosen 'skills' $Skill.name ([bool] $Skill.install)) }

# A catalog skill as this machine installs it. "Update skills" keeps the commit it chose in
# float.local.json (skillRefs: name -> ref, and base: the commit the repository pinned then).
# That choice holds while the repository still pins base; once float-ai pins another
# commit, the repository's wins.
function Resolve-Skill($Skill) {
  $pins = Get-Choice 'skillRefs' $null
  if ($pins -isnot [System.Collections.IDictionary] -or -not $pins.Contains($Skill.name)) { return $Skill }
  $pin = $pins[$Skill.name]
  if ($pin -isnot [System.Collections.IDictionary] -or $pin['base'] -ne $Skill.ref -or $pin['ref'] -isnot [string] -or $pin['ref'] -notmatch '^[0-9a-f]{40}$') { return $Skill }
  $out = Copy-Dict $Skill
  $out['ref'] = [string] $pin['ref']
  return $out
}

# Whether a file under claude/ (relative, with '/') belongs to what this machine selected.
function Test-Selected([string] $Relative) {
  $parts = $Relative.Split('/')
  switch ($parts[0]) {
    'CLAUDE.md' { return (Test-Chosen 'components' 'workflow') }
    'agents' { return (Test-Chosen 'components' 'workflow') }
    'commands' { return (-not $script:ProjectDir -and (Test-Chosen 'components' 'workflow')) }
    # Claude Code reads themes from the user's folder only.
    'themes' { return (-not $script:ProjectDir -and (Test-Chosen 'components' 'themes')) }
    'output-styles' {
      $persona = Get-Persona
      return ($persona -ne 'none' -and $parts.Count -gt 1 -and $parts[1] -eq "$persona.md")
    }
    'skills' {
      if ($parts.Count -lt 3 -or $parts[1] -eq '_shared') { return $true }
      return (Test-Chosen 'skills' $parts[1])
    }
  }
  return $true
}

# A hook that runs a deselected MCP server's program (the codegraph prompt hook) goes with it.
function Test-HookDropped([string] $Command) {
  foreach ($name in @((Get-RepoMcp).Keys)) {
    if (-not (Test-Chosen 'mcp' $name) -and $Command -match "\b$([regex]::Escape($name))\b") { return $true }
  }
  return $false
}

# The repository's settings, narrowed and adjusted to this machine's choices, paths expanded.
function Get-WantedSettings {
  $settings = Copy-Dict (Expand-Tokens (Get-RepoSettings))
  switch (Get-Persona) {
    'gentleman' { $settings['outputStyle'] = 'Gentleman' }
    'neutral' { $settings['outputStyle'] = 'Neutral' }
    default { $settings.Remove('outputStyle') }
  }
  if ($settings.Contains('permissions')) {
    $permissions = Copy-Dict $settings['permissions']
    if ((Get-PermissionMode) -eq 'bypass') { $permissions['defaultMode'] = 'bypassPermissions' } else { $permissions.Remove('defaultMode') }
    if ((Get-GentleRuleFiles).Count -gt 0) { $permissions['allow'] = @(@($permissions['allow'] | Where-Object { $_ }) + (Get-GentleRulesPermission)) }
    $settings['permissions'] = $permissions
  }
  if ($settings.Contains('hooks')) {
    $hooks = [ordered]@{}
    foreach ($event in @($settings['hooks'].Keys)) {
      $groups = [System.Collections.Generic.List[object]]::new()
      foreach ($group in $settings['hooks'][$event]) {
        $kept = @($group['hooks'] | Where-Object { -not (Test-HookDropped ([string] $_['command'])) })
        if ($kept.Count -eq 0) { continue }
        $copy = Copy-Dict $group
        $copy['hooks'] = $kept
        $groups.Add($copy)
      }
      if ($groups.Count -gt 0) { $hooks[$event] = $groups.ToArray() }
    }
    $settings['hooks'] = $hooks
  }
  $gentleHooks = Get-GentleAiHooks
  if ($gentleHooks.Count -gt 0) { $settings['hooks'] = Join-Hooks $(if ($settings.Contains('hooks')) { Remove-GentleAiDuplicates $settings['hooks'] $gentleHooks } else { [ordered]@{} }) $gentleHooks }
  $plugins = [ordered]@{}
  if ($settings.Contains('enabledPlugins')) {
    foreach ($id in @($settings['enabledPlugins'].Keys)) {
      if (Test-Chosen 'plugins' $id ([bool] $settings['enabledPlugins'][$id])) { $plugins[$id] = $settings['enabledPlugins'][$id] }
    }
  }
  $settings['enabledPlugins'] = $plugins
  $needed = @($plugins.Keys | ForEach-Object { $_.Split('@')[-1] })
  if ($settings.Contains('extraKnownMarketplaces')) {
    $markets = [ordered]@{}
    foreach ($name in @($settings['extraKnownMarketplaces'].Keys)) {
      if ($needed -contains $name) { $markets[$name] = $settings['extraKnownMarketplaces'][$name] }
    }
    $settings['extraKnownMarketplaces'] = $markets
  }
  if ($settings.Contains('pluginConfigs')) {
    $configs = [ordered]@{}
    foreach ($id in @($settings['pluginConfigs'].Keys)) { if ($plugins.Contains($id)) { $configs[$id] = $settings['pluginConfigs'][$id] } }
    $settings['pluginConfigs'] = $configs
  }
  # A project gets only what belongs to the project. Personal preferences (model, updates,
  # notifications) stay in the user's settings, and Claude Code reads plugin options only there.
  if ($script:ProjectDir) {
    $project = [ordered]@{}
    foreach ($key in @('permissions', 'hooks', 'outputStyle', 'enabledPlugins', 'extraKnownMarketplaces')) {
      if ($settings.Contains($key)) { $project[$key] = $settings[$key] }
    }
    return $project
  }
  return $settings
}

# The settings files this scope writes, each with the values it should hold. Global scope
# is one file. A project splits in two: settings.json is committed and shared, so it gets
# no personal or machine-specific value; settings.local.json (kept out of git by Claude
# Code) gets the output style, the permission mode and marketplaces that point at a local folder.
# OwnsMode: float-ai sets the permission mode there. OnlyMode: and no other permission.
function Test-DirectoryMarket($Market) {
  return ($Market -is [System.Collections.IDictionary] -and $Market.Contains('source') -and $Market['source'].source -eq 'directory')
}

function Get-SettingsTargets {
  $wanted = Get-WantedSettings
  # Paths on this machine: in a project, they go to settings.local.json.
  $gentleEnv = Get-ProfileEnv
  if (-not $script:ProjectDir) { return , @(Set-PluginsLeftOff ([ordered]@{ File = 'settings.json'; Wanted = $wanted; OwnsMode = $true; OnlyMode = $false; Env = (Add-ModsLanguage $gentleEnv) })) }
  $shared = [ordered]@{}
  $local = [ordered]@{}
  if ($wanted.Contains('outputStyle')) { $local['outputStyle'] = $wanted['outputStyle'] }
  if ($wanted.Contains('permissions')) {
    $permissions = Copy-Dict $wanted['permissions']
    if ($permissions.Contains('defaultMode')) {
      $local['permissions'] = [ordered]@{ defaultMode = $permissions['defaultMode'] }
      $permissions.Remove('defaultMode')
    }
    $shared['permissions'] = $permissions
  }
  if ($wanted.Contains('hooks')) { $shared['hooks'] = $wanted['hooks'] }
  $localMarkets = [ordered]@{}
  $sharedMarkets = [ordered]@{}
  if ($wanted.Contains('extraKnownMarketplaces')) {
    foreach ($name in @($wanted['extraKnownMarketplaces'].Keys)) {
      $market = $wanted['extraKnownMarketplaces'][$name]
      if (Test-DirectoryMarket $market) { $localMarkets[$name] = $market } else { $sharedMarkets[$name] = $market }
    }
  }
  $localPlugins = [ordered]@{}
  $sharedPlugins = [ordered]@{}
  if ($wanted.Contains('enabledPlugins')) {
    foreach ($id in @($wanted['enabledPlugins'].Keys)) {
      if ($localMarkets.Contains($id.Split('@')[-1])) { $localPlugins[$id] = $wanted['enabledPlugins'][$id] } else { $sharedPlugins[$id] = $wanted['enabledPlugins'][$id] }
    }
  }
  $shared['enabledPlugins'] = $sharedPlugins
  $shared['extraKnownMarketplaces'] = $sharedMarkets
  if ($localPlugins.Count -gt 0) { $local['enabledPlugins'] = $localPlugins }
  if ($localMarkets.Count -gt 0) { $local['extraKnownMarketplaces'] = $localMarkets }
  return , @(
    (Set-PluginsLeftOff ([ordered]@{ File = 'settings.json'; Wanted = $shared; OwnsMode = $false; OnlyMode = $false }))
    (Set-PluginsLeftOff ([ordered]@{ File = 'settings.local.json'; Wanted = $local; OwnsMode = $true; OnlyMode = $true; Env = $gentleEnv }))
  )
}

# $Target with each plugin that is installed, and that the person turned off in this same
# settings file, wanted off: an install turns on only what it installs. LeftOff names them.
function Set-PluginsLeftOff($Target) {
  $Target['LeftOff'] = @()
  $on = (Read-Json (Join-Path $ClaudeDir $Target.File))['enabledPlugins']
  if (-not $Target.Wanted.Contains('enabledPlugins') -or $on -isnot [System.Collections.IDictionary]) { return $Target }
  $plugins = Copy-Dict $Target.Wanted['enabledPlugins']
  $Target['LeftOff'] = @($plugins.Keys | Where-Object { $plugins[$_] -and $on.Contains($_) -and $on[$_] -is [bool] -and -not $on[$_] -and (Test-PluginInstalled $_) })
  if ($Target.LeftOff.Count -eq 0) { return $Target }
  foreach ($id in $Target.LeftOff) { $plugins[$id] = $false }
  $Target['Wanted'] = Copy-Dict $Target.Wanted
  $Target.Wanted['enabledPlugins'] = $plugins
  return $Target
}

# The variables Gentle Shell's agents need (manifest/gentle.json env), each set to its file
# in the package, or $null to take it out (the workflow not chosen, or the package without
# that file). $null when no package is found: what an earlier install set stays.
function Get-GentleEnv {
  if (-not (Test-GentlePackage)) { return $null }
  $out = [ordered]@{}
  $wanted = Test-Chosen 'components' 'workflow'
  foreach ($name in @($GentleEnv.Keys)) {
    $path = Join-Path (Get-GentlePackage) $GentleEnv[$name]
    $out[$name] = if ($wanted -and (Test-Path -LiteralPath $path -PathType Leaf)) { [IO.Path]::GetFullPath($path) } else { $null }
  }
  return $out
}

# What Claude Code runs of Gentle AI (its hooks, its review, /rdd) sends no telemetry and does
# not update itself, as the installer's own run (Get-GentleAiOutput).
$GentleAiEnv = [ordered]@{ DO_NOT_TRACK = '1'; GENTLE_AI_NO_SELF_UPDATE = '1' }

# The variables install manages in the profile's env: Gentle Shell's (Get-GentleEnv), and
# $GentleAiEnv once Gentle AI's installer ran. $null when there are none to manage.
function Get-ProfileEnv {
  $out = Get-GentleEnv
  if (-not (Get-GentleAiOutput)) { return $out }
  if ($null -eq $out) { $out = [ordered]@{} }
  foreach ($name in @($GentleAiEnv.Keys)) { $out[$name] = $GentleAiEnv[$name] }
  return $out
}

# The language of these menus, for float-ai's own mods, which speak it unless Claude Code's own
# `language` says otherwise. Nothing is added while the person has chosen none.
function Add-ModsLanguage($Env) {
  $language = Get-SavedLanguage
  if (-not $language) { return $Env }
  $out = if ($null -eq $Env) { [ordered]@{} } else { Copy-Dict $Env }
  $out['FLOAT_MODS_LANG'] = $language
  return $out
}

# A language changed in the menu reaches the mods without an install, once an install told them one.
function Sync-ModsLanguage {
  if ($DryRun) { return }
  $path = Join-Path $GlobalClaudeDir 'settings.json'
  $settings = Read-Json $path
  $vars = $settings['env']
  if ($vars -isnot [System.Collections.IDictionary] -or -not $vars.Contains('FLOAT_MODS_LANG') -or $vars['FLOAT_MODS_LANG'] -eq (Get-SavedLanguage)) { return }
  Backup $path
  Write-Json $path (Set-GentleEnv $settings ([ordered]@{ FLOAT_MODS_LANG = Get-SavedLanguage }))
}

# $Settings with the variables of $Env set or taken out of its env; the rest of env is yours.
function Set-GentleEnv($Settings, $Env) {
  if ($null -eq $Env) { return $Settings }
  $out = Copy-Dict $Settings
  $vars = if ($out.Contains('env') -and $out['env'] -is [System.Collections.IDictionary]) { Copy-Dict $out['env'] } else { [ordered]@{} }
  foreach ($name in @($Env.Keys)) { if ($null -eq $Env[$name]) { $vars.Remove($name) } else { $vars[$name] = $Env[$name] } }
  if ($vars.Count -gt 0) { $out['env'] = $vars } else { $out.Remove('env') }
  return $out
}

function Get-WantedMcp {
  $out = [ordered]@{}
  $repo = Get-RepoMcp
  foreach ($name in @($repo.Keys)) { if (Test-Chosen 'mcp' $name) { $out[$name] = $repo[$name] } }
  return $out
}

function Test-Excluded([string] $Relative) {
  # Catalog skills come from their own repositories, not from claude/.
  foreach ($skill in $Catalog) {
    if ($Relative.StartsWith("skills/$($skill.name)/")) { return $true }
  }
  # Gentle Shell's skills and agents come from its package (Install-FromGentle), and the
  # skills' shared files from Gentle AI's installer.
  if ($Relative.StartsWith('skills/_shared/')) { return $true }
  foreach ($name in $GentleSkills) {
    if ($Relative.StartsWith("skills/$name/")) { return $true }
  }
  foreach ($name in @($GentleAgents) + @($GentleReplaces.Keys)) {
    if ($Relative -eq "agents/$name.md") { return $true }
  }
  foreach ($prefix in $Config.exclude) {
    if ($Relative -eq $prefix -or $Relative.StartsWith("$prefix/")) { return $true }
  }
  foreach ($segment in $Relative.Split('/')) {
    if ($Config.excludeSegments -contains $segment) { return $true }
  }
  return $false
}

# Whether $Relative (with '/') is a claudeFiles entry or lies under one.
function Test-InClaudeFiles([string] $Relative) {
  foreach ($entry in $Config.claudeFiles) {
    if ($Relative -eq $entry -or $Relative.StartsWith("$entry/")) { return $true }
  }
  return $false
}

# Relative paths (with '/') of every managed file under $Base.
function Get-ManagedFiles([string] $Base) {
  $files = [System.Collections.Generic.List[string]]::new()
  foreach ($entry in $Config.claudeFiles) {
    $path = Join-Path $Base $entry
    if (Test-Path -LiteralPath $path -PathType Leaf) { $files.Add($entry); continue }
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { continue }
    foreach ($file in Get-ChildItem -LiteralPath $path -Recurse -File -Force) {
      $files.Add([IO.Path]::GetRelativePath($Base, $file.FullName).Replace('\', '/'))
    }
  }
  $kept = @($files | Where-Object { -not (Test-Excluded $_) -and (Test-Selected $_) } | Sort-Object)
  return , $kept
}

# The managed files on this machine that install may overwrite or delete and doctor checks.
# A folder under skills/ whose name float-ai does not manage (a skill made by hand, or one the
# repository dropped) is left out: extras lists it, and install -Prune removes it only when
# float-ai's record says float-ai installed it. Export still reads every file.
function Get-MachineFiles {
  $managed = (Get-ManagedNames).skill
  $files = Get-ManagedFiles $ClaudeDir
  $kept = @($files | Where-Object {
      $parts = $_.Split('/')
      if ($parts[0] -ne 'skills' -or $parts.Count -lt 3) { return $true }
      # Linux tells folders apart by case, so a Demo folder there is not the managed demo.
      if ($IsLinux) { return $managed -ccontains $parts[1] }
      return $managed -contains $parts[1]
    })
  return , $kept
}

function Get-Hash([string] $Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }

# How many float-<stamp> backup folders to keep, besides the oldest one: float-ai's first run,
# with the files that run changed as they were before it. Only a run that wrote a backup
# removes the others; this run's folder and folders other tools keep under backups/ are never touched.
$KeepBackups = 10

# float-ai's backup folders in $Parent, newest first. Those named poly-<stamp> were written
# while the kit was called poly and count as float-ai's, so the first run's folder stays the oldest.
function Get-BackupFolders([string] $Parent) {
  $stamp = { $_.Name.Substring($_.Name.IndexOf('-') + 1) }
  return @(Get-ChildItem -LiteralPath $Parent -Directory -Force | Where-Object { $_.Name -cmatch '^(float|poly)-\d{8}-\d{6}$' } | Sort-Object -Property @{ Expression = $stamp }, Name -Descending)
}

# Lists float-ai's backup folders, newest first, each with the full path of every .md file it
# holds: the CLAUDE.md, output styles, agents and skills a run replaced.
function Show-Backups {
  $parent = Split-Path -Parent $BackupDir
  Section (T 'Backups of .md files')
  $all = @(if (Test-Path -LiteralPath $parent) {
      Get-BackupFolders $parent
    })
  if ($all.Count -eq 0) { Ok (T 'none yet in {0}' @($parent)); return }
  $first = $all[-1].Name
  foreach ($dir in $all) {
    $stamp = [datetime]::MinValue
    # A folder named like a backup but with an impossible date shows its name instead.
    $when = if ([datetime]::TryParseExact($dir.Name.Substring($dir.Name.IndexOf('-') + 1), 'yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref] $stamp)) { $stamp.ToString('yyyy-MM-dd HH:mm:ss') } else { $dir.Name }
    $note = if ($dir.Name -ceq $first) { '  ' + (T "(float-ai's first run, always kept)") } else { '' }
    $files = @(Get-ChildItem -LiteralPath $dir.FullName -Recurse -File -Force | Where-Object { $_.Extension -eq '.md' } | Sort-Object FullName)
    if ($files.Count -eq 0) { Say ("  {0}{1}  {2}" -f $when, $note, (T 'no .md files')); continue }
    Say "  $when$note"
    foreach ($file in $files) { Say "    $($file.FullName)" }
  }
}

function Limit-Backups {
  if ($DryRun -or $BackupDirBefore -or -not (Test-Path -LiteralPath $BackupDir)) { return }
  $parent = Split-Path -Parent $BackupDir
  $current = Split-Path -Leaf $BackupDir
  $all = @(Get-BackupFolders $parent)
  if ($all.Count -le $KeepBackups + 1) { return }
  $first = $all[-1].Name
  $old = @($all | Select-Object -Skip $KeepBackups | Where-Object { $_.Name -cne $current -and $_.Name -cne $first })
  if ($old.Count -eq 0) { return }
  $removed = 0
  foreach ($dir in $old) {
    try { Remove-Item -LiteralPath $dir.FullName -Recurse -Force; $removed++ }
    catch { Warn (T 'could not remove the old backup {0}: {1}' @($dir.Name, $_.Exception.Message)) }
  }
  if ($removed -gt 0) { Say (T 'Kept the {0} newest float-ai backups and the first one in {1}; removed {2} old backups.' @($KeepBackups, (Format-Home $parent), $removed)) }
}

# Where $Path's backup goes: its path under the home folder, inside this run's backups folder.
function Get-BackupPath([string] $Path) {
  $relative = [IO.Path]::GetRelativePath($HomeDir, $Path)
  # A project outside the home folder (or on another drive) keeps its full path, without the drive's colon.
  if ([IO.Path]::IsPathRooted($relative) -or $relative.StartsWith('..')) {
    $relative = 'outside-home/' + ([IO.Path]::GetFullPath($Path).Replace(':', '').TrimStart('\', '/'))
  }
  return Join-Path $BackupDir $relative
}

# The copies of $First already in the backups and the name for one more, numbered before
# the extension so it still opens as what it is: settings.json, settings-2.json... A
# folder's number goes at the end of its name: mine, mine-2...
function Get-BackupCopies([string] $First, [switch] $Folder) {
  $dir = Split-Path -Parent $First
  $leaf = Split-Path -Leaf $First
  $ext = if ($Folder) { '' } else { [IO.Path]::GetExtension($leaf) }
  $stem = $leaf.Substring(0, $leaf.Length - $ext.Length)
  $last = $null
  $next = $First
  for ($n = 2; Test-Path -LiteralPath $next; $n++) { $last = $next; $next = Join-Path $dir "$stem-$n$ext" }
  return [pscustomobject]@{ Last = $last; Next = $next }
}

# A copy never replaces an earlier one: the first holds the file as it was before anything
# this run did, and a later copy (a second removal, a second install from the menu, another
# run started in the same second) goes beside it with a number. A file that has not changed
# since its last copy is not copied again.
function Backup([string] $Path) {
  if ($DryRun -or -not (Test-Path -LiteralPath $Path)) { return }
  $copies = Get-BackupCopies (Get-BackupPath $Path)
  if ($null -ne $copies.Last -and (Get-Hash $copies.Last) -eq (Get-Hash $Path)) { return }
  New-Item -ItemType Directory -Path (Split-Path -Parent $copies.Next) -Force | Out-Null
  Copy-Item -LiteralPath $Path -Destination $copies.Next
}

function Test-Tool([string] $Name) { return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue) }

# The exit code of the last claude command.
$script:ClaudeCode = 0
function Invoke-Claude([string[]] $Arguments, [string] $Stdin) {
  $script:ClaudeCode = 0
  Step "claude $($Arguments -join ' ')"
  if ($DryRun) { return }
  # Project-scope commands act on the folder they run in.
  if ($script:ProjectDir) { Push-Location -LiteralPath $script:ProjectDir }
  try {
    if ($script:Live -or $script:Events) { $code = Invoke-LiveNative 'claude' $Arguments $(if ($PSBoundParameters.ContainsKey('Stdin')) { $Stdin } else { $null }) $(if ($script:ProjectDir) { $script:ProjectDir } else { '' }) }
    else {
      if ($PSBoundParameters.ContainsKey('Stdin')) { $Stdin | & claude @Arguments | Out-Host } else { & claude @Arguments | Out-Host }
      $code = $LASTEXITCODE
    }
  }
  finally { if ($script:ProjectDir) { Pop-Location } }
  $script:ClaudeCode = $code
  if ($code -ne 0) { Warn (T '{0} failed (exit {1})' @("claude $($Arguments -join ' ')", $code)) }
}
