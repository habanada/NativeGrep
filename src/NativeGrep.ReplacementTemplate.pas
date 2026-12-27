unit NativeGrep.ReplacementTemplate;

interface

uses
  System.SysUtils, System.Classes, NativeGrep.Types;

type
  TGrepReplacementToken = record
    CaptureIndex: Integer;
    LiteralBytes: TBytes;
  end;

  TGrepReplacementTemplate = class sealed
  private
    FTokens: TArray<TGrepReplacementToken>;
  public
    constructor Create(const Query: TGrepQuery; const Template: string);
    procedure WriteTo(Source, Target: TStream; const Match: TGrepMatch;
      const Cancellation: IGrepCancellation);
  end;

implementation

uses
  System.Generics.Collections, NativeGrep.Regex;

constructor TGrepReplacementTemplate.Create(const Query: TGrepQuery; const Template: string);
var
  Plan: TGrepRegexPlan;
  Tokens: TList<TGrepReplacementToken>;
  Literal: TStringBuilder;
  Token: TGrepReplacementToken;
  I, Start, Index: Integer;
  Name: string;

  procedure FlushLiteral;
  begin
    if Literal.Length = 0 then Exit;
    Token := Default(TGrepReplacementToken);
    Token.CaptureIndex := -1;
    Token.LiteralBytes := TEncoding.UTF8.GetBytes(Literal.ToString);
    Tokens.Add(Token);
    Literal.Clear;
  end;

begin
  inherited Create;
  if Query.Mode <> gmRegexText then
    raise EArgumentException.Create('Capture replacement requires a regex search');
  Plan := TGrepRegexPlan.Create(Query);
  try
    Tokens := TList<TGrepReplacementToken>.Create;
    try
      Literal := TStringBuilder.Create;
      try
        I := 1;
        while I <= Length(Template) do
        begin
          if Template[I] <> '$' then
          begin
            Literal.Append(Template[I]);
            Inc(I);
            Continue;
          end;
          Inc(I);
          if I > Length(Template) then
            raise EArgumentException.Create('Trailing $ in replacement; use $$ for a literal dollar');
          if Template[I] = '$' then
          begin
            Literal.Append('$');
            Inc(I);
            Continue;
          end;
          FlushLiteral;
          if Template[I] = '{' then
          begin
            Inc(I);
            Start := I;
            while (I <= Length(Template)) and (Template[I] <> '}') do Inc(I);
            if (I > Length(Template)) or (I = Start) then
              raise EArgumentException.Create('Unclosed or empty ${...} replacement reference');
            Name := Copy(Template, Start, I - Start);
            Inc(I);
          end
          else
          begin
            Start := I;
            while (I <= Length(Template)) and CharInSet(Template[I], ['0'..'9']) do Inc(I);
            if I = Start then
              raise EArgumentException.Create('Expected $N, ${N}, ${name} or $$ in replacement');
            Name := Copy(Template, Start, I - Start);
          end;
          if CharInSet(Name[1], ['0'..'9']) then
          begin
            for Start := 1 to Length(Name) do
              if not CharInSet(Name[Start], ['0'..'9']) then
                raise EArgumentException.Create('Invalid numeric capture reference: ' + Name);
            if not TryStrToInt(Name, Index) or (Index < 0) or (Index > Plan.CaptureCount) then
              raise EArgumentException.Create('Unknown capture number: ' + Name);
          end
          else Index := Plan.CaptureIndex(Name);
          Token := Default(TGrepReplacementToken);
          Token.CaptureIndex := Index;
          Tokens.Add(Token);
        end;
        FlushLiteral;
        FTokens := Tokens.ToArray;
      finally
        Literal.Free;
      end;
    finally
      Tokens.Free;
    end;
  finally
    Plan.Free;
  end;
end;

procedure TGrepReplacementTemplate.WriteTo(Source, Target: TStream; const Match: TGrepMatch;
  const Cancellation: IGrepCancellation);
var
  Token: TGrepReplacementToken;
  Capture: TGrepCapture;
  Offset, Remaining: Int64;
  Buffer: array[0..65535] of Byte;
  N: Integer;
begin
  for Token in FTokens do
  begin
    if (Cancellation <> nil) and Cancellation.IsCancellationRequested then
      raise EAbort.Create('Replace cancelled');
    if Token.CaptureIndex < 0 then
    begin
      if Length(Token.LiteralBytes) > 0 then
        Target.WriteBuffer(Token.LiteralBytes[0], Length(Token.LiteralBytes));
      Continue;
    end;
    if Token.CaptureIndex = 0 then
    begin
      Offset := Match.ByteOffset;
      Remaining := Int64(Match.ByteLength);
    end
    else
    begin
      if Token.CaptureIndex > Length(Match.Captures) then
        raise EInvalidOpException.Create('Missing validated capture data');
      Capture := Match.Captures[Token.CaptureIndex - 1];
      if not Capture.Matched then Continue;
      Offset := Capture.ByteOffset;
      Remaining := Int64(Capture.ByteLength);
    end;
    if (Offset < 0) or (Offset > Source.Size) or (Remaining < 0) or
      (Remaining > Source.Size - Offset) then
      raise EInvalidOpException.Create('Capture is outside the source file');
    Source.Position := Offset;
    while Remaining > 0 do
    begin
      if (Cancellation <> nil) and Cancellation.IsCancellationRequested then
        raise EAbort.Create('Replace cancelled');
      N := SizeOf(Buffer);
      if Remaining < N then N := Integer(Remaining);
      Source.ReadBuffer(Buffer, N);
      Target.WriteBuffer(Buffer, N);
      Dec(Remaining, N);
    end;
  end;
end;

end.
