unit Vittix.Report.Undo;

(*
  Vittix.Report.Undo
  ==================
  Command-pattern undo/redo infrastructure for the VittixReport designer.

  Ownership contract
  ------------------
  TObjectList<TReportObject> with OwnsObjects=True owns its elements.
  Commands that remove objects from such lists must take ownership so the
  object survives until re-inserted on redo/undo.

    TInsertObjectCommand
      After Execute  -> model list owns FObj (FOwned = False)
      After Rollback -> command owns FObj  (FOwned = True)
      Destructor     -> frees FObj if FOwned

    TDeleteObjectsCommand
      After Execute  -> FBuffer owns all deleted objects
      After Rollback -> model lists own all objects; FBuffer is empty
      Destructor     -> FBuffer frees whatever it still holds
*)

interface

{$WARN HIDDEN_VIRTUAL OFF}

uses
  Classes,
  SysUtils,
  Generics.Collections,
  Generics.Defaults,
  Types,
  Rtti,
  Vittix.Report.Objects,
  Vittix.Report.Bands,
  Vittix.Report.Model;

type
  // ---------------------------------------------------------------------------
  // Base command
  // ---------------------------------------------------------------------------
  TUndoableAction = class
  private
    FActionName: string;
  public
    constructor Create; virtual;
    procedure Execute;  virtual; abstract;
    procedure Rollback; virtual; abstract;
    { True when executing OR rolling back this command replaces (or may
      replace) the object graph that other history entries hold raw pointers
      into (e.g. a full-report snapshot). The command manager discards all
      other undo/redo history around either transition so no surviving entry
      can later write through a dangling reference (DP-08, R-01).
      Default: False. }
    function InvalidatesObjectRefs: Boolean; virtual;
    property ActionName: string read FActionName write FActionName;
  end;

  // ---------------------------------------------------------------------------
  // Command manager
  // ---------------------------------------------------------------------------

  TMacroCommand = class(TUndoableAction)
  private
    FCommands: TObjectList<TUndoableAction>;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Add(ACmd: TUndoableAction);
    { True when any child invalidates object refs, so the manager clears the
      history around a macro that contains (for example) a snapshot. }
    function InvalidatesObjectRefs: Boolean; override;
    procedure Execute; override;
    procedure Rollback; override;
  end;

  TCommandManager = class
  private
    FUndo: TObjectList<TUndoableAction>;
    FRedo: TObjectList<TUndoableAction>;
  public
    constructor Create;
    destructor  Destroy; override;
    procedure DoCommand(C: TUndoableAction);
    procedure UndoLast;
    procedure RedoLast;
    procedure Clear;
    function  CanUndo: Boolean;
    function  CanRedo: Boolean;
    function  NextUndoName: string;
    function  NextRedoName: string;

    { Read-only history access, for a history panel. Index 0 is the command that
      UndoLast / RedoLast would act on next. }
    function  UndoCount: Integer;
    function  RedoCount: Integer;
    function  UndoName(AIndex: Integer): string;
    function  RedoName(AIndex: Integer): string;
  end;

  // ---------------------------------------------------------------------------
  // Move single object
  // ---------------------------------------------------------------------------
  TMoveObjectCommand = class(TUndoableAction)
  private
    FObj: TReportObject; FOldBounds, FNewBounds: TRect;
  public
    constructor Create(AObj: TReportObject; const OldB, NewB: TRect);
    procedure Execute;  override;
    procedure Rollback; override;
  end;

  // ---------------------------------------------------------------------------
  // Move/resize multiple objects
  // ---------------------------------------------------------------------------
  TMultiMoveCommand = class(TUndoableAction)
  private
    FItems: TArray<TReportObject>;
    FOld : TArray<TRect>;
    FNew : TArray<TRect>;
  public
    constructor Create(const Items: TArray<TReportObject>;
                       const OldB: TArray<TRect>;
                       const NewB: TArray<TRect>);
    procedure Execute;  override;
    procedure Rollback; override;
  end;

  // ---------------------------------------------------------------------------
  // Insert a single object into a list  (fixed ownership)
  // ---------------------------------------------------------------------------
  TInsertObjectCommand = class(TUndoableAction)
  private
    FList : TObjectList<TReportObject>;
    FObj  : TReportObject;
    FOwned: Boolean;
  public
    constructor Create(AList: TObjectList<TReportObject>; AObj: TReportObject);
    destructor  Destroy; override;
    procedure Execute;  override;
    procedure Rollback; override;
  end;

  // ---------------------------------------------------------------------------
  // Delete one or more objects  (buffer-based ownership)
  // ---------------------------------------------------------------------------
  TDeleteEntry = record
    OwnerList: TObjectList<TReportObject>;
    OrigIndex: Integer;
  end;

  TDeleteObjectsCommand = class(TUndoableAction)
  private
    FEntries: TArray<TDeleteEntry>;
    FBuffer : TObjectList<TReportObject>;
  public
    constructor Create(const AObjects   : TArray<TReportObject>;
                       const AOwnerLists: TArray<TObjectList<TReportObject>>;
                       const AIndices   : TArray<Integer>);
    destructor  Destroy; override;
    procedure Execute;  override;
    procedure Rollback; override;
  end;

  // ---------------------------------------------------------------------------
  // Resize a band (change Height)
  // ---------------------------------------------------------------------------
  TBandResizeCommand = class(TUndoableAction)
  private
    FBand: TReportBand; FOldH, FNewH: Integer;
  public
    constructor Create(ABand: TReportBand; OldH, NewH: Integer);
    procedure Execute;  override;
    procedure Rollback; override;
  end;

  // ---------------------------------------------------------------------------
  // Delete one band from report top-level list (ownership-safe extract/insert)
  // ---------------------------------------------------------------------------
  TDeleteBandCommand = class(TUndoableAction)
  private
    FList: TObjectList<TReportObject>;
    FBand: TReportBand;
    FOrigIndex: Integer;
    FOwned: Boolean;
  public
    constructor Create(AList: TObjectList<TReportObject>; ABand: TReportBand;
      AOrigIndex: Integer);
    destructor Destroy; override;
    procedure Execute; override;
    procedure Rollback; override;
  end;

  // ---------------------------------------------------------------------------
  // Change z-order within a list
  // ---------------------------------------------------------------------------
  TZOrderCommand = class(TUndoableAction)
  private
    FList: TObjectList<TReportObject>;
    FObj : TReportObject;
    FOldIdx, FNewIdx: Integer;
    procedure MoveItemToIndex(TargetIdx: Integer);
  public
    constructor Create(AList: TObjectList<TReportObject>;
                       AObj: TReportObject; OldIdx, NewIdx: Integer);
    procedure Execute;  override;
    procedure Rollback; override;
  end;

  // ---------------------------------------------------------------------------
  // Change a published property via RTTI
  // ---------------------------------------------------------------------------
  TPropertyChangeCommand = class(TUndoableAction)
  private
    FObj: TObject; FPropName: string; FOldValue, FNewValue: TValue;
  public
    constructor Create(AObj: TObject; const Prop: string;
                       const OldV, NewV: TValue);
    procedure Execute;  override;
    procedure Rollback; override;
  end;

