unit Test.Vittix.Report.UndoCommands;

(*
  Test.Vittix.Report.UndoCommands
  ===============================
  Headless contract and round-trip tests for TCommandManager and the concrete
  undo commands, in Vittix.Report.Undo (library) and Frm.Main.Commands
  (designer, reached through the test project's ..\vittixdesigner search path;
  Frm.Main.Commands.pas deliberately has no .dpr entry).

  Intentionally NOT covered
  -------------------------
  TReportMetadataChangeCommand.  Already covered by
  Test.Vittix.Designer.Preferences (Test_MetadataCommand_ExecuteAndRollback).
  There is now a single class (Frm.Main.Commands.pas, TEdit-bound); the
  form-bound duplicate in Frm.Main.pas was removed and the form uses it.

  Characterization / hardening
  ----------------------------
  - Pinned current behavior: TMacroCommand does not roll back on partial
    failure (when a later child raises, earlier children stay applied).
  - Hardened (undo hardening fix): TMacroCommand reports InvalidatesObjectRefs
    when any child does; TMultiMoveCommand skips nil items and tolerates short
    bounds arrays; TPropertyChangeCommand is a no-op for a nil target.
*)

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Rtti,
  System.Generics.Collections,
  Vcl.Graphics,
  Vittix.Report.Objects,
  Vittix.Report.Bands,
  Vittix.Report.Model,
  Vittix.Report.PageSettings,
  Vittix.Report.Serializer,
  Vittix.Report.DesignerControl,
  Vittix.Report.Undo,
  Frm.Main.Commands;

type
  [TestFixture]
  TTestCommandManagerContract = class
  public
    [Test] procedure Test_Clear_EmptiesBothStacks_AndFlagsTrack;
    [Test] procedure Test_DoCommandAfterUndo_ClearsRedo;
    [Test] procedure Test_Names_IndexOrder_AndOutOfRange;
    [Test] procedure Test_EmptyStacks_UndoRedoAreNoOps;
    [Test] procedure Test_Macro_SecondRaises_FirstStaysApplied_NoRollback;
    [Test] procedure Test_Macro_PropagatesInvalidates;
  end;

  [TestFixture]
  TTestLibraryCommandRoundTrips = class
  public
    [Test] procedure Test_Insert_Ownership_UndoRedo;
    [Test] procedure Test_Insert_ManagerFreedWhileUndone_FreesObject;
    [Test] procedure Test_Delete_TwoLists_OrderAndOwnership;
    [Test] procedure Test_MoveAndMultiMove_MultiStep;
    [Test] procedure Test_MultiMove_NilItemAndShortArrays_AreSafe;
    [Test] procedure Test_BandResize_AndDeleteBand;
    [Test] procedure Test_PropertyChange_RoundTrip_UnknownNameNoOp;
    [Test] procedure Test_PropertyChange_NilTarget_IsNoOp;
    [Test] procedure Test_EndToEnd_InsertMoveEditDelete_UndoAllRedoAll;
  end;

  [TestFixture]
  TTestDesignerCommandRoundTrips = class
  public
    [Test] procedure Test_PropertyBatch_RoundTrip;
    [Test] procedure Test_PropertyBatch_MissingNameAndShortArray_Safe;
    [Test] procedure Test_TextFont_RoundTrip_AndFontsFreed;
    [Test] procedure Test_ImagePicture_RoundTrip;
    [Test] procedure Test_PageSettings_CopiedNotAliased_RoundTrip;
    [Test] procedure Test_Snapshot_InvalidatesAndReloads;
  end;

implementation

