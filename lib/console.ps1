# ------------------------------------------------------------------ look
# True-color text when the console shows it. NO_COLOR turns color off; FLOAT_COLOR=1
# forces it on (for previews of redirected output).

$Esc = [char] 27
$script:Color = ($env:FLOAT_COLOR -eq '1') -or (-not [Console]::IsOutputRedirected -and -not $env:NO_COLOR)
# Marks every font draws one column wide: the warning sign and the heavy check come out as
# wide emoji in some terminals, over the letter after them.
$WarnMark = [string] [char] 0x25B2
$OkMark = [string] [char] 0x2713
$Palette = @{
  accent = @(192, 132, 252)   # violet
  accent2 = @(56, 214, 238)   # cyan
  text = @(232, 232, 240)
  muted = @(150, 150, 172)
  faint = @(92, 92, 112)
  ok = @(94, 226, 140)
  warn = @(250, 204, 21)
  bad = @(248, 113, 113)
  selection = @(48, 38, 72)
}

function Paint([string] $Name, [string] $Text, [switch] $Bold, [string] $Back) {
  if (-not $script:Color -or -not $Text) { return $Text }
  $rgb = $Palette[$Name]
  $code = "$Esc[38;2;$($rgb[0]);$($rgb[1]);$($rgb[2])m"
  if ($Bold) { $code += "$Esc[1m" }
  if ($Back) { $bg = $Palette[$Back]; $code += "$Esc[48;2;$($bg[0]);$($bg[1]);$($bg[2])m" }
  return "$code$Text$Esc[0m"
}

# $Text with each character's color moving from accent to accent2.
function Paint-Gradient([string] $Text) {
  if (-not $script:Color) { return $Text }
  $from = $Palette.accent; $to = $Palette.accent2
  $last = [Math]::Max(1, $Text.Length - 1)
  $out = [System.Text.StringBuilder]::new()
  for ($i = 0; $i -lt $Text.Length; $i++) {
    $t = $i / $last
    $r = [int] ($from[0] + ($to[0] - $from[0]) * $t)
    $g = [int] ($from[1] + ($to[1] - $from[1]) * $t)
    $b = [int] ($from[2] + ($to[2] - $from[2]) * $t)
    [void] $out.Append("$Esc[38;2;$r;$g;${b}m$($Text[$i])")
  }
  return "$($out.ToString())$Esc[0m"
}

function Get-VisibleLength([string] $Text) { return ($Text -replace "$Esc\[[0-9;]*m", '').Length }

# The window's size: FLOAT_COLUMNS and FLOAT_LINES (for tests) win, then the real size.
# 100 columns and 40 rows only when the size is unknown.
function Get-ScreenWidth {
  $width = 0
  if (-not [int]::TryParse([string] $env:FLOAT_COLUMNS, [ref] $width)) { try { $width = [Console]::WindowWidth } catch { $width = 0 } }
  if ($width -le 0) { $width = 100 }
  return [Math]::Min([Math]::Max($width, 20) - 2, 108)
}

function Get-ScreenHeight {
  $height = 0
  if (-not [int]::TryParse([string] $env:FLOAT_LINES, [ref] $height)) { try { $height = [Console]::WindowHeight } catch { $height = 0 } }
  if ($height -le 0) { $height = 40 }
  return [Math]::Max($height, 10)
}

# $Text cut to $Width visible characters, ending in an ellipsis when cut.
function Limit-Text([string] $Text, [int] $Width) {
  if ($Text.Length -le $Width) { return $Text }
  return $Text.Substring(0, [Math]::Max(0, $Width - 1)) + [char] 0x2026
}

