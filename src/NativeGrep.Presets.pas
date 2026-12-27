unit NativeGrep.Presets;

interface

uses
  System.SysUtils, System.Classes, System.JSON;

type
  // Versioned storage for named string settings; preset names are never file paths.
  TGrepPresetStore = class sealed
  private
    FPath: string;
    function ReadDocument: TJSONObject;
    procedure WriteDocument(Document: TJSONObject);
    function FindPreset(Document: TJSONObject; const Name: string): Integer;
    function LockStore: THandle;
    class function CheckedName(const Name: string): string; static;
  public
    constructor Create(const Path: string);
    function Names: TArray<string>;
    function Load(const Name: string): TStringList;
    procedure Save(const Name: string; Settings: TStrings; Overwrite: Boolean = False);
    procedure Delete(const Name: string);
  end;

implementation

uses
  System.IOUtils, Winapi.Windows, System.Generics.Collections, System.Generics.Defaults;

constructor TGrepPresetStore.Create(const Path: string);
begin
  inherited Create;
  if Trim(Path) = '' then raise EArgumentException.Create('Preset store path is empty');
  FPath := ExpandFileName(Path);
end;

class function TGrepPresetStore.CheckedName(const Name: string): string;
var
  C: Char;
begin
  Result := Trim(Name);
  if (Result = '') or (Length(Result) > 80) then
    raise EArgumentException.Create('Preset names must contain 1 to 80 characters');
  for C in Result do
    if Ord(C) < 32 then raise EArgumentException.Create('Preset names must not contain control characters');
end;

function PresetArray(Document: TJSONObject): TJSONArray;
begin
  Result := Document.GetValue('presets') as TJSONArray;
end;

function ValidSettingKey(const Key: string): Boolean;
var
  C: Char;
begin
  Result := (Key <> '') and (Length(Key) <= 128);
  if not Result then Exit;
  for C in Key do
    if not CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) then Exit(False);
end;

function TGrepPresetStore.ReadDocument: TJSONObject;
var
  Stream: TFileStream;
  Data: TBytes;
  Value: TJSONValue;
  Version, PresetName: TJSONValue;
  Presets: TJSONArray;
  Entry, Settings: TJSONObject;
  Seen: TDictionary<string, Boolean>;
  Keys: TDictionary<string, Boolean>;
  I, J: Integer;
  Name, Json: string;
