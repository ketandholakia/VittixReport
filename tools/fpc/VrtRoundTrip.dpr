program VrtRoundTrip;

{
  Loads each report file and writes what this compiler saves for it, plus the
  load diagnostics. Built with Delphi and Free Pascal; compare_vrt.ps1 compares
  the two outputs byte by byte.

  Usage: VrtRoundTrip LIST_FILE OUTPUT_DIR
  LIST_FILE is UTF-8 text with one path per line. Outputs are 0001.txt, ...
}

{$APPTYPE CONSOLE}

uses
{$IFDEF FPC}
  Interfaces,
  Vittix.Compat,
{$ENDIF}
  System.IOUtils,
  SysUtils,
  Classes,
  Types,
  Graphics,
  Vittix.Report.Objects,
  Vittix.Report.Bands,
  Vittix.Report.Model,
  Vittix.Report.LoadResult,
  Vittix.Report.Serializer;

function CaseOutput(const AFile: string): string;
var
  First, Second: TReportLoadResult;
  Saved: string;
  I: Integer;
  Copied: TArray<TReportObject>;

  procedure AddImages(AObj: TReportObject);
  var
    J: Integer;
  begin
    if AObj is TReportImageObject then
      if TReportImageObject(AObj).Picture.Graphic = nil then
        Result := Result + 'image ' + AObj.Name + ' empty'#13#10
      else
        Result := Result + Format('image %s %dx%d'#13#10, [AObj.Name,
          TReportImageObject(AObj).Picture.Width,
          TReportImageObject(AObj).Picture.Height]);
    if AObj is TReportBand then
      for J := 0 to TReportBand(AObj).Children.Count - 1 do
        AddImages(TReportBand(AObj).Children[J]);
  end;

begin
  Result := '';
  First := TReportSerializer.LoadFromFileEx(AFile);
  try
    for I := 0 to First.Diagnostics.Count - 1 do
      Result := Result + First.Diagnostics[I].ToString + #13#10;
    if First.Model = nil then
      Exit(Result + 'no model'#13#10);
    for I := 0 to First.Model.Objects.Count - 1 do
      AddImages(First.Model.Objects[I]);
    Saved := TReportSerializer.SaveToJSON(First.Model);
    Result := Result + Saved + #13#10;

    // The default load drops unknown objects; this one must keep them.
    Second := TReportSerializer.LoadFromJSONEx(
      TFile.ReadAllText(AFile, TEncoding.UTF8), False);
    try
      if Second.Model <> nil then
      begin
        Result := Result + 'not strict'#13#10;
        for I := 0 to Second.Diagnostics.Count - 1 do
          Result := Result + Second.Diagnostics[I].ToString + #13#10;
        if TReportSerializer.SaveToJSON(Second.Model) <> Saved then
          Result := Result + TReportSerializer.SaveToJSON(Second.Model) + #13#10;
      end;
    finally
      Second.Free;
    end;

    // A second pass must not change the file again.
    Second := TReportSerializer.LoadFromJSONEx(Saved);
    try
      if (Second.Model = nil) or
         (TReportSerializer.SaveToJSON(Second.Model) <> Saved) then
        Result := Result + 'SECOND SAVE DIFFERS'#13#10;
    finally
      Second.Free;
    end;

    // The clipboard text uses the compact, escaped form.
    SetLength(Copied, First.Model.Objects.Count);
    for I := 0 to High(Copied) do
      Copied[I] := First.Model.Objects[I];
    Result := Result + TReportSerializer.SerializeObjectListToJSON(Copied);
  finally
    First.Free;
  end;
end;

var
  Files: TStringDynArray;
  Text: string;
  I: Integer;
begin
  Files := TStringDynArray(TFile.ReadAllLines(ParamStr(1), TEncoding.UTF8));
  for I := 0 to High(Files) do
  begin
    try
      Text := CaseOutput(Files[I]);
    except
      on E: Exception do
        Text := 'EXCEPTION ' + string(E.ClassName) + ': ' + E.Message;
    end;
    TFile.WriteAllText(IncludeTrailingPathDelimiter(ParamStr(2)) +
      Format('%.4d.txt', [I + 1]), Text, TEncoding.UTF8);
  end;
  WriteLn(Length(Files), ' files');
end.
