# Mixed file tests

Generate a persistent, isolated corpus from the repository root:

```powershell
.\tests\New-NativeGrepMixedCorpus.ps1
```

The default generates 25,000 files under a unique `.test/mixed-...` directory,
plus up to 1,000 source file copies from the configured project directories.
`.test/` is ignored by Git. The generator never deletes a previous corpus.
Use `-FileCount 100000` for larger runs, `-MaxCopies 0` to omit real copies,
or `-CopySource E:\SomeProject\src` to choose other source directories.
Sources are read and copied; tests never modify them.

The generated files cover empty and short inputs, sizes around 4 KiB,
UTF-8 with and without BOM, both UTF-16 byte orders with BOM, binary data,
several extensions, nested directories, spaces, non-ASCII directory names,
and fixed UTC modification timestamps. `manifest.tsv` records each file's
mode, byte length, expected marker offsets, and modification timestamp.
Real file copies have a separate SHA-256 inventory in `copies.json`.
Real copies supplement the synthetic corpus; their content varies by source.

Verify the generated inventory independently before running application tests:

```powershell
.\tests\Test-NativeGrepMixedCorpus.ps1 -Corpus .test\mixed-YOUR-CORPUS
```

This checks file sizes, marker byte offsets, timestamps, totals, and hashes
of the real copies and their sources. It verifies the corpus itself, not
the NativeGrep engine.

## Run with DUnitX

Build `tests/NativeGrep.Mixed.DUnitX.dproj` for Win64 Debug and Release.
The project uses the DUnitX installation supplied with Delphi.

```powershell
$env:NATIVEGREP_TEST_CORPUS = (Resolve-Path '.test\mixed-YOUR-CORPUS').Path
.\bin\Win64\Debug\NativeGrep.Mixed.DUnitX.exe
```

Alternatively, use the wrapper to validate the inventory and reject a stale
test executable before running the suites:

```powershell
.\tests\Invoke-NativeGrepMixedTests.ps1 -Corpus .test\mixed-YOUR-CORPUS
```

Use `-Exe` to select another Debug or Release test executable.

Two DUnitX tests invoke the shared suites. The oracle suite executes 8,192
deterministic byte inputs through both memory and stream search, giving
16,384 search cases. Its independent byte-by-byte reference compares every
offset and length, including overlaps, empty inputs, absent patterns, and
buffer boundary crossings. Failure messages include the seed and case ID.
These cases are iterations within the fixture, not 16,384 separately
registered DUnitX tests.

The corpus suite validates every generated file against its manifest,
samples strict size and exact UTC timestamp filters, and replaces markers
in independent file copies. It checks replacement bytes, original bytes,
backup bytes, statistics, and the absence of the replaced marker.
Replacement outputs and backups remain in a unique `replacement-...`
subdirectory for inspection. Folder searches compare exact raw byte match
sets and sorted output against a reference using 1, 4, and 8 workers with
small bounded queues. Real source copies participate in those folder checks
using `class` as a common source-code pattern instead of the synthetic marker.

The corpus suite fails if the corpus environment variable or manifest is
missing. Corpus generation and large runs are explicit, so routine tests
do not silently allocate substantial disk space or start long stress runs.

## Run with the existing test runner

The same suites are also available without DUnitX:

```powershell
$env:NATIVEGREP_TEST_CORPUS = (Resolve-Path '.test\mixed-YOUR-CORPUS').Path
.\bin\Win64\Debug\NativeGrep.Tests.exe -mixed
```

The ordinary regression tests run first. Without `-mixed`, the existing
quick test behavior is preserved. Run Debug and Release separately.

For manual GUI checks, open the corpus directory, search for `NG_TEST_2026`,
then exercise grouping, collapsing, result filtering, selection, previews,
and file list copying.
