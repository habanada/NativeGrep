unit NativeGrep.PathFilters;

interface

uses
  NativeGrep.Types, NativeGrep.Regex;

type
  // Owned by one discovery thread; compiled patterns are never shared with workers.
  TGrepPathFilters = class sealed
  private
    FFileName: TGrepRegexPlan;
    FDirectory: TGrepRegexPlan;
    FMatchLimit, FDepthLimit: Cardinal;
  public
    constructor Create(const Options: TGrepOptions);
    destructor Destroy; override;
    function AcceptFile(const FileName: string): Boolean;
    function ExcludeDirectory(const RelativePath: string): Boolean;
  end;

implementation

uses
  System.SysUtils;

constructor TGrepPathFilters.Create(const Options: TGrepOptions);
var
  Query: TGrepQuery;
begin
  inherited Create;
  FMatchLimit := Options.RegexMatchLimit;
  FDepthLimit := Options.RegexDepthLimit;
  Query := Default(TGrepQuery);
  Query.Mode := gmRegexText;
  Query.Encoding := geUtf8;
  Query.UnicodeCaseFold := True;
  if Options.FileNameRegex <> '' then
  begin
    Query.Text := Options.FileNameRegex;
    FFileName := TGrepRegexPlan.Create(Query);
  end;
  if Options.ExcludeDirectoryRegex <> '' then
  begin
    Query.Text := Options.ExcludeDirectoryRegex;
    FDirectory := TGrepRegexPlan.Create(Query);
  end;
end;

destructor TGrepPathFilters.Destroy;
begin
  FDirectory.Free;
  FFileName.Free;
  inherited;
end;

function TGrepPathFilters.AcceptFile(const FileName: string): Boolean;
begin
  Result := (FFileName = nil) or FFileName.IsMatch(FileName, FMatchLimit, FDepthLimit);
end;

function TGrepPathFilters.ExcludeDirectory(const RelativePath: string): Boolean;
begin
  Result := (FDirectory <> nil) and FDirectory.IsMatch(
    StringReplace(RelativePath, '\', '/', [rfReplaceAll]), FMatchLimit, FDepthLimit);
end;

end.
