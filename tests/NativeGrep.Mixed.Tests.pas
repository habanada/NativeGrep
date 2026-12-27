unit NativeGrep.Mixed.Tests;

interface

procedure RunMixedOracleTests;
procedure RunMixedCorpusTests(const CorpusRoot: string);

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Generics.Collections,
  NativeGrep.Types, NativeGrep.Api, NativeGrep.Filters, NativeGrep.Replace;

type
  TMixedSink = class(TInterfacedObject, IGrepResultSink)
  public
    Matches: TList<TGrepMatch>;
    constructor Create;
    destructor Destroy; override;
    procedure MatchFound(const Match: TGrepMatch);
    procedure ScanError(const SourcePath, ErrorText: string);
  end;

constructor TMixedSink.Create;
begin
  inherited;
  Matches := TList<TGrepMatch>.Create;
end;

destructor TMixedSink.Destroy;
begin
  Matches.Free;
  inherited;
end;

procedure TMixedSink.MatchFound(const Match: TGrepMatch);
begin
  Matches.Add(Match);
end;

procedure TMixedSink.ScanError(const SourcePath, ErrorText: string);
begin
  raise Exception.Create(SourcePath + ': ' + ErrorText);
end;

procedure Require(Value: Boolean; const Context: string);
begin
  if not Value then raise Exception.Create('MIXED FAIL: ' + Context);
end;

function ReferenceOffsets(const Data, Needle: TBytes): TArray<Int64>;
var I, J, Count: Integer;
begin
  Result := nil;
  SetLength(Result, Length(Data));
  Count := 0;
  for I := 0 to Length(Data) - Length(Needle) do
  begin
    J := 0;
    while (J < Length(Needle)) and (Data[I + J] = Needle[J]) do Inc(J);
    if J = Length(Needle) then
    begin
      Result[Count] := I;
      Inc(Count);
    end;
  end;
  SetLength(Result, Count);
end;

procedure CheckMatches(Collected: TMixedSink; const Expected: TArray<Int64>;
  Width: Integer; const Context: string);
var I: Integer;
begin
  Require(Collected.Matches.Count = Length(Expected), Context + ' count');
  for I := 0 to High(Expected) do
  begin
    Require(Collected.Matches[I].ByteOffset = Expected[I], Context + ' offset ' + IntToStr(I));
    Require(Collected.Matches[I].ByteLength = NativeUInt(Width), Context + ' length ' + IntToStr(I));
  end;
end;

procedure RunMixedOracleTests;
const CaseCount = 8192;
var
  CaseId, I, J, N: Integer;
  State: UInt32;
  Data, Needle: TBytes;
  Expected: TArray<Int64>;
  Request: TGrepRequest;
  Stats: TGrepStatistics;
  Collected: TMixedSink;
  Sink: IGrepResultSink;
  Stream: TBytesStream;
  Context: string;

  function NextValue: UInt32;
  begin
    // Xorshift has defined UInt32 arithmetic even with overflow checks enabled.
    State := State xor (State shl 13);
    State := State xor (State shr 17);
    State := State xor (State shl 5);
    Result := State;
  end;

begin
  State := $6E677270;
  Collected := TMixedSink.Create;
  Sink := Collected;
  for CaseId := 0 to CaseCount - 1 do
  begin
    N := NextValue mod 513;
    if CaseId mod 16 = 0 then N := 4090 + Integer(NextValue mod 32);
    SetLength(Data, N);
    SetLength(Needle, 1 + Integer(NextValue mod 24));
    for I := 0 to High(Data) do Data[I] := Ord('A') + Byte(NextValue mod 4);
    for I := 0 to High(Needle) do Needle[I] := Ord('A') + Byte(NextValue mod 4);
    if (Length(Data) >= Length(Needle)) and (CaseId mod 3 <> 0) then
    begin
      J := NextValue mod UInt32(Length(Data) - Length(Needle) + 1);
      if (CaseId mod 16 = 0) and (Length(Data) >= 4094 + Length(Needle)) then J := 4094;
      Move(Needle[0], Data[J], Length(Needle));
    end;
    if CaseId mod 19 = 0 then
    begin
      for I := 0 to High(Data) do Data[I] := Ord('A');
      for I := 0 to High(Needle) do Needle[I] := Ord('A');
    end;
    Expected := ReferenceOffsets(Data, Needle);
    Request := Default(TGrepRequest);
    Request.Query.Mode := gmLiteralBytes;
    Request.Query.Bytes := Needle;
    Request.Options.BufferSize := 4096;
    Request.Options.BinaryPolicy := gbRaw;
    Request.Options.TextPositions := gtpNone;
    Context := 'seed=6E677270 case=' + IntToStr(CaseId);
    Collected.Matches.Clear;
    Stats := TNativeGrep.SearchBytes(Request, Context, Data, Sink);
    Require((Stats.Errors = 0) and (Stats.Matches = Length(Expected)), Context + ' byte statistics');
    CheckMatches(Collected, Expected, Length(Needle), Context + ' bytes');
    Collected.Matches.Clear;
    Stream := TBytesStream.Create(Data);
    try
      Stats := TNativeGrep.SearchStream(Request, Context, Stream, Sink);
      Require((Stats.Errors = 0) and (Stats.Matches = Length(Expected)), Context + ' stream statistics');
      CheckMatches(Collected, Expected, Length(Needle), Context + ' stream');
    finally
      Stream.Free;
    end;
  end;
  Writeln('Mixed oracle: ', CaseCount * 2, ' search cases passed');