type
  { Records Execute/Rollback calls into a shared log. }
  TLogAction = class(TUndoableAction)
  private
    FLog: TStrings;
    FTag: string;
  public
    constructor Create(ALog: TStrings; const ATag: string); reintroduce;
    procedure Execute; override;
    procedure Rollback; override;
  end;

  TInvalidatingLogAction = class(TLogAction)
  public
    function InvalidatesObjectRefs: Boolean; override;
  end;

  TRaisingAction = class(TUndoableAction)
  public
    procedure Execute; override;
    procedure Rollback; override;
  end;

  { Counts destructions so tests can assert ownership transfers. }
  TProbeText = class(TReportTextObject)
  public
    class var Destroyed: Integer;
    destructor Destroy; override;
  end;

constructor TLogAction.Create(ALog: TStrings; const ATag: string);
begin
  inherited Create;
  FLog := ALog;
  FTag := ATag;
  ActionName := ATag;
end;

procedure TLogAction.Execute;
begin
  FLog.Add('do:' + FTag);
end;

procedure TLogAction.Rollback;
begin
  FLog.Add('undo:' + FTag);
end;

function TInvalidatingLogAction.InvalidatesObjectRefs: Boolean;
begin
  Result := True;
end;

procedure TRaisingAction.Execute;
begin
  raise EInvalidOperation.Create('boom');
end;

procedure TRaisingAction.Rollback;
begin
end;

destructor TProbeText.Destroy;
begin
  Inc(Destroyed);
  inherited;
end;

function NewText(const AName: string; ALeft: Integer): TProbeText;
begin
  Result := TProbeText.Create;
  Result.Name := AName;
  Result.Bounds := Rect(ALeft, 0, ALeft + 10, 10);
end;

function ReportJSON(const ATitle: string): string;
var
  M: TReportModel;
begin
  M := TReportModel.Create;
  try
    M.Title := ATitle;
    Result := TReportSerializer.SaveToJSON(M);
  finally
    M.Free;
  end;
end;

{ TTestCommandManagerContract }

procedure TTestCommandManagerContract.Test_Clear_EmptiesBothStacks_AndFlagsTrack;
var
  Mgr: TCommandManager;
  Log: TStringList;
begin
  Log := TStringList.Create;
  Mgr := TCommandManager.Create;
  try
    Assert.IsFalse(Mgr.CanUndo);
    Assert.IsFalse(Mgr.CanRedo);
    Mgr.DoCommand(TLogAction.Create(Log, 'a'));
    Mgr.DoCommand(TLogAction.Create(Log, 'b'));
    Assert.IsTrue(Mgr.CanUndo);
    Assert.IsFalse(Mgr.CanRedo);
    Mgr.UndoLast;
    Assert.IsTrue(Mgr.CanUndo);
    Assert.IsTrue(Mgr.CanRedo);
    Mgr.UndoLast;
    Assert.IsFalse(Mgr.CanUndo);
    Assert.IsTrue(Mgr.CanRedo);
    Mgr.RedoLast;
    Assert.IsTrue(Mgr.CanUndo);
    Mgr.Clear;
    Assert.IsFalse(Mgr.CanUndo);
    Assert.IsFalse(Mgr.CanRedo);
    Assert.AreEqual(0, Mgr.UndoCount);
    Assert.AreEqual(0, Mgr.RedoCount);
  finally
    Mgr.Free;
    Log.Free;
  end;
end;

procedure TTestCommandManagerContract.Test_DoCommandAfterUndo_ClearsRedo;
var
  Mgr: TCommandManager;
  Log: TStringList;
begin
  Log := TStringList.Create;
  Mgr := TCommandManager.Create;
  try
    Mgr.DoCommand(TLogAction.Create(Log, 'a'));
    Mgr.UndoLast;
    Assert.IsTrue(Mgr.CanRedo);
    Mgr.DoCommand(TLogAction.Create(Log, 'b'));
    Assert.IsFalse(Mgr.CanRedo, 'a new command must clear the redo stack');
    Assert.AreEqual(1, Mgr.UndoCount);
    Assert.AreEqual('b', Mgr.NextUndoName);
  finally
    Mgr.Free;
    Log.Free;
  end;
end;

procedure TTestCommandManagerContract.Test_Names_IndexOrder_AndOutOfRange;
var
  Mgr: TCommandManager;
  Log: TStringList;
