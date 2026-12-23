# ------------------------------------------------------------------ menus
# Arrow keys (or j/k) move, space marks, enter confirms, esc goes back. FLOAT_KEYS
# (comma-separated: Up, Down, Space, Enter, Escape, A, N) feeds the keys instead of the
# keyboard, so the menus can be driven by tests.

$script:KeyQueue = [System.Collections.Generic.Queue[string]]::new()
if ($env:FLOAT_KEYS) { foreach ($key in $env:FLOAT_KEYS.Split(',')) { $script:KeyQueue.Enqueue($key.Trim()) } }
$script:Scripted = $script:KeyQueue.Count -gt 0
# Set while the menu waits for the background update check's answer (Start-UpdateCheck),
# which is started once per run at most.
$script:WatchCache = $false
$script:CheckStarted = $false

function Read-MenuKey {
  if ($script:Scripted) {
    if ($script:KeyQueue.Count -eq 0) { throw 'FLOAT_KEYS ran out of keys' }
    return $script:KeyQueue.Dequeue()
  }
  # While the background update check runs, look for its answer between keys.
  if ($script:WatchCache) {
    while (-not [Console]::KeyAvailable) {
      Start-Sleep -Milliseconds 150
      $before = $script:CacheStamp
      [void] (Get-UpdateCache)
      if ($script:CacheStamp -ne $before) { $script:WatchCache = $false; return 'Refresh' }
    }
  }
  $key = [Console]::ReadKey($true)
  switch ($key.Key) {
    'UpArrow' { return 'Up' }
    'K' { return 'Up' }
    'DownArrow' { return 'Down' }
    'J' { return 'Down' }
    'Spacebar' { return 'Space' }
    'Enter' { return 'Enter' }
    'Escape' { return 'Escape' }
    'A' { return 'A' }
    'N' { return 'N' }
    'PageDown' { return 'PageDown' }
    'PageUp' { return 'PageUp' }
  }
  return ''
}

# $Badge: a short colored mark drawn after the label, such as an update star.
function New-Option([string] $Value, [string] $Label, [string] $Hint = '', [string] $Detail = '', [string] $Group = '', [string] $Badge = '') {
  return [pscustomobject]@{ Value = $Value; Label = $Label; Hint = $Hint; Detail = $Detail; Group = $Group; Badge = $Badge }
}

# Setup's progress, shown above each of its screens: @(step, total), or $null outside setup.
$script:Progress = $null

# Splits $Text into lines of at most $Width characters.
function Format-Wrap([string] $Text, [int] $Width = 72, [switch] $Break) {
  $lines = [System.Collections.Generic.List[string]]::new()
  $line = ''
  $words = @($Text -split '\s+' | Where-Object { $_ })
  # -Break cuts a word longer than a line (a path) into pieces that fit.
  if ($Break -and $Width -gt 0) {
    $words = @(foreach ($word in $words) { for ($i = 0; $i -lt $word.Length; $i += $Width) { $word.Substring($i, [Math]::Min($Width, $word.Length - $i)) } })
  }
  foreach ($word in $words) {
    if ($line -and ($line.Length + 1 + $word.Length) -gt $Width) { $lines.Add($line); $line = $word }
    else { $line = if ($line) { "$line $word" } else { $word } }
  }
  if ($line) { $lines.Add($line) }
  return , $lines.ToArray()
}

# The menus draw a whole screen into this buffer, then show it at once (no flicker).
$script:Frame = [System.Text.StringBuilder]::new()
# Where the current screen sits, shown in its header: @('Set up') and so on. Empty: the main menu.
$script:Crumbs = @()
# Setup's step names, shown with the progress.
$script:StepNames = @()

function Add-Line([string] $Text = '') { [void] $script:Frame.AppendLine($Text) }

function Show-Frame {
  $text = $script:Frame.ToString()
  [void] $script:Frame.Clear()
  if ($script:Scripted -or [Console]::IsOutputRedirected) { [Console]::Out.Write($text); return }
  # Hide the cursor, home, draw over the old screen line by line, then clear what is left below.
  # At most one line less than the window holds: a taller frame would scroll at every key.
  $lines = @($text -split "`r?`n")
  $limit = (Get-ScreenHeight) - 1
  if ($lines.Count - 1 -gt $limit) { $lines = @($lines[0..($limit - 1)]) + '' }
  [Console]::Out.Write("$Esc[?25l$Esc[H" + (($lines | ForEach-Object { "$_$Esc[K" }) -join "`n") + "$Esc[J")
}

# The cursor again, before results print or a program asks something (Show-Frame hides it).
function Show-Cursor {
  if ($script:Scripted -or [Console]::IsOutputRedirected) { return }
  [Console]::Out.Write("$Esc[?25h")
}

function Clear-Screen {
  if ($script:Scripted -or [Console]::IsOutputRedirected) { return }
  [Console]::Out.Write("$Esc[H$Esc[2J$Esc[3J")
}

$Logo = @(
  '█▀▀ █   █▀█ ▄▀█ ▀█▀ ▄▄ ▄▀█ █'
  '█▀  █▄▄ █▄█ █▀█  █     █▀█ █'
)

# This checkout's branch and commit, as "main @ 778a520", or '' when it is not a git checkout.
$script:Version = $null
function Get-FloatVersion {
  if ($null -ne $script:Version) { return $script:Version }
  $script:Version = ''
  if (Test-Path -LiteralPath (Join-Path $Root '.git')) {
    $commit = "$(& git -C $Root rev-parse --short HEAD 2>$null)".Trim()
    $branch = "$(& git -C $Root rev-parse --abbrev-ref HEAD 2>$null)".Trim()
    if ($commit) { $script:Version = if ($branch -and $branch -ne 'HEAD') { "$branch @ $commit" } else { "@ $commit" } }
  }
  return $script:Version
}

# $Left and $Right on one line $Width wide, $Right flush right. $Right is left out when both
# do not fit, and $Left is then cut (losing its colors) if it alone does not.
function Join-Row([string] $Left, [string] $Right, [int] $Width) {
  $gap = $Width - (Get-VisibleLength $Left) - (Get-VisibleLength $Right)
  if ($Right -and $gap -ge 2) { return $Left + (' ' * $gap) + $Right }
  if ((Get-VisibleLength $Left) -le $Width) { return $Left }
  return Paint muted (Limit-Text ($Left -replace "$Esc\[[0-9;]*m", '') $Width)
}

# ------------------------------------------------------------------ update check
# check-updates asks git, the tools' sources and the skills' repositories what is newer, and
# saves the answer in float.cache.json (not committed; in FLOAT_STATE_DIR when set). The menu starts it in the background
# when the saved answer is missing or older than $CheckEvery, and draws again when it lands.

$CachePath = Join-Path $StateDir 'float.cache.json'
$CheckEvery = [TimeSpan]::FromHours(6)
$script:CacheRead = $null
$script:CacheStamp = [datetime]::MinValue

