unit Frm.CommandPalette;

interface

uses
  Classes,
  Forms,
  Menus,
  Frm.Main.Theme;

{ Shows a modal, filterable command palette built from the leaf items of
  AMainMenu. Type to filter, Up/Down to move, Enter to run, Esc to dismiss.
  Returns True when a command was executed.

  Note: the menu tree is the designer's command surface. TCommandDispatcher is
  about undoable model actions rather than UI commands, so it is not used here. }
function ShowCommandPalette(AOwner: TComponent; AMainMenu: TMainMenu): Boolean; overload;
function ShowCommandPalette(AOwner: TComponent; AMainMenu: TMainMenu;
  const APalette: TDesignerPalette): Boolean; overload;

{ The palette's "Menu > Item" entries, each with its menu item as the object. }
procedure CollectPaletteEntries(AMainMenu: TMainMenu; ADest: TStrings);

implementation

uses
{$IFDEF FPC}
  Windows, LCLProc, Vittix.Compat.Windows,
{$ELSE}
  Winapi.Windows,
{$ENDIF}
  SysUtils,
  Types,
  Controls,
  StdCtrls;

type
  TCommandPaletteForm = class(TForm)
  private
    FEdit: TEdit;
    FList: TListBox;
    FAll: TStringList;
    FChosen: TMenuItem;
    procedure ApplyFilter;
    procedure ChooseSelected;
    procedure EditChanged(Sender: TObject);
    procedure EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ListDblClick(Sender: TObject);
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); reintroduce;
    destructor Destroy; override;

    procedure BuildUI(const APalette: TDesignerPalette);
    property Chosen: TMenuItem read FChosen;
  end;

