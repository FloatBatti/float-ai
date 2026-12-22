# ------------------------------------------------------------------ help
# What each float-ai command does, for 'float-ai help', 'float-ai help <command>' and the
# menu. It is also the list of the commands there are: one missing here does not run.

# What asks for help instead of running a command.
$HelpFlags = @('-h', '--help', '-help', '-?', '/?')
# What writes here and has no preview: -DryRun is refused there, as it would be ignored.
$NoPreview = @('setup', 'models', 'export', 'check-updates')

# The options a command may take, in words; 'command -Option' when it means something else there.
function Get-HelpOptions {
  return @{
    '-DryRun' = T 'shows what it would do and changes nothing'
    '-Prune' = T 'also removes what float-ai installed and no longer includes, after a backup'
    '-SkipPlugins' = T 'leaves plugins and mods alone'
    '-Offline' = T 'does not look for newer versions'
    'tools -Offline' = T 'without names: does not look for newer versions'
    'skills -Offline' = T 'without names: does not look for newer versions'
    'check-updates -Offline' = T "asks only the skills' repositories"
    'upgrade -Offline' = T 'updates float-ai only, and leaves Gentle Shell as it is'
    '-Project <folder>' = T 'works on one project instead of the whole machine; a dot is this folder'
  }
}

# Each command: its name, group, what goes after it (Args), what it does in one line (Text) and
# at length (More), the options it takes, examples (what to type, what it does) and the name of
# its page in the menu.
function Get-HelpEntries {
  $setUp = T 'Set up'
  $keep = T 'Keep up to date'
  $yours = T 'What you already had'
  $other = T 'Programs and maintainers'
  $entry = { param($Name, $Group, $Text, $Examples, $Options = @(), $Arguments = '', $More = '', $Menu = '')
    [pscustomobject]@{ Name = $Name; Group = $Group; Args = $Arguments; Text = $Text; More = $More; Options = @($Options); Examples = @($Examples); Menu = $Menu } }
  $example = { param($Type, $Text) [pscustomobject]@{ Type = $Type; Text = $Text } }
  return , @(
    & $entry 'setup' $setUp (T 'chooses what to install, step by step, and installs it') @(
      & $example 'float-ai setup' (T 'the nine steps, for the whole machine')
      & $example 'float-ai setup -Project .' (T 'only for the project in this folder')
    ) @('-Project <folder>') -More (T 'Its last step can show what would change before it installs.') -Menu (T 'Set up')
    & $entry 'models' $setUp (T "changes the subagents' models") @(
      & $example 'float-ai models' (T 'a preset, or a model and effort per agent')
    ) @('-Project <folder>') -Menu (T 'Subagent models')
    & $entry 'install' $setUp (T 'installs what you chose, without the menu') @(
      & $example 'float-ai install -DryRun' (T 'see first what it would change')
      & $example 'float-ai install' (T 'install; what it replaces goes to the backups')
    ) @('-DryRun', '-Prune', '-SkipPlugins', '-Project <folder>')

    & $entry 'upgrade' $keep (T 'updates float-ai and Gentle Shell, and reinstalls with your choices') @(
      & $example 'float-ai upgrade' (T 'the one to run from time to time')
    ) @('-DryRun', '-Prune', '-SkipPlugins', '-Offline', '-Project <folder>') -Menu (T 'Update float-ai')
    & $entry 'tools' $keep (T 'shows the programs float-ai uses, and updates the ones you name') @(
      & $example 'float-ai tools' (T 'the version of each one, and whether there is a newer one')
      & $example 'float-ai tools codegraph' (T 'updates that one')
    ) @('-DryRun', '-Offline') (T '[names]') -Menu (T 'Update tools')
    & $entry 'skills' $keep (T 'shows the skills from other repositories, and updates the ones you name') @(
      & $example 'float-ai skills' (T 'what is installed, and whether there is something newer')
      & $example 'float-ai skills archify' (T 'updates that one, on this machine only')
    ) @('-DryRun', '-Offline', '-Project <folder>') (T '[names]') -Menu (T 'Update skills')
    & $entry 'doctor' $keep (T 'checks what differs from your choices, and changes nothing') @(
      & $example 'float-ai doctor' (T 'files, settings, plugins, MCP servers and programs')
    ) @('-Offline', '-Project <folder>') -Menu (T 'Check')
    & $entry 'list' $keep (T 'lists everything float-ai can install, and what is installed') @(
      & $example 'float-ai list' (T 'plugins and mods, skills, models, MCP servers and programs')
    ) @('-Offline', '-Project <folder>') -Menu (T 'List everything')
    & $entry 'commands' $keep (T 'lists what you can type in Claude Code after a slash') @(
      & $example 'float-ai commands' (T "the mods' commands, your skills and your plugins' skills")
    ) @('-Project <folder>') -Menu (T "Claude's commands")

    & $entry 'replace' $yours (T 'leaves float-ai in place of what Claude Code already had here') @(
      & $example 'float-ai replace' (T "lists what is not float-ai's, and takes nothing out")
      & $example 'float-ai replace gentle -DryRun' (T 'see first what the next one would do')
      & $example 'float-ai replace gentle' (T "takes out what Gentle AI's own installer left")
      & $example 'float-ai replace all' (T 'takes out everything, your own skills, plugins, MCP servers, rules, hooks and permissions too')
      & $example 'float-ai replace skill:my-skill' (T 'takes out only that one; the names are those of the list')
    ) @('-DryRun', '-Prune', '-SkipPlugins') (T '[gentle | all | names]') (T 'Each thing goes to the backups first, and float-ai is installed after. Your model, environment variables and other preferences stay. To keep some of yours, use the menu: press a to mark everything, and unmark those.') (T 'Replace what is here')
    & $entry 'extras' $yours (T 'lists the plugins, MCP servers and skills float-ai does not manage, and removes the ones you name') @(
      & $example 'float-ai extras' (T 'lists them, and removes nothing')
      & $example 'float-ai extras skill:my-skill' (T 'removes that one, after a backup')
    ) @('-DryRun', '-Project <folder>') (T '[names]') (T "To see, update, turn off or uninstall float-ai's own ones too, use the menu.") (T 'Mods, plugins and skills')
    & $entry 'backups' $yours (T "lists float-ai's backups, with the .md files each one holds") @(
      & $example 'float-ai backups' (T 'the newest first, with full paths')
    ) @('-Project <folder>') -Menu (T 'CLAUDE.md and backups')
    & $entry 'optimize' $yours (T 'asks Claude to tighten your own rules in CLAUDE.md') @(
      & $example 'float-ai optimize' (T 'shows the changes, and writes them only if you answer y')
    ) @('-DryRun') -More (T "It uses your Claude account's usage. float-ai's own rules are never changed.") -Menu (T 'CLAUDE.md and backups')

    & $entry 'link' $other (T 'adds the float-ai command to your PATH') @(
      & $example 'float-ai link' (T 'install already does it when the command is missing')
    ) @('-DryRun') -Menu (T 'Add the float-ai command')
    & $entry 'check-updates' $other (T 'looks for updates and saves the answer, which the menu shows') @(
      & $example 'float-ai check-updates' (T 'the menu already runs it in the background')
    ) @('-Offline')
    & $entry 'export' $other (T "takes this machine's changes back to the float-ai repository") @(
      & $example 'float-ai export' (T 'then review them with git diff')
    ) -Menu (T "Save this machine's changes")
    & $entry 'update' $other (T 'moves the skills of the catalog to their newest commit') @(
      & $example 'float-ai update archify' (T 'that one; without names, all of them')
    ) @('-DryRun') (T '[names]') (T 'For whoever maintains float-ai: it changes manifest/skills.json. To update yours, use float-ai skills.')
    & $entry 'api' $other (T 'prints and saves your choices as JSON, for other programs') @(
      & $example 'float-ai api state' (T 'prints the choices and every option')
      & $example 'float-ai api save choices.json' (T 'checks them and saves them')
    ) -Arguments (T 'state | save [file]')
  )
}