# The saved answer, read again only when the file changed; $null when there is none.
function Get-UpdateCache {
  if (-not (Test-Path -LiteralPath $CachePath)) { $script:CacheRead = $null; return $null }
  $stamp = (Get-Item -LiteralPath $CachePath).LastWriteTimeUtc
  if ($stamp -ne $script:CacheStamp) {
    $script:CacheStamp = $stamp
    $script:CacheRead = try { Read-Json $CachePath } catch { $null }
  }
  return $script:CacheRead
}

# What the saved answer says about one kind: 'floatAi' (commits behind, or $null), 'tools'
# or 'skills' (names; skills only when the answer was for this scope).
function Get-CachedUpdates([string] $Kind) {
  # A file of another shape (edited by hand) counts as no answer.
  $cache = Get-UpdateCache
  if ($cache -isnot [System.Collections.IDictionary] -or -not $cache.Contains($Kind)) { return $null }
  $value = $cache[$Kind]
  if ($Kind -eq 'floatAi') {
    if ($value -isnot [System.Collections.IDictionary] -or -not $value.Contains('behind')) { return $null }
    $behind = $value['behind']
    return $(if ($behind -is [int] -or $behind -is [long]) { [int] $behind } else { $null })
  }
  if ($value -isnot [System.Collections.IList] -or $value -is [string]) { return $null }
  if ($Kind -eq 'skills' -and [string] $cache['scope'] -ne [string] $script:ProjectDir) { return $null }
  return , @($value | Where-Object { $_ -is [string] })
}

# The header's word on float-ai itself: up to date, an update, or '' when nobody checked yet.
function Get-UpdateStatus {
  $behind = Get-CachedUpdates 'floatAi'
  if ($null -eq $behind) { return '' }
  if ($behind -gt 0) { return Paint warn "$([char] 0x2605) $(T 'update available')" }
  return Paint ok "$([char] 0x2713) $(T 'up to date')"
}

# The star a main-menu option gets when the saved answer has something for it, else ''.
function Get-UpdateBadge([string] $Kind) {
  $found = Get-CachedUpdates $Kind
  if ($Kind -eq 'floatAi') {
    if ($null -ne $found -and $found -gt 0) { return Paint warn "$([char] 0x2605) $(T 'new version')" }
    # An upgrade brings a newer Gentle Shell too (Update-GentleShell).
    $tools = Get-CachedUpdates 'tools'
    if ((Test-GentleUpgradable) -and @($tools) -contains 'gentle-pi') { return Paint warn "$([char] 0x2605) $(T 'new Gentle Shell')" }
    return ''
  }
  $count = @($found).Count
  if ($null -eq $found -or $count -eq 0) { return '' }
  return Paint warn "$([char] 0x2605) $(if ($count -eq 1) { T '{0} update' @($count) } else { T '{0} updates' @($count) })"
}

# Forgets the saved check after an update, and lets the menu start a new one.
function Clear-UpdateCache {
  if ($DryRun) { return }
  Remove-Item -LiteralPath $CachePath -Force -ErrorAction SilentlyContinue
  $script:CheckStarted = $false
}

# check-updates: what is newer, saved for the menu. -Offline asks only the skills' repositories:
# what the last check said of the rest stays, with its time, so the menu still asks when it is due.
function Save-UpdateCheck {
  $behind = if ($Offline) { Get-CachedUpdates 'floatAi' } else { $null }
  $checked = if (-not $Offline) { (Get-Date).ToUniversalTime().ToString('o') }
    elseif ((Get-UpdateCache) -is [System.Collections.IDictionary]) { [string] (Get-UpdateCache)['checked'] }
    else { '' }
  # A copy that ships with an app updates with the app: its folder is never fetched.
  if (-not $Offline -and -not $Bundled -and (Test-Path -LiteralPath (Join-Path $Root '.git')) -and (Test-Tool 'git')) {
    & git -C $Root fetch -q 2>$null
    if ($LASTEXITCODE -eq 0) {
      $count = "$(& git -C $Root rev-list --count 'HEAD..@{u}' 2>$null)".Trim()
      if ($LASTEXITCODE -eq 0 -and $count -match '^\d+$') { $behind = [int] $count }
    }
  }
  $tools = if ($Offline) { Get-CachedUpdates 'tools' } else { foreach ($tool in Get-Tools) { if ((Get-ToolState $tool).Status -eq 'update') { $tool.name } } }
  $tools = @($tools | Where-Object { $_ })
  $skills = @(foreach ($entry in $Catalog) {
      if (-not (Test-SkillWanted $entry)) { continue }
      $state = Get-SkillUpdateState $entry -Ask
      if ($state.Status -in @('update', 'replaced')) { $state.Name }
    })
  Write-Json $CachePath ([ordered]@{
      checked = $checked
      scope = [string] $script:ProjectDir
      floatAi = [ordered]@{ behind = $behind }
      tools = [string[]] $tools
      skills = [string[]] $skills
    })
}

# Starts check-updates in the background when the saved answer is missing or old, and returns
# whether the menu should watch for it. Never with scripted keys or FLOAT_NO_UPDATE_CHECK set.
function Start-UpdateCheck {
  if ($script:CheckStarted -or $script:Scripted -or [Console]::IsOutputRedirected -or [Console]::IsInputRedirected -or $env:FLOAT_NO_UPDATE_CHECK) { return $script:WatchCache }
  $cache = Get-UpdateCache
  $checked = [datetime]::MinValue
  if ($null -ne $cache -and [datetime]::TryParse([string] $cache['checked'], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref] $checked) -and
    [string] $cache['scope'] -eq [string] $script:ProjectDir -and (Get-Date).ToUniversalTime() - $checked.ToUniversalTime() -lt $CheckEvery) { return $false }
  try {
    $start = [Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
    $arguments = @('-NoProfile', '-NonInteractive', '-File', (Join-Path $Root 'float.ps1'), 'check-updates')
    if ($script:ProjectDir) { $arguments += @('-Project', $script:ProjectDir) }
    foreach ($argument in $arguments) { $start.ArgumentList.Add($argument) }
    # Its own input and output, so it never reads the keys or draws over the menu.
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    $process.StandardInput.Close()
    # Read and dropped in the background, so a full pipe never stalls the check.
    $process.BeginOutputReadLine()
    $process.BeginErrorReadLine()
    $script:CheckStarted = $true
    return $true
  }
  catch { return $false }
}

# The scope, shown at the right of the header, cut to $Width visible characters (0: whole).
function Get-ScopeBadge([int] $Width = 0) {
  $dot = "$([char] 0x25CF) "
  $name, $text = if ($script:ProjectDir) { 'warn', (T 'project: {0}' @(Split-Path -Leaf $script:ProjectDir)) } else { 'faint', (T 'global (every project)') }
  if ($Width -gt 0) { $text = Limit-Text $text ([Math]::Max(1, $Width - $dot.Length)) }
  return Paint $name ($dot + $text)
}

