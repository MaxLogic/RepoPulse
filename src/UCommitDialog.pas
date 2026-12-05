unit UCommitDialog;

interface

uses
  System.Classes, System.UITypes,

  Winapi.Messages,

  Vcl.ComCtrls, Vcl.Controls, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.Forms, Vcl.StdCtrls,

  UGitClient;

type
  TfrmCommitDialog = class(TForm)
    pnlRepository: TPanel;
    edtRepository: TEdit;
    lblRepository: TStaticText;
    pnlFiles: TPanel;
    lstFiles: TListView;
    lblFiles: TStaticText;
    pnlMessage: TPanel;
    memMessage: TMemo;
    lblMessage: TStaticText;
    pnlActions: TPanel;
    lblHint: TStaticText;
    btnCommit: TButton;
    btnCancel: TButton;
    procedure btnCommitClick(aSender: TObject);
    procedure FormCloseQuery(aSender: TObject; var aCanClose: Boolean);
    procedure FormKeyDown(aSender: TObject; var aKey: Word; aShift: TShiftState);
    procedure lstFilesItemChecked(aSender: TObject; aItem: TListItem);
    procedure SelectionChanged(aSender: TObject);
  private
    fGit: TGitClient;
    fChanges: TArray<TGitCommitChange>;
    fLoading: Boolean;
    fCommitWarning: string;
    fHintWindowProc: TWndMethod;
    fCommitThread: TThread;
    procedure AnnotateHint;
    procedure DrawHintFocus;
    procedure FitHint;
    procedure HintWindowProc(var aMessage: TMessage);
    procedure SetHint(const aText: string);
    procedure SetInputEnabled(aEnabled: Boolean);
    procedure UpdateCommitState;
    function MissingForCommit: string;
    function RunCommit(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
      out aError: string): Boolean;
  protected
    // Runs on the commit worker thread: it must not touch controls or other VCL state.
    function CommitPaths(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
      out aError: string): Boolean; virtual;
    procedure ShowCommitMessage(const aText: string; aType: TMsgDlgType); virtual;
  public
    constructor Create(aOwner: TComponent); override;
    destructor Destroy; override;
    class function Execute(aOwner: TComponent; aGit: TGitClient; const aRepoRoot: string;
      out aError: string): Boolean; static;
    function TryCommitSelection(out aError: string): Boolean;
    function LoadRepository(aGit: TGitClient; const aRepoRoot: string; out aError: string): Boolean;
  end;

implementation

uses
  System.Generics.Collections, System.SysUtils,
  System.Win.ComObj, // initialises COM for the hint annotation

  Winapi.ActiveX, Winapi.OleAcc, Winapi.Windows;

{$R *.dfm}

const
  cVisibleFileLimit = 500;

resourcestring
  rsRenamedFrom = '%s (renamed from %s)';
  rsNoChanges = 'This repository has no changes to commit.';
  rsCheckFile = 'Check at least one file.';
  rsEnterMessage = 'Enter a commit message.';
  rsCommitting = 'Committing...';
  rsFilesCount = 'Changed &files (%d)';
  rsFilesLimit = 'Changed &files (showing %d of %d)';
  rsModified = 'modified';
  rsAdded = 'added';
  rsDeleted = 'deleted';
  rsUntracked = 'untracked';
  rsConflicted = 'conflicted';

