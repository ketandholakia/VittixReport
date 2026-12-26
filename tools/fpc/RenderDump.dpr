program RenderDump;

{
  Prepares and exports each report file and writes the results: page count,
  every export command, the exported files, and the recorded pages. Built with
  Delphi and Free Pascal; compare_render.ps1 compares the two outputs.

  Usage: RenderDump LIST_FILE SAMPLE_DATA_JSON OUTPUT_DIR [FIRST STEP]
  LIST_FILE is UTF-8 text with one path per line. Report I writes I.txt (the
  commands), I.html and so on; I is counted from 0001. FIRST and STEP make it
  do only its share, so that several processes can work on one list.

  Files in reports\ get the regression runner's sample data. Other files get
  made-up rows for every field name found in the file.
}

{$APPTYPE CONSOLE}

uses
{$IFDEF FPC}
  Interfaces,
  Vittix.Compat,
  Vittix.Compat.JSON,
  Vittix.Compat.Graphics,
  Fpc.TestSupport,
{$ELSE}
  System.JSON,
  MidasLib,
  Datasnap.DBClient,
  ActiveX, // the SVG exporter reads XML through COM
{$ENDIF}
  System.IOUtils,
  SysUtils,
  Classes,
  Types,
  DB,
  Generics.Collections,
  Graphics,
  Vittix.Report.Model,
  Vittix.Report.Objects,
  Vittix.Report.Serializer,
  Vittix.Report.Engine,
  Vittix.Report.ScriptHost.Adapter,
  Vittix.Report.Export.Commands,
  Vittix.Report.Export.CSV,
  Vittix.Report.Export.HTML,
  Vittix.Report.Export.Text,
  Vittix.Report.Export.XLSX,
  Vittix.Report.Export.VectorPDF;

const
  MaxPageFiles = 6;