# The header: the logo on the main menu, else one line with where the screen sits.
# -Compact draws the one-line header on the main menu too, for short windows.
# The scope and the crumbs are cut so the line fits the window.
function Add-Header([switch] $Compact) {
  $width = Get-ScreenWidth
  Add-Line ''
  # The logo's frame: a double border, as wide as the window, with room inside for the logo.
  $inner = $width - 2 - 4
  if ($script:Crumbs.Count -eq 0 -and -not $Compact -and $inner -ge $Logo[0].Length) {
    $edge = [string] [char] 0x2550
    $side = Paint accent ([string] [char] 0x2551)
    $status = Get-UpdateStatus
    $tagText = T 'Your Claude Code setup, on any machine.'
    # The scope (and whether float-ai is up to date) gets what the tagline leaves, at least 12.
    $right = if ($status) { $status } else { '' }
    $room = $inner - $(if ($right) { (Get-VisibleLength $right) + 2 } else { 0 })
    $badge = Get-ScopeBadge ([Math]::Min([Math]::Max(12, $room - $tagText.Length - 2), [Math]::Max(3, $room)))
    $right = if ($right) { "$badge  $right" } else { $badge }
    if ((Get-VisibleLength $right) -gt $inner) { $right = $badge }
    $tag = Paint muted (Limit-Text $tagText ([Math]::Max(1, $inner - (Get-VisibleLength $right) - 2)))
    $rows = @(
      (Paint-Gradient $Logo[0])
      (Join-Row (Paint-Gradient $Logo[1]) (Paint faint (Get-FloatVersion)) $inner)
      (Join-Row $tag $right $inner)
    )
    Add-Line ('  ' + (Paint accent ([string] [char] 0x2554 + $edge * ($inner + 2) + [char] 0x2557)))
    foreach ($row in $rows) { Add-Line ("  $side $row$(' ' * [Math]::Max(0, $inner - (Get-VisibleLength $row))) $side") }
    Add-Line ('  ' + (Paint accent ([string] [char] 0x255A + $edge * ($inner + 2) + [char] 0x255D)))
    return
  } else {
    $room = $width - 2 - 2
    $left = (Paint accent ([string] [char] 0x25C6)) + ' ' + (Paint text 'float-ai' -Bold)
    $sep = "  $([char] 0x203A)  "
    $crumbs = @($script:Crumbs)
    $crumbsLength = 0
    foreach ($crumb in $crumbs) { $crumbsLength += $sep.Length + $crumb.Length }
    # The scope gets what the crumbs leave (at least 12), the crumbs share what the scope leaves.
    $free = $room - (Get-VisibleLength $left)
    $badge = Get-ScopeBadge ([Math]::Max(3, [Math]::Min([Math]::Max(12, $free - $crumbsLength), $free - $crumbs.Count * ($sep.Length + 1))))
    if ($crumbs.Count) {
      $each = [int] [Math]::Floor(($free - (Get-VisibleLength $badge)) / $crumbs.Count) - $sep.Length
      if ($each -ge 1) { foreach ($crumb in $crumbs) { $left += (Paint faint $sep) + (Paint muted (Limit-Text $crumb $each)) } }
    }
    $gap = [Math]::Max(2, $width - 2 - (Get-VisibleLength $left) - (Get-VisibleLength $badge))
    Add-Line ('  ' + $left + (' ' * $gap) + $badge)
  }
  Add-Line ('  ' + (Paint faint ([string] [char] 0x2500 * ($width - 2))))
}

# Setup's steps: done ones checked, the current one highlighted. A bar when they do not fit.
function Add-Progress {
  if (-not $script:Progress) { return }
  $done, $total = $script:Progress
  $width = Get-ScreenWidth
  $names = @($script:StepNames)
  $parts = for ($i = 0; $i -lt $total; $i++) {
    $name = if ($i -lt $names.Count) { $names[$i] } else { "$($i + 1)" }
    if ($i -lt $done - 1) { Paint ok "$([char] 0x2713) $name" }
    elseif ($i -eq $done - 1) { Paint accent "$([char] 0x25CF) $name" -Bold }
    else { Paint faint "$([char] 0x25CB) $name" }
  }
  $line = $parts -join '   '
  Add-Line ''
  if ((Get-VisibleLength $line) -le $width - 2) { Add-Line "  $line"; return }
  $current = if ($done - 1 -lt $names.Count) { $names[$done - 1] } else { '' }
  $step = T 'Step {0} of {1}' @($done, $total)
  $sep = "  $([char] 0x00B7)  "
  # The bar takes what the text leaves, up to 28; in a narrow window only the text, cut to fit.
  $bar = [Math]::Min(28, $width - 2 - 2 - $step.Length - $sep.Length - $current.Length)
  if ($bar -lt 6) {
    $text = Limit-Text "$step$sep$current" ($width - 2)
    Add-Line ('  ' + (Paint muted $text))
    return
  }
  $filled = [int] [Math]::Round($bar * $done / $total)
  Add-Line ('  ' + (Paint accent ([string] [char] 0x2501 * $filled)) + (Paint faint ([string] [char] 0x2501 * ($bar - $filled))) + '  ' +
    (Paint muted $step) + (Paint faint $sep) + (Paint text $current -Bold))
}

# Lines inside a rounded box, $Width wide, its border in palette color $Border. Lines may
# carry color; each is padded by its visible length.
function Format-BoxLines([string[]] $Lines, [int] $Width, [string] $Border = 'faint') {
  $inner = $Width - 4
  $h = [string] [char] 0x2500
  $side = Paint $Border ([string] [char] 0x2502)
  $out = [System.Collections.Generic.List[string]]::new()
  $out.Add((Paint $Border ([string] [char] 0x256D + $h * ($Width - 2) + [char] 0x256E)))
  foreach ($line in $Lines) {
    # A row wider than the box is cut (a colored one loses its colors), so the border stays in place.
    if ((Get-VisibleLength $line) -gt $inner) {
      $line = if ($line -match [regex]::Escape([string] $Esc)) { Paint muted (Limit-Text ($line -replace "$Esc\[[0-9;]*m", '') $inner) } else { Limit-Text $line $inner }
    }
    $out.Add("$side $line$(' ' * [Math]::Max(0, $inner - (Get-VisibleLength $line))) $side")
  }
  $out.Add((Paint $Border ([string] [char] 0x2570 + $h * ($Width - 2) + [char] 0x256F)))
  return , $out.ToArray()
}

# A rounded box around $Text, for the focused option's explanation. Newlines start new lines.
function Add-Box([string] $Text) {
  $width = [Math]::Min((Get-ScreenWidth) - 4, 84)
  foreach ($line in (Format-BoxLines (Format-BoxText $Text ($width - 4)) $width)) { Add-Line "  $line" }
}

# The lines inside Add-Box's box, $Inner wide. Paragraphs with their own color, and those
# that fit, stay as they are (aligned columns keep their spacing); longer ones wrap.
function Format-BoxText([string] $Text, [int] $Inner) {
  $lines = foreach ($paragraph in ($Text -split "`n")) {
    if ($paragraph -match [regex]::Escape([string] $Esc)) { $paragraph }
    elseif ($paragraph.Length -le $Inner) { if ($paragraph.Trim()) { Paint muted $paragraph } }
    else { foreach ($part in (Format-Wrap $paragraph $Inner)) { Paint muted $part } }
  }
  return , [string[]] @($lines)
}