type
  // The oleacc.h layout up to ClearHwndProps; Winapi.OleAcc declares a marshalling stand-in instead of HWND.
  IHintAnnotation = interface(IUnknown)
    ['{6E26E776-04F0-495D-80E4-3330352E3169}']
    function SetPropValue(aIdString: PByte; aIdStringLength: DWORD; aProp: TGUID; aValue: TVarData): HResult;
      stdcall;
    function SetPropServer(aIdString: PByte; aIdStringLength: DWORD; aProps: PGUID; aCount: Integer;
      const aServer: IUnknown; aScope: Integer): HResult; stdcall;
    function ClearProps(aIdString: PByte; aIdStringLength: DWORD; aProps: PGUID; aCount: Integer): HResult; stdcall;
    function SetHwndProp(aWindow: HWND; aObject, aChild: DWORD; aProp: TGUID; aValue: TVarData): HResult; stdcall;
    function SetHwndPropStr(aWindow: HWND; aObject, aChild: DWORD; aProp: TGUID; aValue: PWideChar): HResult;
      stdcall;
    function SetHwndPropServer(aWindow: HWND; aObject, aChild: DWORD; aProps: PGUID; aCount: Integer;
      const aServer: IUnknown; aScope: Integer): HResult; stdcall;
    function ClearHwndProps(aWindow: HWND; aObject, aChild: DWORD; aProps: PGUID; aCount: Integer): HResult; stdcall;
  end;

  // Runs the selective commit away from the user-interface thread. It holds copies of everything it needs.
  TCommitWorker = class(TThread)
  private
    fDialog: TfrmCommitDialog;
    fRepoRoot: string;
    fMessage: string;
    fPaths: TArray<string>;
    fCommitted: Boolean;
    fError: string;
  protected
    procedure Execute; override;
  public
    constructor Create(aDialog: TfrmCommitDialog; const aRepoRoot, aMessage: string; const aPaths: TArray<string>);
  end;

const
  // Winapi.Windows does not declare these PeekMessage flags.
  cPeekPaint = QS_PAINT shl 16;
  cPeekInput = QS_INPUT shl 16;

// Windows reports a static control as read only even while it has keyboard focus, and screen readers drop focus
// events from objects that do not say they are focused. A state of 0 removes the correction again.
procedure AnnotateState(aWindow: HWND; aState: Integer);
var
  lServices: IHintAnnotation;
  lState: TVarData;
  lProperty: TGUID;
begin
  // Without the annotation the control keeps the state Windows gives it; the dialog stays usable, so no error.
  if Failed(CoCreateInstance(CLSID_AccPropServices, nil, CLSCTX_INPROC_SERVER, IHintAnnotation, lServices)) then
    Exit;
  lProperty := PROPID_ACC_STATE;
  if aState <> 0 then
  begin
    lState := Default(TVarData);
    lState.VType := varInteger;
    lState.VInteger := aState;
    if Succeeded(lServices.SetHwndProp(aWindow, DWORD(OBJID_CLIENT), CHILDID_SELF, lProperty, lState)) then
      Exit;
  end;
  // A failed update could leave an earlier, now wrong state behind; what Windows reports is better than that.
  // Clearing a window that has no annotation is harmless, and nothing else can be done if clearing fails too.
  lServices.ClearHwndProps(aWindow, DWORD(OBJID_CLIENT), CHILDID_SELF, @lProperty, 1);
end;

type
  // PeekMessage returns WM_QUIT whatever the filter; a quit request is kept and posted again after the wait.
  TQuitRequest = record
    Requested: Boolean;
    ExitCode: Integer;
  end;

// Removes matching messages and dispatches them when aDispatch is set.
procedure TakeMessages(aWindow: HWND; aFirst, aLast, aFlags: UINT; aDispatch: Boolean; var aQuit: TQuitRequest);
var
  lMsg: TMsg;
begin
  while PeekMessage(lMsg, aWindow, aFirst, aLast, PM_REMOVE or aFlags) do
    if lMsg.message = WM_QUIT then
    begin
      aQuit.Requested := True;
      aQuit.ExitCode := Integer(lMsg.wParam);
    end else if aDispatch then
      DispatchMessage(lMsg);
end;