# What $Option does in $Command, in words.
function Get-HelpOption([string] $Command, [string] $Option) {
  $options = Get-HelpOptions
  return $(if ($options.Contains("$Command $Option")) { $options["$Command $Option"] } else { $options[$Option] })
}

# The command closest to $Typed, or '' when none is close enough: what it starts, or one a typo
# away. The first letter has to match for two typos, so uninstall does not suggest install.
function Get-ClosestCommand([string] $Typed) {
  $Typed = $Typed.ToLowerInvariant()
  $names = @((Get-HelpEntries).Name) + 'help'
  if ($Typed.Length -ge 3) {
    $starts = @($names | Where-Object { $_.StartsWith($Typed) })
    if ($starts.Count -eq 1) { return $starts[0] }
  }
  $best = ''; $least = 3
  foreach ($name in $names) {
    $distance = Get-EditDistance $Typed $name
    if ($distance -ge $least) { continue }
    if ($distance -eq 2 -and ($Typed[0] -ne $name[0] -or $name.Length -lt 5)) { continue }
    $best = $name; $least = $distance
  }
  return $best
}

# The option of $Command (any, without one) closest to $Typed, or '': the same letters (--dry-run is -DryRun), or one typo away.
function Get-ClosestOption([string] $Typed, [string] $Command = '') {
  $takes = @((Get-HelpEntries) | Where-Object { -not $Command -or $_.Name -eq $Command } | ForEach-Object Options | ForEach-Object { $_.Split(' ')[0].TrimStart('-') } | Select-Object -Unique)
  $bare = ($Typed -replace '-', '').ToLowerInvariant()
  foreach ($allowed in 0, 1) {
    foreach ($name in $takes) {
      if ((Get-EditDistance $bare $name.ToLowerInvariant()) -eq $allowed) { return "-$name" }
    }
  }
  return ''
}

