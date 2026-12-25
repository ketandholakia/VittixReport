unit Fpc.TestSupport;

{ Free Pascal stand-ins for Delphi classes the shared tests use. }

interface

uses
  DB, BufDataset, Variants,
  Vittix.Report.Context, Vittix.Report.Expression.Mode;

type
  { In-memory dataset with the TClientDataSet calls the tests need. }
  TClientDataSet = class(TBufDataset)
  public
    procedure EmptyDataSet;
  end;

  { Modern mode only. Legacy mode arrives with the units of Phase 2. }
  TReportExpression = class
  public
    class function Evaluate(const Expr: string;
      const Context: TExpressionContext;
      AMode: TReportExpressionMode): Variant;
  end;

implementation

uses
  SysUtils, Vittix.Report.Expression.Evaluator;

procedure TClientDataSet.EmptyDataSet;
begin
  First;
  while not IsEmpty do
    Delete;
end;

class function TReportExpression.Evaluate(const Expr: string;
  const Context: TExpressionContext; AMode: TReportExpressionMode): Variant;
begin
  if AMode <> emModern then
    raise Exception.Create('Legacy expressions are not ported yet');
  Result := TModernExpressionEngine.Evaluate(Expr, Context);
end;

end.
