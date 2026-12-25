unit Test.Vittix.Report.CanvasState;

{
  RestoreDC puts an older font, pen and brush back into the device context,
  but TCanvas goes on believing that its own are selected. Whatever was drawn
  next with an unchanged font, pen or brush then used the older one. These
  tests compare pixels: the same object must look the same wherever it stands.
}

interface

uses
  System.SysUtils,
  System.Types,
  Data.DB,
  Datasnap.DBClient,
  Vcl.Graphics,
  DUnitX.TestFramework,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects,
  Vittix.Report.Engine;

type
  [TestFixture]
  TCanvasStateTests = class
  private
    FModel: TReportModel;
    FBand: TReportBand;
    FData: TClientDataSet;
    procedure AddText(AObject: TReportTextObject; const AText, AFont: string;
      ATop: Integer; AColor: TColor = clBlack);
    procedure AddLine(ATop: Integer);
    // The first page, drawn on white.
    function Draw: TBitmap;
    // Fails unless the two strips hold the same pixels, and some ink.
    procedure CheckSame(APage: TBitmap; ATop1, ATop2, AHeight: Integer;
      const AMessage: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Test_Text_SameOnEveryRow;
    [Test] procedure Test_ColoredText_SameOnEveryRow;
    [Test] procedure Test_Line_SameOnEveryRow;
    [Test] procedure Test_TextAfterMemo_KeepsItsFont;
  end;

implementation

const
  RowHeight = 60;

procedure TCanvasStateTests.Setup;
var
  I: Integer;
begin
  FData := TClientDataSet.Create(nil);
  FData.FieldDefs.Add('ID', ftInteger);
  FData.CreateDataSet;
  for I := 1 to 3 do
    FData.AppendRecord([I]);
  FData.First;
  FModel := TReportModel.Create;
  FBand := TReportBand.Create;
  FBand.BandType := btMasterData;
  FBand.Height := RowHeight;
  FModel.Objects.Add(FBand);
end;

procedure TCanvasStateTests.TearDown;
begin
  FModel.Free;
  FData.Free;
end;

procedure TCanvasStateTests.AddText(AObject: TReportTextObject;
  const AText, AFont: string; ATop: Integer; AColor: TColor);
begin
  AObject.Text := AText;
  AObject.Font.Name := AFont;
  AObject.Font.Size := 12;
  AObject.Font.Color := AColor;
  AObject.Bounds := Rect(0, ATop, 300, ATop + 25);
  FBand.Children.Add(AObject);
end;

procedure TCanvasStateTests.AddLine(ATop: Integer);
var
  Line: TReportLineObject;
begin
  Line := TReportLineObject.Create;
  Line.LineColor := clRed;
  Line.LineWidth := 3;
  Line.Bounds := Rect(0, ATop, 300, ATop + 10);
  FBand.Children.Add(Line);
end;

function TCanvasStateTests.Draw: TBitmap;
var
  Engine: TReportEngine;
begin
  Result := TBitmap.Create;
  Engine := TReportEngine.Create(FModel, FData, nil);
  try
    Engine.Prepare;
    Result.PixelFormat := pf32bit;
    Result.SetSize(FModel.PageSettings.PageWidth, FModel.PageSettings.PageHeight);
    Result.Canvas.Brush.Color := clWhite;
    Result.Canvas.FillRect(Rect(0, 0, Result.Width, Result.Height));
    Result.Canvas.Draw(0, 0, Engine.Pages[0]);
  finally
    Engine.Free;
  end;
end;

procedure TCanvasStateTests.CheckSame(APage: TBitmap;
  ATop1, ATop2, AHeight: Integer; const AMessage: string);
var
  X, Y, Left, Top, Ink, Different: Integer;
  Pixel: TColor;
begin
  Left := FModel.PageSettings.Margins.Left;
  Top := FModel.PageSettings.Margins.Top;
  Ink := 0;
  Different := 0;
  for Y := 0 to AHeight - 1 do
    for X := Left to Left + 299 do
    begin
      Pixel := APage.Canvas.Pixels[X, Top + ATop1 + Y];
      if Pixel <> clWhite then
        Inc(Ink);
      if Pixel <> APage.Canvas.Pixels[X, Top + ATop2 + Y] then
        Inc(Different);
    end;
  Assert.IsTrue(Ink > 0, 'nothing was drawn');
  Assert.AreEqual(0, Different, AMessage);
end;

procedure TCanvasStateTests.Test_Text_SameOnEveryRow;
var
  Page: TBitmap;
begin
  AddText(TReportTextObject.Create, 'Same text 123', 'Courier New', 5);
  Page := Draw;
  try
    CheckSame(Page, 0, RowHeight, RowHeight, 'row 2 differs from row 1');
    CheckSame(Page, 0, 2 * RowHeight, RowHeight, 'row 3 differs from row 1');
  finally
    Page.Free;
  end;
end;

procedure TCanvasStateTests.Test_ColoredText_SameOnEveryRow;
var
  Page: TBitmap;
begin
  AddText(TReportTextObject.Create, 'Same text 123', 'Courier New', 5, clRed);
  Page := Draw;
  try
    CheckSame(Page, 0, RowHeight, RowHeight, 'row 2 differs from row 1');
  finally
    Page.Free;
  end;
end;

procedure TCanvasStateTests.Test_Line_SameOnEveryRow;
var
  Page: TBitmap;
begin
  AddLine(10);
  Page := Draw;
  try
    CheckSame(Page, 0, RowHeight, RowHeight, 'row 2 differs from row 1');
  finally
    Page.Free;
  end;
end;

procedure TCanvasStateTests.Test_TextAfterMemo_KeepsItsFont;
var
  Expected, Page: TBitmap;
  X, Y, Left, Top, Different: Integer;
begin
  // A memo restores the device context itself, within the band.
  AddText(TReportTextObject.Create, 'Same text 123', 'Courier New', 30);
  Expected := Draw;
  try
    FBand.Children.Clear;
    AddText(TReportMemoObject.Create, 'Memo', 'Courier New', 0);
    AddText(TReportTextObject.Create, 'Same text 123', 'Courier New', 30);
    Page := Draw;
    try
      Left := FModel.PageSettings.Margins.Left;
      Top := FModel.PageSettings.Margins.Top;
      Different := 0;
      for Y := Top + 30 to Top + RowHeight - 1 do
        for X := Left to Left + 299 do
          if Page.Canvas.Pixels[X, Y] <> Expected.Canvas.Pixels[X, Y] then
            Inc(Different);
      Assert.AreEqual(0, Different, 'a memo changed the font of the next text');
    finally
      Page.Free;
    end;
  finally
    Expected.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TCanvasStateTests);

end.