# $Text, colors and all, as lines at most $Width wide. It breaks at spaces (a longer word is
# cut), and the lines after the first start with $Hang spaces.
function Format-Painted([string] $Text, [int] $Width, [int] $Hang = 0) {
  $plain = $Text -replace "$Esc\[[0-9;]*m", ''
  if ($plain.Length -le $Width) { return , [string[]] @($Text) }
  $Hang = [Math]::Min($Hang, [Math]::Max(0, $Width - 10))
  # The runs of one color: where each starts in $plain, its color code and its text.
  $runs = [System.Collections.Generic.List[object]]::new()
  $code = ''; $at = 0
  foreach ($piece in [regex]::Split($Text, "($Esc\[[0-9;]*m)")) {
    if (-not $piece) { continue }
    if ($piece[0] -eq $Esc) { $code = if ($piece -eq "$Esc[0m") { '' } else { $code + $piece }; continue }
    $runs.Add([pscustomobject]@{ At = $at; Code = $code; Text = $piece })
    $at += $piece.Length
  }
  $lines = [System.Collections.Generic.List[string]]::new()
  $from = 0
  while ($from -lt $plain.Length) {
    $room = $Width - $(if ($lines.Count) { $Hang } else { 0 })
    $to = $plain.Length
    if ($to - $from -gt $room) {
      $first = $from
      while ($first -lt $plain.Length -and $plain[$first] -eq ' ') { $first++ }
      $to = $plain.LastIndexOf(' ', $from + $room, $room + 1)
      if ($to -le $first) { $to = $from + $room }
    }
    $line = if ($lines.Count) { ' ' * $Hang } else { '' }
    foreach ($run in $runs) {
      $a = [Math]::Max($from, $run.At); $b = [Math]::Min($to, $run.At + $run.Text.Length)
      if ($a -ge $b) { continue }
      $part = $run.Text.Substring($a - $run.At, $b - $a)
      $line += if ($run.Code) { "$($run.Code)$part$Esc[0m" } else { $part }
    }
    $lines.Add($line)
    $from = $to
    while ($from -lt $plain.Length -and $plain[$from] -eq ' ') { $from++ }
  }
  return , $lines.ToArray()
}

# $Text cut to $Width visible characters; one that has to be cut loses its colors.
function Limit-Painted([string] $Text, [int] $Width) {
  if ((Get-VisibleLength $Text) -le $Width) { return $Text }
  return Paint muted (Limit-Text ($Text -replace "$Esc\[[0-9;]*m", '') $Width)
}

# ------------------------------------------------------------------ output

# True while a page's lines are kept for the results screen (Invoke-Page), which wraps them itself.
$script:Collecting = $false

# One line of a listing. In a terminal a long one wraps under its own text, $Hang columns in;
# in a file or a pipe it stays whole.
function Write-Row([string] $Line, [int] $Hang) {
  if ($script:Collecting -or [Console]::IsOutputRedirected) { Write-Host $Line; return }
  foreach ($part in (Format-Painted $Line (Get-ScreenWidth) $Hang)) { Write-Host $part }
}

# The secret values Resolve-Mcp filled in this run, raw and as JSON writes them: whatever
# shows or logs install's output masks them first. Export marks every env and header value as a
# secret, flags and ports included; a value shorter than 8 characters is no key or token, and
# masking it would hide every "1" or "true" in the output.
$script:Secrets = [System.Collections.Generic.List[string]]::new()
function Add-Secret([string] $Value) {
  if ($Value.Length -lt 8) { return }
  foreach ($form in @($Value, (ConvertTo-Json -InputObject $Value -Compress).Trim('"'))) { if ($form -and -not $script:Secrets.Contains($form)) { $script:Secrets.Add($form) } }
}
function Hide-Secrets([string] $Text) {
  if (-not $Text -or $script:Secrets.Count -eq 0) { return $Text }
  # Longest first, so a secret that holds another is masked whole.
  foreach ($value in @($script:Secrets | Sort-Object Length -Descending)) { $Text = $Text.Replace($value, '***') }
  return $Text
}