begin
  if not FileExists(FPath) then
  begin
    Result := TJSONObject.Create;
    Result.AddPair('version', TJSONNumber.Create(1));
    Result.AddPair('presets', TJSONArray.Create);
    Exit;
  end;
  Stream := TFileStream.Create(FPath, fmOpenRead or fmShareDenyWrite);
  try
    if Stream.Size > 4 * 1024 * 1024 then raise EArgumentException.Create('Preset store exceeds 4 MiB');
    SetLength(Data, Integer(Stream.Size));
    if Length(Data) > 0 then Stream.ReadBuffer(Data[0], Length(Data));
  finally
    Stream.Free;
  end;
  if not TEncoding.UTF8.IsBufferValid(Data) then raise EArgumentException.Create('Preset store is not valid UTF-8');
  Json := TEncoding.UTF8.GetString(Data);
  if (Json <> '') and (Json[1] = #$FEFF) then System.Delete(Json, 1, 1);
  Value := TJSONObject.ParseJSONValue(Json);
  if not (Value is TJSONObject) then
  begin
    Value.Free;
    raise EArgumentException.Create('Invalid preset store JSON');
  end;
  Result := TJSONObject(Value);
  try
    if Result.Count <> 2 then raise EArgumentException.Create('Invalid preset store fields');
    Version := Result.GetValue('version');
    if not (Version is TJSONNumber) or (Version.Value <> '1') then
      raise EArgumentException.Create('Unsupported preset store version');
    if not (Result.GetValue('presets') is TJSONArray) then
      raise EArgumentException.Create('Invalid preset array');
    Presets := PresetArray(Result);
    if Presets.Count > 256 then raise EArgumentException.Create('Preset store exceeds 256 entries');
    Seen := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
    try
      for I := 0 to Presets.Count - 1 do
      begin
        if not (Presets.Items[I] is TJSONObject) then raise EArgumentException.Create('Invalid preset entry');
        Entry := TJSONObject(Presets.Items[I]);
        if Entry.Count <> 2 then raise EArgumentException.Create('Invalid preset entry fields');
        PresetName := Entry.GetValue('name');
        if not (PresetName is TJSONString) then raise EArgumentException.Create('Invalid preset name');
        Name := CheckedName(PresetName.Value);
        if Seen.ContainsKey(Name) then raise EArgumentException.Create('Duplicate preset name: ' + Name);
        Seen.Add(Name, True);
        if not (Entry.GetValue('settings') is TJSONObject) then raise EArgumentException.Create('Invalid preset settings');
        Settings := TJSONObject(Entry.GetValue('settings'));
        if Settings.Count > 256 then raise EArgumentException.Create('Preset has too many settings');
        Keys := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
        try
          for J := 0 to Settings.Count - 1 do
          begin
            Name := Settings.Pairs[J].JsonString.Value;
            if not ValidSettingKey(Name) or Keys.ContainsKey(Name) or
              not (Settings.Pairs[J].JsonValue is TJSONString) then
              raise EArgumentException.Create('Invalid or duplicate preset setting');
            Keys.Add(Name, True);
          end;
        finally
          Keys.Free;
        end;
      end;
    finally
      Seen.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TGrepPresetStore.FindPreset(Document: TJSONObject; const Name: string): Integer;
var
  I: Integer;
  Presets: TJSONArray;
  Comparer: IEqualityComparer<string>;
begin
  Presets := PresetArray(Document);
  Comparer := TIStringComparer.Ordinal;
  for I := 0 to Presets.Count - 1 do
    if Comparer.Equals(Trim(TJSONObject(Presets.Items[I]).GetValue('name').Value), Name) then Exit(I);
  Result := -1;
end;

function TGrepPresetStore.LockStore: THandle;
begin
  ForceDirectories(ExtractFilePath(FPath));
  Result := CreateFile(PChar(FPath + '.lock'), GENERIC_READ or GENERIC_WRITE, 0, nil,
    OPEN_ALWAYS, FILE_ATTRIBUTE_TEMPORARY or FILE_FLAG_DELETE_ON_CLOSE, 0);
  if Result = INVALID_HANDLE_VALUE then
    raise EInOutError.Create('Preset store is busy or cannot be written');
end;

procedure TGrepPresetStore.WriteDocument(Document: TJSONObject);
var
  Id: TGUID;
  Temp: string;
  Data: TBytes;
  Stream: TFileStream;
begin
  Data := TEncoding.UTF8.GetBytes(Document.ToJSON);
  if Length(Data) > 4 * 1024 * 1024 then raise EArgumentException.Create('Preset store exceeds 4 MiB');
  if CreateGUID(Id) <> 0 then raise EInvalidOpException.Create('Cannot create preset temporary name');
  Temp := FPath + '.' + GUIDToString(Id) + '.tmp';
  try
    Stream := TFileStream.Create(Temp, fmCreate);
    try
      if Length(Data) > 0 then Stream.WriteBuffer(Data[0], Length(Data));
      if not FlushFileBuffers(Stream.Handle) then RaiseLastOSError;
    finally
      Stream.Free;
    end;
    if not MoveFileEx(PChar(Temp), PChar(FPath), MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then RaiseLastOSError;
  finally
    if FileExists(Temp) then Winapi.Windows.DeleteFile(PChar(Temp));
  end;
end;

function TGrepPresetStore.Names: TArray<string>;
var
  Document: TJSONObject;
  List: TStringList;
  I: Integer;
begin
  Document := ReadDocument;
  try
    List := TStringList.Create;
    try
      List.Sorted := True;
      for I := 0 to PresetArray(Document).Count - 1 do
        List.Add(TJSONObject(PresetArray(Document).Items[I]).GetValue('name').Value);
      Result := List.ToStringArray;
    finally
      List.Free;
    end;
  finally
    Document.Free;
  end;
end;

function TGrepPresetStore.Load(const Name: string): TStringList;
var
  Document, Settings: TJSONObject;
  Index, I: Integer;
begin
  Document := ReadDocument;
  try
    Index := FindPreset(Document, CheckedName(Name));
    if Index < 0 then raise EArgumentException.Create('Unknown search preset: ' + Name);
    Settings := TJSONObject(TJSONObject(PresetArray(Document).Items[Index]).GetValue('settings'));
    Result := TStringList.Create;
    try
      for I := 0 to Settings.Count - 1 do
        Result.Add(Settings.Pairs[I].JsonString.Value + '=' + Settings.Pairs[I].JsonValue.Value);
    except
      Result.Free;
      raise;
    end;
  finally
    Document.Free;
  end;
end;

procedure TGrepPresetStore.Save(const Name: string; Settings: TStrings; Overwrite: Boolean);
var
  Document, Entry, Values: TJSONObject;
  Canonical, Key: string;
  Index, I, J: Integer;
  Lock: THandle;
begin
  Canonical := CheckedName(Name);
  if Settings = nil then raise EArgumentNilException.Create('Settings');
  if Settings.Count > 256 then raise EArgumentException.Create('Preset has too many settings');
  Lock := LockStore;
  try
    Document := ReadDocument;
    try
      Index := FindPreset(Document, Canonical);
      if (Index >= 0) and not Overwrite then raise EArgumentException.Create('Search preset already exists: ' + Canonical);
      if (Index < 0) and (PresetArray(Document).Count >= 256) then raise EArgumentException.Create('At most 256 presets are supported');
      Entry := TJSONObject.Create;
      try
        Entry.AddPair('name', Canonical);
        Values := TJSONObject.Create;
        Entry.AddPair('settings', Values);
        for I := 0 to Settings.Count - 1 do
        begin
          Key := Settings.Names[I];
          if not ValidSettingKey(Key) then raise EArgumentException.Create('Invalid preset key');
          for J := 0 to I - 1 do
            if SameText(Settings.Names[J], Key) then raise EArgumentException.Create('Duplicate preset key');
          Values.AddPair(Key, Settings.ValueFromIndex[I]);
        end;
        if Index >= 0 then PresetArray(Document).Remove(Index).Free;
        PresetArray(Document).AddElement(Entry);
        Entry := nil;
        WriteDocument(Document);
      finally
        Entry.Free;
      end;
    finally
      Document.Free;
    end;
  finally
    CloseHandle(Lock);
  end;
end;

procedure TGrepPresetStore.Delete(const Name: string);
var
  Document: TJSONObject;
  Index: Integer;
  Lock: THandle;
begin
  Lock := LockStore;
  try
    Document := ReadDocument;
    try
      Index := FindPreset(Document, CheckedName(Name));
      if Index < 0 then raise EArgumentException.Create('Unknown search preset: ' + Name);
      PresetArray(Document).Remove(Index).Free;
      WriteDocument(Document);
    finally
      Document.Free;
    end;
  finally
    CloseHandle(Lock);
  end;
end;

end.
