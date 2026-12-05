unit TestCommitDialog;

interface

uses
  System.Classes, System.SyncObjs, System.SysUtils, System.UITypes,

  Winapi.Messages, Winapi.Windows,

  Vcl.Controls, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.Forms,

  DUnitX.TestFramework,

  UCommitDialog, UGitClient;

const
  cSampleDuringCommit = WM_APP + 81;
  cSampleTimeoutMs = 15000;

type
  TCommitDialogProbe = class(TfrmCommitDialog)
  private
    procedure SampleDuringCommit(var aMessage: TMessage); message cSampleDuringCommit;
  protected
    function CommitPaths(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
      out aError: string): Boolean; override;
    procedure DoClose(var aAction: TCloseAction); override;
    procedure ShowCommitMessage(const aText: string; aType: TMsgDlgType); override;
  public
    // Set by CommitPaths once the dialog's own thread has sampled its state.
    CommitRunning: TEvent;
    DumpDuringCommit: Boolean;
    CommitThreadId: Cardinal;
    SampleError: string;
    InputPendingAtMessage: Boolean;
    CloseCount: Integer;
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
    FocusDuringCommit: HWND;
    HintDuringCommit: string;
    HintTabStopDuringCommit: Boolean;
    HintPaintPendingDuringCommit: Boolean;
    HintStateDuringCommit: Integer;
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
    [Test] procedure TabReachesHintOnlyWhileItHasText;
    [Test] procedure CommitKeepsFocusOnVisibleCommittingHint;
    [Test] procedure HintShowsWholeTextAtLargerScale;
    [Test] procedure KeyboardCannotReachHiddenListHeader;
    [Test] procedure SlowCommitAnswersScreenReaderAndIgnoresInput;
    [Test] procedure SlowSuccessfulCommitClosesOnce;
    [Test] procedure HintAnnotationFollowsNewHandleAndFocus;
  end;

implementation

uses
  System.Diagnostics, System.IOUtils, System.Variants,

  Winapi.ActiveX, Winapi.CommCtrl, Winapi.OleAcc, Winapi.WinSpool,

  Vcl.Graphics, Vcl.Imaging.pngimage, Vcl.StdCtrls,

  UModels;

const
  cDumpVariable = 'REPOPULSE_A11Y_DUMP';
  cRenderFullContent = 2; // PW_RENDERFULLCONTENT
  cRoleList = $21;
  cRoleListItem = $22;
  cRoleCheckButton = $2C;
  cRoleStaticText = $29;
  cStateSelected = $2;
  cStateFocused = $4;
  cStateChecked = $10;
  cStateReadOnly = $40;
  cStateFocusable = $100000;
  cHintStates = cStateFocused or cStateReadOnly or cStateFocusable;

procedure TCommitDialogProbe.ShowCommitMessage(const aText: string; aType: TMsgDlgType);
var
  lMsg: TMsg;
begin
  // A real message box would receive whatever input is still queued.
  InputPendingAtMessage := PeekMessage(lMsg, 0, WM_KEYFIRST, WM_KEYLAST, PM_NOREMOVE) or
    PeekMessage(lMsg, 0, WM_MOUSEFIRST, WM_MOUSELAST, PM_NOREMOVE);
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

// Runs on the commit worker thread. The dialog's own thread samples its state: a message sent to the dialog is
// served while the commit runs, and a worker must not read controls itself.
function TCommitDialogProbe.CommitPaths(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
  out aError: string): Boolean;
begin
  Inc(CommitCalls);
  CommitThreadId := GetCurrentThreadId;
  // Bounded: a dialog that stopped serving sent messages fails the test instead of blocking the worker for ever.
  if SendMessageTimeout(WindowHandle, cSampleDuringCommit, 0, 0, SMTO_NORMAL, cSampleTimeoutMs, nil) = 0 then
    SampleError := 'The dialog did not serve a sent message during the commit';
  if CommitRunning <> nil then
    CommitRunning.SetEvent;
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

procedure DumpTabOrder(const aTitle: string; aDialog: TfrmCommitDialog);
var
  lPath: string;
  lLine: string;
  lList: TList;
  i: Integer;
begin
  lPath := GetEnvironmentVariable(cDumpVariable);
  if lPath = '' then
    Exit;
  lList := TList.Create;
  try
    aDialog.GetTabOrderList(lList);
    lLine := '';
    for i := 0 to lList.Count - 1 do
      if TWinControl(lList[i]).TabStop and TWinControl(lList[i]).CanFocus then
        lLine := lLine + TWinControl(lList[i]).Name + '  ';
  finally
    lList.Free;
  end;
  TFile.AppendAllText(lPath, '== ' + aTitle + sLineBreak + lLine.Trim + sLineBreak + sLineBreak, TEncoding.UTF8);
end;

// Lists every accessible child of the file list, including the one without a simple child id.
procedure DumpListChildren(aDialog: TfrmCommitDialog);
var
  lPath: string;
  lLines: TStringList;
  lList, lChild: IAccessible;
  lChildren: array of Variant;
  lCount, lObtained, i: Integer;
  lWindow: HWND;
  lClass: array[0..127] of Char;
  lRect: TRect;
