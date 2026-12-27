unit NativeGrep.PathFilters.Tests;

interface

procedure RunPathFilterTests(const Dir: string);

implementation

uses
  System.SysUtils, System.IOUtils, System.Generics.Collections,
  NativeGrep.Types, NativeGrep.Files, NativeGrep.PathFilters;

procedure Check(Value: Boolean; const Name: string);
begin
  if not Value then raise Exception.Create('PATH FILTER FAIL: ' + Name);
end;

procedure RunPathFilterTests(const Dir: string);
var
  Root: string;
  Options: TGrepOptions;
  Found: TList<string>;
  Rejected: Boolean;
  Paths: TGrepPathFilters;

  procedure Enumerate;
  begin
    Found.Clear;
    TGrepFileEnumerator.Execute(Options,
      function: Boolean begin Result := False; end,
      procedure(Path: string) begin Found.Add(Path); end,
      procedure(Path, Error: string) begin raise Exception.Create(Path + ': ' + Error); end);
  end;

begin
  if not FileExists(ExtractFilePath(ParamStr(0)) + 'pcre2-8.dll') then
  begin
    Writeln('Path regex tests: SKIPPED (PCRE2 DLL missing)');
    Exit;
  end;
  Root := TPath.Combine(Dir, 'path-filters');
  ForceDirectories(Root + '\src\build');
  ForceDirectories(Root + '\vendor\deep');
  TFile.WriteAllText(Root + '\main.PAS', 'TODO');
  TFile.WriteAllText(Root + '\notes.txt', 'TODO');
  TFile.WriteAllText(Root + '\src\unit.pas', 'TODO');
  TFile.WriteAllText(Root + '\src\skip.pas', 'TODO');
  TFile.WriteAllText(Root + '\src\build\generated.pas', 'TODO');
  TFile.WriteAllText(Root + '\vendor\deep\library.pas', 'TODO');
  Options := Default(TGrepOptions);
  Options.Roots := [Root];
  Options.Recursive := True;
  Options.FileNameRegex := '\.pas$';
  Options.ExcludeDirectoryRegex := '(^|/)(build|vendor)(/|$)';
  Found := TList<string>.Create;
  try
    Enumerate;
    Check(Found.Count = 3, 'case-insensitive names and pruned directories');
    Check(Found.Contains(Root + '\main.PAS'), 'uppercase extension included');
    Check(Found.Contains(Root + '\src\unit.pas'), 'nested nonexcluded file included');
    Options.FileNameRegex := '(?-i)\.pas$';
    Enumerate;
    Check(Found.Count = 2, 'inline case-sensitive override');
    Options.FileNameRegex := '\.pas$';
    Options.Excludes := ['skip.*'];
    Enumerate;
    Check(Found.Count = 2, 'regex intersects glob exclusions');
    Options.Includes := ['main.*'];
    Enumerate;
    Check(Found.Count = 1, 'regex intersects glob inclusions');
    Options.Roots := [Root + '\notes.txt'];
    Enumerate;
    Check(Found.Count = 0, 'explicit file rejected by name regex');
    Options.Includes := nil;
    Options.Roots := [Root];
    Options.FileNameRegex := '^src/';
    Enumerate;
    Check(Found.Count = 0, 'file regex sees basename only');
    Options.FileNameRegex := '\.pas$';
    Options.Roots := [Root + '\vendor'];
    Enumerate;
    Check(Found.Count = 1, 'explicit search root is retained');
    Paths := TGrepPathFilters.Create(Options);
    try
      Check(Paths.ExcludeDirectory('src\build'), 'directory separator normalization');
      Check(not Paths.ExcludeDirectory('builder'), 'directory regex boundary');
    finally
      Paths.Free;
    end;
    Options.FileNameRegex := '[';
    Rejected := False;
    try Enumerate; except on E: EArgumentException do Rejected := True; end;
    Check(Rejected, 'invalid name pattern rejected');
    Options.FileNameRegex := '';
    Options.ExcludeDirectoryRegex := '[';
    Rejected := False;
    try Enumerate; except on E: EArgumentException do Rejected := True; end;
    Check(Rejected, 'invalid directory pattern rejected');
  finally
    Found.Free;
  end;
end;

end.