begin
  Log := TStringList.Create;
  Mgr := TCommandManager.Create;
  try
    Mgr.DoCommand(TLogAction.Create(Log, 'a'));
    Mgr.DoCommand(TLogAction.Create(Log, 'b'));
    Mgr.DoCommand(TLogAction.Create(Log, 'c'));
    Assert.AreEqual('c', Mgr.UndoName(0), 'index 0 = next command to undo');
    Assert.AreEqual('b', Mgr.UndoName(1));
    Assert.AreEqual('a', Mgr.UndoName(2));
    Assert.AreEqual('', Mgr.UndoName(3));
    Assert.AreEqual('', Mgr.UndoName(-1));
    Assert.AreEqual('c', Mgr.NextUndoName);
    Mgr.UndoLast;
    Mgr.UndoLast;
    Assert.AreEqual('b', Mgr.RedoName(0), 'index 0 = next command to redo');
    Assert.AreEqual('c', Mgr.RedoName(1));
    Assert.AreEqual('', Mgr.RedoName(2));
    Assert.AreEqual('', Mgr.RedoName(-1));
    Assert.AreEqual('b', Mgr.NextRedoName);
    Assert.AreEqual('a', Mgr.NextUndoName);
  finally
    Mgr.Free;
    Log.Free;
  end;
end;

procedure TTestCommandManagerContract.Test_EmptyStacks_UndoRedoAreNoOps;
var
  Mgr: TCommandManager;
begin
  Mgr := TCommandManager.Create;
  try
    Mgr.UndoLast;
    Mgr.RedoLast;
    Assert.IsFalse(Mgr.CanUndo);
    Assert.IsFalse(Mgr.CanRedo);
    Assert.AreEqual('', Mgr.NextUndoName);
    Assert.AreEqual('', Mgr.NextRedoName);
  finally
    Mgr.Free;
  end;
end;

procedure TTestCommandManagerContract.Test_Macro_SecondRaises_FirstStaysApplied_NoRollback;
var
  Mgr: TCommandManager;
  Log: TStringList;
  Macro: TMacroCommand;
  Raised: Boolean;
begin
  Log := TStringList.Create;
  Mgr := TCommandManager.Create;
  try
    Macro := TMacroCommand.Create;
    Macro.Add(TLogAction.Create(Log, 'first'));
    Macro.Add(TRaisingAction.Create);
    Raised := False;
    try
      Mgr.DoCommand(Macro);  // ownership passed; manager frees it on failure
    except
      on EInvalidOperation do Raised := True;
    end;
    Assert.IsTrue(Raised, 'the failure must propagate');
    Assert.AreEqual(1, Log.Count);
    Assert.AreEqual('do:first', Log[0], 'first child stays applied');
    Assert.IsFalse(Mgr.CanUndo, 'a failed macro must not enter history');
  finally
    Mgr.Free;
    Log.Free;
  end;
end;

procedure TTestCommandManagerContract.Test_Macro_PropagatesInvalidates;
var
  Mgr: TCommandManager;
  Log: TStringList;
  Plain, Inval: TMacroCommand;
begin
  Log := TStringList.Create;
  Mgr := TCommandManager.Create;
  try
    Plain := TMacroCommand.Create;
    try
      Plain.Add(TLogAction.Create(Log, 'x'));
      Assert.IsFalse(Plain.InvalidatesObjectRefs, 'plain children: false');
    finally
      Plain.Free;
    end;

    Mgr.DoCommand(TLogAction.Create(Log, 'old'));
    Inval := TMacroCommand.Create;
    Inval.Add(TLogAction.Create(Log, 'plain'));
    Inval.Add(TInvalidatingLogAction.Create(Log, 'snap'));
    Assert.IsTrue(Inval.InvalidatesObjectRefs,
      'a macro must report when any child invalidates object refs');
    Mgr.DoCommand(Inval);
    Assert.AreEqual(1, Mgr.UndoCount, 'older history dropped, macro kept');
  finally
    Mgr.Free;
    Log.Free;
  end;