# Pairs of key and meaning (up/down move, enter choose...) as lines that fit the window:
# a line the terminal wrapped would make the frame taller than counted.
function Format-Keys([string[]] $Pairs) {
  $width = (Get-ScreenWidth) - 2
  $sep = Paint faint "  $([char] 0x00B7)  "
  $lines = [System.Collections.Generic.List[string]]::new()
  $line = ''
  for ($i = 0; $i -lt $Pairs.Count; $i += 2) {
    $part = (Paint accent2 (T $Pairs[$i]) -Bold) + ' ' + (Paint muted (T $Pairs[$i + 1]))
    if ($line -and (Get-VisibleLength $line) + (Get-VisibleLength $sep) + (Get-VisibleLength $part) -gt $width) { $lines.Add("  $line"); $line = '' }
    $line = if ($line) { $line + $sep + $part } else { $part }
  }
  if ($line) { $lines.Add("  $line") }
  return , $lines.ToArray()
}

function Add-Keys([string[]] $Pairs) {
  Add-Line ''
  foreach ($line in (Format-Keys $Pairs)) { Add-Line $line }
}

# From this many columns on, a menu shows its options and, beside them, what the focused one is.
$ColumnsFrom = 86

# $Left and $Right side by side, a line between them, as $Height lines of the frame.
function Add-Columns([string[]] $Left, [string[]] $Right, [int] $LeftWidth, [int] $Height) {
  $rule = Paint faint ([string] [char] 0x2502)
  for ($i = 0; $i -lt $Height; $i++) {
    $a = if ($i -lt $Left.Count) { Limit-Painted $Left[$i] $LeftWidth } else { '' }
    $b = if ($i -lt $Right.Count) { " $($Right[$i])" } else { '' }
    Add-Line ("  $a$(' ' * [Math]::Max(0, $LeftWidth - (Get-VisibleLength $a))) $rule$b")
  }
}

# The right column for $Option, as lines $Width wide: its name, its hint whole, and its detail
# (or the lines it brings, on a results page). Kept, since every key draws the screen again.
$script:Panels = @{}
# The furthest the right column drawn last can scroll.
$script:PanelLast = 0
function Get-PanelLines($Option, [int] $Width) {
  $own = $Option.PSObject.Properties['Lines']
  $key = "$Width`n$($Option.Label)`n$($Option.Hint)`n$($Option.Detail)`n$(if ($own) { $own.Value.GetHashCode() })"
  if ($script:Panels.ContainsKey($key)) { return , $script:Panels[$key] }
  $lines = [System.Collections.Generic.List[string]]::new()
  foreach ($part in (Format-Painted (Paint accent2 $Option.Label.ToUpperInvariant() -Bold) $Width)) { $lines.Add($part) }
  if ($Option.Hint) { $lines.Add(''); foreach ($part in (Format-Painted (Paint text $Option.Hint) $Width)) { $lines.Add($part) } }
  if ($Option.Detail) {
    $lines.Add('')
    foreach ($paragraph in ($Option.Detail -split "`n")) {
      if ($paragraph -notmatch [regex]::Escape([string] $Esc)) { $paragraph = Paint muted $paragraph }
      foreach ($part in (Format-Painted $paragraph $Width)) { $lines.Add($part) }
    }
  }
  if ($own) { $lines.Add(''); foreach ($line in $own.Value) { foreach ($part in (Format-Painted $line $Width 2)) { $lines.Add($part) } } }
  $script:Panels[$key] = $lines.ToArray()
  return , $script:Panels[$key]
}

# Draws the menu in two columns; $false, with nothing drawn, when the window is too small for
# them. $Scroll is how many lines of the right column are above it. Its height is that of the
# longest option, so moving through the list never moves the keys.
function Show-MenuColumns([string] $Heading, [string[]] $IntroLines, [object[]] $Options, [int] $Index, $Checked, [string[]] $Keys, [int] $Scroll) {
  $width = Get-ScreenWidth
  if ($width -lt $ColumnsFrom) { return $false }
  # The left column's lines, and the option each one belongs to (-1: a heading or a blank line).
  $rows = [System.Collections.Generic.List[string]]::new()
  $owners = [System.Collections.Generic.List[int]]::new()
  $mark = if ($null -ne $Checked) { 2 } else { 0 }
  # The badges line up, after the longest name that has one.
  $aligned = [int] ($Options | Where-Object Badge | ForEach-Object { $_.Label.Length } | Measure-Object -Maximum).Maximum
  $need = 0
  foreach ($option in $Options) { $need = [Math]::Max($need, 4 + $mark + $(if ($option.Badge) { $aligned + 2 + (Get-VisibleLength $option.Badge) } else { $option.Label.Length })) }
  $leftWidth = [Math]::Min([Math]::Max(30, $need), [int] [Math]::Floor($width * 0.52))
  $group = $null
  for ($i = 0; $i -lt $Options.Count; $i++) {
    $option = $Options[$i]
    $focused = $i -eq $Index
    if ($option.Group -and $option.Group -ne $group) {
      if ($null -ne $group) { $rows.Add(''); $owners.Add(-1) }
      $rows.Add((Paint accent2 (Limit-Text $option.Group.ToUpperInvariant() $leftWidth))); $owners.Add(-1)
      $group = $option.Group
    }
    $bar = if ($focused) { Paint accent ([string] [char] 0x258C) } else { ' ' }
    $box = if ($null -eq $Checked) { '' } elseif ($Checked.Contains($option.Value)) { (Paint ok ([string] [char] 0x25C9)) + ' ' } else { (Paint faint ([string] [char] 0x25CB)) + ' ' }
    $badge = if ($option.Badge) { "$(' ' * ($aligned - $option.Label.Length))  $($option.Badge)" } else { '' }
    $room = $leftWidth - 4 - $mark - (Get-VisibleLength $badge)
    if ($room -lt [Math]::Min(12, $option.Label.Length)) { $badge = ''; $room = $leftWidth - 4 - $mark }
    $text = Limit-Text $option.Label $room
    $rows.Add("$bar $box$(if ($focused) { Paint text " $text " -Bold -Back selection } else { Paint text " $text " })$badge")
    $owners.Add($i)
  }
  $panelWidth = $width - 2 - $leftWidth - 3
  $tallest = [Math]::Max($rows.Count, 10)
  foreach ($option in $Options) { $tallest = [Math]::Max($tallest, (Get-PanelLines $option $panelWidth).Count) }
  $panel = Get-PanelLines $Options[$Index] $panelWidth
  $keyLines = Format-Keys $Keys
  $start = $script:Frame.Length
  # The logo gives its place to the options when the window cannot hold both.
  foreach ($compact in @(if ($script:Crumbs.Count -eq 0) { $false, $true } else { $false })) {
    $script:Frame.Length = $start
    Add-Header -Compact:$compact
    Add-Progress
    Add-Line ''
    Add-Line "  $Heading"
    foreach ($line in $IntroLines) { Add-Line $line }
    Add-Line ''
    # Less the lines drawn, the rule and the keys under the columns, and the line kept free.
    $height = (Get-ScreenHeight) - 1 - ([regex]::Matches($script:Frame.ToString($start, $script:Frame.Length - $start), "`n")).Count - 1 - $keyLines.Count
    if ($height -ge $rows.Count) { break }
  }
  if ($height -lt [Math]::Min($rows.Count, 8)) { $script:Frame.Length = $start; return $false }
  $height = [Math]::Min($height, $tallest)
  if ($rows.Count -gt $height) {
    # As many lines as fit around the focused option, with an arrow line where some are left out.
    $at = $owners.IndexOf($Index)
    $from = [Math]::Max(0, [Math]::Min($at - [int] [Math]::Floor($height / 2), $rows.Count - $height))
    $to = $from + $height
    $view = @($rows.GetRange($from, $height))
    if ($from -gt 0) { $view[0] = '  ' + (Paint faint ("$([char] 0x2191) " + (T '{0} more' @(@($owners.GetRange(0, $from + 1) | Where-Object { $_ -ge 0 }).Count)))) }
    if ($to -lt $rows.Count) { $view[-1] = '  ' + (Paint faint ("$([char] 0x2193) " + (T '{0} more' @(@($owners.GetRange($to - 1, $rows.Count - $to + 1) | Where-Object { $_ -ge 0 }).Count)))) }
  } else { $view = $rows.ToArray() }
  $script:PanelLast = [Math]::Max(0, $panel.Count - $height)
  # A panel longer than the column scrolls, its last line saying how much is left.
  if ($panel.Count -gt $height) {
    $first = [Math]::Min($Scroll, $panel.Count - $height)
    $left = $panel.Count - $first - $height
    $panel = @($panel[$first..($first + $height - 1)])
    if ($left -gt 0) { $panel[-1] = Paint faint "$([char] 0x2193) $(T '{0} more' @($left + 1))  $([char] 0x00B7)  $(T 'PgDn')" }
    elseif ($first -gt 0) { $panel[0] = Paint faint "$([char] 0x2191) $(T '{0} more' @($first + 1))  $([char] 0x00B7)  $(T 'PgUp')" }
  }
  Add-Columns $view $panel $leftWidth $height
  Add-Line ('  ' + (Paint faint ([string] [char] 0x2500 * ($width - 2))))
  foreach ($line in $keyLines) { Add-Line $line }
  Show-Frame
  return $true
}