begin
  lPath := GetEnvironmentVariable(cDumpVariable);
  if lPath = '' then
    Exit;
  lList := AccessibleFor(aDialog.lstFiles);
  Assert.AreEqual(Integer(S_OK), Integer(lList.Get_accChildCount(lCount)));
  SetLength(lChildren, lCount);
  Assert.AreEqual(Integer(S_OK), Integer(AccessibleChildren(lList, 0, lCount, lChildren[0], lObtained)));
  lLines := TStringList.Create;
  try
    lWindow := ListView_GetHeader(aDialog.lstFiles.Handle);
    GetWindowRect(lWindow, lRect);
    lLines.Add(Format('== Column header window: style 0x%x, size %d x %d, visible %s',
      [GetWindowLong(lWindow, GWL_STYLE), lRect.Width, lRect.Height, BoolToStr(IsWindowVisible(lWindow), True)]));
    lLines.Add(Format('== All accessible children of lstFiles (%d)', [lObtained]));
    for i := 0 to lObtained - 1 do
      if VarType(lChildren[i]) = varDispatch then
      begin
        lChild := IDispatch(lChildren[i]) as IAccessible;
        lWindow := 0;
        WindowFromAccessibleObject(lChild, @lWindow);
        lClass[0] := #0;
        GetClassName(lWindow, lClass, Length(lClass));
        lLines.Add(AccessibleLine(Format('child %d (object, window class %s, window visible %s, WS_TABSTOP %s)',
          [i + 1, string(lClass), BoolToStr(IsWindowVisible(lWindow), True),
          BoolToStr(GetWindowLong(lWindow, GWL_STYLE) and WS_TABSTOP <> 0, True)]), lChild, CHILDID_SELF));
      end else
        lLines.Add(AccessibleLine(Format('child %d (item id %d)', [i + 1, Integer(lChildren[i])]), lList,
          Integer(lChildren[i])));
    lLines.Add('');
    TFile.AppendAllText(lPath, lLines.Text, TEncoding.UTF8);
  finally
    lLines.Free;
  end;
end;

procedure TCommitDialogProbe.SampleDuringCommit(var aMessage: TMessage);
begin
  try
    CommitEnabledDuringCommit := btnCommit.Enabled;
    CancelEnabledDuringCommit := btnCancel.Enabled;
    CursorDuringCommit := Screen.Cursor;
    FocusDuringCommit := GetFocus;
    HintDuringCommit := lblHint.Caption;
    HintTabStopDuringCommit := lblHint.TabStop;
    HintPaintPendingDuringCommit := lblHint.HandleAllocated and GetUpdateRect(lblHint.Handle, nil, False);
    HintStateDuringCommit := 0;
    if lblHint.HandleAllocated then
      HintStateDuringCommit := AccessibleState(AccessibleFor(lblHint), CHILDID_SELF);
    if DumpDuringCommit then
      DumpAccessibility('While a slow pre-commit hook runs (sampled on the dialog''s thread)', Self);
  except
    // An exception must not escape a window procedure; the test reports it.
    on E: Exception do
      SampleError := E.ClassName + ': ' + E.Message;
  end;
end;

procedure TCommitDialogProbe.DoClose(var aAction: TCloseAction);
begin
  Inc(CloseCount);
  inherited;
end;

type
  TFocusQuery = record
    Focus: HWND;
    Answered: Boolean;
    Name: string;
    State: Integer;
    ElapsedMs: Int64;
  end;

// Asks for the focused control of a thread the way a screen reader does after a focus event.
function QueryFocusedControl(aThreadId: Cardinal): TFocusQuery;
var
  lInfo: TGUIThreadInfo;
  lAccessible: IAccessible;
  lName: WideString;
  lState: OleVariant;
  lWatch: TStopwatch;
begin
  Result := Default(TFocusQuery);
  lWatch := TStopwatch.StartNew;
  lInfo := Default(TGUIThreadInfo);
  lInfo.cbSize := SizeOf(lInfo);
  if GetGUIThreadInfo(aThreadId, lInfo) then
  begin
    Result.Focus := lInfo.hwndFocus;
    if AccessibleObjectFromWindow(lInfo.hwndFocus, DWORD(OBJID_CLIENT), IID_IAccessible, lAccessible) = S_OK then
    begin
      Result.Answered := True;
      if lAccessible.Get_accName(CHILDID_SELF, lName) = S_OK then
        Result.Name := lName;
      if lAccessible.Get_accState(CHILDID_SELF, lState) = S_OK then
        Result.State := lState;
    end;
  end;
  Result.ElapsedMs := lWatch.ElapsedMilliseconds;
end;

function QueryText(const aTitle: string; const aQuery: TFocusQuery): string;
begin
  Result := Format('%s: answered=%s name="%s" state=0x%x after %d ms', [aTitle,
    BoolToStr(aQuery.Answered, True), aQuery.Name, aQuery.State, aQuery.ElapsedMs]);
end;

procedure AppendDump(const aLines: string);
var
  lPath: string;
begin
  lPath := GetEnvironmentVariable(cDumpVariable);
  if lPath <> '' then
    TFile.AppendAllText(lPath, aLines + sLineBreak, TEncoding.UTF8);
end;

// REPOPULSE_A11Y_PROBE may name a console program that queries the focused control from another process.
procedure RunProbeProcess(aFocus: HWND);
var
  lProbe, lCommand: string;
  lStartup: TStartupInfo;
  lProcess: TProcessInformation;
begin
  lProbe := GetEnvironmentVariable('REPOPULSE_A11Y_PROBE');
  if (lProbe = '') or (GetEnvironmentVariable(cDumpVariable) = '') then
    Exit;
  lCommand := Format('"%s" %d "%s"', [lProbe, aFocus, GetEnvironmentVariable(cDumpVariable)]);
  UniqueString(lCommand);
  lStartup := Default(TStartupInfo);
  lStartup.cb := SizeOf(lStartup);
  if not CreateProcess(nil, PChar(lCommand), nil, nil, False, CREATE_NO_WINDOW, nil, nil, lStartup, lProcess) then
    Exit;
  WaitForSingleObject(lProcess.hProcess, 15000);
  CloseHandle(lProcess.hThread);
  CloseHandle(lProcess.hProcess);
