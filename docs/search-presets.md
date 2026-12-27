# Named search presets

The GUI's **Search presets** tab saves, loads, overwrites and deletes named searches. A preset contains the search text, replacement text and mode, file masks, path regexes, size and time filter expressions, case/recursive/hidden options, worker selection and result grouping.

The search folder is optional. **Include the search folder when saving or loading a preset** is off by default. With it off, saving omits the folder and loading retains the current folder. With it on, loading restores the folder only if the preset contains one. Loading never starts a search or replacement. Theme, window placement and the temporary result filter are not part of a search preset.

Relative time expressions such as `now-7d` are stored as expressions and resolved when a new search is built. Invalid filter or capture-replacement settings are reported when a preset is loaded; the previous controls are restored if loading fails. Existing search results become ineligible for replacement when search inputs change.

Names are trimmed, case insensitive and limited to 80 characters, without control characters. Overwriting and deleting require confirmation in the GUI. Names are JSON values, never file paths.

## Storage and API

Presets are stored separately from general preferences in `%APPDATA%\NativeGrep\SearchPresets.json`. The JSON document has a `version` of `1` and a `presets` array. Each preset has a `name` and a `settings` object whose values are strings. Keys use `Section.Key`, such as `Search.Pattern`, `Search.Replacement`, `Filters.FileNameRegex` and `Results.Grouping`.

`NativeGrep.Presets.TGrepPresetStore` is independent of VCL. `Names` lists names, `Load` returns an owned `TStringList`, `Save` accepts `TStrings`, and `Delete` removes a named entry. The caller frees the list returned by `Load`. `Save` rejects an existing name unless `Overwrite=True` is passed explicitly.

```pascal
Store := TGrepPresetStore.Create(PresetPath);
Settings := TStringList.Create;
try
  Settings.Add('Search.Pattern=TODO|FIXME');
  Settings.Add('Search.Regex=1');
  Settings.Add('Filters.FileNameRegex=\.(pas|dpr)$');
  Store.Save('Pascal tasks', Settings);
finally
  Settings.Free;
  Store.Free;
end;
```

Writes use a temporary file in the same directory, flush it, and atomically replace the store. An exclusive lock serializes writers; a competing write receives an error rather than losing changes. Invalid JSON, unsupported versions, duplicate names or settings and invalid types are rejected without overwriting the existing file. Empty setting values are preserved. The store supports up to 256 presets, 256 settings per preset and a total size of 4 MiB.

The standalone CLI uses its command-line search options; preset management is provided by the GUI and the storage API.
