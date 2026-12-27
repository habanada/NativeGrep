unit NativeGrep.ResultView;

interface

uses
  System.SysUtils, System.Generics.Collections, NativeGrep.Types;

type
  TGrepResultGrouping = (grgNone, grgFile, grgFolder);
  TGrepResultFileScope = (grfsAll, grfsFiltered, grfsRows);

  // View rows refer to stable source indices; source matches are never reordered.
  TGrepResultView = class
  private
    FRows: TList<Integer>;
    FSourceRows: TDictionary<Integer, Integer>;
    FGroupKeys: TArray<string>;
    FGroupCounts: TDictionary<string, Integer>;
    FGroupNames: TDictionary<string, string>;
    FGrouping: TGrepResultGrouping;
    FGroupSources: TDictionary<string, Integer>;
    FAllFiles: TDictionary<string, Boolean>;
    FFilteredFiles: TDictionary<string, Boolean>;
    FResolvedPaths: TDictionary<string, string>;
    FTotalMatches: Integer;
    function GetCount: Integer;
    function GetTotalFiles: Integer;
    function GetFilteredFiles: Integer;
    function CollectFiles(const Matches: TList<TGrepMatch>; Scope: TGrepResultFileScope;
      const ViewRows: array of Integer): TDictionary<string, Boolean>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Rebuild(const Matches: TList<TGrepMatch>; const Excerpts: TList<string>;
      const Filter: string; Grouping: TGrepResultGrouping);
    function SourceIndex(Row: Integer): Integer;
    function RowIndex(Source: Integer): Integer;
    function GroupText(Row: Integer): string;
    function GroupKey(Row: Integer): string;
    function FirstSourceForGroup(const Key: string): Integer;
    function FilePaths(const Matches: TList<TGrepMatch>; Scope: TGrepResultFileScope;
      const ViewRows: array of Integer): TArray<string>;
    function FileCount(const Matches: TList<TGrepMatch>; const ViewRows: array of Integer): Integer;
    property TotalFileCount: Integer read GetTotalFiles;
    property FilteredFileCount: Integer read GetFilteredFiles;
    property TotalMatchCount: Integer read FTotalMatches;
    property Count: Integer read GetCount;
  end;

implementation

uses
  System.StrUtils, System.Generics.Defaults;

constructor TGrepResultView.Create;
begin
  inherited Create;
  FRows := TList<Integer>.Create;
  FSourceRows := TDictionary<Integer, Integer>.Create;
  FGroupCounts := TDictionary<string, Integer>.Create(TIStringComparer.Ordinal);
  FGroupNames := TDictionary<string, string>.Create(TIStringComparer.Ordinal);
  FGroupSources := TDictionary<string, Integer>.Create(TIStringComparer.Ordinal);
  FAllFiles := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
  FFilteredFiles := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
  FResolvedPaths := TDictionary<string, string>.Create(TIStringComparer.Ordinal);
end;

destructor TGrepResultView.Destroy;
begin
  FResolvedPaths.Free;
  FFilteredFiles.Free;
  FAllFiles.Free;
  FGroupSources.Free;
  FGroupCounts.Free;
  FGroupNames.Free;
  FSourceRows.Free;
  FRows.Free;
  inherited;
end;

procedure TGrepResultView.Clear;
begin
  FRows.Clear;
  FSourceRows.Clear;
  FGroupCounts.Clear;
  FGroupNames.Clear;
  FGroupSources.Clear;
  FAllFiles.Clear;
  FFilteredFiles.Clear;
  FResolvedPaths.Clear;
  FTotalMatches := 0;
  FGroupKeys := nil;
end;

function TGrepResultView.GetCount: Integer;
begin
  Result := FRows.Count;
end;

function TGrepResultView.GetTotalFiles: Integer;
begin Result := FAllFiles.Count; end;

function TGrepResultView.GetFilteredFiles: Integer;
begin Result := FFilteredFiles.Count; end;

function TGrepResultView.FirstSourceForGroup(const Key: string): Integer;
var Prefix: string;
begin
  Result := -1;
  Prefix := IntToStr(Ord(FGrouping)) + ':';
  if (FGrouping = grgNone) or (Copy(Key, 1, Length(Prefix)) <> Prefix) then Exit;
  if not FGroupSources.TryGetValue(Copy(Key, Length(Prefix) + 1, MaxInt), Result) then Result := -1;
end;

function TGrepResultView.CollectFiles(const Matches: TList<TGrepMatch>; Scope: TGrepResultFileScope;
  const ViewRows: array of Integer): TDictionary<string, Boolean>;
var I: Integer;
  procedure AddSource(Source: Integer);
  var Path: string;
  begin
    if (Source < 0) or (Source >= Matches.Count) then Exit;
    if Matches[Source].SourcePath = '' then Exit;
    if not FResolvedPaths.TryGetValue(Matches[Source].SourcePath, Path) then
      Path := ExpandFileName(Matches[Source].SourcePath);
    if not Result.ContainsKey(Path) then Result.Add(Path, True);
  end;
begin
  Result := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
  try
    case Scope of
      grfsAll: for I := 0 to Matches.Count - 1 do AddSource(I);
      grfsFiltered: for I := 0 to FRows.Count - 1 do AddSource(FRows[I]);
      grfsRows: for I := 0 to High(ViewRows) do AddSource(SourceIndex(ViewRows[I]));
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TGrepResultView.FilePaths(const Matches: TList<TGrepMatch>; Scope: TGrepResultFileScope;
  const ViewRows: array of Integer): TArray<string>;
var Files: TDictionary<string, Boolean>;
  Comparer: IComparer<string>;