end;

{ TTestLibraryCommandRoundTrips }

procedure TTestLibraryCommandRoundTrips.Test_Insert_Ownership_UndoRedo;
var
  List: TObjectList<TReportObject>;
  Mgr: TCommandManager;
  Obj: TProbeText;
begin
  TProbeText.Destroyed := 0;
  List := TObjectList<TReportObject>.Create(True);
  Mgr := TCommandManager.Create;
  try
    Obj := NewText('t', 0);
    Mgr.DoCommand(TInsertObjectCommand.Create(List, Obj));
    Assert.AreEqual(1, List.Count);
    Mgr.UndoLast;
    Assert.AreEqual(0, List.Count);
    Assert.AreEqual(0, TProbeText.Destroyed, 'command owns the object while undone');
    Mgr.RedoLast;
    Assert.AreEqual(1, List.Count);
    Assert.IsTrue(List[0] = Obj);
  finally
    Mgr.Free;
    Assert.AreEqual(0, TProbeText.Destroyed, 'list owns it while applied');
    List.Free;
  end;
  Assert.AreEqual(1, TProbeText.Destroyed, 'destroyed exactly once');
end;

procedure TTestLibraryCommandRoundTrips.Test_Insert_ManagerFreedWhileUndone_FreesObject;
var
  List: TObjectList<TReportObject>;
  Mgr: TCommandManager;
begin
  TProbeText.Destroyed := 0;
  List := TObjectList<TReportObject>.Create(True);
  try
    Mgr := TCommandManager.Create;
    Mgr.DoCommand(TInsertObjectCommand.Create(List, NewText('t', 0)));
    Mgr.UndoLast;
    Mgr.Free;
    Assert.AreEqual(1, TProbeText.Destroyed);
    Assert.AreEqual(0, List.Count);
  finally
    List.Free;
  end;
end;

procedure TTestLibraryCommandRoundTrips.Test_Delete_TwoLists_OrderAndOwnership;
var
  A, B: TObjectList<TReportObject>;
  Mgr: TCommandManager;
  A0, A1, A2, B0, B1: TReportObject;
begin
  TProbeText.Destroyed := 0;
  A := TObjectList<TReportObject>.Create(True);
  B := TObjectList<TReportObject>.Create(True);
  Mgr := TCommandManager.Create;
  try
    A0 := NewText('a0', 0); A1 := NewText('a1', 10); A2 := NewText('a2', 20);
    B0 := NewText('b0', 0); B1 := NewText('b1', 10);
    A.Add(A0); A.Add(A1); A.Add(A2);
    B.Add(B0); B.Add(B1);

    Mgr.DoCommand(TDeleteObjectsCommand.Create(
      TArray<TReportObject>.Create(A0, A2, B1),
      TArray<TObjectList<TReportObject>>.Create(A, A, B),
      TArray<Integer>.Create(0, 2, 1)));
    Assert.AreEqual(1, A.Count);
    Assert.IsTrue(A[0] = A1);
    Assert.AreEqual(1, B.Count);
    Assert.IsTrue(B[0] = B0);
    Assert.AreEqual(0, TProbeText.Destroyed, 'command buffer owns deleted objects');

    Mgr.UndoLast;
    Assert.AreEqual(3, A.Count);
    Assert.IsTrue((A[0] = A0) and (A[1] = A1) and (A[2] = A2), 'original order');
    Assert.AreEqual(2, B.Count);
    Assert.IsTrue((B[0] = B0) and (B[1] = B1));

    Mgr.RedoLast;
    Assert.AreEqual(1, A.Count);
    Assert.AreEqual(1, B.Count);
    Assert.AreEqual(0, TProbeText.Destroyed);
  finally
    Mgr.Free;   // frees the buffered (deleted) objects
    A.Free;
    B.Free;
  end;
  Assert.AreEqual(5, TProbeText.Destroyed, 'every object destroyed exactly once');