implementation

{$IFDEF FPC}
uses
  TypInfo;
{$ENDIF}

{ TMacroCommand }

constructor TMacroCommand.Create;
begin
  inherited Create;
  FCommands := TObjectList<TUndoableAction>.Create(True);
end;

destructor TMacroCommand.Destroy;
begin
  FCommands.Free;
  inherited;
end;

procedure TMacroCommand.Add(ACmd: TUndoableAction);
begin
  FCommands.Add(ACmd);
end;

function TMacroCommand.InvalidatesObjectRefs: Boolean;
var I: Integer;
begin
  for I := 0 to FCommands.Count - 1 do
    if FCommands[I].InvalidatesObjectRefs then
      Exit(True);
  Result := False;
end;

procedure TMacroCommand.Execute;
var I: Integer;
begin
  for I := 0 to FCommands.Count - 1 do
    FCommands[I].Execute;
end;

procedure TMacroCommand.Rollback;
var I: Integer;
begin
  for I := FCommands.Count - 1 downto 0 do
    FCommands[I].Rollback;
end;


// ===========================================================================
// TUndoableAction
// ===========================================================================

constructor TUndoableAction.Create;
begin
  inherited Create;
  FActionName := '';
end;

function TUndoableAction.InvalidatesObjectRefs: Boolean;
begin
  Result := False;
end;

// ===========================================================================
// TCommandManager
// ===========================================================================

const
  { DP-23 / M-1: hard bound on the undo history.  Entries beyond the cap
    drop the oldest first (FIFO); a long editing session cannot grow the
    stacks without limit, and the redo stack is implicitly bounded because
    it can only ever receive entries that left the undo stack. }
  MAX_UNDO_HISTORY = 100;

constructor TCommandManager.Create;
begin
  FUndo := TObjectList<TUndoableAction>.Create(True);
  FRedo := TObjectList<TUndoableAction>.Create(True);
end;

destructor TCommandManager.Destroy;
begin
  FUndo.Free; FRedo.Free; inherited;