# How many letters to add, take out or change to go from $A to $B.
function Get-EditDistance([string] $A, [string] $B) {
  $row = @(0..$B.Length)
  for ($i = 1; $i -le $A.Length; $i++) {
    $last = $row[0]; $row[0] = $i
    for ($j = 1; $j -le $B.Length; $j++) {
      $above = $row[$j]
      $row[$j] = [Math]::Min([Math]::Min($above, $row[$j - 1]) + 1, $last + [int] ($A[$i - 1] -cne $B[$j - 1]))
      $last = $above
    }
  }
  return $row[$B.Length]
}

# Whether what was typed is for help: $null when a command (or the menu) should run. Else the
# command to explain (Topic, '' for all of them), the one that does not exist (Unknown), or the
# option that does not (Option): PowerShell hands over as a name what is no option of float.ps1.
# Or a $Preview (-DryRun) of a command that has none (NoPreview), or a name for a command that
# takes none (Extra). api is for programs, and takes a file: nothing of it is refused here.
function Get-HelpRequest([string] $Command, [string[]] $Names, [bool] $Preview) {
  $typed = @($Names | Where-Object { $_ -and $HelpFlags -notcontains $_ })
  $asked = @($Names | Where-Object { $HelpFlags -contains $_ }).Count -gt 0
  $option = if ($Command -ne 'api') { "$($typed | Where-Object { $_ -match '^--?[a-z]' } | Select-Object -First 1)" } else { '' }
  $words = @($typed | Where-Object { $_ -notmatch '^-' })
  $Preview = $Preview -and -not $asked -and $NoPreview -contains $Command
  $topic = if ($Command -eq 'help' -or $HelpFlags -contains $Command -or (-not $Command -and $asked)) { "$($words | Select-Object -First 1)" }
    elseif ($Command) { $Command }
    elseif ($option) { '' }
    else { return $null }
  $known = -not $topic -or $topic -eq 'help' -or (Get-HelpEntries).Name -contains $topic
  $runs = $known -and $topic -and $topic -eq $Command -and $topic -ne 'help' -and -not $asked
  $extra = if ($runs -and -not ((Get-HelpEntries) | Where-Object Name -eq $Command).Args) { "$($words | Select-Object -First 1)" } else { '' }
  if ($runs -and -not $option -and -not $Preview -and -not $extra) { return $null }
  return [pscustomobject]@{ NoPreview = $Preview; Extra = $extra; Option = $(if ($known -and -not $asked) { $option } else { '' }); Topic = $(if ($known -and $topic -ne 'help') { $topic } else { '' }); Unknown = $(if ($known) { '' } else { $topic }) }
}