// Removes keyboard, mouse, touch and pen messages, whether the hardware queued them or a program posted them.
procedure DiscardInput(var aQuit: TQuitRequest);
begin
  TakeMessages(0, 0, 0, cPeekInput, False, aQuit);
  TakeMessages(0, WM_KEYFIRST, WM_KEYLAST, 0, False, aQuit);
  TakeMessages(0, WM_MOUSEFIRST, WM_MOUSELAST, 0, False, aQuit);
  TakeMessages(0, WM_NCMOUSEMOVE, WM_NCXBUTTONDBLCLK, 0, False, aQuit);
  TakeMessages(0, WM_TOUCH, WM_POINTERROUTEDRELEASED, 0, False, aQuit);
end;

// COM delivers calls from other threads and processes, such as a screen reader reading an annotated control,
// as messages posted to this hidden window of the thread's apartment.
function ApartmentWindow: HWND;
begin
  Result := FindWindowEx(HWND_MESSAGE, 0, 'OleMainThreadWndClass', nil);
  while (Result <> 0) and (GetWindowThreadProcessId(Result, nil) <> GetCurrentThreadId) do
    Result := FindWindowEx(HWND_MESSAGE, Result, 'OleMainThreadWndClass', nil);
end;

// Waits for the commit worker while the dialog keeps answering screen readers. Only messages sent by other threads
// and processes (accessibility queries among them), calls into the COM apartment and paint requests are served.
// Input is thrown away as it arrives, and nothing that was posted runs: no timer, no queued close, no click, no
// TThread.Queue callback. MsgWaitForMultipleObjects sleeps until one of these arrives or the worker ends; messages
// left in the queue do not wake it again.
procedure WaitServingQueries(aThread: THandle; aDialog: HWND);
const
  cWakeOn = QS_SENDMESSAGE or QS_PAINT or QS_INPUT or QS_POSTMESSAGE;
var
  lApartment: HWND;
  lQuit: TQuitRequest;
begin
  lQuit := Default(TQuitRequest);
  lApartment := ApartmentWindow;
  while MsgWaitForMultipleObjects(1, aThread, False, INFINITE, cWakeOn) = WAIT_OBJECT_0 + 1 do
  begin
    // Checking the queue also delivers every pending sent message.
    DiscardInput(lQuit);
    if lApartment = 0 then
      lApartment := ApartmentWindow;
    if lApartment <> 0 then
      TakeMessages(lApartment, 0, 0, 0, True, lQuit);
    TakeMessages(0, 0, 0, cPeekPaint, True, lQuit);
  end;
  // Keys pressed while the commit ran must not act on what comes next, such as an error message or the main form.
  DiscardInput(lQuit);
  // A close posted to the dialog while the commit ran (by another program or the taskbar) is still queued. It was
  // refused then and must not cancel the dialog now, when the next message loop runs after a failed commit.
  TakeMessages(aDialog, WM_SYSCOMMAND, WM_SYSCOMMAND, 0, False, lQuit);
  TakeMessages(aDialog, WM_CLOSE, WM_CLOSE, 0, False, lQuit);
  if lQuit.Requested then
    PostQuitMessage(lQuit.ExitCode);
end;

constructor TCommitWorker.Create(aDialog: TfrmCommitDialog; const aRepoRoot, aMessage: string;
  const aPaths: TArray<string>);
begin
  inherited Create(True);
  fDialog := aDialog;
  fRepoRoot := aRepoRoot;
  fMessage := aMessage;
  fPaths := aPaths;
end;

// An exception ends the thread and stays in FatalException for the dialog to report.
procedure TCommitWorker.Execute;
begin
  NameThreadForDebugging('RepoPulse commit');
  fCommitted := fDialog.CommitPaths(fRepoRoot, fMessage, fPaths, fError);
end;

function ChangeCaption(const aChange: TGitCommitChange): string;
var
  lState: string;
begin
  if aChange.State = gcsRenamed then
    Exit(Format(rsRenamedFrom, [aChange.Path, aChange.OriginalPath]));
  case aChange.State of
    gcsAdded: lState := rsAdded;
    gcsDeleted: lState := rsDeleted;
    gcsUntracked: lState := rsUntracked;
    gcsConflicted: lState := rsConflicted;
  else
    lState := rsModified;
  end;
  Result := aChange.Path + ' (' + lState + ')';
