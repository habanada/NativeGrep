param(
    [ValidateRange(1, 1000000)][int]$FileCount = 25000,
    [string[]]$CopySource = @((Join-Path $PSScriptRoot '..\src'), (Join-Path $PSScriptRoot '..\..\NativePattern\src'), (Join-Path $PSScriptRoot '..\..\NimbusForms\NimbusForms.Controls\src')),
    [ValidateRange(0, 100000)][int]$MaxCopies = 1000
)
$ErrorActionPreference = 'Stop'
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$base = Join-Path $repo '.test'
[IO.Directory]::CreateDirectory($base) | Out-Null
# Each generation is independent. Never overwrite or delete an earlier corpus.
$root = Join-Path $base ('mixed-' + [guid]::NewGuid().ToString('N'))
$generated = Join-Path $root 'generated'
[IO.Directory]::CreateDirectory($generated) | Out-Null
$utf8 = [Text.UTF8Encoding]::new($false)
$encodings = @($utf8, [Text.UTF8Encoding]::new($true), [Text.UnicodeEncoding]::new($false, $true), [Text.UnicodeEncoding]::new($true, $true))
$needle = 'NG_TEST_2026'
$extensions = @('.txt', '.pas', '.json', '.csv', '.log', '.xml', '.html', '.md', '.bin', '.dat')
$lengths = @(0, 1, 10, 64, 255, 4095, 4096, 4097, 8193, 32769)
$manifest = [IO.StreamWriter]::new((Join-Path $root 'manifest.tsv'), $false, $utf8)
$totalBytes = 0L
try {
    $manifest.WriteLine("path`tmode`tbytes`toffsets`tmodifiedUtc")
    for ($index = 0; $index -lt $FileCount; $index++) {
        $kind = $index % 5
        $encoding = $encodings[$index % 4]
        $chars = $lengths[[int][Math]::Floor($index / 5) % $lengths.Count]
        $text = [string]::new([char]'Z', $chars)
        $positions = [Collections.Generic.SortedSet[int]]::new()
        if ($chars -ge $needle.Length -and ($index % 7) -ne 0) {
            [void]$positions.Add(0)
            if ($chars -gt 4094 + $needle.Length) { [void]$positions.Add(4094) }
            if ($chars -gt 2 * $needle.Length) { [void]$positions.Add($chars - $needle.Length) }
        }
        $builder = [Text.StringBuilder]::new($text)
        foreach ($position in $positions) {
            for ($j = 0; $j -lt $needle.Length; $j++) { $builder[$position + $j] = $needle[$j] }
        }
        $text = $builder.ToString()
        if ($kind -eq 4) {
            $bytes = [Text.Encoding]::ASCII.GetBytes($text)
            # Binary inputs contain NULs while preserving every expected marker.
            if ($bytes.Length -gt 128) { $bytes[100] = 0; $bytes[101] = 255 }
            $preamble = @()
            $mode = 'bytes'
            $width = 1
        } else {
            $preamble = $encoding.GetPreamble()
            $bytes = [byte[]]($preamble + $encoding.GetBytes($text))
            $mode = 'text'
            $width = if ($index % 4 -ge 2) { 2 } else { 1 }
        }
        $offsets = @($positions | ForEach-Object { $preamble.Length + $_ * $width })
        $folder = 'batch-{0:D4}/level-{1}/space folder' -f [int][Math]::Floor($index / 250), ($index % 3)
        if ($index % 13 -eq 0) { $folder += '/Ümlaut' }
        $relative = $folder + ('/file-{0:D7}{1}' -f $index, $extensions[$index % $extensions.Count])
        $path = Join-Path $generated $relative
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
        [IO.File]::WriteAllBytes($path, $bytes)
        $stamp = [datetime]::new(2020, 1, 1, 0, 0, 0, [DateTimeKind]::Utc).AddDays($index % 2192).AddSeconds($index % 86400)
        [IO.File]::SetLastWriteTimeUtc($path, $stamp)
        $manifest.WriteLine(($relative, $mode, $bytes.Length, ($offsets -join ','), $stamp.ToString('o') -join "`t"))
        $totalBytes += $bytes.Length
    }
} finally { $manifest.Dispose() }

# Copy only regular source/data files, with no links, binaries or credential formats.
$allowed = @('.pas', '.dpr', '.dfm', '.md', '.txt', '.csv', '.xml', '.html', '.css', '.cpp', '.h')
$copies = [Collections.Generic.List[object]]::new()
foreach ($source in $CopySource) {
    if ($copies.Count -ge $MaxCopies) { break }
    if (-not (Test-Path -LiteralPath $source)) { continue }
    $sourceRoot = (Get-Item -LiteralPath $source).FullName
    $sourceNumber = [array]::IndexOf($CopySource, $source)
    foreach ($file in (Get-ChildItem -LiteralPath $sourceRoot -File -Recurse | Sort-Object FullName)) {
        if ($copies.Count -ge $MaxCopies) { break }
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        if ($file.Length -gt 4MB -or $allowed -notcontains $file.Extension.ToLowerInvariant()) { continue }
        $relative = $file.FullName.Substring($sourceRoot.Length).TrimStart('\', '/')
        if ($relative -match '(^|[\\/])(\.git|\.test|secrets|credentials|private|build|bin)([\\/]|$)') { continue }
        $destination = Join-Path $root (Join-Path ('samples/source-' + $sourceNumber) $relative)
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination)) | Out-Null
        [IO.File]::Copy($file.FullName, $destination, $false)
        $copies.Add([pscustomobject]@{ Source = $file.FullName; Copy = $destination; Sha256 = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash })
    }
}
ConvertTo-Json -InputObject ($copies.ToArray()) -Depth 3 | Set-Content -LiteralPath (Join-Path $root 'copies.json') -Encoding utf8
[pscustomobject]@{ Root = $root; GeneratedFiles = $FileCount; CopiedFiles = $copies.Count; GeneratedBytes = $totalBytes } |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $root 'corpus.json') -Encoding utf8
Write-Output "Corpus: $root"
Write-Output "Generated: $FileCount files, $totalBytes bytes; real copies: $($copies.Count)"
Write-Output 'Set NATIVEGREP_TEST_CORPUS to this corpus path before running the mixed tests.'