function Show-Menu([string] $Title, [string[]] $Intro, [object[]] $Options, [int] $Index, $Checked, [string[]] $Keys, [string] $Extra = '', [int] $Scroll = 0) {
  $script:PanelLast = 0
  $width = Get-ScreenWidth
  # The frame holds at most one line less than the window, so redrawing it never scrolls.
  $limit = (Get-ScreenHeight) - 1
  $introLines = [System.Collections.Generic.List[string]]::new()
  foreach ($line in $Intro) {
    # Lines that carry their own color are drawn as they are; one wider than the window is
    # cut (losing its colors), since a line the terminal wrapped would be counted as one.
    if ($line -match [regex]::Escape([string] $Esc)) {
      if ((Get-VisibleLength $line) -gt $width - 2) { $line = Paint muted (Limit-Text ($line -replace "$Esc\[[0-9;]*m", '') ($width - 2)) }
      $introLines.Add("  $line")
      continue
    }
    # Short lines keep their spacing, so aligned summaries stay aligned.
    $parts = if ($line.Length -le $width - 4) { @($line) } else { Format-Wrap $line ($width - 4) }
    foreach ($part in $parts) { $introLines.Add('  ' + (Paint muted $part)) }
  }
  $detail = $Options[$Index].Detail
  # Below the options: the focused option's box (a blank line, borders and text), then the keys (a blank line and their lines).
  $boxLines = if ($detail) { 3 + (Format-BoxText $detail ([Math]::Min($width - 4, 84) - 4)).Count } else { 0 }
  $keyLines = 1 + (Format-Keys $Keys).Count
  # The lines options $from to $to - 1 take, as they are drawn below: each option and its
  # hint, a heading where a group starts (with a blank line before all but the first), and
  # an arrow line for the options left out above and below.
  $spanOf = {
    param($from, $to, $allHints)
    $lines = [int] ($from -gt 0) + [int] ($to -lt $Options.Count)
    $group = $null
    for ($i = $from; $i -lt $to; $i++) {
      $option = $Options[$i]
      if ($option.Group -and $option.Group -ne $group) { $lines += 1 + [int] ($null -ne $group); $group = $option.Group }
      $lines += 1 + [int] [bool] ($option.Hint -and ($allHints -or $i -eq $Index))
    }
    $lines
  }
  # The options shown in $room lines: all when they fit, else as many as fit around the focused one.
  $windowOf = {
    param($room, $allHints)
    if ((& $spanOf 0 $Options.Count $allHints) -le $room) { return 0, $Options.Count }
    $from = $Index
    $to = $Index + 1
    $grew = $true
    while ($grew) {
      $grew = $false
      if ($to -lt $Options.Count -and (& $spanOf $from ($to + 1) $allHints) -le $room) { $to++; $grew = $true }
      if ($from -gt 0 -and (& $spanOf ($from - 1) $to $allHints) -le $room) { $from--; $grew = $true }
    }
    return $from, $to
  }
  # Extra (such as how many are marked) sits at the right of the title, which is cut to leave it room.
  $extraLength = if ($Extra) { (Get-VisibleLength $Extra) + 2 } else { 0 }
  $heading = Paint accent (Limit-Text $Title ([Math]::Max(1, $width - 2 - $extraLength))) -Bold
  if ($Extra) { $heading += (' ' * [Math]::Max(2, $width - 2 - (Get-VisibleLength $heading) - (Get-VisibleLength $Extra))) + $Extra }
  if (Show-MenuColumns $heading $introLines.ToArray() $Options $Index $Checked $Keys $Scroll) { return }
  # Ways to draw the screen, richest first: every hint; the focused option's hint only; on the
  # main menu, the one-line header instead of the logo; last, a cut intro. The first way that
  # shows every option wins, else the one that shows the most (ties go to the richer). The
  # intro is cut only when no other way shows $least options.
  $plans = @(
    @{ AllHints = $true; Compact = $false; CutIntro = $false }
    @{ AllHints = $false; Compact = $false; CutIntro = $false }
  )
  if ($script:Crumbs.Count -eq 0) { $plans += @{ AllHints = $false; Compact = $true; CutIntro = $false } }
  $plans += @{ AllHints = $false; Compact = ($script:Crumbs.Count -eq 0); CutIntro = $true }
  $least = [Math]::Min($Options.Count, 6)
  $start = $script:Frame.Length
  # When not even the focused option fits with its box, the screen is drawn without the box.
  foreach ($withBox in @($true, $false)) {
    $below = $keyLines + $(if ($withBox) { $boxLines } else { 0 })
    $chosen = $null
    foreach ($plan in $plans) {
      if ($plan.CutIntro -and $null -ne $chosen -and $chosen.Shown -ge $least) { break }
      $script:Frame.Length = $start
      Add-Header -Compact:$plan.Compact
      Add-Progress
      Add-Line ''
      Add-Line ('  ' + $heading)
      # The lines above the options and below them, the blank line after the intro included.
      $used = ([regex]::Matches($script:Frame.ToString(), "`n")).Count + 1 + $below
      # A cut intro keeps as many lines as still let $least options show, then a "...".
      # Keeping one line less than the whole intro saves nothing: the "..." takes its place.
      $keep = if ($plan.CutIntro) { $introLines.Count - 2 } else { $introLines.Count }
      if ($keep -lt 0) { continue }
      while ($true) {
        $intro = @($introLines | Select-Object -First $keep)
        if ($keep -lt $introLines.Count) { $intro += '  ' + (Paint faint ([string] [char] 0x2026)) }
        $top, $end = & $windowOf ($limit - $used - $intro.Count) $plan.AllHints
        if (-not $plan.CutIntro -or $keep -eq 0 -or $end - $top -ge $least) { break }
        $keep--
      }
      foreach ($line in $intro) { Add-Line $line }
      Add-Line ''
      $shown = $end - $top
      if ($null -eq $chosen -or $shown -gt $chosen.Shown) {
        $chosen = @{ Text = $script:Frame.ToString($start, $script:Frame.Length - $start); Top = $top; End = $end; Shown = $shown; AllHints = $plan.AllHints; Room = $limit - $used - $intro.Count }
      }
      if ($shown -eq $Options.Count) { break }
    }
    if (-not $detail -or (& $spanOf $chosen.Top $chosen.End $chosen.AllHints) -le $chosen.Room) { break }
  }
  if (-not $withBox) { $detail = $null }
  $script:Frame.Length = $start
  [void] $script:Frame.Append($chosen.Text)
  $top, $end, $allHints = $chosen.Top, $chosen.End, $chosen.AllHints

  if ($top -gt 0) { Add-Line ('    ' + (Paint faint ("$([char] 0x2191) " + (T '{0} more' @($top))))) }
  $group = $null
  for ($i = $top; $i -lt $end; $i++) {
    $option = $Options[$i]
    $focused = $i -eq $Index
    if ($option.Group -and $option.Group -ne $group) {
      if ($null -ne $group) { Add-Line '' }
      $name = Limit-Text $option.Group.ToUpperInvariant() ($width - 4)
      Add-Line ('  ' + (Paint accent2 $name) + ' ' + (Paint faint ([string] [char] 0x2500 * [Math]::Max(1, [Math]::Min(40, $width - 3) - $name.Length))))
      $group = $option.Group
    }
    $bar = if ($focused) { Paint accent ([string] [char] 0x258C) } else { ' ' }
    $box = ''
    if ($null -ne $Checked) {
      $box = if ($Checked.Contains($option.Value)) { (Paint ok ([string] [char] 0x25C9)) + ' ' } else { (Paint faint ([string] [char] 0x25CB)) + ' ' }
    }
    # The label is cut to what the bar, the mark, its padding and the badge leave; the badge
    # is left out when the label alone barely fits.
    $badge = if ($option.Badge -and (Get-VisibleLength $option.Badge) + 2 -le $width - 4 - (Get-VisibleLength $box) - 2 - [Math]::Min(12, $option.Label.Length)) { $option.Badge } else { '' }
    $text = Limit-Text $option.Label ($width - 4 - (Get-VisibleLength $box) - 2 - $(if ($badge) { (Get-VisibleLength $badge) + 2 } else { 0 }))
    $label = if ($focused) { Paint text " $text " -Bold -Back selection } else { Paint text " $text " }
    Add-Line ("  $bar $box$label$(if ($badge) { "  $badge" })")
    if ($option.Hint -and ($allHints -or $focused)) {
      $indent = if ($null -ne $Checked) { '      ' } else { '    ' }
      $hint = Limit-Text $option.Hint ($width - $indent.Length - 4)
      Add-Line ("  $bar$indent" + $(if ($focused) { Paint muted $hint } else { Paint faint $hint }))
    }
  }
  if ($end -lt $Options.Count) { Add-Line ('    ' + (Paint faint ("$([char] 0x2193) " + (T '{0} more' @($Options.Count - $end))))) }
  if ($detail) { Add-Line ''; Add-Box $detail }
  Add-Keys $Keys
  Show-Frame
}

