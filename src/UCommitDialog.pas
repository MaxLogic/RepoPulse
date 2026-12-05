unit UCommitDialog;

interface

uses
  System.Classes,

  Vcl.Buttons, Vcl.ComCtrls, Vcl.Controls, Vcl.ExtCtrls, Vcl.Forms, Vcl.StdCtrls,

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
    btnCommit: TBitBtn;
    btnCancel: TBitBtn;
    procedure btnCommitClick(aSender: TObject);
    procedure FormKeyDown(aSender: TObject; var aKey: Word; aShift: TShiftState);
    procedure lstFilesItemChecked(aSender: TObject; aItem: TListItem);
    procedure SelectionChanged(aSender: TObject);
  private
    fGit: TGitClient;
    fChanges: TArray<TGitCommitChange>;
    fLoading: Boolean;
    fCommitWarning: string;
    procedure UpdateCommitEnabled;
  public
    class function Execute(aOwner: TComponent; aGit: TGitClient; const aRepoRoot: string;
      out aError: string): Boolean; static;
    function TryCommitSelection(out aError: string): Boolean;
    function LoadRepository(aGit: TGitClient; const aRepoRoot: string; out aError: string): Boolean;
  end;

implementation

uses
  System.Generics.Collections, System.SysUtils, System.UITypes,

  Winapi.Windows,

  Vcl.Dialogs;

{$R *.dfm}

const
  cVisibleFileLimit = 500;

resourcestring
  rsFilesCount = 'Changed &files (%d)';
  rsFilesLimit = 'Changed &files (showing %d of %d)';
  rsModified = 'modified';
  rsAdded = 'added';
  rsDeleted = 'deleted';
  rsRenamed = 'renamed';
  rsUntracked = 'untracked';
  rsConflicted = 'conflicted';

function ChangeCaption(const aChange: TGitCommitChange): string;
var
  lState: string;
begin
  Result := aChange.Path;
  case aChange.State of
    gcsAdded: lState := rsAdded;
    gcsDeleted: lState := rsDeleted;
    gcsRenamed:
      begin
        Result := aChange.OriginalPath + ' -> ' + aChange.Path;
        lState := rsRenamed;
      end;
    gcsUntracked: lState := rsUntracked;
    gcsConflicted: lState := rsConflicted;
  else
    lState := rsModified;
  end;
  Result := Result + ' (' + lState + ')';
end;

procedure TfrmCommitDialog.btnCommitClick(aSender: TObject);
var
  lError: string;
begin
  if TryCommitSelection(lError) then
  begin
    fCommitWarning := lError;
    ModalResult := mrOk;
  end else begin
    MessageDlg(lError, mtError, [mbOK], 0);
  end;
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
    Result := fGit.TryCommitSelected(edtRepository.Text, lMessage, lPaths.ToArray, aError);
  finally
    lPaths.Free;
  end;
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
  UpdateCommitEnabled;
end;

procedure TfrmCommitDialog.SelectionChanged(aSender: TObject);
begin
  UpdateCommitEnabled;
end;

procedure TfrmCommitDialog.UpdateCommitEnabled;
var
  i: Integer;
begin
  if fLoading then
    Exit;
  btnCommit.Enabled := False;
  if Trim(memMessage.Text) <> '' then
    for i := 0 to lstFiles.Items.Count - 1 do
      if lstFiles.Items[i].Checked then
      begin
        btnCommit.Enabled := True;
        Exit;
      end;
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
  finally
    fLoading := False;
  end;
  UpdateCommitEnabled;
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
