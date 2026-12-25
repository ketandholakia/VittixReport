unit Vittix.Compat.Zip;

{
  Free Pascal only: the writing part of Delphi's System.Zip that the XLSX
  exporter uses, over FPC's Zipper unit.
}

interface

uses
  Classes, SysUtils, Zipper;

type
  TZipMode = (zmClosed, zmRead, zmWrite);

  TZipFile = class
  private
    FZipper: TZipper;
    FTarget: TStream;
  public
    destructor Destroy; override;
    { Only zmWrite is supported. }
    procedure Open(AStream: TStream; AMode: TZipMode);
    { The stream is read when Close runs, so keep it until then. }
    procedure Add(AData: TStream; const AName: string);
    procedure Close;
  end;

implementation

destructor TZipFile.Destroy;
begin
  FZipper.Free;
  inherited;
end;

procedure TZipFile.Open(AStream: TStream; AMode: TZipMode);
begin
  if AMode <> zmWrite then
    raise ENotSupportedException.Create('Only writing is supported');
  FTarget := AStream;
  FreeAndNil(FZipper);
  FZipper := TZipper.Create;
end;

procedure TZipFile.Add(AData: TStream; const AName: string);
begin
  AData.Position := 0;
  FZipper.Entries.AddFileEntry(AData, AnsiString(AName));
end;

procedure TZipFile.Close;
begin
  FZipper.SaveToStream(FTarget);
  FreeAndNil(FZipper);
end;

end.