# True when the last menu was left with esc: there is no result on the screen to wait on.
$script:WentBack = $false

# One choice. Returns the chosen option's Value, or $null on esc. $Rebuild, when given, makes
# the options again when the background update check lands (Read-MenuKey says 'Refresh').
function Select-One([string] $Title, [object[]] $Options, [string] $Current, [string[]] $Intro = @(), [scriptblock] $Rebuild = $null) {
  $index = [Math]::Max(0, [array]::IndexOf([string[]] @($Options | ForEach-Object Value), $Current))
  $scroll = 0
  while ($true) {
    Show-Menu $Title $Intro $Options $index $null @("$([char]0x2191)$([char]0x2193)", 'move', 'enter', 'choose', 'esc', 'back') '' $scroll
    switch (Read-MenuKey) {
      'Up' { $index = ($index - 1 + $Options.Count) % $Options.Count; $scroll = 0 }
      'Down' { $index = ($index + 1) % $Options.Count; $scroll = 0 }
      'PageDown' { $scroll = [Math]::Min($scroll + 8, $script:PanelLast) }
      'PageUp' { $scroll = [Math]::Max($scroll - 8, 0) }
      'Enter' { $script:WentBack = $false; return $Options[$index].Value }
      'Escape' { $script:WentBack = $true; return $null }
      'Refresh' {
        if ($Rebuild) {
          $value = $Options[$index].Value
          # Each option on its own: Get-MainOptions returns its list as one object.
          $Options = @(& $Rebuild | ForEach-Object { $_ })
          $index = [Math]::Max(0, [array]::IndexOf([string[]] @($Options | ForEach-Object Value), $value))
        }
      }
    }
  }
}