end;

procedure TTestLibraryCommandRoundTrips.Test_MoveAndMultiMove_MultiStep;
var
  Mgr: TCommandManager;
  O1, O2: TReportTextObject;
  R1, R2, N1, N2: TRect;
begin
  O1 := TReportTextObject.Create;
  O2 := TReportTextObject.Create;
  Mgr := TCommandManager.Create;
  try
    R1 := Rect(0, 0, 10, 10);  R2 := Rect(20, 0, 30, 10);
    N1 := Rect(5, 5, 15, 15);  N2 := Rect(25, 5, 35, 15);
    O1.Bounds := R1; O2.Bounds := R2;

    Mgr.DoCommand(TMoveObjectCommand.Create(O1, R1, N1));
    Mgr.DoCommand(TMultiMoveCommand.Create(
      TArray<TReportObject>.Create(O1, O2),
      TArray<TRect>.Create(N1, R2),
      TArray<TRect>.Create(Rect(7, 7, 17, 17), N2)));
    Assert.AreEqual(Rect(7, 7, 17, 17), O1.Bounds);
    Assert.AreEqual(N2, O2.Bounds);

    Mgr.UndoLast;
    Assert.AreEqual(N1, O1.Bounds);
    Assert.AreEqual(R2, O2.Bounds);
    Mgr.UndoLast;
    Assert.AreEqual(R1, O1.Bounds);
    Mgr.RedoLast;
    Assert.AreEqual(N1, O1.Bounds);
    Mgr.RedoLast;
    Assert.AreEqual(Rect(7, 7, 17, 17), O1.Bounds);
    Assert.AreEqual(N2, O2.Bounds);
  finally
    Mgr.Free;
    O1.Free;
    O2.Free;
  end;
end;

procedure TTestLibraryCommandRoundTrips.Test_MultiMove_NilItemAndShortArrays_AreSafe;
var
  Cmd: TMultiMoveCommand;
  O: TReportTextObject;
begin
  O := TReportTextObject.Create;
  try
    O.Bounds := Rect(0, 0, 1, 1);
    // nil item is skipped; the real item still moves
    Cmd := TMultiMoveCommand.Create(
      TArray<TReportObject>.Create(nil, O),
      TArray<TRect>.Create(Rect(0, 0, 1, 1), Rect(0, 0, 1, 1)),
      TArray<TRect>.Create(Rect(5, 5, 6, 6), Rect(7, 7, 8, 8)));
    try
      Cmd.Execute;
      Assert.AreEqual(Rect(7, 7, 8, 8), O.Bounds);
      Cmd.Rollback;
      Assert.AreEqual(Rect(0, 0, 1, 1), O.Bounds);
    finally
      Cmd.Free;
    end;

    // bounds arrays shorter than the item array: extra items are left alone
    Cmd := TMultiMoveCommand.Create(
      TArray<TReportObject>.Create(O, O),
      TArray<TRect>.Create(Rect(0, 0, 1, 1)),
      TArray<TRect>.Create(Rect(3, 3, 4, 4)));
    try
      Cmd.Execute;
      Assert.AreEqual(Rect(3, 3, 4, 4), O.Bounds);
    finally
      Cmd.Free;
    end;
  finally
    O.Free;
  end;
end;

procedure TTestLibraryCommandRoundTrips.Test_BandResize_AndDeleteBand;
var
  List: TObjectList<TReportObject>;
  Mgr: TCommandManager;
  Band0, Band1: TReportBand;