end;

procedure TCommandManager.DoCommand(C: TUndoableAction);
begin
  if C.InvalidatesObjectRefs then
  begin
    // The command is about to replace the object graph that older history
    // entries hold raw pointers into (DP-08).  Discard those entries BEFORE
    // Execute: if the replacement itself dies partway through, the old
    // entries are already dangling, so keeping them is never the safe choice.
    FUndo.Clear;
    FRedo.Clear;
  end;
  try
    C.Execute;
  except
    // The caller passed ownership: a command whose Execute failed must not
    // enter (or corrupt) the history stacks.
    C.Free;
    raise;
  end;
  FUndo.Add(C);
  FRedo.Clear;
  // DP-23 / M-1: bound the history, oldest entries first.
  while FUndo.Count > MAX_UNDO_HISTORY do
    FUndo.Delete(0);
end;

procedure TCommandManager.UndoLast;
var Cmd: TUndoableAction;
begin
  if FUndo.Count = 0 then Exit;
  Cmd := FUndo.Last; FUndo.Extract(Cmd);
  if Cmd.InvalidatesObjectRefs then
  begin
    // Rollback replaces the current graph too. Commands already in FRedo are
    // later edits into that graph and become dangling as soon as Rollback
    // runs. Clear both stacks after extracting Cmd so the snapshot itself can
    // remain redoable, while no other raw object reference survives (R-01).
    FUndo.Clear;
    FRedo.Clear;
  end;
  try
    Cmd.Rollback;
  except
    Cmd.Free;  // ownership stays with the manager; a failed rollback is dropped
    raise;
  end;
  FRedo.Add(Cmd);
end;

procedure TCommandManager.RedoLast;
var Cmd: TUndoableAction;
begin
  if FRedo.Count = 0 then Exit;
  Cmd := FRedo.Last; FRedo.Extract(Cmd);
  if Cmd.InvalidatesObjectRefs then
  begin
    // Re-executing the snapshot replaces the graph restored by Rollback.
    // Preserve only Cmd, which is moved back to FUndo after a successful
    // transition; every other history entry refers to an obsolete graph.
    FUndo.Clear;
    FRedo.Clear;
  end;
  try
    Cmd.Execute;
  except
    Cmd.Free;  // ownership stays with the manager; a failed redo is dropped
    raise;
  end;
  FUndo.Add(Cmd);
end;

procedure TCommandManager.Clear; begin FUndo.Clear; FRedo.Clear; end;
function  TCommandManager.CanUndo: Boolean; begin Result := FUndo.Count > 0; end;
function  TCommandManager.CanRedo: Boolean; begin Result := FRedo.Count > 0; end;
function TCommandManager.UndoCount: Integer;
begin
  Result := FUndo.Count;
end;

function TCommandManager.RedoCount: Integer;
begin
  Result := FRedo.Count;
end;

function TCommandManager.UndoName(AIndex: Integer): string;
begin
  // The stacks keep the newest command last, so index 0 is FUndo.Last.
  if (AIndex >= 0) and (AIndex < FUndo.Count) then
    Result := FUndo[FUndo.Count - 1 - AIndex].ActionName
  else
    Result := '';
end;

function TCommandManager.RedoName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FRedo.Count) then
    Result := FRedo[FRedo.Count - 1 - AIndex].ActionName
  else
    Result := '';
end;

function TCommandManager.NextUndoName: string;
begin
  Result := '';
  if FUndo.Count = 0 then
    Exit;
  Result := Trim(FUndo.Last.ActionName);
end;
function  TCommandManager.NextRedoName: string;
begin
  Result := '';
  if FRedo.Count = 0 then
    Exit;
  Result := Trim(FRedo.Last.ActionName);
end;

// ===========================================================================
// TMoveObjectCommand
// ===========================================================================

constructor TMoveObjectCommand.Create(AObj: TReportObject;
  const OldB, NewB: TRect);
begin
  inherited Create;
  FObj := AObj; FOldBounds := OldB; FNewBounds := NewB;
  ActionName := 'Move Object';
end;

procedure TMoveObjectCommand.Execute;
begin
  // Guard: after an object-graph replacement a stale command could surface
  // here (DP-08 defense-in-depth) - never dereference absent storage.
  if not Assigned(FObj) then Exit;
  FObj.Bounds := FNewBounds;
end;

procedure TMoveObjectCommand.Rollback;
begin
  if not Assigned(FObj) then Exit;
  FObj.Bounds := FOldBounds;
end;

// ===========================================================================
// TMultiMoveCommand
// ===========================================================================