# Several choices. Returns the Values marked (possibly none), or $null on esc.
function Select-Many([string] $Title, [object[]] $Options, [string[]] $Checked, [string[]] $Intro = @()) {
  $marked = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Checked))
  $index = 0
  $scroll = 0
  while ($true) {
    $count = Paint ok (T '{0} of {1} marked' @($marked.Count, $Options.Count))
    Show-Menu $Title $Intro $Options $index $marked @("$([char]0x2191)$([char]0x2193)", 'move', 'space', 'mark', 'a', 'all', 'n', 'none', 'enter', 'continue', 'esc', 'back') $count $scroll
    switch (Read-MenuKey) {
      'Up' { $index = ($index - 1 + $Options.Count) % $Options.Count; $scroll = 0 }
      'Down' { $index = ($index + 1) % $Options.Count; $scroll = 0 }
      'PageDown' { $scroll = [Math]::Min($scroll + 8, $script:PanelLast) }
      'PageUp' { $scroll = [Math]::Max($scroll - 8, 0) }
      'Space' { $value = $Options[$index].Value; if (-not $marked.Remove($value)) { [void] $marked.Add($value) } }
      'A' { foreach ($option in $Options) { [void] $marked.Add($option.Value) } }
      'N' { $marked.Clear() }
      'Enter' { $script:WentBack = $false; return , [string[]] @($Options | Where-Object { $marked.Contains($_.Value) } | ForEach-Object Value) }
      'Escape' { $script:WentBack = $true; return $null }
    }
  }
}

# The header of a page that prints results (check, list, install...), before they print.
function Show-Page([string] $Crumb) {
  $was = $script:Crumbs
  $script:Crumbs = @($Crumb)
  Clear-Screen
  Add-Header
  Show-Frame
  Show-Cursor
  $script:Crumbs = $was
}

# Runs $Run, a page that prints a listing (check, list...), and shows what it printed as a
# screen to move through: its sections, and beside them the lines of the focused one, starting
# at the first with something to look at. Returns $true once the person is done with it. Where
# the window is narrow, or there is no terminal, it prints as it always did and returns $false.
function Invoke-Page([string] $Title, [scriptblock] $Run) {
  if (-not (Test-LiveWanted) -or (Get-ScreenWidth) -lt $ColumnsFrom) { Show-Page $Title; $null = & $Run; return $false }
  $was = $script:Crumbs
  $script:Crumbs = @($Title)
  $sections = [System.Collections.Generic.List[object]]::new()
  $lines = [System.Collections.Generic.List[string]]::new()
  $page = @{ Spin = 0; At = [datetime]::MinValue }
  try {
    Clear-Screen
    $script:Collecting = $true
    & $Run 6>&1 | ForEach-Object {
      if ($_ -isnot [System.Management.Automation.InformationRecord]) { return }
      $line = [string] $_.MessageData
      $name = [regex]::Match(($line -replace "$Esc\[[0-9;]*m", ''), "^\s*$([char] 0x25C6) (.+)$").Groups[1].Value
      if ($name) {
        $lines = [System.Collections.Generic.List[string]]::new()
        $sections.Add([pscustomobject]@{ Name = $name; Lines = $lines })
      } else { $lines.Add($line) }
      if (((Get-Date) - $page.At).TotalMilliseconds -lt 100) { return }
      $page.At = Get-Date
      $page.Spin++
      Add-Header
      Add-Line ''
      Add-Line ('  ' + (Paint warn ([string] $Spinner[$page.Spin % $Spinner.Count])) + ' ' + (Paint muted $(if ($sections.Count) { $sections[-1].Name } else { $Title })))
      Show-Frame
    }
  }
  finally { $script:Collecting = $false; $script:Crumbs = $was }
  if ($sections.Count -eq 0) { $sections.Add([pscustomobject]@{ Name = $Title; Lines = $lines }) }
  # The listing's last word (how many differences, in sync) comes after a blank line: it heads the screen.
  $last = $sections[-1].Lines
  $summary = @()
  $blank = $last.LastIndexOf('')
  if ($blank -ge 0 -and $blank -lt $last.Count - 1) { $summary = @($last.GetRange($blank + 1, $last.Count - $blank - 1) | ForEach-Object { $_ -replace '^ +', '' }); $last.RemoveRange($blank, $last.Count - $blank) }
  # A section that said nothing is left out, unless none said anything.
  $sections = @($sections | Where-Object { @($_.Lines | Where-Object { $_ }).Count -gt 0 })
  if ($sections.Count -eq 0) { $sections = @([pscustomobject]@{ Name = $Title; Lines = @() }) }
  $intro = @(foreach ($line in $summary) { Format-Painted $line ((Get-ScreenWidth) - 4) })
  $options = @(for ($n = 0; $n -lt $sections.Count; $n++) {
      # The listing's own indent is dropped: the column already sets the lines apart.
      $own = [string[]] @($sections[$n].Lines | Where-Object { $_ -ne '' } | ForEach-Object { $_ -replace '^ {2,4}', '' })
      $marks = @($own | ForEach-Object { ($_ -replace "$Esc\[[0-9;]*m", '').TrimStart() } | Where-Object { $_ } | ForEach-Object { $_.Substring(0, 1) })
      $warned = @($marks | Where-Object { $_ -in $WarnMark, '~' }).Count
      $newer = @($marks | Where-Object { $_ -eq [string] [char] 0x2605 }).Count
      $badge = @(if ($warned) { Paint warn "$WarnMark $warned" }; if ($newer) { Paint warn "$([char] 0x2605) $newer" }; if (-not $warned -and -not $newer -and $marks -contains $OkMark) { Paint ok $OkMark }) -join ' '
      $option = New-Option "$n" $sections[$n].Name '' '' '' $badge
      $option | Add-Member -NotePropertyName Lines -NotePropertyValue $own
      $option | Add-Member -NotePropertyName Warned -NotePropertyValue $warned
      $option
    })
  $index = 0
  while ($index -lt $options.Count -and -not $options[$index].Warned) { $index++ }
  if ($index -eq $options.Count) { $index = 0 }
  Show-Reader $Title $options $index $intro
  return $true
}

# A list to read, with nothing to choose: enter and esc both go back.
function Show-Reader([string] $Title, [object[]] $Options, [int] $Index = 0, [string[]] $Intro = @()) {
  $was = $script:Crumbs
  $script:Crumbs = @($Title)
  $scroll = 0
  try {
    while ($true) {
      Show-Menu $Title $Intro $Options $Index $null @("$([char]0x2191)$([char]0x2193)", 'move', 'PgUp PgDn', 'read on', 'enter', 'back to the menu') '' $scroll
      switch (Read-MenuKey) {
        'Up' { $Index = ($Index - 1 + $Options.Count) % $Options.Count; $scroll = 0 }
        'Down' { $Index = ($Index + 1) % $Options.Count; $scroll = 0 }
        'PageDown' { $scroll = [Math]::Min($scroll + 8, $script:PanelLast) }
        'PageUp' { $scroll = [Math]::Max($scroll - 8, 0) }
        'Enter' { return }
        'Escape' { return }
      }
    }
  }
  finally { $script:Crumbs = $was; $script:WentBack = $true }
}

# Runs $Run, which updates or removes $Items and returns how many failed, on the live screen
# when there is a terminal, and closes with $Done or, when some failed, with $Failed (its
# text with the count in place of {0}).
function Invoke-Task([string] $Title, [string[]] $Items, [scriptblock] $Run, [string] $Done, [string] $Failed) {
  if ($DryRun) { $Done = 'Preview done: nothing was changed.' }
  Show-Page $Title
  if (Test-LiveWanted) { Start-Live $Title $Items -Task }
  try {
    $count = & $Run
    if ($script:Live) { if ($count -gt 0) { Stop-Live (T $Failed @($count)) -Failed } else { Stop-Live (T $Done) } }
    elseif ($count -gt 0) { Warn (T $Failed @($count)) } else { Say (T $Done) }
  }
  finally { Exit-Live }
}