begin
  List := TObjectList<TReportObject>.Create(True);
  Mgr := TCommandManager.Create;
  try
    Band0 := TReportBand.Create; Band0.Height := 40;
    Band1 := TReportBand.Create; Band1.Height := 50;
    List.Add(Band0); List.Add(Band1);

    Mgr.DoCommand(TBandResizeCommand.Create(Band1, 50, 80));
    Assert.AreEqual(80, Band1.Height);
    Mgr.UndoLast;
    Assert.AreEqual(50, Band1.Height);
    Mgr.RedoLast;
    Assert.AreEqual(80, Band1.Height);

    Mgr.DoCommand(TDeleteBandCommand.Create(List, Band0, 0));
    Assert.AreEqual(1, List.Count);
    Assert.IsTrue(List[0] = Band1);
    Mgr.UndoLast;
    Assert.AreEqual(2, List.Count);
    Assert.IsTrue(List[0] = Band0, 'restored at original index');
    Mgr.RedoLast;
    Assert.AreEqual(1, List.Count);
    // Mgr.Free destroys the extracted band; List.Free the rest (leak check).
  finally
    Mgr.Free;
    List.Free;
  end;
end;

procedure TTestLibraryCommandRoundTrips.Test_PropertyChange_RoundTrip_UnknownNameNoOp;
var
  Mgr: TCommandManager;
  O: TReportTextObject;
begin
  O := TReportTextObject.Create;
  Mgr := TCommandManager.Create;
  try
    O.Text := 'old';
    Mgr.DoCommand(TPropertyChangeCommand.Create(O, 'Text',
      TValue.From<string>('old'), TValue.From<string>('new')));
    Assert.AreEqual('new', O.Text);
    Mgr.UndoLast;
    Assert.AreEqual('old', O.Text);
    Mgr.RedoLast;
    Assert.AreEqual('new', O.Text);

    Mgr.DoCommand(TPropertyChangeCommand.Create(O, 'NoSuchProperty',
      TValue.From<string>('a'), TValue.From<string>('b')));
    Assert.AreEqual('new', O.Text, 'unknown property is a no-op');
    Mgr.UndoLast;
    Assert.AreEqual('new', O.Text);
  finally
    Mgr.Free;
    O.Free;
  end;
end;

procedure TTestLibraryCommandRoundTrips.Test_PropertyChange_NilTarget_IsNoOp;
var
  Cmd: TPropertyChangeCommand;
begin
  Cmd := TPropertyChangeCommand.Create(nil, 'Text',
    TValue.From<string>('a'), TValue.From<string>('b'));
  try
    Cmd.Execute;
    Cmd.Rollback;
    Assert.Pass('nil target is a safe no-op');
  finally
    Cmd.Free;
  end;
end;

procedure TTestLibraryCommandRoundTrips.Test_EndToEnd_InsertMoveEditDelete_UndoAllRedoAll;
var
  List: TObjectList<TReportObject>;
  Mgr: TCommandManager;
  X: TReportTextObject;
  Y: TProbeText;
  B0, B1: TRect;
begin
  TProbeText.Destroyed := 0;
  List := TObjectList<TReportObject>.Create(True);
  Mgr := TCommandManager.Create;
  try
    X := TReportTextObject.Create;
    B0 := Rect(0, 0, 10, 10);
    B1 := Rect(30, 30, 40, 40);
    X.Bounds := B0;
    X.Text := 'a';
    List.Add(X);
    Y := NewText('y', 100);

    Mgr.DoCommand(TInsertObjectCommand.Create(List, Y));
    Mgr.DoCommand(TMoveObjectCommand.Create(X, B0, B1));
    Mgr.DoCommand(TPropertyChangeCommand.Create(X, 'Text',
      TValue.From<string>('a'), TValue.From<string>('b')));
    Mgr.DoCommand(TDeleteObjectsCommand.Create(
      TArray<TReportObject>.Create(Y),
      TArray<TObjectList<TReportObject>>.Create(List),
      TArray<Integer>.Create(1)));
    Assert.AreEqual(1, List.Count);

    while Mgr.CanUndo do
      Mgr.UndoLast;
    Assert.AreEqual(1, List.Count, 'inserted object removed again');
    Assert.IsTrue(List[0] = X);
    Assert.AreEqual(B0, X.Bounds);
    Assert.AreEqual('a', X.Text);
    Assert.AreEqual(0, TProbeText.Destroyed, 'Y is owned by its insert command');

    while Mgr.CanRedo do
      Mgr.RedoLast;
    Assert.AreEqual(1, List.Count, 'Y deleted again');
    Assert.IsTrue(List[0] = X);
    Assert.AreEqual(B1, X.Bounds);
    Assert.AreEqual('b', X.Text);
    Assert.AreEqual(0, TProbeText.Destroyed, 'Y is owned by the delete buffer');
  finally
    Mgr.Free;
    List.Free;
  end;
  Assert.AreEqual(1, TProbeText.Destroyed, 'Y destroyed exactly once');