constructor TMultiMoveCommand.Create(const Items: TArray<TReportObject>;
  const OldB: TArray<TRect>; const NewB: TArray<TRect>);
begin
  inherited Create;
  FItems := Items;
  FOld   := OldB;
  FNew   := NewB;
  if Length(Items) <= 1 then
    ActionName := 'Move Object'
  else
    ActionName := 'Move Objects';
end;

procedure TMultiMoveCommand.Execute;
var i: Integer;
begin
  // Skip nil items and never read past the bounds arrays.
  for i := 0 to High(FItems) do
    if (FItems[i] <> nil) and (i <= High(FNew)) then
      FItems[i].Bounds := FNew[i];
end;

procedure TMultiMoveCommand.Rollback;
var i: Integer;
begin
  for i := 0 to High(FItems) do
    if (FItems[i] <> nil) and (i <= High(FOld)) then
      FItems[i].Bounds := FOld[i];
end;

// ===========================================================================
// TInsertObjectCommand
// ===========================================================================

constructor TInsertObjectCommand.Create(
  AList: TObjectList<TReportObject>; AObj: TReportObject);
begin
  inherited Create;
  FList := AList; FObj := AObj; FOwned := True;
  ActionName := 'Add Object';
end;

destructor TInsertObjectCommand.Destroy;
begin if FOwned then FObj.Free; inherited; end;

procedure TInsertObjectCommand.Execute;
begin FList.Add(FObj); FOwned := False; end;

procedure TInsertObjectCommand.Rollback;
begin FList.Extract(FObj); FOwned := True; end;

// ===========================================================================
// TDeleteObjectsCommand
// ===========================================================================

function CompareDeleteEntries(const L, R: TDeleteEntry): Integer;
begin
  if NativeInt(Pointer(L.OwnerList)) < NativeInt(Pointer(R.OwnerList)) then
    Exit(-1);
  if NativeInt(Pointer(L.OwnerList)) > NativeInt(Pointer(R.OwnerList)) then
    Exit(1);
  Result := L.OrigIndex - R.OrigIndex;
end;

constructor TDeleteObjectsCommand.Create(
  const AObjects   : TArray<TReportObject>;
  const AOwnerLists: TArray<TObjectList<TReportObject>>;
  const AIndices   : TArray<Integer>);
var i: Integer;
begin
  inherited Create;
  SetLength(FEntries, Length(AObjects));
  for i := 0 to High(AObjects) do
  begin
    FEntries[i].OwnerList := AOwnerLists[i];
    FEntries[i].OrigIndex := AIndices[i];
  end;
{$IFDEF FPC}
  TArrayHelper<TDeleteEntry>.Sort(FEntries,
    TComparer<TDeleteEntry>.Construct(CompareDeleteEntries));
{$ELSE}
  TArray.Sort<TDeleteEntry>(FEntries,
    TComparer<TDeleteEntry>.Construct(CompareDeleteEntries));
{$ENDIF}
  FBuffer := TObjectList<TReportObject>.Create(True);
  if Length(AObjects) <= 1 then
    ActionName := 'Delete Object'
  else
    ActionName := 'Delete Objects';
end;

destructor TDeleteObjectsCommand.Destroy;
begin FBuffer.Free; inherited; end;

procedure TDeleteObjectsCommand.Execute;
var
  i  : Integer;
  Obj: TReportObject;
begin
  // Extract in reverse index order so indices remain valid
  for i := High(FEntries) downto 0 do
  begin
    Obj := FEntries[i].OwnerList.Extract(
             FEntries[i].OwnerList[FEntries[i].OrigIndex]);
    FBuffer.Add(Obj);
  end;
end;

procedure TDeleteObjectsCommand.Rollback;
var
  BufIdx, EntryIdx, InsertAt: Integer;
  Obj: TReportObject;
begin
  // FBuffer holds items in reverse order of FEntries; restore in original order
  for BufIdx := FBuffer.Count - 1 downto 0 do
  begin
    EntryIdx := High(FEntries) - BufIdx;
    Obj      := FBuffer.Extract(FBuffer[BufIdx]);
    InsertAt := FEntries[EntryIdx].OrigIndex;
    if InsertAt > FEntries[EntryIdx].OwnerList.Count then
      InsertAt := FEntries[EntryIdx].OwnerList.Count;
    FEntries[EntryIdx].OwnerList.Insert(InsertAt, Obj);
  end;
end;

// ===========================================================================
// TBandResizeCommand
// ===========================================================================

constructor TBandResizeCommand.Create(ABand: TReportBand; OldH, NewH: Integer);
begin
  inherited Create;
  FBand := ABand; FOldH := OldH; FNewH := NewH;
  ActionName := 'Resize Band';