end;

// REPOPULSE_SHOT_DIR may name a folder for a picture of the dialog; PrintWindow is a sent WM_PRINT.
function CaptureWindow(aWindow: HWND): HBITMAP;
var
  lRect: TRect;
  lScreen, lContext: HDC;
  lPrevious: HGDIOBJ;
begin
  Result := 0;
  if (GetEnvironmentVariable('REPOPULSE_SHOT_DIR') = '') or not GetWindowRect(aWindow, lRect) then
    Exit;
  lScreen := GetDC(0);
  lContext := CreateCompatibleDC(lScreen);
  try
    Result := CreateCompatibleBitmap(lScreen, lRect.Width, lRect.Height);
    lPrevious := SelectObject(lContext, Result);
    PrintWindow(aWindow, lContext, cRenderFullContent);
    SelectObject(lContext, lPrevious);
  finally
    DeleteDC(lContext);
    ReleaseDC(0, lScreen);
  end;
end;

procedure SaveCapture(aBitmap: HBITMAP; const aName: string);
var
  lBitmap: TBitmap;
  lPng: TPngImage;
begin
  if aBitmap = 0 then
    Exit;
  lBitmap := TBitmap.Create;
  lPng := TPngImage.Create;
  try
    lBitmap.Handle := aBitmap;
    lPng.Assign(lBitmap);
    lPng.SaveToFile(TPath.Combine(GetEnvironmentVariable('REPOPULSE_SHOT_DIR'), aName));
  finally
    lPng.Free;
    lBitmap.Free;
  end;
end;

function OpenThread(aAccess: DWORD; aInherit: BOOL; aThreadId: DWORD): THandle; stdcall;
  external kernel32 name 'OpenThread';

// Waits for a helper thread without letting a quit message reach the application.
procedure JoinHelper(aThread: TThread);
var
  lHandle: THandle;
  lMsg: TMsg;
  lWatch: TStopwatch;
begin
  lWatch := TStopwatch.StartNew;
  lHandle := aThread.Handle;
  while MsgWaitForMultipleObjects(1, lHandle, False, 100, QS_ALLINPUT) <> WAIT_OBJECT_0 do
  begin
    Assert.IsTrue(lWatch.ElapsedMilliseconds < 60000, 'The helper thread did not end');
    while PeekMessage(lMsg, 0, 0, 0, PM_REMOVE) do
      if lMsg.message <> WM_QUIT then
      begin
        TranslateMessage(lMsg);
        DispatchMessage(lMsg);
      end;
  end;
  aThread.WaitFor;
end;

function ThreadHasEnded(aThreadId: Cardinal): Boolean;
var
  lThread: THandle;
begin
  lThread := OpenThread(SYNCHRONIZE, False, aThreadId);
  if lThread = 0 then
    Exit(True);
  try
    Result := WaitForSingleObject(lThread, 0) = WAIT_OBJECT_0;
  finally
    CloseHandle(lThread);
  end;
end;

procedure PostKeyTo(aWindow: HWND; aKey: Word; aAlt: Boolean = False);
var
  lKeyData: LPARAM;
begin
  lKeyData := LPARAM(MapVirtualKey(aKey, 0) shl 16) or 1;
  if aAlt then
  begin
    PostMessage(aWindow, WM_SYSKEYDOWN, aKey, lKeyData or $20000000);
    PostMessage(aWindow, WM_SYSKEYUP, aKey, lKeyData or LPARAM($E0000000));
  end else
  begin
    PostMessage(aWindow, WM_KEYDOWN, aKey, lKeyData);
    PostMessage(aWindow, WM_KEYUP, aKey, lKeyData or LPARAM($C0000000));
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
  Assert.AreEqual('Check at least one file.', lError);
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
    Assert.IsTrue(lDialog.lblHint.TabStop, 'A hint with text is a tab stop');
    Assert.IsFalse(lDialog.btnCommit.Enabled);
    lDialog.memMessage.Text := 'Message';
    Assert.AreEqual('', lDialog.lblHint.Caption);
    Assert.IsFalse(lDialog.lblHint.TabStop, 'An empty hint is not a tab stop');
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    lDialog.lstFiles.Items[0].Checked := False;
    Assert.AreEqual('Check at least one file.', lDialog.lblHint.Caption);
    Assert.IsTrue(lDialog.lblHint.TabStop);
    // The dialog and the Git client name a missing file selection with the same words.
    Assert.IsFalse(fGit.TryCommitSelected(fRoot, 'Valid', [], lError));
    Assert.AreEqual(lDialog.lblHint.Caption, lError);
    Assert.IsFalse(lDialog.btnCommit.Enabled);
    lDialog.memMessage.Text := ' '#9#13#10;
    Assert.AreEqual('Check at least one file. Enter a commit message.', lDialog.lblHint.Caption);
    lDialog.lstFiles.Items[1].Checked := True;
    Assert.AreEqual('Enter a commit message.', lDialog.lblHint.Caption);
    Assert.IsTrue(lDialog.ActiveControl = lFocused, 'A changing hint must not move focus');
    // The hint sits under the message field and follows it in tab order, ahead of the buttons.
    Assert.IsTrue(lDialog.lblHint.Parent = lDialog.pnlMessage);
    Assert.IsTrue(lDialog.lblHint.Top >= lDialog.memMessage.BoundsRect.Bottom);
    Assert.IsTrue(lDialog.memMessage.TabOrder < lDialog.lblHint.TabOrder);
    Assert.IsTrue(lDialog.pnlMessage.TabOrder < lDialog.pnlActions.TabOrder);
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
    Assert.IsTrue(GetFocus = lDialog.btnCommit.Handle, 'Keyboard focus returns with it');
    Assert.AreEqual('', lDialog.lblHint.Caption);
    Assert.IsFalse(lDialog.lblHint.TabStop);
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

    // The commit runs on a worker thread; an exception there is reported like a failed commit.
    Prepare(False, True);
    lRaised := False;
    try
      lDialog.btnCommit.Click;
    except
      on EInOutError do
        lRaised := True;
    end;
    Assert.IsFalse(lRaised, 'The exception is reported in the dialog, not raised');
    CheckBusyThenRestored;
    Assert.AreEqual(2, lDialog.MessageCount);
    Assert.AreEqual(Integer(mtError), Integer(lDialog.MessageType));
    Assert.AreEqual('commit raised', lDialog.MessageText);
    Assert.AreEqual(Integer(mrNone), Integer(lDialog.ModalResult));
    Assert.AreEqual(3, lDialog.CommitCalls);
    Assert.AreEqual('', lDialog.SampleError);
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