{ Fills ADest with "Menu > Item" entries; each entry's object is the menu item. }
procedure CollectMenuItems(AItem: TMenuItem; const APrefix: string;
  ADest: TStrings);
var
  I: Integer;
  Item: TMenuItem;
  Caption, Path: string;
begin
  if not Assigned(AItem) then
    Exit;

  for I := 0 to AItem.Count - 1 do
  begin
    Item := AItem.Items[I];
    Caption := StringReplace(Item.Caption, '&', '', [rfReplaceAll]);
    if (Caption = '') or (Caption = '-') then
      Continue;

    Path := APrefix + Caption;
    if Item.Count > 0 then
      CollectMenuItems(Item, Path + ' > ', ADest)
    else if Assigned(Item.OnClick) and Item.Enabled then
    begin
      if Item.ShortCut <> 0 then
        Path := Path + '    (' + ShortCutToText(Item.ShortCut) + ')';
      ADest.AddObject(Path, Item);
    end;
  end;
end;

// Commands first; the long file and sample lists sit one level deeper.
procedure CollectPaletteEntries(AMainMenu: TMainMenu; ADest: TStrings);
var
  All: TStringList;
  Nested: Boolean;
  I: Integer;
begin
  All := TStringList.Create;
  try
    CollectMenuItems(AMainMenu.Items, '', All);
    for Nested := False to True do
      for I := 0 to All.Count - 1 do
        if (Length(All[I].Split([' > '], TStringSplitOptions.None)) > 2) = Nested then
          ADest.AddObject(All[I], All.Objects[I]);
  finally
    All.Free;
  end;
end;

{ TCommandPaletteForm }

constructor TCommandPaletteForm.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  FAll := TStringList.Create;
end;

destructor TCommandPaletteForm.Destroy;
begin
  FAll.Free;
  inherited;
end;

procedure TCommandPaletteForm.BuildUI(const APalette: TDesignerPalette);
begin
  Caption := 'Command Palette';
  BorderStyle := bsSizeToolWin;
  Position := poOwnerFormCenter;
  ClientWidth := 560;
  ClientHeight := 400;
  Color := APalette.PanelBackground;
  KeyPreview := True;
  OnKeyDown := FormKeyDown;

  FEdit := TEdit.Create(Self);
  FEdit.Parent := Self;
  FEdit.Align := alTop;
  FEdit.Color := APalette.InputBackground;
  FEdit.Font.Color := APalette.InputText;
  FEdit.TextHint := 'Type words to filter (e.g. "exp pdf"), then press Enter';
  FEdit.OnChange := EditChanged;
  FEdit.OnKeyDown := EditKeyDown;

  FList := TListBox.Create(Self);
  FList.Parent := Self;
  FList.Align := alClient;
  FList.Color := APalette.PanelBackground;
  FList.Font.Color := APalette.PanelText;
  FList.OnDblClick := ListDblClick;
end;

function MatchesAllTokens(const ACandidateUpper: string;
  const ATokens: TArray<string>): Boolean;
var
  Tok: string;
begin
  for Tok in ATokens do
    if (Tok <> '') and (Pos(Tok, ACandidateUpper) = 0) then
      Exit(False);
  Result := True;
end;

procedure TCommandPaletteForm.ApplyFilter;
var
  I: Integer;
  Needle: string;
  Tokens: TArray<string>;
begin
  Needle := UpperCase(Trim(FEdit.Text));
  if Needle <> '' then
    Tokens := Needle.Split([' '], TStringSplitOptions.ExcludeEmpty)
  else
    Tokens := nil;

  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    for I := 0 to FAll.Count - 1 do
      if (Length(Tokens) = 0) or MatchesAllTokens(UpperCase(FAll[I]), Tokens) then
        FList.Items.AddObject(FAll[I], FAll.Objects[I]);

    if FList.Items.Count > 0 then
      FList.ItemIndex := 0
    else
      FList.ItemIndex := -1;
  finally
    FList.Items.EndUpdate;
  end;
end;

procedure TCommandPaletteForm.ChooseSelected;
var
  Item: TMenuItem;
begin
  if (FList.ItemIndex < 0) or (FList.ItemIndex >= FList.Items.Count) then
    Exit;

  Item := TMenuItem(FList.Items.Objects[FList.ItemIndex]);
  if Assigned(Item) and Item.Enabled then
    FChosen := Item;

  ModalResult := mrOk;
end;

procedure TCommandPaletteForm.EditChanged(Sender: TObject);
begin
  ApplyFilter;
end;

procedure TCommandPaletteForm.EditKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  // Up/Down move the highlight while the caret stays in the edit box.
  case Key of
    VK_DOWN:
      begin
        if FList.ItemIndex < FList.Items.Count - 1 then
          FList.ItemIndex := FList.ItemIndex + 1;
        Key := 0;
      end;
    VK_UP:
      begin
        if FList.ItemIndex > 0 then
          FList.ItemIndex := FList.ItemIndex - 1;
        Key := 0;
      end;
  end;
end;

procedure TCommandPaletteForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  case Key of
    VK_RETURN:
      begin
        ChooseSelected;
        Key := 0;
      end;
    VK_ESCAPE:
      begin
        FChosen := nil;
        ModalResult := mrCancel;
        Key := 0;
      end;
  end;
end;

procedure TCommandPaletteForm.ListDblClick(Sender: TObject);
begin
  ChooseSelected;
end;

function ShowCommandPalette(AOwner: TComponent; AMainMenu: TMainMenu): Boolean;
begin
  Result := ShowCommandPalette(AOwner, AMainMenu, PaletteClassic);
end;

function ShowCommandPalette(AOwner: TComponent; AMainMenu: TMainMenu;
  const APalette: TDesignerPalette): Boolean;
var
  Form: TCommandPaletteForm;
begin
  Result := False;
  if not Assigned(AMainMenu) then
    Exit;

  Form := TCommandPaletteForm.CreateNew(AOwner);
  try
    CollectPaletteEntries(AMainMenu, Form.FAll);
    if Form.FAll.Count = 0 then
      Exit;

    Form.BuildUI(APalette);
    Form.ApplyFilter;
    // Focus the filter box once the form is active (SetFocus would fail here,
    // before the form is visible).
    Form.ActiveControl := Form.FEdit;

    Form.ShowModal;

    // Run the command after the palette is gone, so any dialog it opens nests
    // under the main window rather than under the palette.
    if Assigned(Form.Chosen) and Form.Chosen.Enabled then
    begin
      Form.Chosen.Click;
      Result := True;
    end;
  finally
    Form.Free;
  end;
end;

end.
