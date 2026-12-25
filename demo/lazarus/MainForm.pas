unit MainForm;

{
  Small VittixReport demo for Lazarus: two reports from ..\vrt on the SQLite
  database in ..\db, read through SQLdb.
}

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Dialogs, DB, SQLDB,
  SQLite3Conn, Vittix.Report.Component, Vittix.Report.UserDataSet,
  Vittix.Report.Context;

type
  TDemoForm = class(TForm)
    ReportList: TListBox;
    PreviewButton: TButton;
    PrintButton: TButton;
    ExportButton: TButton;
    Messages: TMemo;
    SaveDialog: TSaveDialog;
    Connection: TSQLite3Connection;
    Transaction: TSQLTransaction;
    Query: TSQLQuery;
    // The reports look for a data set with this name.
    MainData: TVittixUserDataSet;
    Report: TVittixReport;
    procedure FormCreate(Sender: TObject);
    procedure PreviewButtonClick(Sender: TObject);
    procedure PrintButtonClick(Sender: TObject);
    procedure ExportButtonClick(Sender: TObject);
    procedure ReportDiagnostic(Sender: TObject;
      const ADiagnostic: TReportDiagnostic);
  private
    procedure OpenReport;
    procedure ExportTo(const AFileName: UnicodeString);
  public
    // Writes each report in every format to AFolder; returns the exit code.
    function ExportEverything(const AFolder: string): Integer;
  end;

var
  DemoForm: TDemoForm;

implementation

uses
  SQLite3Dyn;

{$R *.lfm}

type
  TDemoReport = record
    Title, FileName, SQL: string;
  end;

const
  DemoReports: array[0..1] of TDemoReport = (
    (Title: 'Customer list'; FileName: 'simple_list.vrt';
     SQL: 'SELECT id AS CustomerID, name AS CompanyName, email AS ContactName,'
       + ' city AS City, ''India'' AS Country, phone AS Phone'
       + ' FROM customers ORDER BY id'),
    (Title: 'Sales by category'; FileName: 'category_sales.vrt';
     SQL: 'SELECT c.name AS CategoryName, COUNT(DISTINCT i.id) AS ProductCount,'
       + ' COUNT(DISTINCT s.invoice_id) AS OrderCount,'
       + ' SUM(s.amount) AS TotalRevenue'
       + ' FROM categories c JOIN items i ON i.category_id = c.id'
       + ' JOIN sales_invoice_items s ON s.item_id = i.id'
       + ' GROUP BY c.name ORDER BY TotalRevenue DESC'));

function DemoFolder: string;
begin
  Result := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..' + PathDelim);
end;

procedure TDemoForm.FormCreate(Sender: TObject);
var
  Demo: TDemoReport;
begin
  // Windows 10 and later include SQLite under this name.
  if not FileExists(ExtractFilePath(ParamStr(0)) + 'sqlite3.dll') then
    SQLiteDefaultLibrary := 'winsqlite3.dll';
  Connection.DatabaseName := DemoFolder + 'db' + PathDelim + 'vittixreportdemodb.db';
  Report.RegisterUserDataSet(MainData);
  for Demo in DemoReports do
    ReportList.Items.Add(Demo.Title);
  ReportList.ItemIndex := 0;
end;

procedure TDemoForm.OpenReport;
begin
  Messages.Clear;
  Query.Close;
  Query.SQL.Text := DemoReports[ReportList.ItemIndex].SQL;
  Query.Open;
  Report.LoadFromFile(UnicodeString(DemoFolder + 'vrt' + PathDelim
    + DemoReports[ReportList.ItemIndex].FileName));
end;

procedure TDemoForm.PreviewButtonClick(Sender: TObject);
begin
  OpenReport;
  Report.Execute;
end;

procedure TDemoForm.PrintButtonClick(Sender: TObject);
begin
  if MessageDlg('Print this report on the default printer?', mtConfirmation,
    [mbYes, mbNo], 0) <> mrYes then
    Exit;
  OpenReport;
  Report.Print;
end;

procedure TDemoForm.ExportTo(const AFileName: UnicodeString);
begin
  // The library's strings are UTF-16; this project's are UTF-8. Both convert
  // by themselves, but the compiler warns unless a cast shows it is meant.
  case LowerCase(ExtractFileExt(string(AFileName))) of
    '.pdf': Report.ExportToPDF(AFileName);
    '.html': Report.ExportToHTML(AFileName);
    '.xlsx': Report.ExportToXLSX(AFileName);
    '.csv': Report.ExportToCSV(AFileName);
    '.txt': Report.ExportToText(AFileName);
  else
    raise Exception.Create('Unknown file type: ' + string(AFileName));
  end;
end;

procedure TDemoForm.ExportButtonClick(Sender: TObject);
begin
  if not SaveDialog.Execute then
    Exit;
  OpenReport;
  ExportTo(UnicodeString(SaveDialog.FileName));
  Messages.Lines.Add('Saved ' + SaveDialog.FileName);
end;

procedure TDemoForm.ReportDiagnostic(Sender: TObject;
  const ADiagnostic: TReportDiagnostic);
begin
  Messages.Lines.Add(string(ADiagnostic.Message));
end;

function TDemoForm.ExportEverything(const AFolder: string): Integer;
const
  Extensions: array[0..4] of string = ('.pdf', '.html', '.xlsx', '.csv', '.txt');
var
  I: Integer;
  Extension, BaseName: string;
begin
  Result := 0;
  try
    ForceDirectories(AFolder);
    for I := 0 to ReportList.Items.Count - 1 do
    begin
      ReportList.ItemIndex := I;
      OpenReport;
      BaseName := IncludeTrailingPathDelimiter(AFolder)
        + ChangeFileExt(DemoReports[I].FileName, '');
      for Extension in Extensions do
        ExportTo(UnicodeString(BaseName + Extension));
      if Messages.Lines.Count > 0 then
      begin
        Messages.Lines.SaveToFile(BaseName + '.messages');
        Result := 1;
      end;
    end;
  except
    on E: Exception do
    begin
      Messages.Lines.Add(E.ClassName + ': ' + E.Message);
      Messages.Lines.SaveToFile(IncludeTrailingPathDelimiter(AFolder) + 'error.messages');
      Result := 1;
    end;
  end;
end;

end.