end;

{ TTestDesignerCommandRoundTrips }

procedure TTestDesignerCommandRoundTrips.Test_PropertyBatch_RoundTrip;
var
  Mgr: TCommandManager;
  O: TReportTextObject;
begin
  O := TReportTextObject.Create;
  Mgr := TCommandManager.Create;
  try
    O.Text := 'a';
    O.Name := 'n1';
    Mgr.DoCommand(TPropertyBatchChangeCommand.Create(O,
      TArray<string>.Create('Text', 'Name'),
      TArray<TValue>.Create(TValue.From<string>('a'), TValue.From<string>('n1')),
      TArray<TValue>.Create(TValue.From<string>('b'), TValue.From<string>('n2'))));
    Assert.AreEqual('b', O.Text);
    Assert.AreEqual('n2', O.Name);
    Mgr.UndoLast;
    Assert.AreEqual('a', O.Text);
    Assert.AreEqual('n1', O.Name);
    Mgr.RedoLast;
    Assert.AreEqual('b', O.Text);
    Assert.AreEqual('n2', O.Name);
  finally
    Mgr.Free;
    O.Free;
  end;
end;

procedure TTestDesignerCommandRoundTrips.Test_PropertyBatch_MissingNameAndShortArray_Safe;
var
  Mgr: TCommandManager;
  O: TReportTextObject;
begin
  O := TReportTextObject.Create;
  Mgr := TCommandManager.Create;
  try
    O.Text := 'a';
    Mgr.DoCommand(TPropertyBatchChangeCommand.Create(O,
      TArray<string>.Create('Missing', 'Text'),
      TArray<TValue>.Create(TValue.From<string>('x')),     // shorter than names
      TArray<TValue>.Create(TValue.From<string>('y'))));
    Assert.AreEqual('a', O.Text, 'second name has no value, so it is skipped');
    Mgr.UndoLast;
    Assert.AreEqual('a', O.Text);
  finally
    Mgr.Free;
    O.Free;
  end;
end;

procedure TTestDesignerCommandRoundTrips.Test_TextFont_RoundTrip_AndFontsFreed;
var
  Mgr: TCommandManager;
  O: TReportTextObject;
  OldF, NewF: TFont;
begin
  O := TReportTextObject.Create;
  OldF := TFont.Create;
  NewF := TFont.Create;
  Mgr := TCommandManager.Create;
  try
    OldF.Name := 'Arial';  OldF.Size := 10;
    NewF.Name := 'Courier New';  NewF.Size := 14;
    O.Font.Assign(OldF);
    Mgr.DoCommand(TTextFontChangeCommand.Create(O, OldF, NewF));
    Assert.AreEqual('Courier New', O.Font.Name);
    Assert.AreEqual(14, O.Font.Size);
    // The command copies the fonts; the caller's instances stay independent.
    OldF.Size := 99;
    NewF.Size := 98;
    Mgr.UndoLast;
    Assert.AreEqual('Arial', O.Font.Name);
    Assert.AreEqual(10, O.Font.Size);
    Mgr.RedoLast;
    Assert.AreEqual(14, O.Font.Size);
  finally
    Mgr.Free;   // frees the command's stored fonts
    OldF.Free;
    NewF.Free;
    O.Free;
  end;