procedure PostKey(aKey: Word);
var
  lScan: Cardinal;
begin
  lScan := MapVirtualKey(aKey, 0) shl 16;
  PostMessage(GetFocus, WM_KEYDOWN, aKey, LPARAM(lScan or 1));
  PostMessage(GetFocus, WM_KEYUP, aKey, LPARAM(lScan or $C0000001));
end;

function FocusedName(aDialog: TfrmCommitDialog): string;
var
  lControl: TWinControl;
begin
  lControl := FindControl(GetFocus);
  if lControl = nil then
    Exit('(no VCL control)');
  Result := lControl.Name;
end;

procedure TCommitDialogTests.TabReachesHintOnlyWhileItHasText;
var
  lDriver: TModalDriver;
  lError: string;
  lSteps: Integer;
begin
  lSteps := 0;
  lDriver := TModalDriver.Create(
    procedure(aDialog: TfrmCommitDialog; aTick: Integer)
    var
      lHint: IAccessible;
    begin
      case aTick of
        1:
          begin
            Assert.AreEqual('Enter a commit message.', aDialog.lblHint.Caption);
            aDialog.ActiveControl := aDialog.memMessage;
            PostKey(VK_TAB);
          end;
        3:
          begin
            Assert.AreEqual('lblHint', FocusedName(aDialog), 'Tab from the message field reaches the hint');
            lHint := AccessibleFor(aDialog.lblHint);
            Assert.AreEqual('Enter a commit message.', AccessibleName(lHint, CHILDID_SELF));
            Assert.AreEqual(cRoleStaticText, AccessibleRole(lHint, CHILDID_SELF));
            // Screen readers drop a focus event from an object that does not report itself as focused.
            Assert.AreEqual(cHintStates, AccessibleState(lHint, CHILDID_SELF) and cHintStates);
            DumpAccessibility('Hint focused after Tab from the empty message field', aDialog);
            PostKey(VK_TAB);
          end;
        5:
          begin
            Assert.AreEqual('btnCancel', FocusedName(aDialog), 'The disabled Commit button is skipped');
            Assert.AreEqual(cStateReadOnly or cStateFocusable,
              AccessibleState(AccessibleFor(aDialog.lblHint), CHILDID_SELF) and cHintStates);
            DumpTabOrder('Tab order while the hint has text', aDialog);
            aDialog.memMessage.Text := 'Message';
            Assert.AreEqual('', aDialog.lblHint.Caption);
            aDialog.ActiveControl := aDialog.memMessage;
            PostKey(VK_TAB);
          end;
        7:
          begin
            Assert.AreEqual('btnCommit', FocusedName(aDialog), 'An empty hint is skipped');
            Assert.AreEqual(cStateReadOnly,
              AccessibleState(AccessibleFor(aDialog.lblHint), CHILDID_SELF) and cHintStates);
            DumpAccessibility('Message entered: Tab from the message field', aDialog);
            DumpTabOrder('Tab order while the hint is empty', aDialog);
            // Assigning the text, unlike Clear, raises OnChange as typing does.
            aDialog.memMessage.Text := '';
            aDialog.ActiveControl := aDialog.memMessage;
            PostKey(VK_TAB);
          end;
        9:
          begin
            Assert.AreEqual('lblHint', FocusedName(aDialog));
            Inc(lSteps);
            PostKey(VK_ESCAPE);
          end;
        25: Assert.Fail('Escape on the focused hint did not close the dialog');
      end;
    end);
  try
    Assert.IsFalse(TfrmCommitDialog.Execute(nil, fGit, fRoot, lError));
    Assert.AreEqual('', lDriver.Failure);
    Assert.AreEqual(1, lSteps);
  finally
    lDriver.Free;
  end;
end;