end;

constructor TfrmCommitDialog.Create(aOwner: TComponent);
begin
  inherited Create(aOwner);
  fHintWindowProc := lblHint.WindowProc;
  lblHint.WindowProc := HintWindowProc;
  FitHint;
end;

// The commit waits for its worker inside btnCommitClick, so the worker normally ends before the dialog can be
// destroyed. Should code ever free the dialog during that wait, the worker still may not outlive it.
destructor TfrmCommitDialog.Destroy;
begin
  if fCommitThread <> nil then
    fCommitThread.WaitFor;
  inherited;
end;

procedure TfrmCommitDialog.HintWindowProc(var aMessage: TMessage);
begin
  fHintWindowProc(aMessage);
  case aMessage.Msg of
    WM_PAINT: DrawHintFocus;
    WM_CREATE: AnnotateHint;
    WM_DESTROY: AnnotateState(lblHint.Handle, 0);
    WM_SETFOCUS, WM_KILLFOCUS:
      begin
        AnnotateHint;
        lblHint.Invalidate;
      end;
    // Text, font (also through DPI scaling) and width decide how many lines the hint needs.
    WM_SIZE, CM_FONTCHANGED: FitHint;
    CM_TEXTCHANGED:
      begin
        AnnotateHint;
        FitHint;
      end;
  end;
end;

procedure TfrmCommitDialog.AnnotateHint;
var
  lFocused: Boolean;
  lState: Integer;
begin
  if not lblHint.HandleAllocated then
    Exit;
  lFocused := GetFocus = lblHint.Handle;
  lState := 0;
  if lFocused or (lblHint.Caption <> '') then
    lState := STATE_SYSTEM_READONLY or STATE_SYSTEM_FOCUSABLE;
  if lFocused then
    lState := lState or STATE_SYSTEM_FOCUSED;
  AnnotateState(lblHint.Handle, lState);
end;

// A static control shows no focus of its own. A solid frame in the theme's text colour survives partial repaints.
procedure TfrmCommitDialog.DrawHintFocus;
var
  lContext: HDC;
begin
  if not lblHint.Focused then
    Exit;
  lContext := GetDC(lblHint.Handle);
  try
    FrameRect(lContext, lblHint.ClientRect, GetSysColorBrush(COLOR_BTNTEXT));
  finally
    ReleaseDC(lblHint.Handle, lContext);
  end;
end;

// TStaticText.AutoSize measures a single line only, so the height of a wrapping hint is set here.
procedure TfrmCommitDialog.FitHint;
var
  lText: string;
  lRect: TRect;
  lContext: HDC;
  lPrevious: HGDIOBJ;
