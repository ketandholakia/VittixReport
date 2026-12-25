unit Vittix.Report.LayoutCache;

interface

uses
  Classes,
  Generics.Collections,
  Generics.Defaults,
  Vittix.Report.Model,
  Vittix.Report.Bands,
  Vittix.Report.Objects;

type
  { The candidate bands for one page-level slot (page header or footer).
    First serves page 1 only; Odd / Even serve those pages; Normal serves any
    page no more specific band claims. }
  TPageBandSet = record
    First: TReportBand;
    Odd: TReportBand;
    Even: TReportBand;
    Normal: TReportBand;
  end;

{ Chooses the band for APageNumber (1-based): the first-page band on page 1,
  else the odd/even band matching the page's parity, else the normal band.
  Returns nil when nothing applies. }
function SelectPageBand(const ASet: TPageBandSet;
  APageNumber: Integer): TReportBand;

procedure CacheReportBands(
  AReport: TReportModel;
  out ATitleBand: TReportBand;
  out AHeaders: TPageBandSet;
  out AColumnHeaderBand: TReportBand;
  out AMasterBand: TReportBand;
  out AFooters: TPageBandSet;
  out ASummaryBand: TReportBand;
  out AOverlayBand: TReportBand;
  out ANoDataBand: TReportBand;
  AGroupHeaders: TObjectList<TReportBand>;
  AGroupFooters: TObjectList<TReportBand>;
  ADetailBands: TObjectList<TReportBand>);

implementation

{ Files a page header/footer band under the slot its PageVariant names. }
function CompareGroupHeaders(const L, R: TReportBand): Integer;
begin
  Result := L.GroupLevel - R.GroupLevel;
end;

function CompareGroupFooters(const L, R: TReportBand): Integer;
begin
  Result := R.GroupLevel - L.GroupLevel;
end;

procedure AssignByVariant(var ASet: TPageBandSet; ABand: TReportBand);
begin
  case ABand.PageVariant of
    pvOdd:  ASet.Odd    := ABand;
    pvEven: ASet.Even   := ABand;
  else
    ASet.Normal := ABand;
  end;
end;

function SelectPageBand(const ASet: TPageBandSet;
  APageNumber: Integer): TReportBand;
begin
  if (APageNumber <= 1) and Assigned(ASet.First) then
    Exit(ASet.First);
  if Odd(APageNumber) then
  begin
    if Assigned(ASet.Odd) then
      Exit(ASet.Odd);
  end
  else if Assigned(ASet.Even) then
    Exit(ASet.Even);
  Result := ASet.Normal;
end;

procedure CacheReportBands(
  AReport: TReportModel;
  out ATitleBand: TReportBand;
  out AHeaders: TPageBandSet;
  out AColumnHeaderBand: TReportBand;
  out AMasterBand: TReportBand;
  out AFooters: TPageBandSet;
  out ASummaryBand: TReportBand;
  out AOverlayBand: TReportBand;
  out ANoDataBand: TReportBand;
  AGroupHeaders: TObjectList<TReportBand>;
  AGroupFooters: TObjectList<TReportBand>;
  ADetailBands: TObjectList<TReportBand>);
var
  Obj: TReportObject;
  I: Integer;
begin
  ATitleBand        := nil;
  AHeaders          := Default(TPageBandSet);
  AColumnHeaderBand := nil;
  AMasterBand       := nil;
  AFooters          := Default(TPageBandSet);
  ASummaryBand      := nil;
  AOverlayBand      := nil;
  ANoDataBand       := nil;

  AGroupHeaders.Clear;
  AGroupFooters.Clear;
  ADetailBands.Clear;

  for I := 0 to AReport.Objects.Count - 1 do
  begin
    Obj := AReport.Objects[I];
    if Obj is TReportBand then
      case TReportBand(Obj).BandType of
        btReportTitle:   ATitleBand        := TReportBand(Obj);
        btPageHeader:    AssignByVariant(AHeaders, TReportBand(Obj));
        btFirstPageHeader: AHeaders.First  := TReportBand(Obj);
        btFirstPageFooter: AFooters.First  := TReportBand(Obj);
        btColumnHeader:  AColumnHeaderBand := TReportBand(Obj);
        btMasterData:    if not Assigned(AMasterBand) then
                           AMasterBand := TReportBand(Obj);
        btDetail:        ADetailBands.Add(TReportBand(Obj));
        btPageFooter:    AssignByVariant(AFooters, TReportBand(Obj));
        btReportSummary: ASummaryBand      := TReportBand(Obj);
        btOverlay:       AOverlayBand      := TReportBand(Obj);
        btNoData:        if not Assigned(ANoDataBand) then
                           ANoDataBand := TReportBand(Obj);
        btGroupHeader:   AGroupHeaders.Add(TReportBand(Obj));
        btGroupFooter:   AGroupFooters.Add(TReportBand(Obj));
      end;
  end;

  if (not Assigned(AMasterBand)) and (ADetailBands.Count > 0) then
  begin
    AMasterBand := ADetailBands[0];
    ADetailBands.Delete(0);
  end;

  AGroupHeaders.Sort(TComparer<TReportBand>.Construct(CompareGroupHeaders));

  AGroupFooters.Sort(TComparer<TReportBand>.Construct(CompareGroupFooters));
end;

end.