# FLOAT_EVENTS=json: every line of output is one JSON object, {"type": ..., "text": ...}, for
# programs that run float-ai. Types: section, step, ok, warn, drift, note, say,
# output (a program's own line) and done. A line that is not JSON comes from a program float-ai
# runs without capturing it.
$script:Events = $env:FLOAT_EVENTS -eq 'json'
function Write-Event([string] $Type, [string] $Text) {
  [Console]::Out.WriteLine((ConvertTo-Json -InputObject ([ordered]@{ type = $Type; text = $Text }) -Compress))
}

# While install draws its live screen ($script:Live), these feed it instead of printing.
function Say([string] $Text) { $Text = Hide-Secrets (T $Text); if ($script:Events) { if ($Text) { Write-Event 'say' $Text }; return }; if ($script:Live) { Add-LiveLog (Paint muted $Text) $Text; return }; if ($Text) { Write-Row "  $Text" 4 } else { Write-Host '' } }
function Section([string] $Text) { $Text = T $Text; if ($script:Events) { Write-Event 'section' $Text; return }; if ($script:Live) { Enter-LiveSection $Text; return }; Write-Host ''; Write-Host ('  ' + (Paint accent ([string] [char] 0x25C6)) + ' ' + (Paint text $Text -Bold)) }
function Step([string] $Text) {
  $text = Hide-Secrets $(if ($DryRun) { T 'would {0}' @(T $Text) } else { T $Text })
  if ($script:Events) { Write-Event 'step' $text; return }
  if ($script:Live) { Add-LiveLog ((Paint accent2 ([string] [char] 0x2192)) + ' ' + (Paint text $text)) "-> $text" -Step; return }
  Write-Row ('    ' + (Paint accent2 ([string] [char] 0x2192)) + ' ' + (Paint text $text)) 6
}
function Warn([string] $Text) { $Text = Hide-Secrets (T $Text); if ($script:Events) { Write-Event 'warn' $Text; return }; if ($script:Live) { Add-LiveLog (Paint warn "$WarnMark $Text") "! $Text" -Warning $Text; return }; Write-Row ('    ' + (Paint warn "$WarnMark $Text")) 6 }
function Drift-Note([string] $Text) { $Text = T $Text; $script:Drift++; if ($script:Events) { Write-Event 'drift' $Text; return }; Write-Row ('    ' + (Paint warn '~') + ' ' + (Paint text $Text)) 6 }
function Ok([string] $Text) { $Text = Hide-Secrets (T $Text); if ($script:Events) { Write-Event 'ok' $Text; return }; if ($script:Live) { Add-LiveLog ((Paint ok $OkMark) + ' ' + (Paint muted $Text)) "ok $Text" -Result $Text; return }; Write-Row ('    ' + (Paint ok $OkMark) + ' ' + (Paint muted $Text)) 6 }
function Done([string] $Text) { $Text = T $Text; if ($script:Events) { Write-Event 'done' $Text; return }; if ($script:Live) { Stop-Live $Text; return }; Write-Host ''; Write-Row ('  ' + (Paint ok "$OkMark $Text" -Bold)) 4 }
# Something newer is out (doctor): a star, the line, and the command that updates it.
function Update-Note([string] $Text, [string] $Command) {
  if ($script:Events) { Write-Event 'update' "$Text ($Command)"; return }
  Write-Row ('    ' + (Paint warn ([string] [char] 0x2605)) + ' ' + (Paint text $Text) + ' ' + (Paint muted "($Command)")) 6
}
# Something the person has to do or know after the run: a plain line, or a line of the live summary box.
function Note([string] $Text) { $Text = Hide-Secrets (T $Text); if ($script:Events) { Write-Event 'note' $Text; return }; if ($script:Live) { $script:Live.Notes.Add($Text); Add-LiveLog (Paint muted $Text) "   $Text"; return }; Say $Text }

# ------------------------------------------------------------------ live install
# In a terminal, install draws one screen that it keeps redrawing: a bar, each section with
# its state, and the last lines of what it did; at the end, a box with what changed, every
# warning, the backups and what to do next. Output that is not a terminal (a file, another
# program, the tests) keeps the plain listing. FLOAT_LIVE=1 forces the screen, FLOAT_PLAIN=1
# turns it off. The whole listing is also written to a log file.
# The menu's updates and removals draw the same screen (-Task): there each item shows its
# result, such as the version it went to, instead of how many changes it took.