procedure TCommitDialogTests.CommitKeepsFocusOnVisibleCommittingHint;
var
  lDialog: TCommitDialogProbe;
  lError: string;

  procedure CommitFrom(aControl: TWinControl; aResult, aRaise: Boolean);
  begin
    lDialog.FakeCommit := True;
    lDialog.FakeResult := aResult;
    lDialog.FakeRaise := aRaise;
    lDialog.FocusDuringCommit := 0;
    lDialog.ActiveControl := aControl;
    Assert.IsTrue(GetFocus = aControl.Handle, 'precondition: ' + aControl.Name + ' owns keyboard focus');
    try
      lDialog.btnCommit.Click;
    except
      on EInOutError do
        Assert.IsTrue(aRaise);
    end;
    Assert.IsTrue(lDialog.FocusDuringCommit <> lDialog.Handle, 'Focus must not fall back to the dialog window');
    Assert.IsTrue(IsChild(lDialog.Handle, lDialog.FocusDuringCommit), 'A child control keeps focus');
    Assert.IsTrue(lDialog.FocusDuringCommit = lDialog.lblHint.Handle, 'The hint owns focus during the commit');
    Assert.AreEqual('Committing...', lDialog.HintDuringCommit);
    Assert.IsTrue(lDialog.HintTabStopDuringCommit);
    Assert.IsFalse(lDialog.HintPaintPendingDuringCommit, 'The hint is painted before the commit starts');
    Assert.AreEqual(cHintStates, lDialog.HintStateDuringCommit and cHintStates,
      'A screen reader is told that the hint has focus');
    Assert.IsFalse(lDialog.CommitEnabledDuringCommit);
    Assert.IsFalse(lDialog.CancelEnabledDuringCommit);
    Assert.AreEqual('', lDialog.lblHint.Caption);
    Assert.IsFalse(lDialog.lblHint.TabStop);
    Assert.AreEqual('', lDialog.SampleError);
  end;

begin
  Screen.Cursor := crDefault;
  lDialog := TCommitDialogProbe.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lDialog.memMessage.Text := 'Message';
    lDialog.Show;

    CommitFrom(lDialog.btnCommit, False, False);
    Assert.IsTrue(GetFocus = lDialog.btnCommit.Handle, 'After a failure focus returns to Commit');
    CommitFrom(lDialog.lstFiles, False, False);
    Assert.IsTrue(GetFocus = lDialog.lstFiles.Handle, 'After a failure focus returns to the file list');
    CommitFrom(lDialog.memMessage, False, True);
    Assert.IsTrue(GetFocus = lDialog.memMessage.Handle, 'After an exception focus returns to the message');
    CommitFrom(lDialog.btnCancel, True, False);
    Assert.AreEqual(Integer(mrOk), Integer(lDialog.ModalResult));
    // The dialog closes after a success; focus stays put instead of announcing a button that disappears.
    Assert.IsTrue(GetFocus = lDialog.lblHint.Handle, 'After a success focus is not moved back to Cancel');
  finally
    lDialog.Free;
    Screen.Cursor := crDefault;
  end;
end;

function WrappedTextSize(aControl: TStaticText): TSize;
var
  lContext: HDC;
  lPrevious: HGDIOBJ;
  lRect: TRect;
