unit UCommitDialog;

interface

uses
  System.Classes, System.UITypes,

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
    procedure UpdateCommitState;
    function MissingForCommit: string;
  protected
    function CommitPaths(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
      out aError: string): Boolean; virtual;
    procedure ShowCommitMessage(const aText: string; aType: TMsgDlgType); virtual;
  public
    class function Execute(aOwner: TComponent; aGit: TGitClient; const aRepoRoot: string;
      out aError: string): Boolean; static;
    function TryCommitSelection(out aError: string): Boolean;
    function LoadRepository(aGit: TGitClient; const aRepoRoot: string; out aError: string): Boolean;
  end;

implementation

uses
  System.Generics.Collections, System.SysUtils,

  Winapi.Windows;

{$R *.dfm}

const
  cVisibleFileLimit = 500;

resourcestring
  rsRenamedFrom = '%s (renamed from %s)';
  rsNoChanges = 'This repository has no changes to commit.';
  rsCheckFile = 'Check at least one file.';
  rsEnterMessage = 'Enter a commit message.';
  rsFilesCount = 'Changed &files (%d)';
  rsFilesLimit = 'Changed &files (showing %d of %d)';
  rsModified = 'modified';
  rsAdded = 'added';
  rsDeleted = 'deleted';
  rsUntracked = 'untracked';
  rsConflicted = 'conflicted';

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

procedure TfrmCommitDialog.btnCommitClick(aSender: TObject);
var
  lError: string;
  lFocused: TWinControl;
  lCursor: TCursor;
  lCommitted: Boolean;
begin
  lFocused := ActiveControl;
  lCursor := Screen.Cursor;
  btnCommit.Enabled := False;
  btnCancel.Enabled := False;
  Screen.Cursor := crHourGlass;
  try
    lCommitted := TryCommitSelection(lError);
  finally
    Screen.Cursor := lCursor;
    btnCancel.Enabled := True;
    UpdateCommitState;
    // Disabling a focused button takes focus away from it.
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
  lblHint.Caption := lMissing;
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