end;

procedure TBandResizeCommand.Execute;  begin FBand.Height := FNewH; end;
procedure TBandResizeCommand.Rollback; begin FBand.Height := FOldH; end;

// ===========================================================================
// TDeleteBandCommand
// ===========================================================================

constructor TDeleteBandCommand.Create(AList: TObjectList<TReportObject>;
  ABand: TReportBand; AOrigIndex: Integer);
begin
  inherited Create;
  FList := AList;
  FBand := ABand;
  FOrigIndex := AOrigIndex;
  FOwned := False;
  ActionName := 'Delete Band';
end;

destructor TDeleteBandCommand.Destroy;
begin
  if FOwned then
    FBand.Free;
  inherited;
end;

procedure TDeleteBandCommand.Execute;
begin
  if not Assigned(FList) or not Assigned(FBand) then
    Exit;
  if FList.Extract(FBand) <> nil then
    FOwned := True;
end;

procedure TDeleteBandCommand.Rollback;
var
  InsertAt: Integer;
begin
  if not Assigned(FList) or not Assigned(FBand) then
    Exit;
  if FList.IndexOf(FBand) >= 0 then
  begin
    FOwned := False;
    Exit;
  end;

  InsertAt := FOrigIndex;
  if InsertAt < 0 then
    InsertAt := FList.Count;
  if InsertAt > FList.Count then
    InsertAt := FList.Count;

  if InsertAt = FList.Count then
    FList.Add(FBand)
  else
    FList.Insert(InsertAt, FBand);
  FOwned := False;
end;

// ===========================================================================
// TZOrderCommand
// ===========================================================================

constructor TZOrderCommand.Create(AList: TObjectList<TReportObject>;
  AObj: TReportObject; OldIdx, NewIdx: Integer);
begin
  inherited Create;
  FList := AList; FObj := AObj; FOldIdx := OldIdx; FNewIdx := NewIdx;
  ActionName := 'Z Order';
end;

procedure TZOrderCommand.MoveItemToIndex(TargetIdx: Integer);
var
  Obj: TReportObject;
  CurrentIdx: Integer;
begin
  { TargetIdx is the final index after the move. Resolve the object by
    identity because stored indexes can be stale after other list changes.
    An absent object is a safe no-op; clamp requested targets to the ends. }
  if not Assigned(FList) then
    Exit;
  CurrentIdx := FList.IndexOf(FObj);
  if CurrentIdx < 0 then
    Exit;
  Obj := FList.Extract(FObj);
  if TargetIdx < 0 then
    TargetIdx := 0;
  if TargetIdx >= FList.Count then
    FList.Add(Obj)
  else
    FList.Insert(TargetIdx, Obj);
end;

procedure TZOrderCommand.Execute;  begin MoveItemToIndex(FNewIdx); end;
procedure TZOrderCommand.Rollback; begin MoveItemToIndex(FOldIdx); end;

// ===========================================================================
// TPropertyChangeCommand
// ===========================================================================

constructor TPropertyChangeCommand.Create(AObj: TObject; const Prop: string;
  const OldV, NewV: TValue);
begin
  inherited Create;
  FObj := AObj; FPropName := Prop; FOldValue := OldV; FNewValue := NewV;
  ActionName := 'Property Change';
end;

procedure SetPropertyValue(AObj: TObject; AProp: TRttiProperty;
  const AValue: TValue);
begin
{$IFDEF FPC}
  // FPC 3.2.4's SetValue rejects UnicodeString properties.
  if AProp.PropertyType.TypeKind = tkUString then
  begin
    SetUnicodeStrProp(AObj, AProp.Name, AValue.AsUnicodeString);
    Exit;
  end;
{$ENDIF}
  AProp.SetValue(AObj, AValue);
end;

procedure TPropertyChangeCommand.Execute;
var ctx: TRttiContext; p: TRttiProperty;
begin
  if not Assigned(FObj) then Exit;
  ctx := TRttiContext.Create;
  p   := ctx.GetType(FObj.ClassType).GetProperty(FPropName);
  if Assigned(p) then SetPropertyValue(FObj, p, FNewValue);
end;

procedure TPropertyChangeCommand.Rollback;
var ctx: TRttiContext; p: TRttiProperty;
begin
  if not Assigned(FObj) then Exit;
  ctx := TRttiContext.Create;
  p   := ctx.GetType(FObj.ClassType).GetProperty(FPropName);
  if Assigned(p) then SetPropertyValue(FObj, p, FOldValue);
end;

end.
