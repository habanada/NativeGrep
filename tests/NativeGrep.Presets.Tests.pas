unit NativeGrep.Presets.Tests;

interface

procedure RunPresetTests(const Dir: string);

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, Winapi.Windows, NativeGrep.Presets;

procedure Check(Value: Boolean; const Name: string);
begin
  if not Value then raise Exception.Create('PRESET FAIL: ' + Name);
end;

procedure ExpectInvalid(const Action: TProc; const Name: string);
begin
  try Action(); except on E: EArgumentException do Exit; end;
  raise Exception.Create('PRESET FAIL: expected rejection of ' + Name);
end;

procedure RunPresetTests(const Dir: string);
var
  Path, Saved: string;
  Store, Other: TGrepPresetStore;
  Settings, Loaded: TStringList;
  Name: string;
  Lock: THandle;
  Busy: Boolean;
begin
  Path := TPath.Combine(Dir, 'presets\SearchPresets.json');
  Store := TGrepPresetStore.Create(Path);
  Settings := TStringList.Create;
  try
    Check(Length(Store.Names) = 0, 'missing file is an empty store');
    Settings.Add('Search.Pattern=(?<name>a=b)');
    Settings.Add('Search.Replacement=${name} $$');
    Settings.Add('Filters.Exclude=');
    Settings.Add('Search.Folder=C:\source');
    Settings.Add('Search.Unicode=Gr' + #$00FC + #$00DF + 'e');
    Store.Save(' Code search ', Settings);
    Check(Length(Store.Names) = 1, 'save trimmed name');
    Loaded := Store.Load('CODE SEARCH');
    try
      Check(Loaded.Count = Settings.Count, 'empty values preserved');
      Check(Loaded.Values['Search.Pattern'] = '(?<name>a=b)', 'equals in pattern preserved');
      Check(Loaded.Values['Search.Replacement'] = '${name} $$', 'replacement references preserved');
      Check(Loaded.IndexOfName('Filters.Exclude') >= 0, 'blank setting remains present');
      Check(Loaded.Values['Search.Unicode'] = 'Gr' + #$00FC + #$00DF + 'e', 'Unicode round trip');
    finally Loaded.Free; end;
    Saved := TFile.ReadAllText(Path, TEncoding.UTF8);
    ExpectInvalid(procedure begin Store.Save('Code search', Settings); end, 'unconfirmed overwrite');
    Check(TFile.ReadAllText(Path, TEncoding.UTF8) = Saved, 'failed save leaves store intact');
    Settings.Values['Search.Pattern'] := 'changed';
    Store.Save('Code search', Settings, True);
    Other := TGrepPresetStore.Create(Path);
    try
      Loaded := Other.Load('Code search');
      try Check(Loaded.Values['Search.Pattern'] = 'changed', 'new store instance reads persisted replacement'); finally Loaded.Free; end;
    finally Other.Free; end;
    ExpectInvalid(procedure begin Store.Save('', Settings); end, 'empty name');
    ExpectInvalid(procedure begin Store.Save('bad' + #10 + 'name', Settings); end, 'control character name');
    Store.Save('Second', Settings);
    Lock := CreateFile(PChar(Path + '.lock'), GENERIC_READ or GENERIC_WRITE, 0, nil,
      OPEN_ALWAYS, FILE_ATTRIBUTE_TEMPORARY or FILE_FLAG_DELETE_ON_CLOSE, 0);
    if Lock = INVALID_HANDLE_VALUE then RaiseLastOSError;
    try
      Busy := False;
      try Store.Save('Busy', Settings); except on E: EInOutError do Busy := True; end;
      Check(Busy, 'concurrent writer is rejected');
    finally CloseHandle(Lock); end;
    Store.Delete('code SEARCH');
    Check(Length(Store.Names) = 1, 'delete one preset retains another');
    ExpectInvalid(procedure begin Store.Delete('missing'); end, 'unknown delete');
    Store.Delete('Second');
    Check(Length(Store.Names) = 0, 'delete last preset');
    for Name in TArray<string>.Create('{', '{"version":2,"presets":[]}',
      '{"version":1,"presets":[{"name":"a","settings":{"x":42}}]}',
      '{"version":1,"presets":[{"name":"a","settings":{"x":"1","X":"2"}}]}',
      '{"version":1,"presets":[{"name":"a","settings":{}},{"name":"A","settings":{}}]}') do
    begin
      TFile.WriteAllText(Path, Name, TEncoding.UTF8);
      ExpectInvalid(procedure begin Store.Names; end, 'invalid store');
      ExpectInvalid(procedure begin Store.Save('Safe', Settings); end, 'write over invalid store');
      Check(TFile.ReadAllText(Path, TEncoding.UTF8) = Name, 'invalid store is never silently overwritten');
    end;
    Check(Length(TDirectory.GetFiles(ExtractFilePath(Path), '*.tmp')) = 0, 'temporary files are cleaned up');
  finally
    Settings.Free;
    Store.Free;
  end;
end;

end.
