# NativeGrep

<p align="center">
  <img src="images/nativegrep.png" alt="NativeGrep mascot: a Viking helmet and axe" width="480">
</p>

NativeGrep is a native Windows file search and replacement toolkit for Delphi. It combines a graphical workbench, the `npgrep.exe` command-line search tool, and a reusable library. All three use the same search engine, with parallel file scanning built on NativePattern and PCRE2 support for regular expressions.

The [NimbusForms GUI](apps/NativeGrep.GUI/README.md) provides file filters, saved searches, searchable grouped results, code and hex previews, and replacement with backups. The library has no VCL dependency and also searches streams and byte arrays.

![NativeGrep main window with search results and code preview](images/nativegrep.jpg)

Search runs **per file**: a producer enumerates files, 1 to 64 workers search different files in parallel, and a single dispatcher delivers matches to the `IGrepResultSink`.

## Features

- Literal text, raw bytes, multiple patterns, masked hex signatures, fuzzy search, and PCRE2 regular expressions.
- UTF-8, UTF-16LE and UTF-16BE, with BOM-based automatic encoding selection for exact text searches.
- Optional full Unicode case folding, NFD normalization and codepoint-based fuzzy matching, mapped to original byte offsets.
- Recursive discovery, include/exclude masks, filename regexes and directory regexes that prune matching subtrees.
- File size comparisons and ranges, plus independent creation, modification and access date/time ranges.
- Parallel file scanning with configurable workers, bounded queues, cancellation, result limits, statistics and profiling.
- Line/column positions, context lines, JSONL output, file counts and deterministic sorting.
- A virtual GUI result list with file/folder grouping, collapsible groups, result filtering and selection-aware actions.
- Separate totals for matching files and matches, with shown and selected counts.
- Code and hex previews, file opening, Explorer navigation, properties and file list copying.
- Literal and regex capture replacement through the GUI and library, with automatic backups and per-file atomic replacement.
- Named GUI search presets, persistent preferences, themes and file-change tracking.
- File, stream and in-memory entry points for integration into other applications.

| Component | Main uses |
| --- | --- |
| GUI | Interactive literal/regex search, filters, grouped results, previews, replacement and presets |
| CLI | Scripted searches, multiple patterns, fuzzy/hex queries, standard input, context, JSONL and file-list output |
| Library | All query modes, file/stream/byte-array sources, callbacks, cancellation, replacement, result models and preset storage |

The GUI exposes literal and regex queries. Additional query modes are available through the CLI and library.

## Project layout

```text
NativeGrep/
  src/                          library units
  apps/npgrep/                  Win64 console CLI
  apps/NativeGrep.GUI/          VCL GUI
  tests/                        regression tests, DUnitX suites and corpus tools
  benchmarks/                   benchmark script
  docs/                         API, semantics, and limits
  external/NativePattern3/src/  local NativePattern dependency (not included)
  .test/                        generated corpora and disposable copies (Git-ignored)
```

## Build

Use RAD Studio 12 / Delphi 12 and the **Windows 64-bit** target. Build the desired project in Debug or Release:

| Project | Output under `bin/Win64/<Config>/` |
| --- | --- |
| `apps/NativeGrep.GUI/NativeGrep.GUI.dproj` | `NativeGrep.GUI.exe` |
| `apps/npgrep/npgrep.dproj` | `npgrep.exe` |
| `tests/NativeGrep.Tests.dproj` | `NativeGrep.Tests.exe` |
| `tests/NativeGrep.Mixed.DUnitX.dproj` | `NativeGrep.Mixed.DUnitX.exe` |