begin
  lRect := Rect(0, 0, aControl.ClientWidth, 0);
  lContext := GetDC(0);
  try
    lPrevious := SelectObject(lContext, aControl.Font.Handle);
    DrawText(lContext, PChar(aControl.Caption), -1, lRect, DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
    SelectObject(lContext, lPrevious);
  finally
    ReleaseDC(0, lContext);
  end;
  Result.cx := lRect.Right;
  Result.cy := lRect.Bottom;
end;

procedure AssertHintHoldsItsText(aDialog: TfrmCommitDialog; const aWhere: string);
const
  cTexts: array[0..3] of string = ('Check at least one file. Enter a commit message.',
    'This repository has no changes to commit.', 'Enter a commit message.', 'Committing...');
var
  lText: string;
  lSize: TSize;
begin
  for lText in cTexts do
  begin
    aDialog.lblHint.Caption := lText;
    lSize := WrappedTextSize(aDialog.lblHint);
    Assert.IsTrue(lSize.cy <= aDialog.lblHint.ClientHeight, Format('%s: "%s" needs height %d, hint has %d',
      [aWhere, lText, lSize.cy, aDialog.lblHint.ClientHeight]));
    Assert.IsTrue(lSize.cx <= aDialog.lblHint.ClientWidth, aWhere + ': width of ' + lText);
    Assert.IsTrue((aDialog.lblHint.Top >= aDialog.memMessage.BoundsRect.Bottom) and
      (aDialog.lblHint.BoundsRect.Bottom <= aDialog.pnlMessage.ClientHeight), aWhere + ': the hint stays in its panel');
    Assert.IsTrue(aDialog.memMessage.Height > 0, aWhere + ': the message field remains');
  end;
end;

procedure TCommitDialogTests.HintShowsWholeTextAtLargerScale;
var
  lDialog: TfrmCommitDialog;
  lError: string;
  lFontAt96: Integer;
  lOneLine: Integer;
begin
  lDialog := TfrmCommitDialog.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lDialog.HandleNeeded;
    lDialog.ScaleForPPI(96);
    lDialog.Width := lDialog.Constraints.MinWidth;
    lFontAt96 := Abs(lDialog.lblHint.Font.Height);
    AssertHintHoldsItsText(lDialog, '96 DPI');
    lDialog.ScaleForPPI(144);
    lDialog.Width := lDialog.Constraints.MinWidth;
    Assert.IsTrue(Abs(lDialog.lblHint.Font.Height) > lFontAt96, 'precondition: the font grew with the scale');
    AssertHintHoldsItsText(lDialog, '150 percent');

    // Larger text without a larger window: the longest hint has to wrap.
    lDialog.lblHint.Caption := 'Committing...';
    lDialog.Font.Height := MulDiv(lDialog.Font.Height, 2, 1);
    lOneLine := WrappedTextSize(lDialog.lblHint).cy;
    AssertHintHoldsItsText(lDialog, 'doubled text');
    lDialog.lblHint.Caption := 'Check at least one file. Enter a commit message.';
    Assert.IsTrue(WrappedTextSize(lDialog.lblHint).cy > lOneLine, 'precondition: the longest hint wraps');
    // A wider dialog needs one line again and gives the room back to the message field.
    lDialog.Width := lDialog.Width * 3;
    Assert.IsTrue(lDialog.lblHint.ClientHeight < 2 * lOneLine, 'The hint shrinks when one line is enough');
  finally
    lDialog.Free;
  end;
end;

procedure TCommitDialogTests.KeyboardCannotReachHiddenListHeader;
const
  cKeys: array[0..7] of Word = (VK_UP, VK_LEFT, VK_RIGHT, VK_HOME, VK_PRIOR, VK_DOWN, VK_END, VK_NEXT);
var
  lDriver: TModalDriver;
  lError: string;
  lChecked: Integer;
begin
  lChecked := 0;
  lDriver := TModalDriver.Create(
    procedure(aDialog: TfrmCommitDialog; aTick: Integer)
    var
      lHeader: HWND;
      lRect: TRect;
      lFocused: Integer;
    begin
      if aTick = 1 then
      begin
        DumpListChildren(aDialog);
        lHeader := ListView_GetHeader(aDialog.lstFiles.Handle);
        Assert.IsTrue(lHeader <> 0);
        Assert.AreEqual(0, GetWindowLong(lHeader, GWL_STYLE) and WS_TABSTOP);
        Assert.IsTrue(GetWindowLong(lHeader, GWL_STYLE) and HDS_HIDDEN <> 0, 'The column header is hidden');
        Assert.IsTrue(GetWindowRect(lHeader, lRect));
        Assert.AreEqual(0, lRect.Height);
      end;
      if aTick > 1 then
      begin
        Assert.IsTrue(GetFocus = aDialog.lstFiles.Handle, Format('Focus left the list after key %d', [lChecked]));
        lFocused := ListView_GetNextItem(aDialog.lstFiles.Handle, -1, LVNI_FOCUSED);
        Assert.IsTrue((lFocused >= 0) and (lFocused < aDialog.lstFiles.Items.Count), 'A file keeps the item focus');
        Inc(lChecked);
      end;
      if aTick - 1 <= High(cKeys) then
      begin
        if aTick - 1 >= 0 then
          PostKey(cKeys[aTick - 1]);
      end else if aTick = High(cKeys) + 3 then
        aDialog.ModalResult := mrCancel;
    end);
  try
    Assert.IsFalse(TfrmCommitDialog.Execute(nil, fGit, fRoot, lError));
    Assert.AreEqual('', lDriver.Failure);
    Assert.AreEqual(High(cKeys) + 2, lChecked);
  finally
    lDriver.Free;
  end;
end;

procedure TCommitDialogTests.SlowCommitAnswersScreenReaderAndIgnoresInput;
var
  lOwner: TForm;
  lDialog: TCommitDialogProbe;
  lRunning: TEvent;
  lHelper: TThread;
  lDuring, lAfterInput: TFocusQuery;
  lDialogWindow, lCommitWindow, lCancelWindow, lListWindow, lMessageWindow, lOwnerWindow: HWND;
  lCommitEnabled, lCancelEnabled, lListEnabled, lMessageEnabled: Boolean;
  lVisibleDuring, lVisibleAfterInput, lQuitKept: Boolean;
  lShot: HBITMAP;
  lError, lHead: string;
  lMsg: TMsg;
  lWatch: TStopwatch;
  i: Integer;
begin
  TDirectory.CreateDirectory(TPath.Combine(fRoot, '.git\slow-hooks'));
  WriteFile('.git\slow-hooks\pre-commit',
    '#!/bin/sh'#10'sleep 5'#10'echo "slow hook rejected this commit" >&2'#10'exit 1'#10);
  Git(['config', 'core.hooksPath', '.git/slow-hooks']);
  lHead := Git(['rev-parse', 'HEAD']);
  lShot := 0;
  lHelper := nil;
  lRunning := TEvent.Create(nil, True, False, '');
  lOwner := TForm.CreateNew(nil);
  try
    lDialog := TCommitDialogProbe.Create(lOwner);
    lDialog.CommitRunning := lRunning;
    lDialog.DumpDuringCommit := True;
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lDialog.lstFiles.Items[1].Checked := True;
    lDialog.memMessage.Text := 'Rejected slowly';
    lDialog.Show;
    lDialog.ActiveControl := lDialog.btnCommit;
    lDialogWindow := lDialog.Handle;
    lCommitWindow := lDialog.btnCommit.Handle;
    lCancelWindow := lDialog.btnCancel.Handle;
    lListWindow := lDialog.lstFiles.Handle;
    lMessageWindow := lDialog.memMessage.Handle;
    lOwnerWindow := lOwner.Handle;
    // A screen reader asks from another thread; this one has its own COM apartment and no message loop.
    lHelper := TThread.CreateAnonymousThread(
      procedure
      begin
        CoInitializeEx(nil, COINIT_MULTITHREADED);
        try
          if lRunning.WaitFor(30000) <> wrSignaled then
            Exit;
          // Well inside the hook's five seconds.
          Sleep(1000);
          lDuring := QueryFocusedControl(MainThreadID);
          lVisibleDuring := IsWindowVisible(lDialogWindow);
          lCommitEnabled := IsWindowEnabled(lCommitWindow);
          lCancelEnabled := IsWindowEnabled(lCancelWindow);
          lListEnabled := IsWindowEnabled(lListWindow);
          lMessageEnabled := IsWindowEnabled(lMessageWindow);
          lShot := CaptureWindow(lDialogWindow);
          RunProbeProcess(lDuring.Focus);
          // Enter twice, Escape, Space, Alt+F4 and a click on Cancel, then close requests that are served at once.
          PostKeyTo(lDuring.Focus, VK_RETURN);
          PostKeyTo(lDuring.Focus, VK_RETURN);
          PostKeyTo(lDuring.Focus, VK_ESCAPE);
          PostKeyTo(lDuring.Focus, VK_SPACE);
          PostKeyTo(lDuring.Focus, VK_F4, True);
          PostMessage(lCancelWindow, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(4, 4));
          PostMessage(lCancelWindow, WM_LBUTTONUP, 0, MakeLParam(4, 4));
          SendMessage(lDialogWindow, WM_SYSCOMMAND, SC_CLOSE, 0);
          SendMessage(lDialogWindow, WM_CLOSE, 0, 0);
          // Posted close requests are not served during the commit and must not act once it has failed either.
          PostMessage(lDialogWindow, WM_SYSCOMMAND, SC_CLOSE, 0);
          PostMessage(lDialogWindow, WM_CLOSE, 0, 0);
          lAfterInput := QueryFocusedControl(MainThreadID);
          lVisibleAfterInput := IsWindowVisible(lDialogWindow);
          // The owner form and the application are asked to close while the commit runs.
          SendMessage(lOwnerWindow, WM_CLOSE, 0, 0);
          PostThreadMessage(MainThreadID, WM_QUIT, 7, 0);
        finally
          CoUninitialize;
        end;
      end);
    lHelper.FreeOnTerminate := False;
    lHelper.Start;

    lWatch := TStopwatch.StartNew;
    lDialog.btnCommit.Click;
    lWatch.Stop;
    // Take the quit request before anything could hand it to the application.
    lQuitKept := PeekMessage(lMsg, 0, WM_QUIT, WM_QUIT, PM_REMOVE) and (lMsg.wParam = 7);
    JoinHelper(lHelper);

    AppendDump(QueryText('Focused control queried from a second thread during the commit', lDuring));
    AppendDump(QueryText('The same query after keys, a click and close requests', lAfterInput));
    AppendDump(Format('Commit with a 5 s pre-commit hook took %d ms', [lWatch.ElapsedMilliseconds]) + sLineBreak);
    SaveCapture(lShot, 'commit-running.png');
    lShot := 0;

    Assert.AreEqual('', lDialog.SampleError);
    Assert.IsTrue(lDialog.CommitThreadId <> MainThreadID, 'The commit runs on a worker thread');
    Assert.IsTrue(lDuring.Answered, QueryText('during the commit', lDuring));
    Assert.IsTrue(lDuring.ElapsedMs < 1000, QueryText('during the commit', lDuring));
    Assert.IsTrue(lDuring.Focus = lDialog.lblHint.Handle, 'The hint has focus during the commit');
    Assert.AreEqual('Committing...', lDuring.Name);
    Assert.AreEqual(cHintStates, lDuring.State and cHintStates);
    Assert.IsTrue(lVisibleDuring, 'The dialog stays open');
    Assert.IsFalse(lCommitEnabled, 'Commit is disabled');
    Assert.IsFalse(lCancelEnabled, 'Cancel is disabled');
    Assert.IsFalse(lListEnabled, 'The file list is disabled');
    Assert.IsFalse(lMessageEnabled, 'The message field is disabled');
    Assert.IsTrue(lAfterInput.ElapsedMs < 1000, QueryText('after input', lAfterInput));
    Assert.AreEqual('Committing...', lAfterInput.Name);
    Assert.IsTrue(lVisibleAfterInput, 'Keys, a click and close requests do not close the dialog during the commit');
    Assert.IsTrue(lWatch.ElapsedMilliseconds >= 4000, 'precondition: the hook ran while the queries were made');
    Assert.IsTrue(lQuitKept, 'A quit request made during the commit reaches the application afterwards');

    Assert.AreEqual(1, lDialog.CommitCalls, 'Enter during the commit does not start another one');
    Assert.AreEqual(1, lDialog.MessageCount);
    Assert.AreEqual(Integer(mtError), Integer(lDialog.MessageType));
    Assert.Contains(lDialog.MessageText, 'slow hook rejected this commit');
    Assert.IsFalse(lDialog.InputPendingAtMessage, 'Keys typed during the commit cannot dismiss the error message');
    Assert.AreEqual(0, lDialog.CloseCount);
    // Nothing typed during the commit acts later either.
    for i := 1 to 5 do
      Application.ProcessMessages;
    Assert.AreEqual(1, lDialog.MessageCount);
    Assert.AreEqual(0, lDialog.CloseCount, 'A close posted during the commit does not close the dialog afterwards');
    Assert.AreEqual(Integer(mrNone), Integer(lDialog.ModalResult));
    Assert.IsTrue(lDialog.Visible);
    Assert.IsTrue(lDialog.btnCommit.Enabled);
    Assert.IsTrue(lDialog.btnCancel.Enabled);
    Assert.IsTrue(lDialog.lstFiles.Enabled and lDialog.memMessage.Enabled and lDialog.edtRepository.Enabled);
    Assert.IsTrue(GetFocus = lDialog.btnCommit.Handle, 'Focus returns to Commit after the failure');
    Assert.IsTrue(ThreadHasEnded(lDialog.CommitThreadId), 'The worker ended before the commit returned');
  finally
    if lShot <> 0 then
      DeleteObject(lShot);
    lHelper.Free;
    // Frees the dialog as well.
    lOwner.Free;
    lRunning.Free;
  end;
  Assert.AreEqual(lHead, Git(['rev-parse', 'HEAD']));
end;

procedure TCommitDialogTests.SlowSuccessfulCommitClosesOnce;
var
  lDialog: TCommitDialogProbe;
  lDriver: TModalDriver;
  lRunning: TEvent;
  lHelper: TThread;
  lDuring: TFocusQuery;
  lDialogWindow: HWND;
  lError, lHead: string;
  lResult: Integer;
  lMsg: TMsg;
begin
  TDirectory.CreateDirectory(TPath.Combine(fRoot, '.git\slow-hooks'));
  WriteFile('.git\slow-hooks\pre-commit', '#!/bin/sh'#10'sleep 3'#10'exit 0'#10);
  Git(['config', 'core.hooksPath', '.git/slow-hooks']);
  lHead := Git(['rev-parse', 'HEAD']);
  lDialogWindow := 0;
  lRunning := TEvent.Create(nil, True, False, '');
  lDialog := TCommitDialogProbe.Create(nil);
  lDriver := nil;
  lHelper := nil;
  try
    lDialog.CommitRunning := lRunning;
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lDialog.memMessage.Text := 'Committed slowly';
    lHelper := TThread.CreateAnonymousThread(
      procedure
      begin
        CoInitializeEx(nil, COINIT_MULTITHREADED);
        try
          if lRunning.WaitFor(30000) <> wrSignaled then
            Exit;
          Sleep(500);
          lDuring := QueryFocusedControl(MainThreadID);
          PostKeyTo(lDuring.Focus, VK_RETURN);
          PostKeyTo(lDuring.Focus, VK_RETURN);
          PostKeyTo(lDuring.Focus, VK_ESCAPE);
          SendMessage(lDialogWindow, WM_CLOSE, 0, 0);
        finally
          CoUninitialize;
        end;
      end);
    lHelper.FreeOnTerminate := False;
    lHelper.Start;
    lDriver := TModalDriver.Create(
      procedure(aDialog: TfrmCommitDialog; aTick: Integer)
      begin
        if aTick = 1 then
        begin
          lDialogWindow := aDialog.Handle;
          aDialog.btnCommit.Click;
        end;
      end);
    lResult := lDialog.ShowModal;
    JoinHelper(lHelper);
    Assert.AreEqual('', lDriver.Failure);
    Assert.AreEqual('', lDialog.SampleError);
    Assert.AreEqual(Integer(mrOk), lResult);
    Assert.AreEqual(1, lDialog.CommitCalls);
    Assert.AreEqual(1, lDialog.CloseCount, 'The dialog closes once');
    Assert.AreEqual(0, lDialog.MessageCount, 'A clean success shows no message');
    Assert.AreEqual('Committing...', lDuring.Name);
    Assert.IsFalse(PeekMessage(lMsg, 0, WM_KEYFIRST, WM_KEYLAST, PM_NOREMOVE),
      'Keys typed during the commit do not reach what comes after the dialog');
    Assert.IsTrue(ThreadHasEnded(lDialog.CommitThreadId));
  finally
    lHelper.Free;
    lDriver.Free;
    lDialog.Free;
    lRunning.Free;
  end;
  Assert.AreNotEqual(lHead, Git(['rev-parse', 'HEAD']));
end;

procedure TCommitDialogTests.HintAnnotationFollowsNewHandleAndFocus;
var
  lDialog: TfrmCommitDialog;
  lError: string;
  lOldHandle: HWND;
begin
  lDialog := TfrmCommitDialog.Create(nil);
  try
    Assert.IsTrue(lDialog.LoadRepository(fGit, fRoot, lError), lError);
    lDialog.Show;
    Assert.AreEqual('Enter a commit message.', lDialog.lblHint.Caption);
    lDialog.ActiveControl := lDialog.lblHint;
    Assert.IsTrue(GetFocus = lDialog.lblHint.Handle, 'precondition: the hint has focus');
    Assert.AreEqual(cHintStates, AccessibleState(AccessibleFor(lDialog.lblHint), CHILDID_SELF) and cHintStates);

    lOldHandle := lDialog.lblHint.Handle;
    lDialog.lblHint.Perform(CM_RECREATEWND, 0, 0);
    Assert.IsTrue(lDialog.lblHint.HandleAllocated and (lDialog.lblHint.Handle <> lOldHandle),
      'precondition: the hint has a new window');
    Assert.IsTrue(GetFocus = lDialog.lblHint.Handle, 'precondition: the new window has focus');
    Assert.AreEqual(cHintStates, AccessibleState(AccessibleFor(lDialog.lblHint), CHILDID_SELF) and cHintStates,
      'The new window is annotated as focused');

    lDialog.ActiveControl := lDialog.memMessage;
    Assert.IsTrue(GetFocus = lDialog.memMessage.Handle, 'precondition: the message field has focus');
    Assert.AreEqual(cStateReadOnly or cStateFocusable,
      AccessibleState(AccessibleFor(lDialog.lblHint), CHILDID_SELF) and cHintStates,
      'The focused state is gone once the hint loses focus');
  finally
    lDialog.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TCommitDialogTests);

end.