$script:Live = $null
$Spinner = [char[]] @(0x280B, 0x2819, 0x2839, 0x2838, 0x283C, 0x2834, 0x2826, 0x2827, 0x2807, 0x280F)

function Test-LiveWanted {
  if ($script:Events -or $env:FLOAT_PLAIN -eq '1') { return $false }
  if ($env:FLOAT_LIVE -eq '1') { return $true }
  return -not $script:Scripted -and -not [Console]::IsOutputRedirected
}

# Starts the live screen with the sections install expects; others join as they start.
function Start-Live([string] $Title, [string[]] $Sections, [switch] $Task) {
  $items = [System.Collections.Generic.List[object]]::new()
  foreach ($name in $Sections) { $items.Add([pscustomobject]@{ Label = (T $name); Status = 'pending'; Steps = 0; Warned = $false; Result = '' }) }
  $script:Live = [pscustomobject]@{
    Title = $Title; Items = $items; Current = $null; Spin = 0; Task = [bool] $Task
    Lines = [System.Collections.Generic.List[string]]::new()
    Plain = [System.Collections.Generic.List[string]]::new()
    Warnings = [System.Collections.Generic.List[string]]::new()
    Notes = [System.Collections.Generic.List[string]]::new()
    # Redrawn on every line only on a real terminal; elsewhere once per section.
    Terminal = -not [Console]::IsOutputRedirected
    # In the user's own Claude folder, readable only by them: never a shared temp folder.
    LogPath = Join-Path $GlobalClaudeDir $(if ($Task) { 'float-ai-update.log' } else { 'float-ai-install.log' })
  }
  Clear-Screen
  Show-Live
}

# The next item of a -Task screen; nothing in a plain listing, which names it on its own lines.
function Enter-LiveItem([string] $Name) { if ($script:Live) { Enter-LiveSection $Name } }

# Runs a program: under the live screen when there is one, else straight on the console.
# Returns its exit code.
function Invoke-Program([string[]] $Command) {
  $rest = [string[]] @($Command | Select-Object -Skip 1)
  if ($script:Live) { return Invoke-LiveNative $Command[0] $rest }
  & $Command[0] @rest | Out-Host
  return $LASTEXITCODE
}

function Enter-LiveSection([string] $Text) {
  $live = $script:Live
  if ($live.Current) { $live.Current.Status = if ($live.Current.Warned) { 'warned' } else { 'done' } }
  $item = $live.Items | Where-Object { $_.Label -eq $Text -and $_.Status -eq 'pending' } | Select-Object -First 1
  if (-not $item) { $item = [pscustomobject]@{ Label = $Text; Status = 'pending'; Steps = 0; Warned = $false; Result = '' }; $live.Items.Add($item) }
  $item.Status = 'running'
  $live.Current = $item
  $live.Plain.Add('')
  $live.Plain.Add("== $Text")
  Show-Live
}

# One line of what install did: $Line for the screen, $Plain for the log file. -Step counts
# a change in the current section; -Warning keeps the text for the summary, -Result what the
# current item ended as.
function Add-LiveLog([string] $Line, [string] $Plain, [switch] $Step, [string] $Warning = '', [string] $Result = '') {
  $live = $script:Live
  # $Line is already painted, from text its caller masked: masking it again could cut a color code.
  $Plain = Hide-Secrets $Plain; $Warning = Hide-Secrets $Warning
  $live.Lines.Add($Line)
  $live.Plain.Add($Plain)
  if ($Step -and $live.Current) { $live.Current.Steps++ }
  if ($Result -and $live.Current) { $live.Current.Result = $Result }
  if ($Warning) { $live.Warnings.Add($Warning); if ($live.Current) { $live.Current.Warned = $true } }
  if ($live.Terminal) { Show-Live }
}

