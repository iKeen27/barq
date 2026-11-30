#requires -Version 5.1
Set-StrictMode -Version 2

function ConvertTo-BarqLink([string]$Name,[string]$Address) {
    $name = $Name.Trim()
    $address = $Address.Trim()
    $uri = $null
    if (!$name -or $name.Length -gt 100 -or $name -match '[\x00-\x1f\x7f]' -or
        $address.Length -gt 2048 -or ![uri]::TryCreate($address,[UriKind]::Absolute,[ref]$uri) -or
        $uri.Scheme -notin 'http','https' -or !$uri.Host -or $uri.UserInfo -or
        !$uri.IsWellFormedOriginalString()) {
        throw 'Enter a name and a valid HTTP or HTTPS address.'
    }
    [pscustomobject]@{name=$name; url=$uri.AbsoluteUri}
}

function Read-BarqLinks([string]$DataRoot) {
    $path = Join-Path $DataRoot 'Links.json'
    if (!(Test-Path -LiteralPath $path)) { return [pscustomobject]@{revision=''; items=@()} }
    if ([IO.FileInfo]::new($path).Length -gt 4194304) { throw 'Links file is too large.' }
    $data = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path)) -ErrorAction Stop
    if ($data.schemaVersion -ne 1 -or $data.revision -cnotmatch '^[a-f0-9]{32}$' -or $data.items -isnot [Array]) {
        throw 'Unsupported Barq links file.'
    }
    $items = @(foreach ($entry in $data.items) { ConvertTo-BarqLink $entry.name $entry.url })
    [pscustomobject]@{revision=$data.revision; items=$items}
}

function Write-BarqLinks([string]$DataRoot,[string]$ExpectedRevision,[object[]]$Items) {
    $null = [IO.Directory]::CreateDirectory($DataRoot)
    $path = Join-Path $DataRoot 'Links.json'
    $lock = [IO.File]::Open(($path + '.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    $temp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        if ((Read-BarqLinks $DataRoot).revision -cne $ExpectedRevision) {
            throw 'Links changed since the list was loaded.'
        }
        $clean = @(foreach ($entry in $Items) { ConvertTo-BarqLink $entry.name $entry.url })
        $record = [pscustomobject]@{schemaVersion=1; revision=[guid]::NewGuid().ToString('N'); items=$clean}
        $json = ($record | ConvertTo-Json -Depth 4) + [Environment]::NewLine
        if ([Text.Encoding]::UTF8.GetByteCount($json) -gt 4194304) { throw 'Links file is too large.' }
        [IO.File]::WriteAllText($temp,$json)
        if ($ExpectedRevision) { [IO.File]::Replace($temp,$path,[NullString]::Value) }
        else { [IO.File]::Move($temp,$path) }
        return $record
    } finally {
        $lock.Dispose()
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

Export-ModuleMember -Function ConvertTo-BarqLink,Read-BarqLinks,Write-BarqLinks