end;

procedure TTestDesignerCommandRoundTrips.Test_ImagePicture_RoundTrip;
var
  Mgr: TCommandManager;
  O: TReportImageObject;
  OldP, NewP: TPicture;
begin
  O := TReportImageObject.Create;
  OldP := TPicture.Create;
  NewP := TPicture.Create;
  Mgr := TCommandManager.Create;
  try
    OldP.Bitmap.SetSize(4, 4);
    NewP.Bitmap.SetSize(8, 6);
    O.Picture.Assign(OldP);
    Mgr.DoCommand(TImagePictureChangeCommand.Create(O, OldP, NewP));
    Assert.AreEqual(8, O.Picture.Width);
    Assert.AreEqual(6, O.Picture.Height);
    Mgr.UndoLast;
    Assert.AreEqual(4, O.Picture.Width);
    Assert.AreEqual(4, O.Picture.Height);
    Mgr.RedoLast;
    Assert.AreEqual(8, O.Picture.Width);
  finally
    Mgr.Free;
    OldP.Free;
    NewP.Free;
    O.Free;
  end;
end;

procedure TTestDesignerCommandRoundTrips.Test_PageSettings_CopiedNotAliased_RoundTrip;
var
  D: TVittixReportDesigner;
  Mgr: TCommandManager;
  OldS, NewS: TReportPageSettings;
begin
  D := TVittixReportDesigner.Create(nil);
  OldS := TReportPageSettings.Create;
  NewS := TReportPageSettings.Create;
  Mgr := TCommandManager.Create;
  try
    D.ReportJSON := ReportJSON('t');
    OldS.Orientation := orPortrait;
    NewS.Orientation := orLandscape;
    D.Report.PageSettings.Orientation := orPortrait;

    Mgr.DoCommand(TPageSettingsChangeCommand.Create(D, OldS, NewS));
    // Mutating the sources after construction must not change the command.
    NewS.Orientation := orPortrait;
    OldS.Orientation := orLandscape;
    Assert.IsTrue(D.Report.PageSettings.Orientation = orLandscape);

    Mgr.UndoLast;
    Assert.IsTrue(D.Report.PageSettings.Orientation = orPortrait);
    Mgr.RedoLast;
    Assert.IsTrue(D.Report.PageSettings.Orientation = orLandscape);
  finally
    Mgr.Free;
    NewS.Free;
    OldS.Free;
    D.Free;
  end;
end;

procedure TTestDesignerCommandRoundTrips.Test_Snapshot_InvalidatesAndReloads;
var
  D: TVittixReportDesigner;
  Log: TStringList;
  Cmd: TReportSnapshotCommand;
begin
  Log := TStringList.Create;
  D := TVittixReportDesigner.Create(nil);
  try
    D.ReportJSON := ReportJSON('A');
    D.Commands.DoCommand(TLogAction.Create(Log, 'older'));
    Assert.AreEqual(1, D.Commands.UndoCount);

    Cmd := TReportSnapshotCommand.Create(D, ReportJSON('A'), ReportJSON('B'));
    Assert.IsTrue(Cmd.InvalidatesObjectRefs);
    D.Commands.DoCommand(Cmd);
    Assert.AreEqual('B', D.Report.Title);
    Assert.AreEqual(1, D.Commands.UndoCount, 'older history dropped, snapshot kept');
    Assert.AreEqual(0, D.Commands.RedoCount);

    D.Commands.Undo;
    Assert.AreEqual('A', D.Report.Title);
    Assert.AreEqual(1, D.Commands.RedoCount);
    D.Commands.Redo;
    Assert.AreEqual('B', D.Report.Title);
  finally
    D.Free;
    Log.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestCommandManagerContract);
  TDUnitX.RegisterTestFixture(TTestLibraryCommandRoundTrips);
  TDUnitX.RegisterTestFixture(TTestDesignerCommandRoundTrips);

end.