# The screen as it is now. -Final, with the summary's lines in $Box, is the last one: the log
# gives its place to the box, and the list goes too when the window is too short for both.
function Show-Live([switch] $Final, [string[]] $Box = @()) {
  $live = $script:Live
  $width = Get-ScreenWidth
  $live.Spin++
  $total = [Math]::Max(1, $live.Items.Count)
  $finished = @($live.Items | Where-Object { $_.Status -in @('done', 'warned', 'skipped') }).Count
  $percent = if ($Final) { 100 } else { [int] [Math]::Floor(100 * $finished / $total) }
  Add-Line ''
  Add-Line ('  ' + (Join-Row ((Paint accent ([string] [char] 0x25C6)) + ' ' + (Paint text 'float-ai' -Bold) + (Paint faint "  $([char] 0x203A)  ") + (Paint muted $live.Title)) (Get-ScopeBadge 30) ($width - 2)))
  Add-Line ('  ' + (Paint faint ([string] [char] 0x2500 * ($width - 2))))
  $bar = [Math]::Max(10, [Math]::Min(44, $width - 12))
  $filled = [int] [Math]::Round($bar * $percent / 100)
  $current = if (-not $Final -and $live.Current) { T 'Current: {0}' @($live.Current.Label) } else { '' }
  $gauge = (Paint ok ([string] [char] 0x2501 * $filled)) + (Paint faint ([string] [char] 0x2501 * ($bar - $filled))) + '  ' + (Paint warn "$percent%" -Bold)
  Add-Line ('  ' + (Join-Row $gauge (Paint muted (Limit-Text $current ([Math]::Max(1, $width - $bar - 12)))) ($width - 2)))
  Add-Line ''
  $labelWidth = [Math]::Min(36, [Math]::Max(12, ($live.Items | ForEach-Object { $_.Label.Length } | Measure-Object -Maximum).Maximum + 2))
  $items = @(foreach ($item in $live.Items) {
      $status = if ($Final -and $item.Status -eq 'running') { 'done' } else { $item.Status }
      $icon, $label = switch ($status) {
        'done' { (Paint ok $OkMark), (Paint text $item.Label) }
        'warned' { (Paint warn $WarnMark), (Paint text $item.Label) }
        'running' { (Paint warn ([string] $Spinner[$live.Spin % $Spinner.Count])), (Paint text $item.Label -Bold) }
        'skipped' { (Paint faint '-'), (Paint faint $item.Label) }
        default { (Paint faint ([string] [char] 0x00B7)), (Paint muted $item.Label) }
      }
      $note = if ($live.Task -or $item.Steps -eq 0) { '' } elseif ($item.Steps -eq 1) { T '1 change' } else { T '{0} changes' @($item.Steps) }
      "$icon $label$(' ' * [Math]::Max(1, $labelWidth - $item.Label.Length))$(Paint faint $note)"
    })
  # The lines left below the header (5 lines), keeping one free so the frame never scrolls.
  $room = (Get-ScreenHeight) - 1 - 5
  if ($Final) {
    # Below the last frame come the page's last lines and the way back to the menu.
    if ($items.Count + 1 + $Box.Count -le $room - 4) { foreach ($line in $items) { Add-Line "  $(Limit-Painted $line ($width - 2))" }; Add-Line '' }
    foreach ($line in $Box) { Add-Line "  $line" }
    Show-Frame
    return
  }
  # Two columns when they fit: the list, and the last lines of what is being done.
  $leftWidth = [Math]::Max(34, $labelWidth + 14)
  $twoColumns = $width -ge $ColumnsFrom
  $logWidth = if ($twoColumns) { $width - 2 - $leftWidth - 3 } else { $width - 4 }
  $height = if ($twoColumns) { [Math]::Min($room, [Math]::Max($items.Count, 14)) } else { [Math]::Min(8, $room - $items.Count - 2) }
  $log = @($live.Lines | Select-Object -Last ([Math]::Max(0, $height)) | ForEach-Object { Limit-Painted $_ $logWidth })
  if ($twoColumns) {
    Add-Columns $items $log $leftWidth $height
    Show-Frame
    return
  }
  foreach ($line in $items) { Add-Line "  $(Limit-Painted $line ($width - 2))" }
  if ($log.Count -gt 0) {
    Add-Line ''
    Add-Line ('  ' + (Paint accent2 (T 'LOG')) + ' ' + (Paint faint ([string] [char] 0x2500 * [Math]::Max(1, [Math]::Min(40, $width - 6)))))
    foreach ($line in $log) { Add-Line "  $line" }
  }
  Show-Frame
}