function Wait-Menu {
  Show-Cursor
  Write-Host ''
  Write-Host ('  ' + (Paint faint ([string] [char] 0x2500 * ((Get-ScreenWidth) - 2))))
  Write-Host ('  ' + (Paint accent2 'enter' -Bold) + ' ' + (Paint muted (T 'back to the menu')))
  while ((Read-MenuKey) -notin @('Enter', 'Escape')) { }
}

function Get-SkillDescription([string] $Name) {
  if ($script:SkillText.Contains($Name)) { return [string] $script:SkillText[$Name] }
  $path = Join-Path $RepoClaude "skills/$Name/SKILL.md"
  # A skill float-ai takes from Gentle Shell is described by Gentle Shell's copy.
  if (-not (Test-Path -LiteralPath $path) -and $GentleSkills -contains $Name -and (Test-GentlePackage)) { $path = Join-Path (Get-GentlePackage) "skills/$Name/SKILL.md" }
  # One only Gentle AI's installer brings, by its copy once a run wrote it (the menu runs no installer for it).
  if (-not (Test-Path -LiteralPath $path) -and $null -ne $script:GentleAiRun -and $script:GentleAiRun.Dir) { $path = Join-Path $script:GentleAiRun.Dir "skills/$Name/SKILL.md" }
  if (-not (Test-Path -LiteralPath $path)) { return '' }
  $text = Read-Text $path
  $line = [regex]::Match($text, '(?m)^description:\s*"?(.*?)"?\s*$').Groups[1].Value
  $line = $line -replace '^Trigger:[^.]*\.\s*', ''
  if ($line.Length -gt 70) { $line = $line.Substring(0, 69) + '...' }
  return $line
}

# What each subagent does, from manifest/models.json: label, summary and detail.
function Get-Role([string] $Name) {
  $roles = (Get-ModelsManifest)['roles']
  if ($roles -and $roles.Contains($Name)) {
    $role = $roles[$Name]
    return @{ label = (T $role.label); summary = (T $role.summary); detail = (T $role.detail) }
  }
  return @{ label = $Name; summary = ''; detail = '' }
}

function Get-PresetDetail([string] $Name, $Choices) {
  $agents = (Get-ModelsManifest)['presets'][$Name]['agents']
  $lines = foreach ($agent in (Select-AgentsOf @($agents.Keys) $Choices.skills)) { Format-ModelRow (Get-Role $agent).label $agents[$agent] }
  return $lines -join "`n"
}

# One subagent's model as a colored row: label, model and effort.
function Format-ModelRow([string] $Label, $Model) {
  $effort = if ($Model.effort) { Paint faint "$([char] 0x00B7) $($Model.effort)" } else { '' }
  return (Paint muted $Label.PadRight(26)) + (Paint text $Model.model -Bold) + ' ' + $effort
}

function Get-AgentIntro($Choices) {
  $lines = @(T 'Subagents are helpers Claude starts for one job and then closes:')
  foreach ($name in (Select-AgentsOf @((Get-DefaultModels).Keys) $Choices.skills)) {
    $role = Get-Role $name
    $lines += (Paint accent2 "  $([char] 0x2022) ") + (Paint text $role.label) + (Paint muted ": $($role.summary).")
  }
  return , $lines
}

# The choices to start setup from: float.local.json, else everything in the repository.
function Get-CurrentChoices {
  $settings = Expand-Tokens (Get-RepoSettings)
  $plugins = @($settings['enabledPlugins'].Keys | Where-Object { $settings['enabledPlugins'][$_] })
  return [ordered]@{
    persona = Get-Persona
    verbosity = Get-Verbosity
    components = [string[]] @(@(Get-ComponentNames | Where-Object { Test-Chosen 'components' $_ ($_ -ne 'copilot') }) + @(@((Get-RepoMcp).Keys) | Where-Object { Test-Chosen 'mcp' $_ } | ForEach-Object { "mcp:$_" }))
    permissions = Get-PermissionMode
    allPlugins = [string[]] $plugins
    plugins = [string[]] @($plugins | Where-Object { Test-Chosen 'plugins' $_ })
    allSkills = [string[]] (@(Get-RepoSkillNames) + @($Catalog | ForEach-Object name))
    skills = [string[]] (@(Get-RepoSkillNames | Where-Object { Test-Chosen 'skills' $_ }) + @($Catalog | Where-Object { Test-SkillWanted $_ } | ForEach-Object name))
    modelPreset = Get-ModelPreset
    models = Copy-Dict (Get-WantedModels)
  }
}

# Saves $Choices. $Chosen names the ones the person just made among those Claude Code can change
# too (persona, permissions): the next install applies them over what it finds there.
function Save-Choices($Choices, [string[]] $Chosen = @('persona', 'permissions')) {
  $mcp = [ordered]@{}
  foreach ($name in @((Get-RepoMcp).Keys)) { $mcp[$name] = $Choices.components -contains "mcp:$name" }
  $plugins = [ordered]@{}
  foreach ($id in $Choices.allPlugins) { $plugins[$id] = $Choices.plugins -contains $id }
  $skills = [ordered]@{}
  foreach ($name in $Choices.allSkills) { $skills[$name] = $Choices.skills -contains $name }
  $local = [ordered]@{
    persona = $Choices.persona
    verbosity = $Choices.verbosity
    permissions = $Choices.permissions
    components = [ordered]@{ workflow = $Choices.components -contains 'workflow'; themes = $Choices.components -contains 'themes'; copilot = $Choices.components -contains 'copilot' }
    mcp = $mcp
    plugins = $plugins
    skills = $skills
    modelPreset = $Choices.modelPreset
  }
  if ($Choices.modelPreset -eq 'custom') { $local['models'] = $Choices.models }
  # Skills updated on this machine stay at the commit chosen.
  if ($script:Local.Contains('skillRefs')) { $local['skillRefs'] = $script:Local['skillRefs'] }
  # What install recorded as its own, so it can still tell what the repository dropped.
  if ($script:Local.Contains('installed')) { $local['installed'] = $script:Local['installed'] }
  if ($Chosen.Count -gt 0) {
    $installed = if ($local['installed'] -is [System.Collections.IDictionary]) { Copy-Dict $local['installed'] } else { [ordered]@{} }
    $installed['chosen'] = [string[]] @(@(Get-InstalledRecord 'chosen') + $Chosen | Sort-Object -Unique -CaseSensitive)
    $local['installed'] = $installed
  }
  # The menu language lives in this file too, in global scope: keep it.
  if ($script:Local.Contains('language')) { $local.Insert(0, 'language', $script:Local['language']) }
  Write-Json $LocalPath $local
  $script:Local = Read-Local $LocalPath
}