# A row of help: what to type, and what it does beside it, wrapping under itself.
function Write-HelpRow([string] $Left, [string] $Text, [int] $Width) {
  $line = (Paint accent2 $Left.PadRight($Width)) + '  ' + (Paint text $Text)
  if ($script:Events) { Write-Event 'say' "$Left  $Text" } else { Write-Row "    $line" ($Width + 6) }
}

# help: every command in a line each, or one of them whole. Returns the exit code.
function Show-Help($Request) {
  if ($Request.Unknown) {
    $text = T '{0} is not a float-ai command: nothing was run' @($Request.Unknown)
    if ($script:Events) { Write-Event 'error' $text } else { Warn $text }
    $closest = Get-ClosestCommand $Request.Unknown
    if ($closest) { Say (T 'Did you mean float-ai {0}?' @($closest)) }
    Say (T 'See every command with: float-ai help')
    return 1
  }
  if ($Request.Option -or $Request.NoPreview -or $Request.Extra) {
    $text = if ($Request.Option) { T '{0} is not an option of float-ai: nothing was run' @($Request.Option) }
      elseif ($Request.NoPreview) { T '{0} has no preview: it does not take -DryRun, and nothing was run' @($Request.Topic) }
      else { T '{0} takes no names, and got {1}: nothing was run' @($Request.Topic, $Request.Extra) }
    if ($script:Events) { Write-Event 'error' $text } else { Warn $text }
    $closest = if ($Request.Option) { Get-ClosestOption $Request.Option $Request.Topic } else { '' }
    if ($closest) { Say (T 'Did you mean {0}?' @($closest)) }
    Say $(if ($Request.Topic) { T 'See how it is used with: float-ai help {0}' @($Request.Topic) } else { T 'See every command with: float-ai help' })
    return 1
  }
  $entries = Get-HelpEntries
  if (-not $Request.Topic) {
    Say (T 'Usage: float-ai [command] [options]. Without a command it opens the menu, which has almost all of this.')
    $width = ($entries.Name | Measure-Object -Property Length -Maximum).Maximum
    $group = ''
    foreach ($one in $entries) {
      if ($one.Group -ne $group) { $group = $one.Group; Section $group }
      Write-HelpRow $one.Name $one.Text $width
    }
    Say ''
    Say (T 'See one with its options and examples: float-ai help replace')
    return 0
  }
  $one = $entries | Where-Object Name -eq $Request.Topic
  Section "float-ai $($one.Name) $($one.Args)".TrimEnd()
  Say "$($one.Text.Substring(0, 1).ToUpperInvariant())$($one.Text.Substring(1))."
  if ($one.More) { Say $one.More }
  if ($one.Menu) { Say (T 'In the menu: {0}' @($one.Menu)) }
  Section 'Examples'
  foreach ($line in $one.Examples) { Write-HelpRow $line.Type $line.Text ($one.Examples.Type | Measure-Object -Property Length -Maximum).Maximum }
  if ($one.Options.Count -gt 0) {
    Section 'Options'
    foreach ($option in $one.Options) { Write-HelpRow $option (Get-HelpOption $one.Name $option) ($one.Options | Measure-Object -Property Length -Maximum).Maximum }
  }
  return 0
}

# The menu's page: the same list, each command with its examples and options beside it.
function Invoke-HelpMenu {
  $rows = @(foreach ($one in (Get-HelpEntries)) {
      $detail = @(
        if ($one.More) { $one.More }
        @(foreach ($line in $one.Examples) { (Paint accent2 $line.Type); "  $($line.Text)" }) -join "`n"
        if ($one.Options.Count -gt 0) { @(foreach ($option in $one.Options) { "$option  $(Get-HelpOption $one.Name $option)" }) -join "`n" }
        if ($one.Menu) { T 'In the menu: {0}' @($one.Menu) }
      ) -join "`n`n"
      New-Option $one.Name $one.Name $one.Text $detail $one.Group
    })
  Show-Reader (T "float-ai's commands") $rows 0 @(T 'What you can type in a terminal after float-ai.')
}