# A program's output and exit code, run while the live screen spins: its lines go to the
# log instead of over the screen. Falls back to a plain run when thread jobs are missing.
function Invoke-LiveNative([string] $File, [string[]] $Arguments, [string] $Stdin = $null, [string] $Folder = '') {
  $run = {
    param($File, $Arguments, $Stdin, $Folder)
    if ($Folder) { Set-Location -LiteralPath $Folder }
    if ($null -ne $Stdin) { $Stdin | & $File @Arguments 2>&1 } else { & $File @Arguments 2>&1 }
    "float-exit:$LASTEXITCODE"
  }
  $where = if ($Folder) { $Folder } else { (Get-Location).Path }
  $lines = if (Get-Command Start-ThreadJob -ErrorAction SilentlyContinue) {
    $job = Start-ThreadJob -ScriptBlock $run -ArgumentList $File, $Arguments, $Stdin, $where
    while ($job.State -in @('NotStarted', 'Running')) {
      [void] ($job | Wait-Job -Timeout 0)
      if ($script:Live -and $script:Live.Terminal) { Show-Live }
      Start-Sleep -Milliseconds 120
    }
    @($job | Receive-Job -ErrorAction SilentlyContinue)
    $job | Remove-Job -Force
  } else { @(& $run $File $Arguments $Stdin $where) }
  $code = 1
  foreach ($line in $lines) {
    $text = Hide-Secrets "$line"
    if ($text -match '^float-exit:(-?\d+)$') { $code = [int] $Matches[1]; continue }
    if (-not $text.Trim()) { continue }
    if ($script:Events) { Write-Event 'output' $text } else { Add-LiveLog (Paint faint $text) "   $text" }
  }
  return $code
}

