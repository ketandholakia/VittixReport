unit Fpc.TestSupport;

{ Free Pascal stand-in for the Delphi dataset class the shared tests use. }

interface

uses
  DB, BufDataset;

type
  { In-memory dataset with the TClientDataSet calls the tests need. }
  TClientDataSet = class(TBufDataset)
  public
    procedure EmptyDataSet;
  end;

implementation

procedure TClientDataSet.EmptyDataSet;
begin
  First;
  while not IsEmpty do
    Delete;
end;

end.
