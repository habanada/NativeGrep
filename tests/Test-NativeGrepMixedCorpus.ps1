param([Parameter(Mandatory = $true)][string]$Corpus)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $Corpus).Path
$generated = [IO.Path]::GetFullPath((Join-Path $root 'generated')) + [IO.Path]::DirectorySeparatorChar
$latin1 = [Text.Encoding]::GetEncoding(28591)
$count = 0
$matchCount = 0L
$totalBytes = 0L
$modes = @{}
foreach ($row in (Import-Csv -LiteralPath (Join-Path $root 'manifest.tsv') -Delimiter "`t")) {
    $path = [IO.Path]::GetFullPath((Join-Path $generated $row.path))
    if (-not $path.StartsWith($generated, [StringComparison]::OrdinalIgnoreCase)) { throw 'Manifest path escapes corpus' }
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -ne [long]$row.bytes) { throw "Size mismatch: $path" }
    $encoding = [Text.Encoding]::UTF8
    $mode = $row.mode
    if ($mode -eq 'text' -and $bytes.Length -ge 2) {
        if ($bytes[0] -eq 255 -and $bytes[1] -eq 254) { $encoding = [Text.Encoding]::Unicode; $mode = 'utf16le' }
        elseif ($bytes[0] -eq 254 -and $bytes[1] -eq 255) { $encoding = [Text.Encoding]::BigEndianUnicode; $mode = 'utf16be' }
        elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) { $mode = 'utf8bom' }
    }
    $needle = $latin1.GetString($encoding.GetBytes('NG_TEST_2026'))
    $raw = $latin1.GetString($bytes)
    $offsets = [Collections.Generic.List[int]]::new()
    $start = 0
    while ($start -le $raw.Length - $needle.Length) {
        $offset = $raw.IndexOf($needle, $start, [StringComparison]::Ordinal)
        if ($offset -lt 0) { break }
        $offsets.Add($offset)
        $start = $offset + 1
    }
    if (($offsets -join ',') -ne $row.offsets) { throw "Offset mismatch: $path" }
    $stamp = [datetime]::Parse($row.modifiedUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)
    if ([IO.File]::GetLastWriteTimeUtc($path).Ticks -ne $stamp.Ticks) { throw "Timestamp mismatch: $path" }
    if (-not $modes.ContainsKey($mode)) { $modes[$mode] = 0 }
    $modes[$mode]++
    $matchCount += $offsets.Count
    $totalBytes += $bytes.Length
    $count++
}
$info = Get-Content -LiteralPath (Join-Path $root 'corpus.json') -Raw | ConvertFrom-Json
if ($count -ne $info.GeneratedFiles -or $totalBytes -ne $info.GeneratedBytes) { throw 'Corpus totals mismatch' }
# Windows PowerShell 5.1 emits JSON arrays as a single pipeline object.
# Materialize first, then normalize the collection independently of pipeline enumeration.
$copyEntries = Get-Content -LiteralPath (Join-Path $root 'copies.json') -Raw | ConvertFrom-Json
$copies = @()
if ($null -ne $copyEntries) { $copies = @($copyEntries) }
if ($copies.Count -ne $info.CopiedFiles) {
    throw "Copied file count mismatch: expected $($info.CopiedFiles), found $($copies.Count)"
}
foreach ($copy in $copies) {
    if ((Get-FileHash -LiteralPath $copy.Copy -Algorithm SHA256).Hash -ne $copy.Sha256) { throw "Copy changed: $($copy.Copy)" }
    if ((Get-FileHash -LiteralPath $copy.Source -Algorithm SHA256).Hash -ne $copy.Sha256) { throw "Source changed since generation: $($copy.Source)" }
}
Write-Output "Corpus inventory PASS: $count generated files, $matchCount expected matches, $totalBytes bytes, $($copies.Count) unchanged real copies"
$modes.GetEnumerator() | Sort-Object Name | ForEach-Object { Write-Output "$($_.Name): $($_.Value)" }