# The end of the live screen: the last frame at 100%, with the summary box. $Text is the
# closing line ("Done. Restart Claude Code..."): its first sentence heads the box, the rest
# is what to do next. -Failed heads it as a warning.
function Stop-Live([string] $Text, [switch] $Failed) {
  $live = $script:Live
  # Where the screen is drawn once per section, the last section's lines are still to show.
  if (-not $live.Terminal) { Show-Live }
  foreach ($item in $live.Items) { if ($item.Status -eq 'pending') { $item.Status = 'skipped' } elseif ($item.Status -eq 'running') { $item.Status = if ($item.Warned) { 'warned' } else { 'done' } } }
  $width = [Math]::Min((Get-ScreenWidth) - 4, 84)
  $inner = $width - 4
  $head, $next = $Text -split '(?<=\.)\s+', 2
  $rows = [System.Collections.Generic.List[string]]::new()
  if ($Failed) { $rows.Add((Paint warn "$WarnMark $head" -Bold)) } else { $rows.Add((Paint ok "$OkMark $head" -Bold)) }
  # A task's box says what each item ended as; an install's, how much each section changed.
  if ($live.Task) { foreach ($item in $live.Items) { if ($item.Result) { foreach ($part in (Format-Painted ((Paint ok $OkMark) + ' ' + (Paint text $item.Result)) $inner 2)) { $rows.Add($part) } } } }
  $counts = @(if (-not $live.Task) { $live.Items | Where-Object { $_.Steps -gt 0 } | ForEach-Object { "$($_.Label) $($_.Steps)" } })
  $warnings = $live.Warnings.Count
  # A task names each warning below: counting them adds nothing.
  $tally = @($counts) + @(if ($warnings -gt 0 -and -not $live.Task) { if ($warnings -eq 1) { T '1 warning' } else { T '{0} warnings' @($warnings) } })
  if ($tally.Count -eq 0 -and -not $live.Task) { $tally = @(T 'nothing to change') }
  # The tallies wrap whole: "Files 26", "1 warning" never break across lines.
  $line = ''
  foreach ($part in $tally) {
    if ($line -and $line.Length + 5 + $part.Length -gt $inner) { $rows.Add((Paint text $line)); $line = $part }
    else { $line = if ($line) { "$line  $([char] 0x00B7)  $part" } else { $part } }
  }
  if ($line) { $rows.Add((Paint text $line)) }
  # A path longer than the box breaks across lines instead of losing its end.
  foreach ($warning in $live.Warnings) {
    foreach ($part in (Format-Painted (Paint warn "$WarnMark $warning") $inner 2)) { $rows.Add($part) }
  }
  foreach ($note in $live.Notes) {
    foreach ($part in (Format-Wrap $note $inner -Break)) { $rows.Add((Paint text $part)) }
  }
  # A path keeps its end (the folder's date, the file's name) when it has to be cut.
  $addPath = {
    param($Label, $Path, $Color)
    $line = T $Label @($Path)
    if ($line.Length -le $inner) { $rows.Add((Paint $Color $line)); return }
    $rows.Add((Paint $Color (T $Label @('')).TrimEnd()))
    $rows.Add((Paint $Color "  $(if ($Path.Length -gt $inner - 2) { [string] [char] 0x2026 + $Path.Substring($Path.Length - ($inner - 3)) } else { $Path })"))
  }
  if (-not $DryRun -and (Test-Path -LiteralPath $BackupDir)) { & $addPath 'Backups: {0}' (Format-Home $BackupDir) 'muted' }
  if ($next) { foreach ($part in (Format-Wrap $next $inner)) { $rows.Add((Paint muted $part)) } }
  & $addPath 'Full log: {0}' (Format-Home $live.LogPath) 'faint'
  $box = Format-BoxLines $rows.ToArray() $width $(if ($Failed -or $warnings -gt 0) { 'warn' } else { 'ok' })
  # In the frame when it fits; a longer one (many warnings) prints below, where it can scroll.
  $fits = $box.Count -le (Get-ScreenHeight) - 1 - 5 - 4
  if ($fits) { Show-Live -Final -Box $box } else { Show-Live -Final }
  Exit-Live
  if ($fits) { return }
  Write-Host ''
  foreach ($line in $box) { Write-Host "  $line" }
}

# Writes $Lines to $Path, created readable and writable by its owner only on Linux and macOS.
function Write-PrivateLog([string] $Path, [string[]] $Lines) {
  New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force | Out-Null
  $options = [IO.FileStreamOptions]::new()
  $options.Mode = [IO.FileMode]::Create
  $options.Access = [IO.FileAccess]::Write
  $private = [IO.UnixFileMode] 'UserRead, UserWrite'
  if (-not $IsWindows) { $options.UnixCreateMode = $private }
  $writer = [IO.StreamWriter]::new($Path, [Text.UTF8Encoding]::new($false), $options)
  try { foreach ($line in $Lines) { $writer.WriteLine($line) } } finally { $writer.Dispose() }
  # A file an older run left keeps its mode on create: set it again.
  if (-not $IsWindows) { [IO.File]::SetUnixFileMode($Path, $private) }
}

# Leaves the live screen: writes the log file and gives the terminal back.
function Exit-Live {
  $live = $script:Live
  if (-not $live) { return }
  $script:Live = $null
  try { Write-PrivateLog $live.LogPath $live.Plain } catch { }
  Show-Cursor
}
