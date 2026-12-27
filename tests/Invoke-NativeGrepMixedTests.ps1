param(
    [string]$Exe = '',
    [Parameter(Mandatory = $true)][string]$Corpus
)
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Exe)) {
    $Exe = Join-Path $PSScriptRoot '../bin/Win64/Debug/NativeGrep.Mixed.DUnitX.exe'
}
$exePath = (Resolve-Path -LiteralPath $Exe).Path
$corpusPath = (Resolve-Path -LiteralPath $Corpus).Path
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$inputs = @(Get-ChildItem -LiteralPath (Join-Path $repo 'src'), $PSScriptRoot -File |
    Where-Object { $_.Extension -in @('.pas', '.dpr', '.dproj') })
$latest = ($inputs | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).LastWriteTimeUtc
if ((Get-Item -LiteralPath $exePath).LastWriteTimeUtc -lt $latest) {
    throw 'Test executable is older than the sources. Rebuild it before running the mixed suites.'
}
& (Join-Path $PSScriptRoot 'Test-NativeGrepMixedCorpus.ps1') -Corpus $corpusPath
$previousCorpus = $env:NATIVEGREP_TEST_CORPUS
try {
    $env:NATIVEGREP_TEST_CORPUS = $corpusPath
    $arguments = @()
    switch ([IO.Path]::GetFileNameWithoutExtension($exePath)) {
        'NativeGrep.Tests' { $arguments = @('-mixed') }
        'NativeGrep.Mixed.DUnitX' { }
        default { throw 'Use NativeGrep.Tests.exe or NativeGrep.Mixed.DUnitX.exe' }
    }
    & $exePath @arguments
    if ($LASTEXITCODE -ne 0) { throw "Mixed tests failed with exit code $LASTEXITCODE" }
} finally {
    $env:NATIVEGREP_TEST_CORPUS = $previousCorpus
}