end;

procedure CheckParallelFolder(const Folder, NeedleText: string);
var
  Files, Baseline: TArray<string>;
  Data, Needle: TBytes;
  Offsets: TArray<Int64>;
  Expected: TDictionary<string, Boolean>;
  Seen: TDictionary<string, Boolean>;
  Collected: TMixedSink;
  Sink: IGrepResultSink;
  Request: TGrepRequest;
  Stats: TGrepStatistics;
  FileName, Key: string;
  I, Workers: Integer;
  Offset: Int64;
begin
  Require(TDirectory.Exists(Folder), 'parallel folder missing: ' + Folder);
  Files := TDirectory.GetFiles(Folder, '*', TSearchOption.soAllDirectories);
  Needle := TEncoding.ASCII.GetBytes(NeedleText);
  Expected := TDictionary<string, Boolean>.Create;
  Seen := TDictionary<string, Boolean>.Create;
  Collected := TMixedSink.Create;
  Sink := Collected;
  Baseline := nil;
  try
    for FileName in Files do
    begin
      Data := TFile.ReadAllBytes(FileName);
      Offsets := ReferenceOffsets(Data, Needle);
      for Offset in Offsets do
        Expected.Add(UpperCase(ExpandFileName(FileName)) + #9 + IntToStr(Offset), True);
    end;
    for Workers in [1, 4, 8] do
    begin
      Request := Default(TGrepRequest);
      Request.Query.Mode := gmLiteralBytes;
      Request.Query.Bytes := Needle;
      Request.Options.Roots := [Folder];
      Request.Options.Recursive := True;
      Request.Options.IncludeHidden := True;
      Request.Options.BinaryPolicy := gbRaw;
      Request.Options.TextPositions := gtpNone;
      Request.Options.BufferSize := 4096;
      Request.Options.MaxWorkers := Workers;
      Request.Options.WorkQueueCapacity := 2;
      Request.Options.ResultQueueCapacity := 3;
      Request.Options.SortResults := True;
      Seen.Clear;
      Collected.Matches.Clear;
      Stats := TNativeGrep.Search(Request, Sink);
      Require((Stats.Errors = 0) and (Stats.Matches = Expected.Count), Folder + ' parallel count');
      Require(Stats.FilesEnumerated = Length(Files), Folder + ' enumerated file count');
      Require(Collected.Matches.Count = Expected.Count, Folder + ' sink count');
      if Workers = 1 then SetLength(Baseline, Collected.Matches.Count);
      for I := 0 to Collected.Matches.Count - 1 do
      begin
        Key := UpperCase(ExpandFileName(Collected.Matches[I].SourcePath)) + #9 + IntToStr(Collected.Matches[I].ByteOffset);
        Require(Expected.ContainsKey(Key), Folder + ' unexpected match ' + Key);
        Require(not Seen.ContainsKey(Key), Folder + ' duplicate match ' + Key);
        Require(Collected.Matches[I].ByteLength = NativeUInt(Length(Needle)), Folder + ' parallel match length');
        Seen.Add(Key, True);
        if Workers = 1 then Baseline[I] := Key
        else Require(Baseline[I] = Key, Folder + ' sorted order worker=' + IntToStr(Workers));
      end;
    end;
    Writeln('Mixed parallel: ', Length(Files), ' files, 1/4/8 workers: ', Folder);
  finally
    Seen.Free;
    Expected.Free;
  end;
end;

procedure RunMixedCorpusTests(const CorpusRoot: string);
const Needle = 'NG_TEST_2026';
var
  Lines: TStringList;
  Fields, OffsetFields: TArray<string>;
  Expected: TArray<Int64>;
  Root, Path, Relative, Work, CopyPath: string;
  I, J, Width, FileCases, ReplaceCases: Integer;
  Request: TGrepRequest;
  Stats: TGrepStatistics;
  ReplacementStats: TGrepReplaceStatistics;
  Collected: TMixedSink;
  Sink: IGrepResultSink;
  Replacer: TGrepReplacer;
  Original, Changed, Backup, Replacement, ExpectedBytes: TBytes;
  Reference: TMemoryStream;
  Cursor: Integer;
  Guid: TGUID;
begin
  Require(CorpusRoot <> '', 'NATIVEGREP_TEST_CORPUS must point to a generated corpus');
  Root := IncludeTrailingPathDelimiter(ExpandFileName(CorpusRoot));
  Require(TFile.Exists(Root + 'manifest.tsv'), 'corpus manifest missing');
  Lines := TStringList.Create;
  Collected := TMixedSink.Create;
  Sink := Collected;
  Replacer := TGrepReplacer.Create;
  CreateGUID(Guid);
  Work := Root + 'replacement-' + GUIDToString(Guid);
  ForceDirectories(Work);
  FileCases := 0;
  ReplaceCases := 0;
  try
    Lines.LoadFromFile(Root + 'manifest.tsv', TEncoding.UTF8);
    Require((Lines.Count > 1) and (Lines[0] = 'path'#9'mode'#9'bytes'#9'offsets'#9'modifiedUtc'), 'manifest format');
    for I := 1 to Lines.Count - 1 do
    begin
      Fields := Lines[I].Split([#9]);
      Require(Length(Fields) = 5, 'manifest row ' + IntToStr(I));
      Relative := StringReplace(Fields[0], '/', PathDelim, [rfReplaceAll]);
      Path := ExpandFileName(Root + 'generated' + PathDelim + Relative);
      Require(SameText(Copy(Path, 1, Length(Root + 'generated' + PathDelim)), Root + 'generated' + PathDelim), 'manifest path containment');
      Original := TFile.ReadAllBytes(Path);
      Require(Length(Original) = StrToInt64(Fields[2]), Path + ' file size');
      Expected := nil;
      if Fields[3] <> '' then
      begin
        OffsetFields := Fields[3].Split([',']);
        SetLength(Expected, Length(OffsetFields));
        for J := 0 to High(Expected) do Expected[J] := StrToInt64(OffsetFields[J]);
      end;
      Request := Default(TGrepRequest);
      Request.Query.Text := Needle;
      Request.Options.Roots := [Path];
      Request.Options.MaxWorkers := 1;
      Request.Options.BufferSize := 4096;
      Request.Options.BinaryPolicy := gbText;
      Request.Options.TextPositions := gtpNone;
      Width := Length(Needle);
      if Fields[1] = 'bytes' then
      begin
        Request.Query.Mode := gmLiteralBytes;
        Request.Query.Bytes := TEncoding.ASCII.GetBytes(Needle);
        Request.Options.BinaryPolicy := gbRaw;
      end
      else
      begin
        Require(Fields[1] = 'text', 'manifest search mode');
        Request.Query.Mode := gmLiteralText;
        Request.Query.Encoding := geAuto;
        if (Length(Original) >= 2) and (((Original[0] = $FF) and (Original[1] = $FE)) or
          ((Original[0] = $FE) and (Original[1] = $FF))) then Width := Width * 2;
      end;
      Collected.Matches.Clear;
      Stats := TNativeGrep.Search(Request, Sink);
      Require((Stats.Errors = 0) and (Stats.FilesScanned = 1) and (Stats.Matches = Length(Expected)), Path + ' search statistics');
      CheckMatches(Collected, Expected, Width, Path);
      Inc(FileCases);

      // Every 101st input exercises strict size and UTC timestamp boundaries.
      if I mod 101 = 0 then
      begin
        Request.Options.FileSizeFilter := TGrepFileFilters.ParseSizeRange('>' + Fields[2]);
        Collected.Matches.Clear;
        Stats := TNativeGrep.Search(Request, Sink);
        Require((Stats.FilesScanned = 0) and (Stats.Matches = 0) and (Stats.Errors = 0), Path + ' strict size exclusion');
        Request.Options.FileSizeFilter := TGrepFileFilters.ParseSizeRange('=' + Fields[2]);
        Request.Options.ModifiedTimeFilter := TGrepFileFilters.ParseTimeRange(Fields[4], Fields[4]);
        Stats := TNativeGrep.Search(Request, Sink);
        Require((Stats.Errors = 0) and (Stats.FilesScanned = 1) and (Stats.Matches = Length(Expected)), Path + ' exact size and timestamp inclusion');
        Request.Options.FileSizeFilter := Default(TGrepFilterRange);
        Request.Options.ModifiedTimeFilter := Default(TGrepFilterRange);
      end;

      // Work only on an independent byte-for-byte copy, never on corpus originals.
      if (I mod 97 = 0) and (Length(Expected) > 0) then
      begin
        CopyPath := Work + PathDelim + IntToStr(I) + '.dat';
        TFile.Copy(Path, CopyPath);
        Request.Options.Roots := [CopyPath];
        Collected.Matches.Clear;
        TNativeGrep.Search(Request, Sink);
        if Request.Query.Mode = gmLiteralBytes then
          ReplacementStats := Replacer.ReplaceBytes(Request, Collected.Matches.ToArray, TEncoding.ASCII.GetBytes('REPLACED'))
        else ReplacementStats := Replacer.ReplaceText(Request, Collected.Matches.ToArray, 'REPLACED');
        Require((ReplacementStats.Errors = 0) and not ReplacementStats.Failed and not ReplacementStats.Cancelled and
          (ReplacementStats.FilesChanged = 1) and (ReplacementStats.MatchesReplaced = Length(Expected)) and
          (ReplacementStats.BackupsCreated = 1), CopyPath + ' replacement statistics');
        Changed := TFile.ReadAllBytes(CopyPath);
        Require(Length(Changed) = Length(Original) - Length(Expected) * (Width - (Width div Length(Needle)) * 8), CopyPath + ' replacement byte size');
        if Request.Query.Mode = gmLiteralBytes then Replacement := TEncoding.ASCII.GetBytes('REPLACED')
        else if Width = Length(Needle) then Replacement := TEncoding.UTF8.GetBytes('REPLACED')
        else if Original[0] = $FF then Replacement := TEncoding.Unicode.GetBytes('REPLACED')
        else Replacement := TEncoding.BigEndianUnicode.GetBytes('REPLACED');
        Reference := TMemoryStream.Create;
        try
          Cursor := 0;
          for J := 0 to High(Expected) do
          begin
            if Expected[J] > Cursor then Reference.WriteBuffer(Original[Cursor], Expected[J] - Cursor);
            Reference.WriteBuffer(Replacement[0], Length(Replacement));
            Cursor := Expected[J] + Width;
          end;
          if Cursor < Length(Original) then Reference.WriteBuffer(Original[Cursor], Length(Original) - Cursor);
          SetLength(ExpectedBytes, Reference.Size);
          Reference.Position := 0;
          if Length(ExpectedBytes) > 0 then Reference.ReadBuffer(ExpectedBytes[0], Length(ExpectedBytes));
        finally
          Reference.Free;
        end;
        Require((Length(Changed) = Length(ExpectedBytes)) and CompareMem(Pointer(Changed), Pointer(ExpectedBytes), Length(Changed)), CopyPath + ' exact replacement bytes');
        Backup := TFile.ReadAllBytes(CopyPath + '.bak');
        Require((Length(Backup) = Length(Original)) and CompareMem(Pointer(Backup), Pointer(Original), Length(Original)), CopyPath + ' backup bytes');
        Backup := TFile.ReadAllBytes(Path);
        Require((Length(Backup) = Length(Original)) and CompareMem(Pointer(Backup), Pointer(Original), Length(Original)), Path + ' original unchanged');
        Collected.Matches.Clear;
        Stats := TNativeGrep.Search(Request, Sink);
        Require((Stats.Matches = 0) and (Stats.Errors = 0), CopyPath + ' replaced marker absent');
        Inc(ReplaceCases);
      end;
    end;
    CheckParallelFolder(Root + 'generated', Needle);
    if TDirectory.Exists(Root + 'samples') then CheckParallelFolder(Root + 'samples', 'class');
    Writeln('Mixed corpus: ', FileCases, ' files, ', ReplaceCases, ' copy replacement cases passed');
  finally
    // Keep replacement outputs and backups for inspection; each run has its own directory.
    Replacer.Free;
    Lines.Free;
  end;
end;

end.