The projects use unit search paths for `src` and `external/NativePattern3/src`. Obtain [NativePattern](https://github.com/habanada/NativePattern) separately and place its units in `external/NativePattern3/src`, or adjust the search paths. The local `external` directory is excluded from Git.

The GUI additionally uses NimbusForms from a sibling `../NimbusForms` checkout, including Controls, Theming and HexEditor. Install the matching runtime and design-time packages for form-designer editing. Rebuild the packages after updating NimbusForms. The mixed test project uses DUnitX supplied with Delphi. See [GUI setup](apps/NativeGrep.GUI/README.md) for package and renderer details.

## Runtime dependencies

| Feature | Requirement |
| --- | --- |
| Literal, byte, wildcard, multi-pattern, and fuzzy search | No PCRE2 DLL required when path regex filters are empty |
| Regex search, regex-based replacement and path regex filters | Win64 `pcre2-8.dll` (PCRE2 10.x with Unicode support) beside the application EXE |
| GUI | NimbusForms units at build time; PCRE2 is required for content or path regexes |
| Optional GUI Skia preview renderer | See the [GUI setup](apps/NativeGrep.GUI/README.md) |

Place `pcre2-8.dll` beside `npgrep.exe`, `NativeGrep.GUI.exe`, or the host EXE when using the library. Regex tests need it beside `NativeGrep.Tests.exe` as well. The loader uses the EXE directory, not the working directory or `PATH`.

Debug and Release have separate output directories. Supply the DLL in each directory you run, such as `bin/Win64/Debug` and `bin/Win64/Release`. Building the Delphi project does not copy this dependency. The repository does not include third-party DLL binaries. See the [regex guide](docs/regex.md) for setup and limits.

## GUI workbench

**Appearance and search options**

![NativeGrep options with theme selection and search engine settings](images/nativegrep2.jpg)

**File filters**

![NativeGrep file filters for size, timestamps, exclude masks and path regexes](images/nativegrep3.jpg)

### Search and saved configurations

Choose a folder, enter the search text, select literal or regex mode, and configure file masks, recursion, case matching, hidden files and worker count. Start with the Search button, F5 or Ctrl+Enter; Escape requests cancellation. Searches run in the background and feed results into the workbench.

The **File filters** tab provides size comparisons, independent creation/modification/access bounds, a date/time calendar, relative time templates, exclude masks, filename regexes and directory regexes. Conditions can be disabled while retaining their values, cleared, or saved with the search configuration.

The **Search presets** tab saves, loads, overwrites and deletes named configurations. Presets include search and replacement text, replacement mode, masks, filters, case and recursion settings, worker selection and grouping. Including the search folder is optional. Loading a preset restores the controls; starting the search remains a separate action. Relative expressions such as `now-7d` are evaluated for each search.

### Results, grouping and file lists

- Group results by file or folder, or retain arrival order without grouping. Group headers show match counts.
- Click a header to collapse or expand it, or use **Collapse all** and **Expand all**. Expansion state survives incoming results and result filtering; a new search starts with expanded groups.
- Navigate headers and rows with the arrow keys. Left/Right collapse or expand; Enter/Space toggle a focused header.
- Search within results by path, cached match-line text, line/column or decimal/hexadecimal byte offset. Ctrl+F focuses this filter; Escape clears it when focused.
- Read separate **Total**, **Shown** and **Selected** file/match counters. A file is counted once across its matches. A focused file header counts as one selected file.
- Right-click a file header, including a collapsed header, to open the file, use its code/hex preview, locate it in Explorer, copy its name/path or show properties. Folder headers provide folder actions.
- Copy **all result files**, **filtered result files** or **selected files**, as full paths or filenames only. Lists contain one entry per distinct file, ordered by full path. Equal filenames in different folders remain separate entries. All/filtered lists include collapsed groups; selected-file copying also accepts a focused file header.

The match-text column caches up to 512 characters around the start of a hit. Result filtering searches that excerpt together with the path and positions. Row identity follows the original match through grouping and filtering.

### Previews and replacement

The **Code Editor** displays read-only source with syntax highlighting, line numbers, match ranges, overview markers and bookmarks. The **Hex Viewer** reads file data on demand and navigates to exact byte offsets. The result menu can open either viewer directly. The output pane provides diagnostic messages, copying, saving and clearing.

Replacement supports literal text and explicit regex capture expansion. `$0` inserts the complete match, `$1` or `${1}` a numbered group, `${name}` a named group, and `$$` a literal dollar sign. Literal replacement is the default.

**Replace visible** uses matches passing the result filter in expanded groups. **Replace selected** uses selected visible match rows. Collapsing a group removes its rows from selection; focusing a file header for copying does not select its hidden matches for replacement. Replacement requires confirmation and revalidates source matches before writing.

Preferences and themes are stored in `%APPDATA%\NativeGrep\GUI.ini`; named presets are stored in `%APPDATA%\NativeGrep\SearchPresets.json`. See the [GUI guide](apps/NativeGrep.GUI/README.md) and [preset format](docs/search-presets.md).

## Command-line usage

```powershell
npgrep "GetCustomer" "C:\Projects" -r --threads 4 --include "*.pas"
npgrep "TODO" . -r --threads 1 --stats
npgrep --hex "48 8B ?? ?? 48 85 C0" "C:\Bins" -r --include "*.exe" --threads 8
npgrep "needle" . -r --threads 0 --buffer-kib 1024 --max-count 100 --max-results 2000
npgrep --regex 'TODO|FIXME' . -r --file-name-regex '\.(pas|dpr)$' --exclude-dir-regex '(^|/)(build|vendor)(/|$)'
npgrep "ERROR" . -r --file-size "1KiB..20MiB" --modified-from now-7d --line-text -C 2
npgrep "customer" . -r --jsonl --sort
npgrep "TODO" . -r --files-with-matches
npgrep --help
```

`--threads 0` (default) picks the CPU count, capped at 8. `--threads 1` effectively disables parallelism but still uses the same pipeline. `--buffer-kib` defaults to 1024 KiB, allocated separately per worker. Internal queues are bounded (4 x worker count file paths by default, 1024 result events). `MaxWorkers` is capped at 64.

Use repeated `-e` arguments for multiple literal patterns, `--fuzzy N` for edit-distance matching, and `--hex` for masked signatures. `--count` prints per-file counts, `--files-with-matches` prints matching paths, `--jsonl` emits structured events, and `--quiet` suppresses match output. `--stdin` searches standard input. `--stats` reports counters and `--profile` adds phase timings.

| Exit code | Meaning |
| --- | --- |
| `0` | Matches found |
| `1` | No matches |
| `2` | Invalid arguments or search errors |
| `130` | Cancelled with Ctrl+C |

## Library integration

Configure a `TGrepRequest` and pass an `IGrepResultSink` to one of the public entry points:

```pascal
Request := Default(TGrepRequest);
Request.Query.Mode := gmLiteralText;
Request.Query.Text := 'TODO';
Request.Query.Encoding := geAuto;
Request.Options.Roots := ['C:\Projects'];
Request.Options.Recursive := True;
Request.Options.MaxWorkers := 4;
Request.Options.FileSizeFilter := TGrepFileFilters.ParseSizeRange('<=20MiB');
Request.Options.ModifiedTimeFilter := TGrepFileFilters.ParseTimeRange('now-7d', '');
Stats := TNativeGrep.Search(Request, Sink);
```

The example uses `NativeGrep.Types`, `NativeGrep.Api` and `NativeGrep.Filters`; `Sink` is an application-provided `IGrepResultSink` implementation. `MatchFound` receives source paths, byte offsets, lengths and text positions; `ScanError` receives file errors. The [API guide](docs/api.md) contains a complete sink example.

- `Search` discovers and scans files in parallel.
- `SearchStream` reads from the stream's current position; the caller retains stream ownership.
- `SearchBytes` searches an existing byte array.
- `TGrepCancellationToken` supports cancellation from another thread.
- `TGrepReplacer.ReplaceText` and `ReplaceBytes` process match arrays from the original request.
- `TGrepResultView` provides filtered/grouped row mappings, distinct file counts and file-path lists.
- `TGrepPresetStore` persists named configurations independently of VCL.

Calls are synchronous; sink callbacks execute sequentially on the calling thread. File search uses worker threads internally. Run the call on a background task when integrating it into a GUI, and marshal UI updates separately.

### Replacement and backups

`TGrepReplacer` re-searches selected matches before writing, rejects overlapping ranges, streams unchanged bytes into a temporary file in the source directory, creates a complete backup, and commits with Windows `ReplaceFileW`. Original BOMs and line endings outside replacement spans are preserved. Backup names advance from `.bak` to `.bak2`, `.bak3` and so on, retaining existing backups.

Each file is committed independently. Match revalidation verifies the selected ranges against the current contents; it does not provide a whole-file snapshot transaction. Events report progress, skips, cancellation, errors, completed operations and backup paths. See [replacement semantics](docs/replace.md) for the API and capture-template rules.

## How it works

- **Producer:** enumerates directories depth-first without following reparse points/junctions; applies path masks, regexes, size and timestamp filters before content scanning; permission errors become events.
- **Worker:** owns its file stream, read buffer, and compiled matcher. NativePattern-based searches read files in blocks using 64-bit offsets. Regex buffers each source up to `RegexMaxBytes` (64 MiB by default).
- **Chunk boundaries:** the last `PatternLength - 1` bytes are retained across chunks. Every possible match start is attributed to exactly one block. Overlapping matches are preserved.
- **Result queue:** a worker blocks on a full queue (backpressure) and checks for cancellation periodically. The dispatcher calls `MatchFound`/`ScanError` sequentially, never from multiple workers in parallel.
- **Cancellation:** via `IGrepCancellation` or an internal result limit; no `Synchronize` dependency. An in-flight `Read`/matcher call is not preempted, only stopped after it returns.
- **Ordering:** within one file, matches are ordered by byte offset. Across files, order depends on the scheduler by default. `--sort` makes result order independent of worker count; sorting large result sets uses temporary disk space.

## Search modes

| Mode | Semantics |
|---|---|
| `gmLiteralText` | Literal in the selected encoding; original byte offsets with optional line and UTF-16 code-unit column |
| `gmLiteralBytes` | Exact byte sequence, no text decoding |
| `gmMultiText` / `gmMultiBytes` | Multiple literal patterns via NativePattern's Aho-Corasick/Commentz-Walter auto-dispatch |
| `gmFuzzyText` / `gmFuzzyBytes` | Levenshtein/Myers edit-distance search |
| `gmMaskedHex` | `??`/nibble-masked signature, currently up to 64 bytes (NativePattern Bitap) |
| `gmRegexText` | PCRE2-8 regular expressions (opt-in, see `docs/regex.md`) |

`TGrepMatch.ByteOffset` is 0-based. `Line` and `Column` are 1-based in text mode and 0 in binary mode. Columns count UTF-16 code units (e.g. an emoji counts as 2), not graphemes. The fast default UTF-8 path searches raw bytes. Full Unicode case folding, NFD normalization, and codepoint-based fuzzy search are separate, explicitly opt-in modes (`docs/unicode.md`). A UTF-8 BOM is ignored for column counting.

The text CLI prints the **matched literal text**, not the whole line, unless `--line-text`/`-A`/`-B`/`-C` is used. Binary matches print as `path:@0xOFFSET:BYTE_LENGTH`. Permission errors on individual files are not fatal to the rest of the scan but still produce CLI exit code 2.

## Encoding and paths

`--encoding auto` detects UTF-16LE (`FF FE`) or UTF-16BE (`FE FF`) from a file's preamble; otherwise UTF-8 is assumed. The CLI default is `auto`; the API record default stays `geUtf8` for compatibility. Auto-detection applies to literal and multi-text search; fuzzy search still requires an explicit UTF-8 byte pattern.

`--include`/`--exclude` patterns without a slash match the filename only; patterns with a slash match the relative path, including `**` across directory boundaries. Long absolute Windows/UNC paths are converted to extended-path form internally when needed; reported match paths remain exactly as supplied by the caller.

## File size and time filters

CLI, GUI and library share file size and timestamp filters. Use `--file-size ">1MiB"`, `--file-size "1MiB..20MiB"`, or `--min-file-size`/`--max-file-size`. Creation, modification and last access each support `--created-from`/`--created-to`, `--modified-from`/`--modified-to` and `--accessed-from`/`--accessed-to`, with dates, timestamps and relative values such as `now-7d`. The GUI provides a **File filters** tab with comparisons, a calendar, time templates and saved settings. See [file filters](docs/file-filters.md) for units, boundary rules and API examples.

| Size expression | Meaning |
| --- | --- |
| `<1MiB` / `<=1MiB` | Smaller than / at most 1 MiB |
| `>1MiB` / `>=1MiB` | Larger than / at least 1 MiB |
| `=0` | Empty files |
| `1MiB..20MiB` | Inclusive range |

Units include decimal `KB`, `MB`, `GB`, `TB` and binary `KiB`, `MiB`, `GiB`, `TiB`; fractional values such as `1.5MiB` are accepted when they resolve to whole bytes. Quote CLI expressions containing `<` or `>`.

Time filters accept `YYYY-MM-DD`, ISO 8601 timestamps, `today`, `yesterday`, `now` and relative expressions such as `now-24h` or `now-30m`. A date used as an upper bound includes the whole day. Unzoned timestamps use local time; `Z` and explicit offsets specify the timezone. Active filters combine with AND and apply to explicit files as well as directory searches.

Filename regexes match the basename. Directory exclusions match relative directory paths normalized to `/` and skip the whole matching subtree. Both are case insensitive by default and support PCRE2 inline options. Globs and regex filters can be combined. Filesystem metadata and path regex filters apply to file searches; stream and byte-array calls use their source data directly.

## Context lines

`--line-text`, `-A N`, `-B N`, and `-C N` (each 0..32) print the original line and optionally bounded neighboring lines, via the standalone `NativeGrep.Context` unit. Context is match-oriented: matches on the same or adjacent lines can produce overlapping context, with no grep-style global line grouping. JSONL output includes a `context` array (`line`, `text`, `match`, `truncated`) on the match object. Not available for `--stdin`, binary patterns, `--count`, or `--files-with-matches`.

## Deterministic result ordering

`--sort` orders matches by full source path (UTF-16 ordinal, case-sensitive), then 0-based byte offset, pattern index, distance, and match length. It is available via `TGrepOptions.SortResults` in the API and via `SearchStream`/`SearchBytes` as well. Sorting collects up to 2,048 matches per block in memory and spills larger result sets to temporary runs in the Windows temp directory, merged incrementally; the required disk space scales with result count. Results only appear once the scan completes; file errors are still delivered immediately rather than in path order. `--max-results N` bounds the **sorted** output to the first N matches, though all files are still scanned.

## Regex (opt-in)

Regex search uses the PCRE2 engine through NativeGrep's Delphi adapter in `src/NativeGrep.Regex.pas`. The engine is loaded from an external `pcre2-8.dll` beside the executable. Content regexes and path regex filters use this dependency; other searches run without it when path regex filters are empty. See the [regex guide](docs/regex.md) for installation, capture groups, size limits, and invalid-UTF-8 handling.

## Application limits

The GUI retains up to 50,000 matches. Code previews load source files up to 16 MiB; the hex viewer reads data on demand. Regex scans buffer each source up to 64 MiB by default, with configurable size, match and depth limits through the CLI/API. Content regexes operate on UTF-8 sources. Masked hex signatures support up to 64 bytes.

Sorting uses temporary disk runs for large result sets and publishes matches after scanning completes. The library's sink controls how many delivered matches an application retains. Cancellation is cooperative between read/matcher operations. Replacement commits apply per file, with a separate backup for every changed file.

## Testing

The test tools combine focused regression tests, an independent reference matcher, a generated mixed-file corpus and copied source files. Run commands from the repository root after building the test projects for Win64. Use Debug and Release configurations separately.

### Regression and CLI tests

```powershell
.\bin\Win64\Debug\NativeGrep.Tests.exe
.\tests\Invoke-NativeGrepCliSmoke.ps1 -Exe .\bin\Win64\Debug\npgrep.exe
.\tests\Invoke-NativeGrepRegexSmoke.ps1 -Exe .\bin\Win64\Debug\npgrep.exe
```

The regression suite covers chunk boundaries, overlapping matches, text positions, encodings, stream behavior, parallel dispatch, cancellation, queue pressure, errors, sorting, Unicode matching, file filters, result mapping, presets, regex captures, replacement and file monitoring. Replacement tests include backup suffixes, existing backups, stale matches, skips, event order, cancellation and randomized cases. The CLI scripts check arguments, exit codes, output modes, filters and regex behavior. Place `pcre2-8.dll` beside the test and CLI executables for regex tests.

### Mixed-file corpus

Generate the default workload:

```powershell
.\tests\New-NativeGrepMixedCorpus.ps1
```

The generator prints the new corpus path under `.test/mixed-...`. Set `$corpus` to that path, then run:

```powershell
$corpus = '.test\mixed-<id>'
.\tests\Invoke-NativeGrepMixedTests.ps1 -Corpus $corpus
```

The wrapper validates the inventory, checks the test executable's source timestamps, and runs `bin/Win64/Debug/NativeGrep.Mixed.DUnitX.exe`. To use the Release build:

```powershell
.\tests\Invoke-NativeGrepMixedTests.ps1 -Corpus $corpus -Exe .\bin\Win64\Release\NativeGrep.Mixed.DUnitX.exe
```

| Workload | Checks |
| --- | --- |
| 8,192 deterministic inputs through two APIs | 16,384 memory/stream search cases compared with an independent byte-by-byte matcher; counts, offsets, lengths, overlaps, absent patterns and chunk crossings |
| 25,000 generated files by default | Empty and short files, sizes around 4 KiB, UTF-8 with/without BOM, UTF-16LE/BE with BOM, binary data, multiple extensions and nested paths with spaces and non-ASCII names |
| Manifest for every generated file | Exact byte length, search mode, expected marker offsets and fixed UTC modification timestamp |
| Metadata filter samples | Strict size exclusion and exact size/timestamp inclusion |
| Replacement copies | Exact replacement output, backup content, unchanged corpus originals, statistics and absence of the old marker |
| Recursive searches with 1, 4 and 8 workers | Complete match sets and identical sorted output, using small bounded work/result queues |
| Real source-file copies | SHA-256 inventory and parallel searches compared with the reference matcher |

DUnitX reports two top-level tests: the reference-search suite and the corpus/replacement suite. The individual inputs and file checks run inside those suites. The default generated workload contains 34,284 expected marker occurrences and exercises 157 replacement inputs. The generated marker is `NG_TEST_2026`; source-copy comparisons use `class`.

The corpus generator creates a new directory for every generation. `.test/` is excluded from Git. Originals are read and copied; replacement tests use additional independent copies and retain their output and backups in a separate directory for inspection.

The default corpus contains about 188 MB of generated data plus up to 1,000 real source-file copies. Configure the workload explicitly:

```powershell
.\tests\New-NativeGrepMixedCorpus.ps1 -FileCount 100000 -CopySource 'E:\Projects\SomeProject\src' -MaxCopies 1000
.\tests\New-NativeGrepMixedCorpus.ps1 -FileCount 25000 -MaxCopies 0
```

`-FileCount` accepts up to 1,000,000 files. Without `-CopySource`, the generator uses the configured NativeGrep, NativePattern and NimbusForms source directories when present. Copy candidates are regular source/data files selected by extension and size. The inventory verifier supports Windows PowerShell 5.1 and PowerShell 7.

The same mixed suites are available through the ordinary regression runner:

```powershell
$env:NATIVEGREP_TEST_CORPUS = (Resolve-Path $corpus).Path
.\bin\Win64\Debug\NativeGrep.Tests.exe -mixed
```

See [testing](docs/testing.md), [mixed-file testing](docs/mixed-testing.md) and [replacement testing](docs/replace-testing.md) for detailed commands and coverage.

## Benchmark

```powershell
.\benchmarks\bench.ps1 -Exe '.\bin\Win64\Release\npgrep.exe' -Root 'C:\Projects' -Pattern 'TODO' -Include '*.pas' -Repeats 5 -Warmups 1 -CsvPath '.\nativegrep-benchmark.csv'
```

Runs the search across 1/2/4/8 workers, verifies matches/bytes/file counts/errors, reports the median runtime per worker count, and writes per-run measurements to CSV. See `docs/benchmarks.md` for the full profiling field reference.

## Documentation

| Topic | Guide |
| --- | --- |
| Public API and ownership | [API](docs/api.md) |
| Search modes, encodings, and source types | [Search modes](docs/search-modes.md) |
| Regex setup and limits | [Regex](docs/regex.md) |
| Unicode matching | [Unicode](docs/unicode.md) |
| Replacement and backups | [Replace API](docs/replace.md) |
| File size, time and path filters | [File filters](docs/file-filters.md) |
| Named GUI search presets | [Search presets](docs/search-presets.md) |
| File-change tracking | [File monitor](docs/file-monitor.md) |
| Performance measurements | [Benchmarks](docs/benchmarks.md) |
| Build and test commands | [Testing](docs/testing.md) |
| Mixed-file corpus, reference matching and DUnitX | [Mixed file tests](docs/mixed-testing.md) |
| Replacement test coverage | [Replace tests](docs/replace-testing.md) |
| GUI setup and controls | [GUI](apps/NativeGrep.GUI/README.md) |

## License

NativeGrep is released under the [MIT License](LICENSE). See [third-party notices](THIRD-PARTY-NOTICES.txt) for NativePattern, NimbusForms, PCRE2, and Unicode data. Binary distributions must retain the applicable license files, including the PCRE2 notice when shipping `pcre2-8.dll`.
