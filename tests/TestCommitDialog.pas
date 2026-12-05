unit TestCommitDialog;

interface

uses
  System.SysUtils, System.UITypes,

  Vcl.Controls, Vcl.Dialogs, Vcl.ExtCtrls,

  DUnitX.TestFramework,

  UCommitDialog, UGitClient;

type
  TCommitDialogProbe = class(TfrmCommitDialog)
  protected
    function CommitPaths(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
      out aError: string): Boolean; override;
    procedure ShowCommitMessage(const aText: string; aType: TMsgDlgType); override;
  public
    FakeCommit: Boolean;
    FakeResult: Boolean;
    FakeRaise: Boolean;
    CommitCalls: Integer;
    CommitEnabledDuringCommit: Boolean;
    CancelEnabledDuringCommit: Boolean;
    CursorDuringCommit: TCursor;
    MessageCount: Integer;
    MessageText: string;
    MessageType: TMsgDlgType;
    ModalResultAtMessage: TModalResult;
    CommitEnabledAtMessage: Boolean;
    CancelEnabledAtMessage: Boolean;
    CursorAtMessage: TCursor;
  end;

  TModalStep = reference to procedure(aDialog: TfrmCommitDialog; aTick: Integer);

  // Drives the dialog from inside the modal loop that TfrmCommitDialog.Execute runs.
  TModalDriver = class
  private
    fTimer: TTimer;
    fStep: TModalStep;
    fTick: Integer;
    fFailure: string;
    procedure TimerTick(aSender: TObject);
  public
    constructor Create(const aStep: TModalStep);
    destructor Destroy; override;
    property Failure: string read fFailure;
    property Ticks: Integer read fTick;
  end;

  [TestFixture]
  TCommitDialogTests = class
  private
    fGit: TGitClient;
    fRoot: string;
    function Git(const aArgs: TArray<string>): string;
    procedure WriteFile(const aPath, aText: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure DefaultsCommitTrackedOnly;
    [Test] procedure CheckedUntrackedAndVerbatimMessage;
    [Test] procedure BlankMessageAndEmptySelectionAreRejected;
    [Test] procedure RenameDeleteAndUnicodeLeaveOtherChangesAlone;
    [Test] procedure StatusLimitCountsWholeRows;
    [Test] procedure DialogKeyboardAndValidation;
    [Test] procedure OpensOnFirstFileAndSpaceTogglesIt;
    [Test] procedure HintSaysWhatIsMissingWithoutMovingFocus;
    [Test] procedure NoChangesExplainsItselfAndEscapeCloses;
    [Test] procedure RenamedFileReadsNewNameFirst;
    [Test] procedure FailingHookKeepsRepositoryAndDialogUsable;
    [Test] procedure CommitIsBusyAndRestoredWhateverTheResult;
    [Test] procedure WarningAfterCommitIsShownBeforeClosing;
    [Test] procedure ButtonsAreSystemDrawn;
  end;

implementation

uses
  System.Classes, System.IOUtils, System.Variants,

  Winapi.ActiveX, Winapi.Messages, Winapi.OleAcc, Winapi.Windows,

  Vcl.Forms, Vcl.StdCtrls,

  UModels;

const
  cDumpVariable = 'REPOPULSE_A11Y_DUMP';
  cRoleList = $21;
  cRoleListItem = $22;
  cRoleCheckButton = $2C;
  cStateSelected = $2;
  cStateFocused = $4;
  cStateChecked = $10;

function TCommitDialogProbe.CommitPaths(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
  out aError: string): Boolean;
begin
  Inc(CommitCalls);
  CommitEnabledDuringCommit := btnCommit.Enabled;
  CancelEnabledDuringCommit := btnCancel.Enabled;
  CursorDuringCommit := Screen.Cursor;
  if FakeRaise then
    raise EInOutError.Create('commit raised');
  if not FakeCommit then
    Exit(inherited CommitPaths(aRepoRoot, aMessage, aPaths, aError));
  Result := FakeResult;
  if Result then
    aError := ''
  else
    aError := 'commit failed';
end;

procedure TCommitDialogProbe.ShowCommitMessage(const aText: string; aType: TMsgDlgType);
begin
  Inc(MessageCount);
  MessageText := aText;
  MessageType := aType;
  ModalResultAtMessage := ModalResult;
  CommitEnabledAtMessage := btnCommit.Enabled;
  CancelEnabledAtMessage := btnCancel.Enabled;
  CursorAtMessage := Screen.Cursor;
end;

constructor TModalDriver.Create(const aStep: TModalStep);
begin
  inherited Create;
  fStep := aStep;
  fTimer := TTimer.Create(nil);
  fTimer.Interval := 50;
  fTimer.OnTimer := TimerTick;
end;

destructor TModalDriver.Destroy;
begin
  fTimer.Free;
  inherited;
end;

procedure TModalDriver.TimerTick(aSender: TObject);
const
  cGiveUpTick = 200;
var
  i: Integer;
begin
  for i := 0 to Screen.FormCount - 1 do
    if (Screen.Forms[i] is TfrmCommitDialog) and Screen.Forms[i].Visible then
    begin
      Inc(fTick);
      try
        if fTick >= cGiveUpTick then
          Assert.Fail('The commit dialog did not close');
        fStep(TfrmCommitDialog(Screen.Forms[i]), fTick);
      except
        on E: Exception do
        begin
          // Report outside the modal loop; an escaping exception would only reach Application.HandleException.
          fFailure := E.Message;
          Screen.Forms[i].ModalResult := mrAbort;
        end;
      end;
      Exit;
    end;
end;

function AccessibleFor(aControl: TWinControl): IAccessible;
begin
  Assert.AreEqual(Integer(S_OK), Integer(AccessibleObjectFromWindow(aControl.Handle, DWORD(OBJID_CLIENT),
    IID_IAccessible, Result)), aControl.Name);
end;

function AccessibleName(const aAccessible: IAccessible; aChild: Integer): string;
var
  lName: WideString;
begin
  if aAccessible.Get_accName(aChild, lName) <> S_OK then
    Exit('');
  Result := lName;
end;

function AccessibleRole(const aAccessible: IAccessible; aChild: Integer): Integer;
var
  lRole: OleVariant;
begin
  Assert.AreEqual(Integer(S_OK), Integer(aAccessible.Get_accRole(aChild, lRole)),
    'role of ' + AccessibleName(aAccessible, CHILDID_SELF) + ' child ' + IntToStr(aChild));
  Result := lRole;
end;

function AccessibleState(const aAccessible: IAccessible; aChild: Integer): Integer;
var
  lState: OleVariant;
begin
  Assert.AreEqual(Integer(S_OK), Integer(aAccessible.Get_accState(aChild, lState)),
    'state of ' + AccessibleName(aAccessible, CHILDID_SELF) + ' child ' + IntToStr(aChild));
  Result := lState;
end;

function RoleText(aRole: Integer): string;
begin
  case aRole of
    $0A: Result := 'client';
    cRoleList: Result := 'list';
    cRoleListItem: Result := 'list item';
    $29: Result := 'static text';
    $2A: Result := 'editable text';
    $2B: Result := 'push button';
    cRoleCheckButton: Result := 'check box';
  else
    Result := 'role ' + IntToStr(aRole);
  end;
end;

function StateText(aState: Integer): string;
const
  cBits: array[0..7] of Integer = ($1, $2, $4, $10, $40, $8000, $100000, $200000);
  cNames: array[0..7] of string = ('unavailable', 'selected', 'focused', 'checked', 'read only', 'invisible',
    'focusable', 'selectable');
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(cBits) do
    if (aState and cBits[i]) <> 0 then
      Result := Result + cNames[i] + ', ';
  Result := Format('%s(0x%x)', [Result, aState]);
end;

function AccessibleLine(const aLabel: string; const aAccessible: IAccessible; aChild: Integer): string;
begin
  Result := Format('%s: name="%s"; role=%s; state=%s', [aLabel, AccessibleName(aAccessible, aChild),
    RoleText(AccessibleRole(aAccessible, aChild)), StateText(AccessibleState(aAccessible, aChild))]);
end;

// Writes the MSAA view of the open dialog when REPOPULSE_A11Y_DUMP names a file.
procedure DumpAccessibility(const aTitle: string; aDialog: TfrmCommitDialog);
var
  lPath: string;
  lLines: TStringList;
  lControl: TWinControl;
  lControls: TArray<TWinControl>;
  lList: IAccessible;
  lCount, i: Integer;
begin
  lPath := GetEnvironmentVariable(cDumpVariable);
  if lPath = '' then
    Exit;
  lLines := TStringList.Create;
  try
    lLines.Add('== ' + aTitle);
    lLines.Add('Control with focus: ' + aDialog.ActiveControl.Name);
    lLines.Add('Dialog is the foreground window (MSAA focused state needs it): ' +
      BoolToStr(GetForegroundWindow = aDialog.Handle, True));
    lControls := [aDialog, aDialog.lblRepository, aDialog.edtRepository, aDialog.lblFiles, aDialog.lstFiles,
      aDialog.lblMessage, aDialog.memMessage, aDialog.lblHint, aDialog.btnCommit, aDialog.btnCancel];
    for lControl in lControls do
      lLines.Add(AccessibleLine(lControl.Name, AccessibleFor(lControl), CHILDID_SELF));
    lList := AccessibleFor(aDialog.lstFiles);
    // accChildCount also counts the hidden column header, which has no simple child id; list the file items only.
    Assert.AreEqual(Integer(S_OK), Integer(lList.Get_accChildCount(lCount)));
    lLines.Add(Format('lstFiles accessible child count: %d (files: %d)', [lCount, aDialog.lstFiles.Items.Count]));
    for i := 1 to aDialog.lstFiles.Items.Count do
      lLines.Add(AccessibleLine(Format('lstFiles item %d', [i]), lList, i));
    lLines.Add('');
    TFile.AppendAllText(lPath, lLines.Text, TEncoding.UTF8);
  finally
    lLines.Free;
  end;
end;

function TCommitDialogTests.Git(const aArgs: TArray<string>): string;
var
  lError: string;
  lResult: TGitResult;
begin
  Assert.IsTrue(fGit.TryRunGit(fRoot, aArgs, lResult, lError, 0), lError);
  Assert.AreEqual(Cardinal(0), lResult.ExitCode, lResult.OutputText);
  Result := lResult.OutputText;
end;

procedure TCommitDialogTests.WriteFile(const aPath, aText: string);
begin
  TFile.WriteAllBytes(TPath.Combine(fRoot, aPath), TEncoding.UTF8.GetBytes(aText));
end;

procedure TCommitDialogTests.Setup;
begin
  fGit := TGitClient.Create;
  fRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseCommit-' + TPath.GetRandomFileName);
  TDirectory.CreateDirectory(fRoot);
  Git(['init', '-q']);
  Git(['config', 'user.name', 'RepoPulse Test']);
  Git(['config', 'user.email', 'repo-pulse@example.invalid']);
  Git(['config', 'commit.gpgSign', 'false']);
  Git(['config', 'core.autocrlf', 'false']);
  Git(['config', 'core.hooksPath', '.git/no-test-hooks']);
  WriteFile('a.txt', 'original');
  Git(['add', '--', 'a.txt']);
  Git(['commit', '-qm', 'Initial']);
  WriteFile('a.txt', 'modified');
  WriteFile('new.txt', 'new');
end;

procedure TCommitDialogTests.TearDown;
begin
  fGit.Free;
  if TDirectory.Exists(fRoot) then
    TDirectory.Delete(fRoot, True);
end;

procedure TCommitDialogTests.DefaultsCommitTrackedOnly;
var
  lDialog: TfrmCommitDialog;
  lError: string;
begin
  lDialog := TfrmCommitDialog.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    Assert.AreEqual('a.txt (modified)', lDialog.lstFiles.Items[0].Caption);
    Assert.IsTrue(lDialog.lstFiles.Items[0].Checked);
    Assert.AreEqual('new.txt (untracked)', lDialog.lstFiles.Items[1].Caption);
    Assert.IsFalse(lDialog.lstFiles.Items[1].Checked);
    lDialog.memMessage.Text := 'Tracked';
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    Assert.IsTrue(lDialog.TryCommitSelection(lError), lError);
    Assert.AreEqual('', lError);
  finally
    lDialog.Free;
  end;
  Assert.AreEqual('a.txt'#10, Git(['diff-tree', '--no-commit-id', '--name-only', '-r', 'HEAD']));
  Assert.AreEqual('?? new.txt'#10, Git(['status', '--porcelain']));
end;

procedure TCommitDialogTests.CheckedUntrackedAndVerbatimMessage;
const
  cMessage = 'First paragraph'#13#10#13#10'# Keep this line '#13#10'UTF-8: '#$017C;
  cExpected = 'First paragraph'#10#10'# Keep this line '#10'UTF-8: '#$017C;
var
  lDialog: TfrmCommitDialog;
  lError: string;
begin
  lDialog := TfrmCommitDialog.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lDialog.lstFiles.Items[1].Checked := True;
    lDialog.memMessage.Text := cMessage;
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    Assert.IsTrue(lDialog.TryCommitSelection(lError), lError);
    Assert.AreEqual('', lError);
  finally
    lDialog.Free;
  end;
  Assert.AreEqual('a.txt'#10'new.txt'#10, Git(['diff-tree', '--no-commit-id', '--name-only', '-r', 'HEAD']));
  Assert.AreEqual(cExpected + #10, Git(['log', '-1', '--format=%B']));
  Assert.AreEqual('', Git(['status', '--porcelain']));
end;

procedure TCommitDialogTests.BlankMessageAndEmptySelectionAreRejected;
var
  lBefore: string;
  lError: string;
begin
  lBefore := Git(['rev-parse', 'HEAD']);
  Assert.IsFalse(fGit.TryCommitSelected(fRoot, ' '#9#10, ['a.txt'], lError));
  Assert.AreEqual('Enter a commit message.', lError);
  Assert.IsFalse(fGit.TryCommitSelected(fRoot, 'Valid', [], lError));
  Assert.AreEqual('Select at least one file to commit.', lError);
  Assert.AreEqual(lBefore, Git(['rev-parse', 'HEAD']));
end;

procedure TCommitDialogTests.RenameDeleteAndUnicodeLeaveOtherChangesAlone;
const
  cUnicodePath = 'file '#$017C' name.txt';
var
  lCached: string;
  lDialog: TfrmCommitDialog;
  lError: string;
  lUnstaged: string;
begin
  WriteFile('old.txt', 'rename content');
  WriteFile('delete.txt', 'delete content');
  Git(['add', '--', 'old.txt', 'delete.txt']);
  Git(['commit', '-qm', 'More tracked files']);
  Git(['mv', 'old.txt', 'renamed.txt']);
  TFile.Delete(TPath.Combine(fRoot, 'delete.txt'));
  WriteFile(cUnicodePath, 'unicode content');
  Git(['add', '--', 'a.txt']);
  WriteFile('a.txt', 'different unstaged content');

  lCached := Git(['diff', '--cached', '--', 'a.txt']);
  lUnstaged := Git(['diff', '--', 'a.txt']);
  lDialog := TfrmCommitDialog.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    Assert.AreEqual('delete.txt (deleted)', lDialog.lstFiles.Items[1].Caption);
    Assert.AreEqual('renamed.txt (renamed from old.txt)', lDialog.lstFiles.Items[2].Caption);
    lDialog.lstFiles.Items[0].Checked := False;
    Assert.AreEqual(cUnicodePath + ' (untracked)', lDialog.lstFiles.Items[3].Caption);
    lDialog.lstFiles.Items[3].Checked := True;
    lDialog.memMessage.Text := 'Selected changes';
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    Assert.IsTrue(lDialog.TryCommitSelection(lError), lError);
    Assert.AreEqual('', lError);
  finally
    lDialog.Free;
  end;
  Assert.AreEqual('D'#0'delete.txt'#0'A'#0 + cUnicodePath + #0'D'#0'old.txt'#0'A'#0'renamed.txt'#0,
    Git(['diff-tree', '--no-commit-id', '--no-renames', '--name-status', '-z', '-r', 'HEAD']));
  Assert.AreEqual(lCached, Git(['diff', '--cached', '--', 'a.txt']));
  Assert.AreEqual(lUnstaged, Git(['diff', '--', 'a.txt']));
  Assert.AreEqual('MM a.txt'#10'?? new.txt'#10, Git(['status', '--porcelain']));
end;

procedure TCommitDialogTests.StatusLimitCountsWholeRows;
var
  lChanges: TArray<TGitCommitChange>;
  lCount: Integer;
  lError: string;
begin
  WriteFile('added.txt', 'staged addition');
  Git(['add', '--', 'added.txt']);
  Assert.IsTrue(fGit.TryGetCommitChanges(fRoot, 2, lChanges, lCount, lError), lError);
  Assert.AreEqual(2, Length(lChanges));
  Assert.AreEqual(3, lCount);
  Assert.AreEqual('added.txt', lChanges[1].Path);
  Assert.AreEqual(Integer(gcsAdded), Integer(lChanges[1].State));
end;

procedure TCommitDialogTests.DialogKeyboardAndValidation;
var
  lDialog: TfrmCommitDialog;
  lError: string;
  lKey: Word;
begin
  lDialog := TfrmCommitDialog.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    Assert.AreEqual(fRoot, lDialog.edtRepository.Text);
    Assert.IsTrue(lDialog.lblRepository.FocusControl = lDialog.edtRepository);
    Assert.IsTrue(lDialog.lblFiles.FocusControl = lDialog.lstFiles);
    Assert.IsTrue(lDialog.lblMessage.FocusControl = lDialog.memMessage);
    Assert.IsTrue(Pos('&', lDialog.lblRepository.Caption) > 0);
    Assert.IsTrue(Pos('&', lDialog.lblFiles.Caption) > 0);
    Assert.IsTrue(Pos('&', lDialog.lblMessage.Caption) > 0);
    Assert.IsTrue(lDialog.pnlRepository.TabOrder < lDialog.pnlFiles.TabOrder);
    Assert.IsTrue(lDialog.pnlFiles.TabOrder < lDialog.pnlMessage.TabOrder);
    Assert.IsTrue(lDialog.pnlMessage.TabOrder < lDialog.pnlActions.TabOrder);
    Assert.IsTrue(lDialog.lstFiles.Checkboxes);
    Assert.IsTrue(lDialog.memMessage.WantReturns);
    Assert.IsTrue(lDialog.btnCommit.Default);
    Assert.IsTrue(lDialog.btnCancel.Cancel);
    Assert.IsTrue(lDialog.KeyPreview);
    Assert.IsTrue(lDialog.btnCommit.TabOrder < lDialog.btnCancel.TabOrder);
    Assert.IsFalse(lDialog.btnCommit.Enabled);
    lDialog.memMessage.Text := ' '#9#13#10;
    Assert.IsFalse(lDialog.btnCommit.Enabled);
    lDialog.memMessage.Text := 'Message';
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    lDialog.lstFiles.Items[0].Checked := False;
    Assert.IsFalse(lDialog.btnCommit.Enabled);
    lDialog.lstFiles.Items[1].Checked := True;
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    lKey := VK_ESCAPE;
    lDialog.FormKeyDown(lDialog, lKey, []);
    Assert.AreEqual(Word(0), lKey);
    Assert.AreEqual(mrCancel, lDialog.ModalResult);
  finally
    lDialog.Free;
  end;
end;

procedure TCommitDialogTests.OpensOnFirstFileAndSpaceTogglesIt;
var
  lDriver: TModalDriver;
  lError: string;
  lSteps: Integer;
begin
  lSteps := 0;
  lDriver := TModalDriver.Create(
    procedure(aDialog: TfrmCommitDialog; aTick: Integer)
    var
      lList: IAccessible;
      lFocus: OleVariant;
    begin
      if aTick = 1 then
      begin
        Assert.IsTrue(aDialog.ActiveControl = aDialog.lstFiles, 'The file list must be the active control');
        Assert.IsTrue(GetFocus = aDialog.lstFiles.Handle, 'The file list must own keyboard focus');
        Assert.AreEqual('a.txt (modified)', aDialog.lstFiles.Items[0].Caption);
        Assert.IsTrue(aDialog.lstFiles.ItemFocused = aDialog.lstFiles.Items[0]);
        Assert.IsTrue(aDialog.lstFiles.Selected = aDialog.lstFiles.Items[0]);
        Assert.AreEqual(1, Integer(aDialog.lstFiles.SelCount));
        DumpAccessibility('Dialog as opened: one modified and one untracked file', aDialog);

        Assert.AreEqual('Repository', AccessibleName(AccessibleFor(aDialog.edtRepository), CHILDID_SELF));
        Assert.AreEqual('Commit message', AccessibleName(AccessibleFor(aDialog.memMessage), CHILDID_SELF));
        lList := AccessibleFor(aDialog.lstFiles);
        Assert.AreEqual('Changed files (2)', AccessibleName(lList, CHILDID_SELF));
        Assert.AreEqual('a.txt (modified)', AccessibleName(lList, 1));
        Assert.AreEqual('new.txt (untracked)', AccessibleName(lList, 2));
        Assert.AreEqual(cRoleCheckButton, AccessibleRole(lList, 1));
        Assert.AreEqual(cStateSelected or cStateChecked,
          AccessibleState(lList, 1) and (cStateSelected or cStateChecked));
        Assert.AreEqual(0, AccessibleState(lList, 2) and (cStateFocused or cStateSelected or cStateChecked));
        // MSAA reports a focused item only while the dialog is the desktop's foreground window, which another
        // process can prevent. The thread's keyboard focus and the list's focused item are asserted above.
        if GetForegroundWindow = aDialog.Handle then
        begin
          Assert.AreEqual(cStateFocused, AccessibleState(lList, 1) and cStateFocused);
          Assert.AreEqual(Integer(S_OK), Integer(lList.Get_accFocus(lFocus)));
          Assert.AreEqual(1, Integer(lFocus));
        end;
        Assert.AreEqual('Enter a commit message.',
          AccessibleName(AccessibleFor(aDialog.lblHint), CHILDID_SELF));

        PostMessage(aDialog.lstFiles.Handle, WM_KEYDOWN, VK_SPACE, $00390001);
        PostMessage(aDialog.lstFiles.Handle, WM_KEYUP, VK_SPACE, LPARAM($C0390001));
        Inc(lSteps);
      end else if aTick = 4 then
      begin
        Assert.IsFalse(aDialog.lstFiles.Items[0].Checked, 'Space must toggle the focused file at once');
        Assert.AreEqual(0, AccessibleState(AccessibleFor(aDialog.lstFiles), 1) and cStateChecked);
        Inc(lSteps);
        aDialog.ModalResult := mrCancel;
      end;
    end);
  try
    Assert.IsFalse(TfrmCommitDialog.Execute(nil, fGit, fRoot, lError));
    Assert.AreEqual('', lDriver.Failure);
    Assert.AreEqual(2, lSteps);
  finally
    lDriver.Free;
  end;
end;

procedure TCommitDialogTests.HintSaysWhatIsMissingWithoutMovingFocus;
var
  lDialog: TfrmCommitDialog;
  lError: string;
  lFocused: TWinControl;
begin
  lDialog := TfrmCommitDialog.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lFocused := lDialog.ActiveControl;
    Assert.AreEqual('Enter a commit message.', lDialog.lblHint.Caption);
    Assert.IsFalse(lDialog.btnCommit.Enabled);
    lDialog.memMessage.Text := 'Message';
    Assert.AreEqual('', lDialog.lblHint.Caption);
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    lDialog.lstFiles.Items[0].Checked := False;
    Assert.AreEqual('Check at least one file.', lDialog.lblHint.Caption);
    Assert.IsFalse(lDialog.btnCommit.Enabled);
    lDialog.memMessage.Text := ' '#9#13#10;
    Assert.AreEqual('Check at least one file. Enter a commit message.', lDialog.lblHint.Caption);
    lDialog.lstFiles.Items[1].Checked := True;
    Assert.AreEqual('Enter a commit message.', lDialog.lblHint.Caption);
    Assert.IsTrue(lDialog.ActiveControl = lFocused, 'A changing hint must not move focus');
    // The hint sits under the message field and is not a tab stop.
    Assert.IsTrue(lDialog.lblHint.Parent = lDialog.pnlMessage);
    Assert.IsTrue(lDialog.lblHint.Top >= lDialog.memMessage.BoundsRect.Bottom);
    Assert.IsFalse(lDialog.lblHint.TabStop);
  finally
    lDialog.Free;
  end;
end;

procedure TCommitDialogTests.NoChangesExplainsItselfAndEscapeCloses;
var
  lDriver: TModalDriver;
  lError: string;
  lEscapeSent: Boolean;
begin
  Git(['add', '--', 'a.txt', 'new.txt']);
  Git(['commit', '-qm', 'Everything']);
  lEscapeSent := False;
  lDriver := TModalDriver.Create(
    procedure(aDialog: TfrmCommitDialog; aTick: Integer)
    begin
      if aTick = 1 then
      begin
        Assert.AreEqual(0, aDialog.lstFiles.Items.Count);
        Assert.AreEqual('This repository has no changes to commit.', aDialog.lblHint.Caption);
        Assert.IsFalse(aDialog.btnCommit.Enabled);
        aDialog.memMessage.Text := 'Message';
        Assert.AreEqual('This repository has no changes to commit.', aDialog.lblHint.Caption);
        Assert.IsFalse(aDialog.btnCommit.Enabled);
        aDialog.memMessage.Clear;
        Assert.IsTrue(GetFocus = aDialog.lstFiles.Handle, 'The empty file list keeps the initial focus');
        DumpAccessibility('Repository without changes', aDialog);
        PostMessage(GetFocus, WM_KEYDOWN, VK_ESCAPE, $00010001);
        lEscapeSent := True;
      end else if aTick > 20 then
        Assert.Fail('Escape did not close the dialog');
    end);
  try
    Assert.IsFalse(TfrmCommitDialog.Execute(nil, fGit, fRoot, lError));
    Assert.AreEqual('', lDriver.Failure);
    Assert.IsTrue(lEscapeSent);
  finally
    lDriver.Free;
  end;
end;

procedure TCommitDialogTests.RenamedFileReadsNewNameFirst;
var
  lDialog: TfrmCommitDialog;
  lError: string;
begin
  WriteFile('old.txt', 'rename content');
  Git(['add', '--', 'old.txt']);
  Git(['commit', '-qm', 'Old name']);
  Git(['mv', 'old.txt', 'new-name.txt']);
  lDialog := TfrmCommitDialog.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    Assert.AreEqual('new-name.txt (renamed from old.txt)', lDialog.lstFiles.Items[1].Caption);
  finally
    lDialog.Free;
  end;
end;

procedure TCommitDialogTests.FailingHookKeepsRepositoryAndDialogUsable;
var
  lDialog: TCommitDialogProbe;
  lError: string;
  lHead: string;
  lStatus: string;
begin
  TDirectory.CreateDirectory(TPath.Combine(fRoot, '.git\failing-hooks'));
  WriteFile('.git\failing-hooks\pre-commit', '#!/bin/sh'#10'echo "pre-commit rejected this commit" >&2'#10'exit 1'#10);
  Git(['config', 'core.hooksPath', '.git/failing-hooks']);
  lHead := Git(['rev-parse', 'HEAD']);
  lStatus := Git(['status', '--porcelain']);
  Screen.Cursor := crDefault;
  lDialog := TCommitDialogProbe.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lDialog.lstFiles.Items[1].Checked := True;
    lDialog.memMessage.Text := 'Rejected';
    lDialog.Show;
    lDialog.ActiveControl := lDialog.btnCommit;
    lDialog.btnCommit.Click;
    Assert.AreEqual(1, lDialog.MessageCount);
    Assert.AreEqual(Integer(mtError), Integer(lDialog.MessageType));
    Assert.Contains(lDialog.MessageText, 'pre-commit rejected this commit');
    Assert.AreEqual(Integer(mrNone), Integer(lDialog.ModalResult));
    Assert.IsTrue(lDialog.CommitEnabledAtMessage);
    Assert.IsTrue(lDialog.CancelEnabledAtMessage);
    Assert.AreEqual(Integer(crDefault), Integer(lDialog.CursorAtMessage));
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    Assert.IsTrue(lDialog.btnCancel.Enabled);
    Assert.IsTrue(lDialog.ActiveControl = lDialog.btnCommit, 'Focus returns to where the commit was started');
  finally
    lDialog.Free;
  end;
  Assert.AreEqual(lHead, Git(['rev-parse', 'HEAD']));
  Assert.AreEqual(' M a.txt'#10'?? new.txt'#10, lStatus);
  Assert.AreEqual(lStatus, Git(['status', '--porcelain']));
  Assert.AreEqual(0, Length(TDirectory.GetFiles(TPath.Combine(fRoot, '.git'), '*.lock',
    TSearchOption.soAllDirectories)));
end;

procedure TCommitDialogTests.CommitIsBusyAndRestoredWhateverTheResult;
var
  lDialog: TCommitDialogProbe;
  lError: string;
  lRaised: Boolean;

  procedure Prepare(aResult, aRaise: Boolean);
  begin
    lDialog.FakeCommit := True;
    lDialog.FakeResult := aResult;
    lDialog.FakeRaise := aRaise;
    lDialog.ModalResult := mrNone;
    lDialog.CommitEnabledDuringCommit := True;
    lDialog.CancelEnabledDuringCommit := True;
    lDialog.CursorDuringCommit := crDefault;
  end;

  procedure CheckBusyThenRestored;
  begin
    Assert.IsFalse(lDialog.CommitEnabledDuringCommit, 'Commit is disabled while the commit runs');
    Assert.IsFalse(lDialog.CancelEnabledDuringCommit, 'Cancel is disabled while the commit runs');
    Assert.AreEqual(Integer(crHourGlass), Integer(lDialog.CursorDuringCommit));
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    Assert.IsTrue(lDialog.btnCancel.Enabled);
    Assert.AreEqual(Integer(crDefault), Integer(Screen.Cursor));
  end;

begin
  Screen.Cursor := crDefault;
  lDialog := TCommitDialogProbe.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lDialog.memMessage.Text := 'Message';

    Prepare(False, False);
    lDialog.btnCommit.Click;
    CheckBusyThenRestored;
    Assert.AreEqual('commit failed', lDialog.MessageText);
    Assert.AreEqual(Integer(mrNone), Integer(lDialog.ModalResult));

    Prepare(True, False);
    lDialog.btnCommit.Click;
    CheckBusyThenRestored;
    Assert.AreEqual(1, lDialog.MessageCount, 'A clean success shows no message');
    Assert.AreEqual(Integer(mrOk), Integer(lDialog.ModalResult));

    Prepare(False, True);
    lRaised := False;
    try
      lDialog.btnCommit.Click;
    except
      on EInOutError do
        lRaised := True;
    end;
    Assert.IsTrue(lRaised);
    CheckBusyThenRestored;
    Assert.AreEqual(3, lDialog.CommitCalls);
  finally
    lDialog.Free;
    Screen.Cursor := crDefault;
  end;
end;

procedure TCommitDialogTests.WarningAfterCommitIsShownBeforeClosing;
var
  lDialog: TCommitDialogProbe;
  lError: string;
  lHead: string;
  lIndex: TFileStream;
begin
  lHead := Git(['rev-parse', 'HEAD']);
  lDialog := TCommitDialogProbe.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lDialog.memMessage.Text := 'Committed with a warning';
    // An open handle without delete sharing stops Git's updated index from replacing the old one.
    lIndex := TFileStream.Create(TPath.Combine(fRoot, '.git\index'), fmOpenRead or fmShareDenyNone);
    try
      lDialog.btnCommit.Click;
    finally
      lIndex.Free;
    end;
    Assert.AreEqual(1, lDialog.MessageCount);
    Assert.AreEqual(Integer(mtWarning), Integer(lDialog.MessageType));
    Assert.Contains(lDialog.MessageText, 'could not publish the updated index');
    Assert.AreEqual(Integer(mrNone), Integer(lDialog.ModalResultAtMessage), 'The warning precedes closing');
    Assert.AreEqual(Integer(mrOk), Integer(lDialog.ModalResult));
  finally
    lDialog.Free;
  end;
  Assert.AreNotEqual(lHead, Git(['rev-parse', 'HEAD']));
end;

procedure CheckButtons(aControl: TWinControl; var aChecked: Integer);
const
  cButtonTypeMask = $0F;
var
  i: Integer;
begin
  if (aControl is TButtonControl) and not ((aControl is TCheckBox) or (aControl is TRadioButton)) then
  begin
    Inc(aChecked);
    Assert.AreEqual('TButton', aControl.ClassName, aControl.Name);
    Assert.AreNotEqual(Integer(BS_OWNERDRAW), Integer(GetWindowLong(aControl.Handle, GWL_STYLE) and cButtonTypeMask),
      aControl.Name);
  end;
  for i := 0 to aControl.ControlCount - 1 do
    if aControl.Controls[i] is TWinControl then
      CheckButtons(TWinControl(aControl.Controls[i]), aChecked);
end;

procedure TCommitDialogTests.ButtonsAreSystemDrawn;
var
  lDialog: TfrmCommitDialog;
  lChecked: Integer;
begin
  lChecked := 0;
  lDialog := TfrmCommitDialog.Create(nil);
  try
    CheckButtons(lDialog, lChecked);
  finally
    lDialog.Free;
  end;
  Assert.AreEqual(2, lChecked);
end;

initialization
  TDUnitX.RegisterTestFixture(TCommitDialogTests);

end.
