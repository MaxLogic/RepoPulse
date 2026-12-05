unit TestCommitDialog;

interface

uses
  DUnitX.TestFramework,

  UGitClient;

type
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
  end;

implementation

uses
  System.IOUtils, System.SysUtils,

  Winapi.Windows,

  Vcl.Controls, Vcl.Forms,

  UCommitDialog, UModels;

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
    Assert.AreEqual('old.txt -> renamed.txt (renamed)', lDialog.lstFiles.Items[2].Caption);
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

initialization
  TDUnitX.RegisterTestFixture(TCommitDialogTests);

end.
