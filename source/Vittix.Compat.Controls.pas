unit Vittix.Compat.Controls;

{ Control members that Delphi has and the LCL lacks. Lazarus only. }

interface

uses
  LCLType, Controls, Dialogs;

const
  { FPC's Windows unit has another type with this name. }
  odSelected = LCLType.odSelected;

type
  { VCL margins, kept in the control's BorderSpacing. }
  TControlMargins = record
  private
    FControl: TControl;
    procedure SetLeft(AValue: Integer);
    procedure SetTop(AValue: Integer);
    procedure SetRight(AValue: Integer);
    procedure SetBottom(AValue: Integer);
  public
    procedure SetBounds(ALeft, ATop, ARight, ABottom: Integer);
    property Left: Integer write SetLeft;
    property Top: Integer write SetTop;
    property Right: Integer write SetRight;
    property Bottom: Integer write SetBottom;
  end;

  TControlMarginsHelper = class helper for TControl
  private
    function GetMargins: TControlMargins;
    procedure SetAlignWithMargins(AValue: Boolean);
  public
    { BorderSpacing always applies, so set this only together with Margins. }
    property AlignWithMargins: Boolean write SetAlignWithMargins;
    property Margins: TControlMargins read GetMargins;
  end;

{ The LCL's takes an ANSI string variable. }
function InputQuery(const ACaption, APrompt: string;
  var AValue: string): Boolean;

implementation

function InputQuery(const ACaption, APrompt: string;
  var AValue: string): Boolean;
var
  Value: UTF8String;
begin
  Value := UTF8Encode(AValue);
  Result := Dialogs.InputQuery(UTF8Encode(ACaption), UTF8Encode(APrompt),
    RawByteString(Value));
  if Result then
    AValue := UTF8ToString(Value);
end;

procedure TControlMargins.SetLeft(AValue: Integer);
begin
  FControl.BorderSpacing.Left := AValue;
end;

procedure TControlMargins.SetTop(AValue: Integer);
begin
  FControl.BorderSpacing.Top := AValue;
end;

procedure TControlMargins.SetRight(AValue: Integer);
begin
  FControl.BorderSpacing.Right := AValue;
end;

procedure TControlMargins.SetBottom(AValue: Integer);
begin
  FControl.BorderSpacing.Bottom := AValue;
end;

procedure TControlMargins.SetBounds(ALeft, ATop, ARight, ABottom: Integer);
begin
  Left := ALeft;
  Top := ATop;
  Right := ARight;
  Bottom := ABottom;
end;

function TControlMarginsHelper.GetMargins: TControlMargins;
begin
  Result.FControl := Self;
end;

procedure TControlMarginsHelper.SetAlignWithMargins(AValue: Boolean);
begin
  if not AValue then
    BorderSpacing.Around := 0;
end;

end.
