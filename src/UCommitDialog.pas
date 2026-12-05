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
    procedure FormKeyDown(aSender: TObject; var aKey: Word; aShift: TShiftState);
    procedure lstFilesItemChecked(aSender: TObject; aItem: TListItem);
    procedure SelectionChanged(aSender: TObject);
  private
    fGit: TGitClient;
    fChanges: TArray<TGitCommitChange>;
    fLoading: Boolean;
    fCommitWarning: string;
    fHintWindowProc: TWndMethod;
    procedure AnnotateHint;
    procedure DrawHintFocus;
    procedure FitHint;
    procedure HintWindowProc(var aMessage: TMessage);
    procedure SetHint(const aText: string);
    procedure UpdateCommitState;
    function MissingForCommit: string;
  protected
    function CommitPaths(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
      out aError: string): Boolean; virtual;
    procedure ShowCommitMessage(const aText: string; aType: TMsgDlgType); virtual;
  public
    constructor Create(aOwner: TComponent); override;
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
    procedure SetPropValue; stdcall;
    procedure SetPropServer; stdcall;
    procedure ClearProps; stdcall;
    function SetHwndProp(aWindow: HWND; aObject, aChild: DWORD; aProp: TGUID; aValue: TVarData): HResult; stdcall;
    procedure SetHwndPropStr; stdcall;
    procedure SetHwndPropServer; stdcall;
    function ClearHwndProps(aWindow: HWND; aObject, aChild: DWORD; aProps: PGUID; aCount: Integer): HResult; stdcall;
  end;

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
  if aState = 0 then
  begin
    lServices.ClearHwndProps(aWindow, DWORD(OBJID_CLIENT), CHILDID_SELF, @lProperty, 1);
    Exit;
  end;
  lState := Default(TVarData);
  lState.VType := varInteger;
  lState.VInteger := aState;
  lServices.SetHwndProp(aWindow, DWORD(OBJID_CLIENT), CHILDID_SELF, lProperty, lState);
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

procedure TfrmCommitDialog.btnCommitClick(aSender: TObject);
var
  lError: string;
  lFocused: TWinControl;
  lCursor: TCursor;
  lCommitted: Boolean;
begin
  lFocused := ActiveControl;
  lCursor := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  try
    // Disabling a focused button would drop focus on the dialog window, so move it first.
    SetHint(rsCommitting);
    ActiveControl := lblHint;
    btnCommit.Enabled := False;
    btnCancel.Enabled := False;
    // The commit blocks the message loop; paint the new state before it starts.
    RedrawWindow(Handle, nil, 0, RDW_UPDATENOW or RDW_ALLCHILDREN);
    lCommitted := TryCommitSelection(lError);
  finally
    Screen.Cursor := lCursor;
    btnCancel.Enabled := True;
    UpdateCommitState;
    if (lFocused <> nil) and lFocused.Enabled then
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
    Result := CommitPaths(edtRepository.Text, lMessage, lPaths.ToArray, aError);
  finally
    lPaths.Free;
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

procedure TfrmCommitDialog.FormKeyDown(aSender: TObject; var aKey: Word; aShift: TShiftState);
begin
  if aKey = VK_ESCAPE then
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
