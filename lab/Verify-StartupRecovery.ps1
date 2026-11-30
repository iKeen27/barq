#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'StartupRecovery.ps1'
$workspace = Split-Path $PSScriptRoot -Parent
$testRoot = Join-Path (Join-Path $workspace '.verification') ('startup-lab-' + [guid]::NewGuid().ToString('N'))
$testRoot = [IO.Directory]::CreateDirectory($testRoot).FullName
$script:checks = 0
function Assert-Check([bool]$Pass, [string]$Name) {
    if (!$Pass) { throw "FAIL $Name" }
    $script:checks++
    Write-Host "PASS $Name"
}
function Assert-Rejected([string]$Message, [scriptblock]$Run) {
    $errorText = $null
    try { & $Run | Out-Null } catch { $errorText = $_.Exception.Message }
    Assert-Check ($errorText -like "*$Message*") $Message
}

$extracted = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'Extracted Barq')).FullName
$scriptPath = Join-Path $extracted 'StartupRecovery.ps1'
[IO.File]::Copy($source,$scriptPath,$false)
$fixture = Join-Path $testRoot 'Fixture state'
$entry = Join-Path $fixture 'Fixture-Run-Entry.json'
$backup = Join-Path $fixture 'Recovery\Original.json'
Assert-Check ((& $scriptPath Seed -FixtureRoot $fixture) -eq 'SeedVerified') 'Test entry seeded'
Assert-Rejected 'preview and current entry must match' { & $scriptPath Apply -FixtureRoot $fixture }
Assert-Check ((& $scriptPath Preview -FixtureRoot $fixture) -eq 'PreviewSaved') 'Preview saved'
$original = [IO.File]::ReadAllText($entry)
$changed = '{"Value":"Different command","Kind":"String"}'
[IO.File]::WriteAllText($entry,$changed)
Assert-Rejected 'preview and current entry must match' { & $scriptPath Apply -FixtureRoot $fixture }
Assert-Check (([IO.File]::ReadAllText($entry) -ceq $changed) -and ![IO.File]::Exists($backup)) 'Changed preview target preserved'
[IO.File]::WriteAllText($entry,$original)
Assert-Rejected 'Simulated interruption after durable backup' { & $scriptPath Apply -FixtureRoot $fixture -InterruptAt AfterBackup }
Assert-Check (([IO.File]::ReadAllText($entry) -ceq $original) -and ([IO.File]::ReadAllText($backup) -ceq $original)) 'Backup retains exact text and type before target change'
Assert-Rejected 'Simulated interruption after target removal' { & $scriptPath Apply -FixtureRoot $fixture -InterruptAt AfterChange }
Assert-Check (![IO.File]::Exists($entry)) 'Interrupted change left target absent with recovery files'

$removed = Join-Path $testRoot 'Extracted Barq moved away'
$testPrefix = $testRoot.TrimEnd('\') + '\'
if (!$extracted.StartsWith($testPrefix,[StringComparison]::OrdinalIgnoreCase) -or
    ![IO.Path]::GetFullPath($removed).StartsWith($testPrefix,[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Test paths must stay within the verification directory.'
}
[IO.Directory]::Move($extracted,$removed)
$restore = Join-Path $fixture 'Recovery\StartupRecovery.ps1'
Assert-Check (![IO.File]::Exists($scriptPath) -and [IO.File]::Exists($restore)) 'Independent recovery remains after moving the extracted folder'
[IO.File]::WriteAllText($entry,$changed)
Assert-Rejected 'Restore conflicts with a changed entry' { & $restore Restore -FixtureRoot $fixture }
Assert-Check ([IO.File]::ReadAllText($entry) -ceq $changed) 'Recovery preserves a conflicting entry'
[IO.File]::Delete($entry)
Assert-Check ((& $restore Restore -FixtureRoot $fixture) -eq 'RestoreVerified') 'Recovery succeeds from independent copy'
Assert-Check (([IO.File]::ReadAllText($entry) -ceq $original)) 'Restored fixture matches original exactly'
Assert-Check ((& $restore Restore -FixtureRoot $fixture) -eq 'OriginalAlreadyPresent') 'Repeat restore is safe'

$fixture2 = Join-Path $testRoot 'Normal completed apply'
& $restore Seed -FixtureRoot $fixture2 | Out-Null
& $restore Preview -FixtureRoot $fixture2 | Out-Null
Assert-Check ((& $restore Apply -FixtureRoot $fixture2) -eq 'DisableVerified') 'Normal disable verifies target removal'
Assert-Check ((& $restore Restore -FixtureRoot $fixture2) -eq 'RestoreVerified') 'Normal recovery verified'
Write-Host "$script:checks lab fixture checks passed. No registry mutation or restart was performed."