begin
  lText := lblHint.Caption;
  // An empty hint keeps one line, so the message field does not jump while the user types.
  if lText = '' then
    lText := ' ';
  lRect := Rect(0, 0, lblHint.Width, 0);
  lContext := GetDC(0);
  try
    lPrevious := SelectObject(lContext, lblHint.Font.Handle);
    DrawText(lContext, PChar(lText), -1, lRect, DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
    SelectObject(lContext, lPrevious);
  finally
    ReleaseDC(0, lContext);
  end;
  // The extra border pixels keep the focus frame clear of the text, as TStaticText.AutoSize does.
  lblHint.Height := lRect.Bottom + 4 * GetSystemMetrics(SM_CYBORDER);
end;

// A disabled Commit button leaves the Tab ring, so the reason has to be reachable by Tab itself.
procedure TfrmCommitDialog.SetHint(const aText: string);
begin
  lblHint.Caption := aText;
  lblHint.TabStop := aText <> '';
end;

// Every control that takes input is disabled during a commit. The hint stays enabled: it holds focus and says
// what is happening.
procedure TfrmCommitDialog.SetInputEnabled(aEnabled: Boolean);
begin
  edtRepository.Enabled := aEnabled;
  lstFiles.Enabled := aEnabled;
  memMessage.Enabled := aEnabled;
  btnCancel.Enabled := aEnabled;
  if aEnabled then
    UpdateCommitState
  else
    btnCommit.Enabled := False;
end;

procedure TfrmCommitDialog.btnCommitClick(aSender: TObject);
var
  lError: string;
  lFocused: TWinControl;
  lCursor: TCursor;
  lCommitted: Boolean;
begin
  // A sent BM_CLICK is served while a commit runs; it must not start a second one.
  if fCommitThread <> nil then
    Exit;
  lFocused := ActiveControl;
  lCursor := Screen.Cursor;
  lCommitted := False;
  Screen.Cursor := crHourGlass;
  try
    // Disabling a focused control would drop focus on the dialog window, so move it first.
    SetHint(rsCommitting);
    ActiveControl := lblHint;
    SetInputEnabled(False);
    // Paint the new state at once; the wait below serves paint requests only after something wakes it.
    RedrawWindow(Handle, nil, 0, RDW_UPDATENOW or RDW_ALLCHILDREN);
    lCommitted := TryCommitSelection(lError);
  finally
    Screen.Cursor := lCursor;
    SetInputEnabled(True);
    // After a successful commit the dialog closes; moving focus first would only make a screen reader announce
    // a control that is about to disappear.
    if (not lCommitted) and (lFocused <> nil) and lFocused.Enabled then
      ActiveControl := lFocused;
  end;
  if not lCommitted then
  begin
    ShowCommitMessage(lError, mtError);
    Exit;
  end;
  fCommitWarning := lError;
  if lError <> '' then
    ShowCommitMessage(lError, mtWarning);
  ModalResult := mrOk;
end;

function TfrmCommitDialog.TryCommitSelection(out aError: string): Boolean;
var
  lPaths: TList<string>;
  lMessage: string;
  i: Integer;
begin
  if fGit = nil then
  begin
    aError := 'Open a repository before committing.';
    Exit(False);
  end;
  lPaths := TList<string>.Create;
  try
    for i := 0 to High(fChanges) do
      if lstFiles.Items[i].Checked then
      begin
        lPaths.Add(fChanges[i].Path);
        if fChanges[i].OriginalPath <> '' then
          lPaths.Add(fChanges[i].OriginalPath);
      end;
    // The Windows edit control represents paragraph breaks as CRLF.
    lMessage := StringReplace(memMessage.Text, #13#10, #10, [rfReplaceAll]);
    Result := RunCommit(edtRepository.Text, lMessage, lPaths.ToArray, aError);
  finally
    lPaths.Free;
  end;
end;

// Runs CommitPaths on a worker thread and returns when it has finished. Meanwhile the dialog answers accessibility
// queries and repaints, but takes no input and cannot close. An exception in the worker is reported as a failure.
function TfrmCommitDialog.RunCommit(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
  out aError: string): Boolean;
var
  lModalResult: TModalResult;
begin
  lModalResult := ModalResult;
  fCommitThread := TCommitWorker.Create(Self, aRepoRoot, aMessage, aPaths);
  try
    fCommitThread.Start;
    WaitServingQueries(fCommitThread.Handle, Handle);
    // Freeing waits as well; the thread has ended before the dialog goes on.
    fCommitThread.WaitFor;
    if fCommitThread.FatalException is Exception then
    begin
      aError := Exception(fCommitThread.FatalException).Message;
      Result := False;
    end else if fCommitThread.FatalException <> nil then
    begin
      aError := 'The commit stopped with an unexpected error.';
      Result := False;
    end else
    begin
      aError := TCommitWorker(fCommitThread).fError;
      Result := TCommitWorker(fCommitThread).fCommitted;
    end;
  finally
    FreeAndNil(fCommitThread);
    // A close requested during the wait was refused; only the commit result decides whether the dialog closes.
    ModalResult := lModalResult;
  end;
end;

function TfrmCommitDialog.CommitPaths(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
  out aError: string): Boolean;
begin
  Result := fGit.TryCommitSelected(aRepoRoot, aMessage, aPaths, aError);
end;

procedure TfrmCommitDialog.ShowCommitMessage(const aText: string; aType: TMsgDlgType);
begin
  MessageDlg(aText, aType, [mbOK], 0);
end;

procedure TfrmCommitDialog.FormCloseQuery(aSender: TObject; var aCanClose: Boolean);
begin
  aCanClose := fCommitThread = nil;
end;

procedure TfrmCommitDialog.FormKeyDown(aSender: TObject; var aKey: Word; aShift: TShiftState);
begin
  if (aKey = VK_ESCAPE) and (fCommitThread = nil) then
  begin
    aKey := 0;
    ModalResult := mrCancel;
  end;
end;

procedure TfrmCommitDialog.lstFilesItemChecked(aSender: TObject; aItem: TListItem);
begin
  UpdateCommitState;
end;

procedure TfrmCommitDialog.SelectionChanged(aSender: TObject);
begin
  UpdateCommitState;
end;

function TfrmCommitDialog.MissingForCommit: string;
var
  lChecked: Boolean;
  i: Integer;
begin
  if lstFiles.Items.Count = 0 then
    Exit(rsNoChanges);
  lChecked := False;
  for i := 0 to lstFiles.Items.Count - 1 do
    if lstFiles.Items[i].Checked then
    begin
      lChecked := True;
      Break;
    end;
  Result := '';
  if not lChecked then
    Result := rsCheckFile;
  if Trim(memMessage.Text) = '' then
    Result := Trim(Result + ' ' + rsEnterMessage);
end;

procedure TfrmCommitDialog.UpdateCommitState;
var
  lMissing: string;
begin
  if fLoading then
    Exit;
  lMissing := MissingForCommit;
  SetHint(lMissing);
  btnCommit.Enabled := lMissing = '';
end;

function TfrmCommitDialog.LoadRepository(aGit: TGitClient; const aRepoRoot: string; out aError: string): Boolean;
var
  lChange: TGitCommitChange;
  lItem: TListItem;
  lTotal: Integer;
begin
  Result := aGit.TryGetCommitChanges(aRepoRoot, cVisibleFileLimit, fChanges, lTotal, aError);
  if not Result then
    Exit;

  fGit := aGit;
  edtRepository.Text := aRepoRoot;
  if lTotal > Length(fChanges) then
    lblFiles.Caption := Format(rsFilesLimit, [Length(fChanges), lTotal])
  else
    lblFiles.Caption := Format(rsFilesCount, [lTotal]);

  fLoading := True;
  try
    lstFiles.Items.BeginUpdate;
    try
      lstFiles.Items.Clear;
      for lChange in fChanges do
      begin
        lItem := lstFiles.Items.Add;
        lItem.Caption := ChangeCaption(lChange);
        lItem.Checked := lChange.State <> gcsUntracked;
      end;
    finally
      lstFiles.Items.EndUpdate;
    end;
    if lstFiles.Items.Count > 0 then
    begin
      lstFiles.Items[0].Selected := True;
      lstFiles.Items[0].Focused := True;
    end;
  finally
    fLoading := False;
  end;
  UpdateCommitState;
end;

class function TfrmCommitDialog.Execute(aOwner: TComponent; aGit: TGitClient; const aRepoRoot: string;
  out aError: string): Boolean;
var
  lDialog: TfrmCommitDialog;
begin
  lDialog := TfrmCommitDialog.Create(aOwner);
  try
    Result := lDialog.LoadRepository(aGit, aRepoRoot, aError) and (lDialog.ShowModal = mrOk);
    if Result then
      aError := lDialog.fCommitWarning;
  finally
    lDialog.Free;
  end;
end;

initialization
  System.Classes.RegisterClass(TfrmCommitDialog);

finalization
  System.Classes.UnRegisterClass(TfrmCommitDialog);

end.