begin
  Files := CollectFiles(Matches, Scope, ViewRows);
  try
    Result := Files.Keys.ToArray;
    Comparer := TIStringComparer.Ordinal;
    TArray.Sort<string>(Result, Comparer);
  finally
    Files.Free;
  end;
end;

function TGrepResultView.FileCount(const Matches: TList<TGrepMatch>; const ViewRows: array of Integer): Integer;
var Files: TDictionary<string, Boolean>;
begin
  Files := CollectFiles(Matches, grfsRows, ViewRows);
  try Result := Files.Count; finally Files.Free; end;
end;

function TGrepResultView.SourceIndex(Row: Integer): Integer;
begin
  if (Row < 0) or (Row >= FRows.Count) then Exit(-1);
  Result := FRows[Row];
end;

function TGrepResultView.RowIndex(Source: Integer): Integer;
begin
  if not FSourceRows.TryGetValue(Source, Result) then Result := -1;
end;

function TGrepResultView.GroupText(Row: Integer): string;
var
  Index, N: Integer;
  Key: string;
begin
  Result := '';
  Index := SourceIndex(Row);
  if (Index < 0) or (Index >= Length(FGroupKeys)) then Exit;
  Key := FGroupKeys[Index];
  if (Key <> '') and FGroupCounts.TryGetValue(Key, N) then
    if N = 1 then Result := Key + ' (1 match)'
    else Result := Format('%s (%d matches)', [Key, N]);
end;

function TGrepResultView.GroupKey(Row: Integer): string;
var Index: Integer;
begin
  Result := '';
  Index := SourceIndex(Row);
  if (FGrouping = grgNone) or (Index < 0) or (Index >= Length(FGroupKeys)) then Exit;
  Result := IntToStr(Ord(FGrouping)) + ':' + UpperCase(FGroupKeys[Index]);
end;

procedure TGrepResultView.Rebuild(const Matches: TList<TGrepMatch>; const Excerpts: TList<string>;
  const Filter: string; Grouping: TGrepResultGrouping);
var
  I, N: Integer;
  Query, Text, Canonical, FullPath: string;
  Match: TGrepMatch;
  Comparer: IComparer<Integer>;
  PathComparer: IComparer<string>;
begin
  if Matches.Count <> Excerpts.Count then
    raise EArgumentException.Create('Every source match must have an excerpt');
  Clear;
  FGrouping := Grouping;
  FTotalMatches := Matches.Count;
  SetLength(FGroupKeys, Matches.Count);
  Query := Trim(Filter);
  for I := 0 to Matches.Count - 1 do
  begin
    Match := Matches[I];
    FullPath := '';
    if (Match.SourcePath <> '') and not FResolvedPaths.TryGetValue(Match.SourcePath, FullPath) then
    begin
      FullPath := ExpandFileName(Match.SourcePath);
      FResolvedPaths.Add(Match.SourcePath, FullPath);
    end;
    if (FullPath <> '') and not FAllFiles.ContainsKey(FullPath) then FAllFiles.Add(FullPath, True);
    if Query <> '' then
    begin
      Text := Match.SourcePath + #10 + Excerpts[I] + #10 +
        IntToStr(Match.Line) + ':' + IntToStr(Match.Column) + #10 +
        IntToStr(Match.ByteOffset) + #10 + '0x' + IntToHex(Match.ByteOffset, 1) +
        #10 + '$' + IntToHex(Match.ByteOffset, 1);
      if not ContainsText(Text, Query) then Continue;
    end;
    case Grouping of
      grgFile: FGroupKeys[I] := Match.SourcePath;
      grgFolder: FGroupKeys[I] := ExcludeTrailingPathDelimiter(ExtractFilePath(Match.SourcePath));
    end;
    if (Grouping = grgFolder) and (FGroupKeys[I] = '') then FGroupKeys[I] := '.';
    FRows.Add(I);
    if (FullPath <> '') and not FFilteredFiles.ContainsKey(FullPath) then FFilteredFiles.Add(FullPath, True);
    if Grouping <> grgNone then
    begin
      if FGroupNames.TryGetValue(FGroupKeys[I], Canonical) then FGroupKeys[I] := Canonical
      else FGroupNames.Add(FGroupKeys[I], FGroupKeys[I]);
      if not FGroupCounts.TryGetValue(FGroupKeys[I], N) then N := 0;
      FGroupCounts.AddOrSetValue(FGroupKeys[I], N + 1);
    end;
  end;
  if Grouping <> grgNone then
  begin
    PathComparer := TIStringComparer.Ordinal;
    Comparer := TComparer<Integer>.Construct(
      function(const Left, Right: Integer): Integer
      begin
        Result := PathComparer.Compare(FGroupKeys[Left], FGroupKeys[Right]);
        if Result <> 0 then Exit;
        Result := PathComparer.Compare(Matches[Left].SourcePath, Matches[Right].SourcePath);
        if Result <> 0 then Exit;
        if Matches[Left].ByteOffset < Matches[Right].ByteOffset then Exit(-1);
        if Matches[Left].ByteOffset > Matches[Right].ByteOffset then Exit(1);
        if Left < Right then Result := -1 else if Left > Right then Result := 1;
      end);
    FRows.Sort(Comparer);
  end;
  for I := 0 to FRows.Count - 1 do
  begin
    FSourceRows.Add(FRows[I], I);
    if (Grouping <> grgNone) and not FGroupSources.ContainsKey(FGroupKeys[FRows[I]]) then
      FGroupSources.Add(FGroupKeys[FRows[I]], FRows[I]);
  end;
end;

end.