function HasPart(const AName: string; const AParts: array of string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(AParts) do
    if Pos(UpperCase(AParts[I]), UpperCase(AName)) > 0 then
      Exit(True);
end;

function FieldTypeFor(const AName: string): TFieldType;
begin
  if HasPart(AName, ['Date']) then
    Result := ftDate
  else if HasPart(AName, ['Price', 'Amount', 'Total', 'Rate', 'Value', 'Freight', 'Sales']) then
    Result := ftCurrency
  else if HasPart(AName, ['Qty', 'Quantity', 'Stock', 'Units', 'Year']) then
    Result := ftInteger
  else
    Result := ftWideString;
end;

{ Every [Name], [DataSet.Name] and "...Field...": "Name" in the file. }
function FieldNames(const AText: string): TStringList;
var
  I, J: Integer;
  Name: string;

  procedure Add(const AName: string);
  var
    K: Integer;
    S: string;
  begin
    S := Copy(AName, LastDelimiter('.', AName) + 1, MaxInt);
    if (S = '') or (Length(S) > 40) or not CharInSet(S[1], ['A'..'Z', 'a'..'z', '_']) then
      Exit;
    for K := 1 to Length(S) do
      if not CharInSet(S[K], ['A'..'Z', 'a'..'z', '_', '0'..'9']) then
        Exit;
    Result.Add(S);
  end;

begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  I := 1;
  while I <= Length(AText) do
  begin
    if AText[I] = '[' then
    begin
      J := Pos(']', AText, I);
      if J > 0 then
        Add(Copy(AText, I + 1, J - I - 1));
    end
    else if (AText[I] = 'F') and (Copy(AText, I, 5) = 'Field') then
    begin
      J := Pos('": "', AText, I);
      if (J > 0) and (J - I < 16) then
      begin
        Name := Copy(AText, J + 4, 41);
        Add(Copy(Name, 1, Pos('"', Name) - 1));
      end;
    end;
    Inc(I);
  end;
end;

function NewDataSet(ANames: TStrings; ARows: Integer): TClientDataSet;
var
  Row, I: Integer;
  F: TField;
begin
  Result := TClientDataSet.Create(nil);
  for I := 0 to ANames.Count - 1 do
    if FieldTypeFor(ANames[I]) = ftWideString then
      Result.FieldDefs.Add(ANames[I], ftWideString, 300)
    else
      Result.FieldDefs.Add(ANames[I], FieldTypeFor(ANames[I]));
  Result.FieldDefs.Add('RowId', ftInteger);
  Result.CreateDataSet;
  for Row := 1 to ARows do
  begin
    Result.Append;
    for I := 0 to ANames.Count - 1 do
    begin
      F := Result.FieldByName(ANames[I]);
      if (Row + I) mod 11 = 0 then
        Continue; // null
      case F.DataType of
        ftDate: F.AsDateTime := EncodeDate(2026, 1 + Row mod 12, 1 + (Row * 7 + I) mod 28);
        ftCurrency: F.AsCurrency := (Row * 137 + I * 11) / 8;
        ftInteger: F.AsInteger := Row * 3 + I;
      else
        // Values repeat, so that groups and master-detail links match.
        if HasPart(ANames[I], ['ID', 'No', 'Code', 'Category', 'Group', 'Name']) then
          F.AsString := Format('%s %d', [ANames[I], (Row - 1) div 4])
        else if Row mod 4 = 1 then
          F.AsString := ANames[I] + ' long text that has to wrap over several ' +
            'lines, with '#$0928#$092E#$0938#$094D#$0924#$0947' '#$20B9'1,250.50, caf'#$E9 +
            ' and the end of row ' + IntToStr(Row)
        else
          F.AsString := Format('%s row %d', [ANames[I], Row]);
      end;
    end;
    Result.FieldByName('RowId').AsInteger := Row;
    Result.Post;
  end;
  Result.First;
end;

{ The FireDAC JSON file the regression runner loads. }
function LoadSampleData(const AFile: string): TClientDataSet;
var
  Root, Table, Col, Values: TJSONObject;
  Cols, Rows: TJSONArray;
  I, J: Integer;
  Kind, Text: string;
  F: TField;
begin
  Result := TClientDataSet.Create(nil);
  Root := TJSONObject.ParseJSONValue(TFile.ReadAllText(AFile, TEncoding.UTF8)) as TJSONObject;
  try
    Table := Root.GetValue('FDBS') as TJSONObject;
    Table := Table.GetValue('Manager') as TJSONObject;
    Table := (Table.GetValue('TableList') as TJSONArray).Items[0] as TJSONObject;
    Cols := Table.GetValue('ColumnList') as TJSONArray;
    Rows := Table.GetValue('RowList') as TJSONArray;
    for I := 0 to Cols.Count - 1 do
    begin
      Col := Cols.Items[I] as TJSONObject;
      Kind := Col.GetValue<string>('DataType', '');
      if Kind = 'Int32' then
        Result.FieldDefs.Add(Col.GetValue<string>('Name', ''), ftInteger)
      else if Kind = 'Currency' then
        Result.FieldDefs.Add(Col.GetValue<string>('Name', ''), ftCurrency)
      else if Kind = 'Date' then
        Result.FieldDefs.Add(Col.GetValue<string>('Name', ''), ftDate)
      else
        Result.FieldDefs.Add(Col.GetValue<string>('Name', ''), ftWideString, 1000);
    end;
    Result.CreateDataSet;
    for I := 0 to Rows.Count - 1 do
    begin
      Values := (Rows.Items[I] as TJSONObject).GetValue('Original') as TJSONObject;
      Result.Append;
      for J := 0 to Result.Fields.Count - 1 do
      begin
        F := Result.Fields[J];
        if Values.GetValue(F.FieldName) = nil then
          Continue;
        Text := Values.GetValue(F.FieldName).Value;
        case F.DataType of
          ftInteger: F.AsInteger := StrToInt(Text);
          ftCurrency: F.AsFloat := StrToFloat(Text, TFormatSettings.Invariant);
          ftDate: F.AsDateTime := EncodeDate(StrToInt(Copy(Text, 1, 4)),
            StrToInt(Copy(Text, 5, 2)), StrToInt(Copy(Text, 7, 2)));
        else
          F.AsString := Text;
        end;
      end;
      Result.Post;
    end;
  finally
    Root.Free;
  end;
  Result.First;
end;

function RectText(const R: TRect): string;
begin
  Result := Format('(%d,%d,%d,%d)', [R.Left, R.Top, R.Right, R.Bottom]);
end;

function StyleText(AStyle: TFontStyles): string;
var
  S: TFontStyle;
begin
  Result := '';
  for S in AStyle do
    Result := Result + IntToStr(Ord(S));
end;

function CommandText(C: TReportExportCommand; const AImageBase: string;
  var AImages: Integer): string;
var
  T: TReportExportTextCommand;
  L: TReportExportLineCommand;
  E: TReportExportEllipseCommand;
  Img: TReportExportImageCommand;
  Run: TReportExportTextRun;
begin
  Result := Format('%d role%d col%d+%d ', [Ord(C.Kind), Ord(C.BandRole),
    C.ColumnIndex, C.ColumnOffset]);
  if C is TReportExportTextCommand then
  begin
    T := TReportExportTextCommand(C);
    Result := Result + RectText(T.Bounds) + Format(' %s %d [%s] %x h%d v%d w%d link=%s "%s"',
      [T.FontName, T.FontSize, StyleText(T.FontStyle), T.FontColor, Ord(T.HAlign),
       Ord(T.VAlign), Ord(T.WordWrap), T.Hyperlink, T.Text]);
    for Run in T.Runs do
      Result := Result + Format(' {%s %d [%s] %x b%d "%s"}', [Run.FontName, Run.FontSize,
        StyleText(Run.FontStyle), Run.FontColor, Ord(Run.IsBreak), Run.Text]);
  end
  else if C is TReportExportLineCommand then
  begin
    L := TReportExportLineCommand(C);
    Result := Result + Format('(%d,%d,%d,%d) %x %d', [L.X1, L.Y1, L.X2, L.Y2, L.Color, L.Width]);
  end
  else if C is TReportExportRectangleCommand then
    Result := Result + RectText(TReportExportRectangleCommand(C).Bounds) +
      Format(' %x %d', [TReportExportRectangleCommand(C).BorderColor,
      TReportExportRectangleCommand(C).BorderWidth])
  else if C is TReportExportFillRectangleCommand then
    Result := Result + RectText(TReportExportFillRectangleCommand(C).Bounds) +
      Format(' %x', [TReportExportFillRectangleCommand(C).FillColor])
  else if C is TReportExportEllipseCommand then
  begin
    E := TReportExportEllipseCommand(C);
    Result := Result + RectText(E.Bounds) + Format(' %x %d %x %d %d', [E.BorderColor,
      E.BorderWidth, E.FillColor, Ord(E.HasFill), Ord(E.HasBorder)]);
  end
  else if C is TReportExportImageCommand then
  begin
    // The image itself goes to a file, which is compared by its pixels.
    Img := TReportExportImageCommand(C);
    Inc(AImages);
    if Length(Img.Bytes) > 0 then
      TFile.WriteAllBytes(Format('%s.%d.img', [AImageBase, AImages]), Img.Bytes)
    else if FileExists(Img.Source) then
      TFile.Copy(Img.Source, Format('%s.%d.img', [AImageBase, AImages]), True);
    Result := Result + RectText(Img.Bounds) + Format(' %s %s s%d c%d p%d',
      [Img.SourceFormat, ExtractFileExt(Img.Source), Ord(Img.Stretch),
       Ord(Img.Center), Ord(Img.Proportional)]);
  end;
end;

procedure DumpReport(const AFile, ABase: string; ASample: TClientDataSet);
var
  Report: TReportModel;
  Engine: TReportEngine;
  Doc: TReportExportDocument;
  Adapter: TReportScriptHostAdapter;
  Fields: TStringList;
  Primary, Extra: TClientDataSet;
  Owned: TObjectList<TClientDataSet>;
  Named: TDictionary<string, TDataSet>;
  Output: TStringList;
  Mark: TReportExportBookmark;
  Stream: TFileStream;
  I, J, Images: Integer;
begin
  Output := TStringList.Create;
  Owned := TObjectList<TClientDataSet>.Create(True);
  Named := TDictionary<string, TDataSet>.Create;
  Adapter := TReportScriptHostAdapter.Create;
  Doc := TReportExportDocument.Create;
  Report := nil;
  Engine := nil;
  Fields := nil;
  try
    try
      Report := TReportSerializer.LoadFromFile(AFile);
      Fields := FieldNames(TFile.ReadAllText(AFile, TEncoding.UTF8));
      if Pos('\reports\', AFile) > 0 then
      begin
        Primary := ASample;
        Primary.First;
      end
      else
      begin
        Primary := NewDataSet(Fields, 40);
        Owned.Add(Primary);
      end;
      for I := 0 to Report.DataSetNames.Count - 1 do
        if not Named.ContainsKey(Report.DataSetNames[I]) then
        begin
          Extra := NewDataSet(Fields, 12);
          Owned.Add(Extra);
          Named.Add(Report.DataSetNames[I], Extra);
        end;

      Engine := TReportEngine.Create(Report, Primary, Named, nil);
      Engine.ExportDocument := Doc;
      Engine.Parameters.Values['ReportTitle'] := 'Parameter title';
      Engine.ScriptEngine.OnObjectBeforePrint := Adapter.EngineObjectBeforePrint;
      Engine.ScriptEngine.OnObjectAfterPrint := Adapter.EngineObjectAfterPrint;
      Engine.Prepare;

      Output.Add(Format('pages %d, export pages %d', [Engine.Pages.Count, Doc.Pages.Count]));
      Images := 0;
      for I := 0 to Doc.Pages.Count - 1 do
      begin
        Output.Add(Format('PAGE %d %dx%d, metafile %dx%d', [I + 1, Doc.Pages[I].Width,
          Doc.Pages[I].Height, Engine.Pages[I].Width, Engine.Pages[I].Height]));
        for J := 0 to Doc.Pages[I].Commands.Count - 1 do
          Output.Add(CommandText(Doc.Pages[I].Commands[J], ABase, Images));
      end;
      for Mark in Doc.Bookmarks do
        Output.Add(Format('BOOKMARK %d %d %d %s', [Mark.Level, Mark.PageIndex, Mark.Y, Mark.Title]));

      for I := 0 to Engine.Pages.Count - 1 do
        if I < MaxPageFiles then
          Engine.Pages[I].SaveToFile(Format('%s.%d.emf', [ABase, I + 1]));

      TReportCSVExporter.ExportToFile(Doc.Pages, ABase + '.csv');
      TReportHTMLExporter.ExportDocument(Doc, ABase + '.html');
      TReportXLSXExporter.ExportToFile(Doc.Pages, ABase + '.xlsx');
      TReportVectorPDFExporter.ExportDocumentAtomic(Doc, ABase + '.pdf');
      Primary.First;
      TReportTextExporter.ExportToFile(Report, Primary, Named, Engine.Parameters, ABase + '.out');
    except
      on E: Exception do
      begin
        Output.Add('EXCEPTION ' + string(E.ClassName) + ': ' + E.Message);
{$IFDEF FPC}
        if E is EAccessViolation then
        begin
          Output.Add(string(BackTraceStrFunc(ExceptAddr)));
          for I := 0 to ExceptFrameCount - 1 do
            Output.Add(string(BackTraceStrFunc(ExceptFrames[I])));
        end;
{$ENDIF}
      end;
    end;
    Output.WriteBOM := True;
    Stream := TFileStream.Create(ABase + '.txt', Classes.fmCreate);
    try
      Output.SaveToStream(Stream, TEncoding.UTF8);
    finally
      Stream.Free;
    end;
  finally
    Fields.Free;
    Engine.Free;
    Doc.Free;
    Report.Free;
    Adapter.Free;
    Named.Free;
    Owned.Free;
    Output.Free;
  end;
end;

var
  Files: TStringDynArray;
  Sample: TClientDataSet;
  I, Step: Integer;
begin
{$IFNDEF FPC}
  CoInitialize(nil);
{$ENDIF}
  Files := TStringDynArray(TFile.ReadAllLines(ParamStr(1), TEncoding.UTF8));
  Sample := LoadSampleData(ParamStr(2));
  try
    I := StrToIntDef(ParamStr(4), 1) - 1;
    Step := StrToIntDef(ParamStr(5), 1);
    while I <= High(Files) do
    begin
      DumpReport(Files[I], IncludeTrailingPathDelimiter(ParamStr(3)) +
        Format('%.4d', [I + 1]), Sample);
      Inc(I, Step);
    end;
  finally
    Sample.Free;
  end;
end.
