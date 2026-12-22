#requires -Version 7.5
<#
.SYNOPSIS
  Runs every test, in groups side by side. Exits 1 when one fails or did not run.
.DESCRIPTION
  Each top-level Describe goes whole to one group, and each group runs in a PowerShell of its
  own, so no test shares anything with another group's. The groups come from the test files
  themselves: a new Describe needs nothing here.
.PARAMETER Workers
  How many groups run at a time. One per processor by default, 8 at most.
.PARAMETER Results
  A folder for the results, one NUnit file per group. None are written without it.
#>
param([int] $Workers = [Math]::Min([Environment]::ProcessorCount, 8), [string] $Results = '')

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
Import-Module Pester -MinimumVersion 5.5.0
if ($Results) { $Results = (New-Item -ItemType Directory -Force -Path $Results).FullName }
$watch = [Diagnostics.Stopwatch]::StartNew()

# What there is to run, without running it.
$config = New-PesterConfiguration
$config.Run.Path = $PSScriptRoot
$config.Run.SkipRun = $true
$config.Run.PassThru = $true
$config.Output.Verbosity = 'None'
$found = Invoke-Pester -Configuration $config
if ($found.FailedContainersCount -gt 0 -or $found.TotalCount -eq 0) { Write-Host 'The test files could not be read, or have no tests.'; exit 1 }

function Get-TestCount($Block) {
  $count = $Block.Tests.Count
  foreach ($inner in $Block.Blocks) { $count += Get-TestCount $inner }
  return $count
}

# The largest first, each to the group with the fewest tests so far. More groups than workers,
# so one that takes long does not leave the others idle.
$groups = @(foreach ($n in 1..($Workers * 3)) { [pscustomobject]@{ Number = $n; Tests = 0; Lines = [Collections.Generic.List[string]]::new() } })
$blocks = foreach ($container in $found.Containers) {
  foreach ($block in $container.Blocks) { [pscustomobject]@{ Tests = Get-TestCount $block; Line = "$($container.Item.FullName):$($block.StartLine)" } }
}
# A Describe with -ForEach is several blocks on one line: they go together, or each group would run them all.
$blocks = foreach ($same in ($blocks | Group-Object Line)) { [pscustomobject]@{ Tests = [int] ($same.Group | Measure-Object Tests -Sum).Sum; Line = $same.Name } }
foreach ($block in ($blocks | Sort-Object Tests -Descending -Stable)) {
  $group = $groups | Sort-Object Tests -Stable | Select-Object -First 1
  $group.Tests += $block.Tests
  $group.Lines.Add($block.Line)
}
$groups = @($groups | Where-Object Tests -GT 0 | Sort-Object Tests -Descending -Stable)
Write-Host "$($found.TotalCount) tests in $($groups.Count) groups, $Workers at a time"

$run = {
  param([string] $Folder, [string] $Lines, [string] $File)
  [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
  Import-Module Pester -MinimumVersion 5.5.0
  $config = New-PesterConfiguration
  $config.Run.Path = $Folder
  $config.Run.PassThru = $true
  $config.Filter.Line = $Lines.Split('|')
  $config.Output.Verbosity = 'Detailed'
  # Each group would make Pester's registry key on Windows: at the same time, one of them fails.
  $config.TestRegistry.Enabled = $false
  if ($File) { $config.TestResult.Enabled = $true; $config.TestResult.OutputPath = $File }
  $result = Invoke-Pester -Configuration $config
  $broken = $result.FailedCount + $result.FailedBlocksCount + $result.FailedContainersCount
  "##ran $($result.PassedCount) $($result.FailedCount) $($result.SkippedCount) $broken"
}
$folder = $PSScriptRoot
$text = $run.ToString()
$done = @($groups | ForEach-Object -ThrottleLimit $Workers -Parallel {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    $file = if ($using:Results) { Join-Path $using:Results "group-$($_.Number).xml" } else { '' }
    $command = "& { $($using:text) } '$(($using:folder).Replace("'", "''"))' '$(($_.Lines -join '|').Replace("'", "''"))' '$($file.Replace("'", "''"))'"
    $output = @(& pwsh -NoProfile -NonInteractive -EncodedCommand ([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))) 2>&1 | ForEach-Object { "$_" })
    $code = $LASTEXITCODE
    $last = @($output | Where-Object { $_ -match '^##ran ' })[-1]
    # A group that ended without saying what it ran, or with an error, counts as broken.
    $counts = if ($last -and $code -eq 0) { @($last.Split(' ') | Select-Object -Skip 1 | ForEach-Object { [int] $_ }) } else { @(0, 0, 0, 1) }
    # One write for the whole group, so two that end together do not mix.
    [Console]::Out.WriteLine((@($output | Where-Object { $_ -notmatch '^##ran ' }) -join "`n"))
    [pscustomobject]@{ Passed = $counts[0]; Failed = $counts[1]; Skipped = $counts[2]; Broken = $counts[3] }
  })
$sum = @{}
foreach ($name in 'Passed', 'Failed', 'Skipped', 'Broken') { $sum[$name] = [int] ($done | Measure-Object $name -Sum).Sum }
$ran = $sum.Passed + $sum.Failed + $sum.Skipped
Write-Host ''
Write-Host ('Passed {0}, failed {1}, skipped {2}, of {3}, in {4:n0} s' -f $sum.Passed, $sum.Failed, $sum.Skipped, $found.TotalCount, $watch.Elapsed.TotalSeconds)
if ($ran -ne $found.TotalCount) { Write-Host "$($found.TotalCount - $ran) tests did not run."; exit 1 }
if ($sum.Broken -gt 0) { exit 1 }
