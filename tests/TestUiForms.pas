unit TestUiForms;

interface

uses
  System.Classes, System.DateUtils, System.Diagnostics, System.Generics.Collections, System.IOUtils, System.SyncObjs,
  System.SysUtils, System.Types, System.UITypes,
  Winapi.ActiveX, Winapi.Messages, Winapi.OleAcc, Winapi.Windows,
  Vcl.Clipbrd, Vcl.ComCtrls, Vcl.Controls, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.Forms, Vcl.Graphics, Vcl.Menus,
  Vcl.StdCtrls, Vcl.VirtualImageList,
  AdvTypes, VirtualTrees.Types,
  DUnitX.TestFramework, maxLogic.ioutils,
  UAppSettings, UCommitDialog, UFolderSelection, UFolderTreeFrame, UGitClient, UMainForm, UModels, URepoBadges, URepoCache,
  URepoListModel, URepoScanner, URepositoryExclusionsDialog, UScanPathsDialog, UStatusFilterHelp, UTextDetailsDialog,
  UTortoiseGit, UUiEventQueue;

type
  TFolderTreeAccess = class(TFolderTreeFrame);
  TControlAccess = class(TControl);

  TTestMainForm = class(TfrmMain)
  private
    // Tests share the desktop with a person working in other windows: the form never activates.
    procedure CMShowingChanged(var aMessage: TMessage); message CM_SHOWINGCHANGED;
    // Windows caps a window at the screen size; layout tests need wider windows, also at 150 percent.
    procedure WMGetMinMaxInfo(var aMessage: TWMGetMinMaxInfo); message WM_GETMINMAXINFO;
  protected
    procedure CreateParams(var aParams: TCreateParams); override;
    procedure InvalidateRepositoryColors; override;
    function RepositoryCachePath: string; override;
  public
    class var CachePathForTest: string;
  public
    fColorInvalidations: Integer;
    fCommitDialogSeen: Boolean;
    fCommitDialogCancel: Boolean;
    fCommitDialogTicks: Integer;
    fCommitDialogError: string;
    fCommitDialogBlocksAnalysis: Boolean;
    fListEnabledDuringCommit: Boolean;
    fBulkSummaryCount: Integer;
    fImmediateErrorCount: Integer;
    fLastDialogCaption: string;
    fLastDialogText: string;
    procedure DriveCommitDialog(Sender: TObject);
    procedure StartBulkForTest;
    procedure EndBulkForTest;
    procedure AddRepoForTest(const aRepoRoot: string);
    procedure FlushRepoViewForTest;
    procedure ApplyExclusionsForTest(const aPatterns: TArray<string>);
    function SelectedRootForTest: string;
    procedure FocusRootForTest(const aRepoRoot: string);
    procedure FocusRootAfterRefreshForTest(const aRepoRoot: string);
    function SharedCacheForTest: TRepoCache;
    function HasMutationGlyphForTest(const aStatus: TRepoStatus): Boolean;
    procedure GlyphsForTest(const aStatus: TRepoStatus; out aPull, aPush: Boolean);
    function RealignConfirmationForTest(const aStatus: TRepoStatus): string;
    function ConfirmRealignForTest(const aStatus: TRepoStatus; out aText: string): TRealignState;
    procedure FinishStartupForTest;
    procedure PerformActionForTest(const aRequest: TRepoActionRequest);
    procedure AddStatusForTest(const aStatus: TRepoStatus);
    procedure HandleEventForTest(const aEvent: TUiEvent);
    procedure SetSearchFilterCounts(const aMatchedCount, aDiscoveredCount: Integer;
      const aHasCounts: Boolean);
    procedure ShowBulkActionSummary(const aCaption, aText: string); override;
    procedure ShowImmediateActionError(const aCaption, aText: string); override;
    procedure ShowSettingsError(const aText: string); override;
  public
    fSettingsErrorCount: Integer;
    fLastSettingsError: string;
    function StoredSettingsForTest: TAppSettings;
    procedure WaitForIdleJobForTest(const aTimeoutMs: Integer);
    procedure ShowOffscreenForTest;
    procedure HideAfterTest;
  end;

  TTestScanPathsDialog = class(TfrmScanPathsDialog)
  public
    procedure SendKey(const aKey: Word);
    procedure SetIgnorePath(const aPath: string);
  end;

  [TestFixture]
  TUiFormTests = class
  private
    fSettingsBytes: TBytes;
    fSettingsExisted: Boolean;
    function ReadClipboardText: string;
    procedure CheckColourPairs(const aControl: TControl; const aBackground: TColor;
      const aProblems: TStrings; var aChecked: Integer);
    function RunFixtureGit(const aGit: TGitClient; const aRepo: string;
      const aArgs: TArray<string>): string;
    procedure AssertPullProjection(const aStatus: TRepoStatus; const aPullable: Boolean);
    procedure AssertNoPushOffered(const aStatus: TRepoStatus);
    procedure CollectOwnerDrawnButtons(const aControl: TControl; const aProblems: TStrings;
      var aChecked: Integer);
  public
    [Setup]
    procedure PreserveSettings;
    [TearDown]
    procedure RestoreSettings;
    [Test]
    procedure Toolbar_ScanIsLeftmostAction;
    [Test]
    procedure RepositoryCommands_SeparateDiscoveryFromAnalysis;
    [TestCase('Cancelled', 'True')]
    [TestCase('Completed', 'False')]
    procedure DiscoveryEvents_PreserveSnapshotsAndReconcileMembership(const aCancelled: Boolean);
    [TestCase('Cancelled', 'True')]
    [TestCase('Completed', 'False')]
    procedure DiscoveryEvents_PreserveSelectedRootAcrossInsertionsAndTerminal(const aCancelled: Boolean);
    [TestCase('Search', '0')]
    [TestCase('Folders', '1')]
    [TestCase('Status', '2')]
    [TestCase('Exclusions', '3')]
    [TestCase('Clear filters', '4')]
    procedure Filters_PreserveSelectedRootWhileDiscoveryRefreshIsPending(const aFilter: Integer);
    [Test]
    procedure Analysis_CapturesVisibleCachedAndWaitingRootsBeforeFilterChanges;
    [Test]
    procedure FolderContext_DiscoveryKeepsUncheckedResultsHiddenAndPreservesRules;
    [Test]
    procedure Toolbar_AllActionsHaveDistinctSvgImages;
    [Test]
    procedure AllApplicationButtons_AreSystemDrawnButtons;
    [TestCase('Diverged', '1,1,[Diverged: 1 ahead; 1 behind]')]
    [TestCase('Behind', '0,2,[Behind: 2]')]
    [TestCase('Ahead', '2,0,[Ahead: 2]')]
    [TestCase('No known difference', '0,0,')]
    procedure FetchFailed_KeepsTheLocallyComputedSyncBadges(const aAhead, aBehind: Integer;
      const aExpected: string);
    [TestCase('System colour change', '21')]
    [TestCase('Settings change', '26')]
    procedure SystemColourMessages_RepaintTheRepositoryList(const aMessage: Integer);
    [Test]
    procedure ScanActivity_UsesSkillSearchAnimatedControl;
    [Test]
    procedure BulkActivity_ShowsProgressStatusAndAnimation;
    [Test]
    procedure StatusBar_NativeBottomLeftLookupExposesCompletion;
    [Test]
    procedure ScanPathsDialog_EscapeCancels;
    [Test]
    procedure ScanPathsDialog_CombinesScanAndIgnoredPaths;
    [Test]
    procedure ScanPathsDialog_SavePersistsIgnoreRules;
    [Test]
    procedure SearchFilter_HasMnemonicAndHelpButton;
    [Test]
    procedure SearchFilter_ProjectsKnownRowsImmediately;
    [Test]
    procedure SearchFilter_SurvivesRestartWithoutStartingWork;
    [Test]
    procedure Exclusions_ApplyToKnownRowsAndPersist;
    [Test]
    procedure Filters_KeepCountsCurrentAfterResultsAndCompletion;
    [Test]
    procedure StatusFilter_SurvivesRestart;
    [TestCase('Clean', '0')]
    [TestCase('Dirty', '1')]
    [TestCase('Ahead', '2')]
    [TestCase('Diverged', '3')]
    [TestCase('No upstream', '4')]
    [TestCase('Behind with relative parent and age', '5')]
    [TestCase('Fetch failed without upstream', '6')]
    [TestCase('Fallback ahead', '7')]
    [TestCase('Fallback behind', '8')]
    [TestCase('Fallback diverged', '9')]
    [TestCase('Committed analyzing', '10')]
    procedure RepositoryBadgeAndName_Agree(const aMode: Integer);
    [TestCase('Confirm', '0')]
    [TestCase('Cancel', '1')]
    [TestCase('Hook rejects', '2')]
    [TestCase('Re-analysis cannot start', '3')]
    procedure RepositoryPopup_OpensSelectiveCommit(const aMode: Integer);
    [Test]
    procedure RepositoryPopup_UsesUniqueExplicitAccelerators;
    [Test]
    procedure RepositoryAccessibilityText_DirectlyIncludedFolder;
    [Test]
    procedure CommittedAnalyzing_FailureAndActions;
    [Test]
    procedure StatusFilter_ReadsOldOrdinalAndDefaultsToAll;
    [Test]
    procedure StatusFilter_ExplainsWaitingRows;
    [TestCase('Negative', '-1')]
    [TestCase('Past end', '999')]
    procedure StatusFilter_InvalidSavedIndexUsesAttention(const aIndex: Integer);
    [Test]
    procedure Filters_ExplainEmptyResultsAndCanBeCleared;
    [Test]
    procedure Exclusions_ButtonReflectsSavedPatternsAndApply;
    [Test]
    procedure Folders_ProjectCachedRowsAndKeepJobsIdle;
    [Test]
    procedure Folders_PersistEmptySelectionAndPaneWidth;
    [Test]
    procedure Folders_MnemonicKeepsSearchShortcutUnambiguous;
    [Test]
    procedure TraversalOptions_HidesPathEditorAndSavesIgnores;
    [Test]
    procedure SearchFilter_ShowsMatchedAndDiscoveredCounts;
    [Test]
    procedure StatusFilter_OffersActionableStatesAndHelp;
    [Test]
    procedure StatusFilterHelp_IsModalReadyAndExplainsEveryState;
    [Test]
    procedure BulkActions_ExplainVisibleScopeWithBalloonHints;
    [Test]
    procedure Settings_SeparatesScanAndActionThreadLimits;
    [Test]
    procedure RepositoryView_WiresHoverAndCopiesSelectedPath;
    [Test]
    procedure RepositoryAccessibilityText_DescribesFailureStates;
    [TestCase('Waiting', 'False')]
    [TestCase('Cached', 'True')]
    procedure RepositoryAccessibilityText_OmitsAbsolutePath(const aCached: Boolean);
    [TestCase('Minutes', '0')]
    [TestCase('Hours', '1')]
    [TestCase('Days', '2')]
    [TestCase('Months', '3')]
    [TestCase('Years', '4')]
    [TestCase('One minute', '5')]
    [TestCase('One hour', '6')]
    [TestCase('One day', '7')]
    [TestCase('One month', '8')]
    [TestCase('One year', '9')]
    [TestCase('Just now', '10')]
    procedure RepositoryAccessibilityText_UsesRelativeAge(const aMode: Integer);
    [Test]
    procedure RepositoryAccessibilityText_DescribesUnrelatedHistory;
    [Test]
    procedure RepositoryPopup_OffersTortoiseGitLogWhenInstalled;
    [Test]
    procedure RepositoryPopup_OffersPullAndPushForEligibleRow;
    [TestCase('Clean ahead 2', '2,0,False,False,main,False,True')]
    [TestCase('Dirty only', '0,0,True,False,main,False,False')]
    [TestCase('Diverged', '1,1,False,False,main,False,False')]
    [TestCase('Detached behind 3', '0,3,False,False,(detached),True,False')]
    [TestCase('Restored ahead', '1,0,False,True,main,False,False')]
    procedure RowActions_GlyphsPopupAndBulkAgree(const aAhead, aBehind: Integer;
      const aDirty, aCached: Boolean; const aBranch: string; const aPull, aPush: Boolean);
    [TestCase('Same ref as upstream', 'origin/main,False')]
    [TestCase('Other ref', 'origin/master,True')]
    procedure Diverged_ShowsOneBadgeInRowText(const aMainRef: string; const aWarns: Boolean);
    [Test]
    procedure Realign_ConfirmationNamesDiscardedCommitsAndUncommittedChanges;
    [Test]
    procedure Realign_StopsWhenTheRepositoryDiffersFromTheConfirmation;
    [TestCase('Tracked file replaced by a folder', 'a.txt,a.txt\keep.log')]
    [TestCase('Tracked folder replaced by a file', 'd,d')]
    [TestCase('Submodule that the target has as a file', 'm,m\keep.log')]
    [TestCase('Nested tracked folder replaced by a file', 'n/d,n\d')]
    [TestCase('Assume-unchanged file replaced by a folder', 'h.txt,h.txt\keep.log')]
    procedure Realign_KeepsUntrackedContentBehindATrackedPath(const aPath, aPrecious: string);
    [Test]
    procedure PullAndPush_NeedATrackingUpstreamNotOnlyAComparisonRef;
    [TestCase('Alert', 'True,False')]
    [TestCase('Neutral', 'False,False')]
    [TestCase('Selected alert', 'True,True')]
    [TestCase('Selected neutral', 'False,True')]
    procedure BadgeColours_HighContrastUsesSystemPairs(const aAlert, aSelected: Boolean);
    [TestCase('Row', 'False')]
    [TestCase('Selected row', 'True')]
    procedure BadgeColours_OrdinaryThemeKeepsReadableDistinctFills(const aSelected: Boolean);
    [Test]
    procedure BadgeText_HighContrastMarksOnlyAlerts;
    [TestCase('Main window', '0')]
    [TestCase('Scan paths', '1')]
    [TestCase('Exclusions', '2')]
    [TestCase('Status filter help', '3')]
    [TestCase('Text details', '4')]
    procedure Colours_PairEveryBackgroundWithItsTextColour(const aForm: Integer);
    [Test]
    procedure Dfm_FilesContainNoTLabel;
    [Test]
    procedure RepositoryPopup_OffersLastOperationErrors;
    [Test]
    procedure RepositoryPopup_ShowsFullScanErrorAndRecoveryPreservesActionError;
    [Test]
    procedure DetailsDialog_IsScrollableCopyableAndEscapeCloseable;
    [Test]
    procedure DialogButtons_UseSharedSvgGlyphs;
    [Test]
    procedure BulkActionFailures_AreSummarizedWithoutIntermediateDialogs;
    [Test]
    procedure ActionFailureState_PersistsAcrossRescanAndClearsIndependently;
    [Test]
    procedure SingleActionFailure_ShowsImmediateDialog;
    [Test]
    procedure RepositoryView_UsesVirtualStringTree;
    [TestCase('Cached', 'True,False')]
    [TestCase('Failed', 'False,True')]
    procedure StaleStatus_DisablesMutatingUiActions(const aCached, aFailed: Boolean);
    [Test]
    procedure Startup_RestoresUnavailableCachedAndUnanalyzedRepositories;
    [Test]
    procedure Startup_ReportsAndPreservesCorruptCache;
    [Test]
    procedure Startup_DisablesActionsBeforeCompletion;
    [TestCase('Cached mutation', '0')]
    [TestCase('Failed mutation', '1')]
    [TestCase('Shared refresh', '2')]
    [TestCase('Fresh mutation', '3')]
    [TestCase('Cache write warning', '4')]
    procedure ActionWorker_UsesSharedObservation(const aMode: Integer);
    [TestCase('Fresh', '0')]
    [TestCase('Cached', '1')]
    [TestCase('Failed', '2')]
    procedure InlineActions_RequireFreshStatus(const aMode: Integer);
    [Test]
    procedure Shutdown_FlushesPendingObservation;
    [Test]
    procedure Vocabulary_UsesUpdateRepoListAndAnalyzeEverywhere;
    [Test]
    procedure Accelerators_AreUniqueAcrossTheMainForm;
    [Test]
    procedure Keys_F6CyclesFoldersListAndSearch;
    [Test]
    procedure Keys_F5AnalyzesOnceAndLogOmitsMetrics;
    [Test]
    procedure Settings_InvalidValueIsReportedAndKeepsStoredSetting;
    [Test]
    procedure ProgressStrip_AnalysisCaptionCountsFinishedAndFailed;
    [Test]
    procedure ProgressStrip_BulkCaptionCountsFailures;
    [TestCase('Completed', 'False')]
    [TestCase('Cancelled', 'True')]
    procedure ProgressStrip_DiscoveryCountsFoundAndHides(const aCancel: Boolean);
    [Test]
    procedure ProgressStrip_ScalesWithoutClippingAt150Percent;
    [Test]
    procedure EmptyList_ExplainsEachCauseAndWhatToDo;
    [Test]
    procedure EmptyList_HidesWhenRowsArriveWithoutMovingFocus;
    [TestCase('96 DPI', '2,2')]
    [TestCase('150 percent', '3,2')]
    procedure Toolbar_KeepsEveryControlVisibleAtNarrowWidths(const aScaleM, aScaleD: Integer);
    [Test]
    procedure ToolbarIcons_FollowButtonTextColour;
    [TestCase('Search Filter', 'False')]
    [TestCase('Status Filter', 'True')]
    procedure Keys_FormKeysWaitWhileAFilterListIsOpen(const aStatusFilter: Boolean);
    [Test]
    procedure Keys_F6ReachesTheEmptyListMessage;
    [Test]
    procedure StatusBar_JobProgressAndSummaryOutrankEmptyListAdvice;
    [Test]
    procedure StatusBar_FollowsTheEmptyListMessageOnEveryTransition;
    [TestCase('96 DPI', '2,2')]
    [TestCase('150 percent', '3,2')]
    procedure Toolbar_PanelsStayBelowTheToolbarAfterAnOutsideResize(const aScaleM, aScaleD: Integer);
    [Test]
    procedure HelpButtons_HaveAccessibleNamesThatSurviveANewHandle;
    [Test]
    procedure SettingsDrawer_MovesFocusInAndBackOnlyOnCommand;
    [Test]
    procedure Settings_TabFromAnInvalidFieldReportsItAndReturnsFocus;
  end;

implementation

uses
  AutoFree;

// Where a control sits on its form, whatever panels it is nested in.
function RectInForm(const aControl: TControl): TRect;
var
  lControl: TControl;
begin
  Result := aControl.BoundsRect;
  lControl := aControl.Parent;
  while (lControl <> nil) and not (lControl is TCustomForm) do
  begin
    Result.Offset(lControl.Left, lControl.Top);
    lControl := lControl.Parent;
  end;
end;

// The status bar repeats a visible empty-list message after the latest message.
function StatusWithAdvice(const aForm: TTestMainForm; const aMessage: string): string;
begin
  Result := aMessage;
  if aForm.lblEmptyList.Visible then
    Result := aMessage + ' ' + string(aForm.lblEmptyList.Caption);
end;

// Posts a key press to the window with this thread's keyboard focus and lets the message loop route it, as typing
// does. Shift is set in this thread's own key state only; the desktop keyboard is not touched.
procedure PressKey(const aKey: Word; const aShift: Boolean = False);
var
  lFocus: HWND;
  lState, lSaved: TKeyboardState;
begin
  lFocus := GetFocus;
  Assert.IsTrue(lFocus <> 0, 'A control of this thread has keyboard focus');
  GetKeyboardState(lSaved);
  try
    if aShift then
    begin
      lState := lSaved;
      lState[VK_SHIFT] := $80;
      SetKeyboardState(lState);
    end;
    PostMessage(lFocus, WM_KEYDOWN, aKey, 1);
    Application.ProcessMessages;
    PostMessage(GetFocus, WM_KEYUP, aKey, Integer($C0000001));
    Application.ProcessMessages;
  finally
    SetKeyboardState(lSaved);
  end;
end;

procedure TypeText(const aText: string);
begin
  for var lChar in aText do
    PostMessage(GetFocus, WM_CHAR, Ord(lChar), 1);
  Application.ProcessMessages;
end;

procedure TUiFormTests.StatusBar_NativeBottomLeftLookupExposesCompletion;
const
  cCompletionText = 'Analysis completed: 1 of 1 repositories.';
var
  g: TGarbos;
  lForm: TTestMainForm;
  lClient, lStatus: IAccessible;
  lName: WideString;
  lLeft, lTop, lWidth, lHeight: Integer;
  lStatusLeft, lStatusTop, lStatusWidth, lStatusHeight: Integer;
  lPoint: TPoint;
  lForeground: HWND;
  lEvent: TUiEvent;
begin
  lForeground := GetForegroundWindow;
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.HandleNeeded;
  lForm.stsMain.HandleNeeded;
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekLog;
  lEvent.Text := cCompletionText;
  lForm.HandleEventForTest(lEvent);
  Assert.AreEqual(Integer(S_OK), Integer(AccessibleObjectFromWindow(lForm.Handle,
    DWORD(OBJID_CLIENT), IID_IAccessible, lClient)));
  Assert.AreEqual(Integer(S_OK), Integer(lClient.accLocation(lLeft, lTop, lWidth, lHeight, CHILDID_SELF)));
  Assert.IsTrue((lWidth > 0) and (lHeight > 0));
  // NVDA derives this point from foreground OBJID_CLIENT, independently of status-bar layout.
  // The companion external probe verifies actual desktop hit testing against the running app.
  lPoint := Point(lLeft, lTop + lHeight - 1);
  Assert.AreEqual(Integer(S_OK), Integer(AccessibleObjectFromWindow(lForm.stsMain.Handle,
    DWORD(OBJID_CLIENT), IID_IAccessible, lStatus)));
  Assert.AreEqual(Integer(S_OK), Integer(lStatus.accLocation(lStatusLeft, lStatusTop,
    lStatusWidth, lStatusHeight, CHILDID_SELF)));
  Assert.IsTrue(PtInRect(Rect(lStatusLeft, lStatusTop, lStatusLeft + lStatusWidth,
    lStatusTop + lStatusHeight), lPoint),
    'Native status bounds must contain the foreground client bottom-left lookup point');
  Assert.AreEqual(Integer(S_OK), Integer(lStatus.Get_accName(1, lName)));
  Assert.AreEqual(cCompletionText, string(lName), 'Native status child must expose the latest completion');
  Assert.AreEqual(NativeUInt(lForeground), NativeUInt(GetForegroundWindow),
    'Status lookup must leave keyboard focus unchanged');
end;
procedure TUiFormTests.TraversalOptions_HidesPathEditorAndSavesIgnores;
var
  lDialog: TTestScanPathsDialog;
  lPath: string;
begin
  lPath := TPath.Combine(TPath.GetTempPath, 'RepoPulse-ignore-' + TPath.GetRandomFileName);
  lDialog := TTestScanPathsDialog.Create(nil);
  try
    lDialog.SetIgnorePath(lPath);
    lDialog.memPaths.Text := TPath.GetTempPath;
    lDialog.ConfigureTraversalOnly;
    Assert.IsFalse(lDialog.pnlScanPaths.Visible, 'Folder selection belongs to the checkbox tree');
    Assert.IsFalse(lDialog.btnAddFolder.Visible);
    Assert.IsTrue(lDialog.pnlIgnorePaths.Visible);
    lDialog.memIgnorePaths.Text := '.git' + sLineBreak + 'bin';
    lDialog.btnOkClick(nil);
    Assert.AreEqual(Integer(mrOk), lDialog.ModalResult);
    Assert.IsTrue(TFile.ReadAllText(lPath, TEncoding.UTF8).Contains('bin'));
  finally
    lDialog.Free;
    if TFile.Exists(lPath) then
      TFile.Delete(lPath);
  end;
end;

procedure TUiFormTests.Folders_MnemonicKeepsSearchShortcutUnambiguous;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lFolderMnemonic: string;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lFolderMnemonic := GetHotkey(lForm.FolderPane.HeadingText.Caption);
  Assert.AreEqual(1, Length(lFolderMnemonic), 'Folder navigation needs an accelerator');
  Assert.AreSame(lForm.FolderPane.FolderTree, lForm.FolderPane.HeadingText.FocusControl,
    'The folder accelerator must target the native folder tree');
  Assert.IsFalse(SameText(lFolderMnemonic, GetHotkey(lForm.lblTargetName.Caption)),
    'Folder navigation must not compete with the existing search accelerator');
  Assert.IsFalse(SameText(lFolderMnemonic, GetHotkey(lForm.btnBrowseStart.Caption)),
    'Folder navigation must not compete with traversal options when Settings is open');
end;

procedure TUiFormTests.Folders_ProjectCachedRowsAndKeepJobsIdle;
var
  lSettings: TAppSettings;
  lRules: TArray<TFolderSelectionRule>;
  lForm: TTestMainForm;
  lFolders: TFolderTreeFrame;
  lNode: TTreeNode;
  lScanCaption: string;
begin
  SetLength(lRules, 1);
  lRules[0].Path := 'C:\RepoPulseFixture';
  lRules[0].Included := True;
  lSettings := TAppSettings.Create;
  try
    lSettings.FolderSelectionRules := lRules;
    lSettings.StatusFilterIndex := Ord(TRepoFilter.rfAll);
    lSettings.Save;
  finally
    lSettings.Free;
  end;
  lForm := TTestMainForm.Create(nil);
  try
    Assert.IsNotNull(lForm.FindComponent('FolderPane'), 'Main form must host the folder tree');
    Assert.IsNull(lForm.FindComponent('pnlRootField'), 'The old scan-path field is replaced');
    Assert.IsNotNull(lForm.FindComponent('FolderSplitter'));
    lFolders := lForm.FindComponent('FolderPane') as TFolderTreeFrame;
    lForm.AddRepoForTest('C:\RepoPulseFixture\Alpha');
    lForm.AddRepoForTest('C:\RepoPulseFixture2\Hidden');
    Assert.AreEqual(Cardinal(1), lForm.RepoTree.RootNodeCount);
    lScanCaption := lForm.btnScan.Caption;
    lNode := TFolderTreeAccess(lFolders).FindNode('C:\RepoPulseFixture');
    Assert.IsNotNull(lNode);
    lNode.CheckState := TNodeCheckState.ncsUnchecked;
    Assert.AreEqual(Cardinal(0), lForm.RepoTree.RootNodeCount, 'Checkbox changes project cached rows immediately');
    Assert.AreEqual(lScanCaption, string(lForm.btnScan.Caption), 'Checkbox changes must not start a job');
    Assert.IsFalse(lForm.pbProgress.Visible);
    lNode.CheckState := TNodeCheckState.ncsChecked;
    Assert.AreEqual(Cardinal(1), lForm.RepoTree.RootNodeCount, 'Checking restores retained rows');
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.Folders_PersistEmptySelectionAndPaneWidth;
var
  lForm: TTestMainForm;
  lFolders: TFolderTreeFrame;
  lSettings: TAppSettings;
begin
  lSettings := TAppSettings.Create;
  try
    lSettings.FolderSelectionRules := [];
    lSettings.FoldersPaneWidth := 310;
    lSettings.Save;
  finally
    lSettings.Free;
  end;
  lForm := TTestMainForm.Create(nil);
  try
    Assert.IsNotNull(lForm.FindComponent('FolderPane'));
    lFolders := lForm.FindComponent('FolderPane') as TFolderTreeFrame;
    Assert.AreEqual(MulDiv(310, lForm.CurrentPPI, 96), lFolders.Width);
    lForm.AddRepoForTest('C:\RepoPulseFixture\Alpha');
    Assert.AreEqual(Cardinal(0), lForm.RepoTree.RootNodeCount);
    lFolders.Width := MulDiv(340, lForm.CurrentPPI, 96);
  finally
    lForm.Free;
  end;
  lForm := TTestMainForm.Create(nil);
  try
    lFolders := lForm.FindComponent('FolderPane') as TFolderTreeFrame;
    Assert.AreEqual(MulDiv(340, lForm.CurrentPPI, 96), lFolders.Width);
    Assert.AreEqual(0, Length(lFolders.Rules), 'Explicit empty selection must not remigrate old scan paths');
    lForm.AddRepoForTest('C:\RepoPulseFixture\Alpha');
    Assert.AreEqual(Cardinal(0), lForm.RepoTree.RootNodeCount);
  finally
    lForm.Free;
  end;
end;

procedure TTestMainForm.FocusRootForTest(const aRepoRoot: string);
var
  lNode: PVirtualNode;
begin
  lNode := RepoTree.GetFirst;
  while lNode <> nil do
  begin
    RepoTree.FocusedNode := lNode;
    RepoTree.Selected[lNode] := True;
    if SameText(SelectedRepoRoot, aRepoRoot) then
      Exit;
    lNode := RepoTree.GetNextSibling(lNode);
  end;
  Assert.Fail('Repository row is not visible: ' + aRepoRoot);
end;

procedure TTestMainForm.FocusRootAfterRefreshForTest(const aRepoRoot: string);
begin
  // Streamed results reach the tree on a later timer tick.
  TThread.Sleep(110);
  tmrUiTimer(nil);
  FocusRootForTest(aRepoRoot);
end;

function TTestMainForm.SelectedRootForTest: string;
begin
  Result := SelectedRepoRoot;
end;

procedure TUiFormTests.Filters_KeepCountsCurrentAfterResultsAndCompletion;
var
  lEvent: TUiEvent;
  lForm: TTestMainForm;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lForm.AddRepoForTest('C:\RepoPulseFixture\Alpha');
    lForm.AddRepoForTest('C:\RepoPulseFixture\Beta');
    lForm.cboTargetName.Text := 'Alpha';
    lForm.cboTargetName.OnChange(lForm.cboTargetName);
    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekScanFinished;
    lEvent.HasScanSummary := True;
    lEvent.ScanSummary.CandidateCount := 50;
    lEvent.ScanSummary.DiscoveredCount := 100;
    lForm.HandleEventForTest(lEvent);
    Assert.AreEqual('Search &Filter (1 of 2)', string(lForm.lblTargetName.Caption),
      'Job totals must not overwrite current projection counts');
    lForm.AddRepoForTest('C:\RepoPulseFixture\Alpha-next');
    TThread.Sleep(110);
    lForm.tmrUiTimer(nil);
    Assert.AreEqual('Search &Filter (2 of 3)', string(lForm.lblTargetName.Caption));
    lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfDirty);
    lForm.cboStatusFilterChange(nil);
    Assert.AreEqual('Search &Filter (0 of 3)', string(lForm.lblTargetName.Caption));
  finally
    lForm.Free;
  end;
end;

procedure TTestMainForm.StartBulkForTest;
var
  lEvent: TUiEvent;
begin
  // A bulk job that starts while the dialog is open keeps the re-analysis from starting.
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekProgressStart;
  lEvent.ProgressMode := TProgressMode.pmDeterminate;
  lEvent.ProgressMax := 1;
  lEvent.Text := 'Pulling 0 of 1 repositories';
  HandleUiEvent(lEvent);
end;

procedure TTestMainForm.EndBulkForTest;
var
  lEvent: TUiEvent;
begin
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekProgressEnd;
  lEvent.Text := 'Pull finished for 1 repositories.';
  HandleUiEvent(lEvent);
end;

procedure TTestMainForm.DriveCommitDialog(Sender: TObject);
var
  lDialog: TfrmCommitDialog;
  lForm: TForm;
  lKey: Word;
begin
  Inc(fCommitDialogTicks);
  for var i := 0 to Screen.FormCount - 1 do
  begin
    lForm := Screen.Forms[i];
    if not (fsModal in lForm.FormState) then
      Continue;
    if (lForm is TfrmCommitDialog) and (lForm.Owner = Self) then
    begin
      if fCommitDialogSeen then
        Continue;
      lDialog := TfrmCommitDialog(lForm);
      fCommitDialogSeen := True;
      fListEnabledDuringCommit := RepoTree.Enabled;
      if fCommitDialogBlocksAnalysis then
        StartBulkForTest;
      if fCommitDialogCancel then
      begin
        lKey := VK_ESCAPE;
        lDialog.FormKeyDown(lDialog, lKey, []);
      end else begin
        lDialog.memMessage.Text := 'fix';
        lDialog.btnCommit.Click;
        if lDialog.ModalResult = mrNone then
          lDialog.ModalResult := mrCancel;
      end;
      TTimer(Sender).Enabled := False;
      Exit;
    end else if fCommitDialogSeen then
    begin
      for var j := 0 to lForm.ComponentCount - 1 do
        if lForm.Components[j] is TLabel then
          fCommitDialogError := fCommitDialogError + ' ' + TLabel(lForm.Components[j]).Caption;
      lForm.ModalResult := mrOk;
      Exit;
    end else if fCommitDialogTicks >= 160 then
    begin
      // Bound a regression to the wrong modal dialog instead of hanging the suite.
      lForm.ModalResult := mrCancel;
      TTimer(Sender).Enabled := False;
      Exit;
    end;
  end;
end;

procedure TUiFormTests.RepositoryPopup_OpensSelectiveCommit(const aMode: Integer);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lGit: TGitClient;
  lTimer: TTimer;
  lStatus: TRepoStatus;
  lRoot, lRepo, lHead, lText: string;
  lOldDialogs: Boolean;
  lAccessible: IAccessible;
  lName: WideString;
begin
  lForm := nil;
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseCommitMenu-' + TPath.GetRandomFileName);
  lRepo := TPath.Combine(lRoot, 'repo');
  ForceDirectories(lRepo);
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    GC(lGit, TGitClient.Create, g);
    RunFixtureGit(lGit, lRepo, ['init', '--initial-branch=main']);
    RunFixtureGit(lGit, lRepo, ['config', 'user.name', 'RepoPulse Test']);
    RunFixtureGit(lGit, lRepo, ['config', 'user.email', 'repopulse@example.invalid']);
    TFile.WriteAllText(TPath.Combine(lRepo, 'a.txt'), 'before');
    RunFixtureGit(lGit, lRepo, ['add', 'a.txt']);
    RunFixtureGit(lGit, lRepo, ['commit', '-m', 'fixture']);
    lHead := RunFixtureGit(lGit, lRepo, ['rev-parse', 'HEAD']);
    TFile.WriteAllText(TPath.Combine(lRepo, 'a.txt'), 'after');
    TFile.WriteAllText(TPath.Combine(lRepo, 'new.txt'), 'untracked');
    if aMode = 2 then
    begin
      RunFixtureGit(lGit, lRepo, ['config', 'core.hooksPath', '.git/test-hooks']);
      ForceDirectories(TPath.Combine(lRepo, '.git/test-hooks'));
      TFile.WriteAllText(TPath.Combine(lRepo, '.git/test-hooks/pre-commit'),
        '#!/bin/sh'#10'echo fixture-hook-rejected >&2'#10'exit 1'#10, TEncoding.ASCII);
    end;
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    // The list takes focus only on a visible form; the commit dialog is shown anyway.
    lForm.ShowOffscreenForTest;
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := lRepo;
    lStatus.Branch := 'main';
    lStatus.IsDirty := True;
    lStatus.HasProblem := True;
    lStatus.IsCached := True;
    lForm.AddStatusForTest(lStatus);
    lForm.RepoActionsPopup(nil);
    Assert.AreEqual('&Commit...', lForm.miRepoCommit.Caption);
    Assert.IsFalse(lForm.miRepoCommit.Enabled);
    lForm.RepoMenuClick(lForm.miRepoCommit);
    Assert.Contains(lForm.stsMain.SimpleText, 'Analyze this repository before changing it.');
    lStatus.IsCached := False;
    lForm.AddStatusForTest(lStatus);
    lForm.RepoActionsPopup(nil);
    Assert.IsTrue(lForm.miRepoCommit.Enabled);
    lForm.fCommitDialogCancel := aMode = 1;
    lForm.fCommitDialogBlocksAnalysis := aMode = 3;
    lForm.ActiveControl := lForm.RepoTree;
    lTimer := TTimer.Create(lForm);
    lTimer.Interval := 50;
    lTimer.OnTimer := lForm.DriveCommitDialog;
    lOldDialogs := UseLatestCommonDialogs;
    try
      // Use a VCL error dialog so the test can read and dismiss it in this process.
      UseLatestCommonDialogs := False;
      lTimer.Enabled := True;
      lForm.RepoMenuClick(lForm.miRepoCommit);
    finally
      lTimer.Enabled := False;
      UseLatestCommonDialogs := lOldDialogs;
    end;
    Assert.IsTrue(lForm.fCommitDialogSeen, 'Popup must open the selective commit dialog');
    Assert.IsTrue(lForm.fListEnabledDuringCommit,
      'The list stays enabled so focus does not move to the window around the dialog');
    Assert.IsTrue(lForm.ActiveControl = lForm.RepoTree, 'Focus is back on the list after the dialog');
    if aMode = 2 then
      Assert.Contains(lForm.fCommitDialogError, 'fixture-hook-rejected')
    else
      Assert.AreEqual('', lForm.fCommitDialogError);
    Assert.AreEqual(Integer(S_OK), Integer(AccessibleObjectFromWindow(lForm.RepoTree.Handle,
      DWORD(OBJID_CLIENT), IID_IAccessible, lAccessible)));
    Assert.AreEqual(Integer(S_OK), Integer(lAccessible.Get_accName(1, lName)));
    lText := lName;
    if aMode = 3 then
    begin
      Assert.Contains(lText, 'Analysis failed');
      Assert.IsFalse(lText.Contains('Committed, analyzing'), lText);
      lForm.EndBulkForTest;
    end else if aMode = 0 then
    begin
      Assert.Contains(lText, 'Committed, analyzing. Branch: main');
      Assert.IsFalse(lText.Contains('Dirty'), lText);
      lForm.RepoActionsPopup(nil);
      Assert.IsFalse(lForm.miRepoCommit.Visible);
      Assert.IsFalse(lForm.miRepoFixSubmoduleMain.Visible);
      Assert.IsFalse(lForm.miRepoPull.Enabled);
      Assert.IsFalse(lForm.miRepoPush.Enabled);
    end else
    begin
      Assert.IsFalse(lText.Contains('Committed, analyzing'), lText);
      Assert.Contains(lText, 'Dirty');
    end;
    lForm.FinishStartupForTest;
    Assert.AreEqual(lRepo, lForm.SelectedRootForTest);
    if aMode in [1, 2] then
      Assert.AreEqual(lHead, RunFixtureGit(lGit, lRepo, ['rev-parse', 'HEAD']))
    else
    begin
      Assert.AreNotEqual(lHead, RunFixtureGit(lGit, lRepo, ['rev-parse', 'HEAD']));
      Assert.AreEqual('a.txt', RunFixtureGit(lGit, lRepo, ['show', '--format=', '--name-only', 'HEAD']));
      Assert.AreEqual('?? new.txt', RunFixtureGit(lGit, lRepo, ['status', '--porcelain']));
      lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];
      if aMode = 0 then
        Assert.Contains(lText, 'Dirty: new.txt')
      else
        Assert.Contains(lText, 'Analysis failed', 'No re-analysis ran, so the row keeps asking for one');
      Assert.IsFalse(lText.Contains('Committed, analyzing'), lText);
    end;
  finally
    if lForm <> nil then
      lForm.HideAfterTest;
    g.Clear;
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.RepositoryBadgeAndName_Agree(const aMode: Integer);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lItem: TRepoListItem;
  lBadge: TRepoBadge;
  lBadges, lExpectedBadges, lExpectedName: string;
  lAccessible: IAccessible;
  lName: WideString;
begin
  lItem := Default(TRepoListItem);
  lItem.State := TRepoListItemState.rlisReady;
  lItem.Status.RepoRoot := 'C:\MaxLogic\RepoPulse';
  lItem.Status.Branch := 'main';
  lItem.Status.Upstream := 'origin/main';
  lItem.Status.HasOrigin := True;
  lItem.Status.SubmoduleMainRemoteRef := 'origin/main';
  case aMode of
    0:
      begin
        lExpectedBadges := '[Branch: main][Up to date]';
        lExpectedName := 'RepoPulse. Clean. Branch: main. In MaxLogic';
      end;
    1:
      begin
        lItem.Status.IsDirty := True;
        lExpectedBadges := '[Branch: main][Up to date][Dirty]';
        lExpectedName := 'RepoPulse. Dirty. Branch: main. In MaxLogic';
      end;
    2:
      begin
        lItem.Status.Ahead := 2;
        lItem.Status.SubmoduleNeedsMainFastForward := True;
        lExpectedBadges := '[Branch: main][Ahead: 2]';
        lExpectedName := 'RepoPulse. Ahead: 2. Branch: main. In MaxLogic';
      end;
    3:
      begin
        lItem.Status.Ahead := 2;
        lItem.Status.Behind := 1;
        lItem.Status.SubmoduleNeedsMainFastForward := True;
        lExpectedBadges := '[Branch: main][Diverged: 2 ahead, 1 behind]';
        lExpectedName := 'RepoPulse. Diverged: 2 ahead, 1 behind. Branch: main. In MaxLogic';
      end;
    4:
      begin
        lItem.Status.Branch := 'feature';
        lItem.Status.UpstreamIsFallback := True;
        lExpectedBadges := '[Branch: feature][No upstream]';
        lExpectedName := 'RepoPulse. No upstream. Branch: feature. In MaxLogic';
      end;
    6:
      begin
        lItem.Status.Branch := 'feature';
        lItem.Status.FetchFailed := True;
        lItem.Status.UpstreamIsFallback := True;
        lExpectedBadges := '[Branch: feature][Fetch failed][No upstream]';
        lExpectedName := 'RepoPulse. Fetch failed. No upstream. Branch: feature. In MaxLogic';
      end;
    7, 8, 9:
      begin
        lItem.Status.Branch := 'feature';
        lItem.Status.UpstreamIsFallback := True;
        lItem.Status.SubmoduleNeedsMainFastForward := True;
        if aMode in [7, 9] then
          lItem.Status.Ahead := 1;
        if aMode in [8, 9] then
          lItem.Status.Behind := 1;
        case aMode of
          7:
            lBadges := 'Ahead of origin/main: 1';
          8:
            lBadges := 'Behind origin/main: 1';
        else
          lBadges := 'Diverged from origin/main: 1 ahead, 1 behind';
        end;
        lExpectedBadges := '[Branch: feature][No upstream][' + lBadges + ']';
        lExpectedName := 'RepoPulse. No upstream. ' + lBadges + '. Branch: feature. In MaxLogic';
      end;
    10:
      begin
        lItem.Status.CommittedAnalyzing := True;
        lItem.Status.IsDirty := True;
        lItem.Status.Ahead := 3;
        lExpectedBadges := '[Branch: main][Committed, analyzing...]';
        lExpectedName := 'RepoPulse. Committed, analyzing. Branch: main. In MaxLogic';
      end;
  else
    begin
      lItem.Status.RepoRoot := 'C:\3rdParty\AI-Related\awesome-agent-skills';
      lItem.Status.Behind := 1;
      lItem.Status.LastAnalyzedUtc := DateToISO8601(TTimeZone.Local.ToUniversalTime(
        Now - EncodeTime(0, 3, 15, 0)), True);
      lExpectedBadges := '[Branch: main][Behind: 1]';
      lExpectedName := 'awesome-agent-skills. Behind: 1. Branch: main. In 3rdParty/AI-Related. Last analyzed 3 minutes ago';
    end;
  end;
  lBadges := '';
  for lBadge in BuildRepoBadges(lItem) do
    lBadges := lBadges + '[' + lBadge.Caption + ']';
  Assert.AreEqual(lExpectedBadges, lBadges);
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.AddStatusForTest(lItem.Status);
  Assert.AreEqual(Integer(S_OK), Integer(AccessibleObjectFromWindow(lForm.RepoTree.Handle,
    DWORD(OBJID_CLIENT), IID_IAccessible, lAccessible)));
  Assert.AreEqual(Integer(S_OK), Integer(lAccessible.Get_accName(1, lName)));
  Assert.IsTrue(string(lName).StartsWith(lExpectedName), string(lName));
end;

procedure TUiFormTests.RepositoryPopup_UsesUniqueExplicitAccelerators;
const
  cCaptions: array[0..13] of string = (
    '&Commit...', '&Fetch', '&Pull', 'P&ush', '&Realign branch to remote main...',
    'Show last Pull &error...', 'Show last Pus&h error...', 'Show last A&nalysis error...', '-',
    '&TortoiseGit Commit...', 'TortoiseGit &Sync...', 'TortoiseGit &Log...', '&Analyze this repo', '-');
var
  g: TGarbos;
  lForm: TTestMainForm;
  lItem: TMenuItem;
  lCaption, lSeen, lKey: string;
  i: Integer;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  Assert.AreEqual(15, lForm.pmRepoActions.Items.Count);
  Assert.IsTrue(lForm.pmRepoActions.AutoHotkeys = maManual);
  lSeen := '';
  for i := 0 to lForm.pmRepoActions.Items.Count - 1 do
  begin
    lItem := lForm.pmRepoActions.Items[i];
    lItem.Visible := True;
    if i <= High(cCaptions) then
      lCaption := cCaptions[i]
    else
      lCaption := '&Open folder...';
    Assert.AreEqual(lCaption, lItem.Caption);
    if lCaption = '-' then
      Continue;
    lKey := GetHotkey(lItem.Caption).ToUpperInvariant;
    Assert.IsFalse(lKey.IsEmpty, lItem.Caption);
    Assert.IsFalse(lSeen.Contains(lKey), lItem.Caption);
    lSeen := lSeen + lKey;
  end;
end;

procedure TUiFormTests.RepositoryAccessibilityText_DirectlyIncludedFolder;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lSettings: TAppSettings;
  lRules: TArray<TFolderSelectionRule>;
  lStatus: TRepoStatus;
  lText: string;
begin
  GC(lSettings, TAppSettings.Create, g);
  SetLength(lRules, 1);
  lRules[0].Path := 'C:\Included';
  lRules[0].Included := True;
  lSettings.FolderSelectionRules := lRules;
  lSettings.Save;
  GC(lForm, TTestMainForm.Create(nil), g);
  lStatus := Default(TRepoStatus);
  lStatus.RepoRoot := 'C:\Included\Name';
  lStatus.Branch := 'main';
  lStatus.HasOrigin := True;
  lStatus.Upstream := 'origin/main';
  lStatus.LastAnalyzedUtc := DateToISO8601(TTimeZone.Local.ToUniversalTime(Now), True);
  lForm.AddStatusForTest(lStatus);
  lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];
  Assert.IsTrue(lText.StartsWith('Name. Clean. Branch: main. Last analyzed '), lText);
  Assert.IsFalse(lText.Contains('. In '), lText);
end;

procedure TUiFormTests.CommittedAnalyzing_FailureAndActions;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lItem: TRepoListItem;
  lEvent: TUiEvent;
  lText: string;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.FinishStartupForTest;
  lStatus := Default(TRepoStatus);
  lStatus.RepoRoot := 'C:\Repositories\Committed';
  lStatus.Branch := 'main';
  lStatus.Upstream := 'origin/main';
  lStatus.HasOrigin := True;
  lItem := Default(TRepoListItem);
  lItem.State := TRepoListItemState.rlisReady;

  // Each negative check uses a row that would allow the action without the marker.
  lStatus.Behind := 1;
  lItem.Status := lStatus;
  Assert.IsTrue(TRepoListModel.AllowsAction(lItem, TRepoListAction.rlaPull), 'Behind and clean allows Pull');
  lForm.AddStatusForTest(lStatus);
  lForm.RepoActionsPopup(nil);
  Assert.IsTrue(lForm.miRepoPull.Enabled, 'Pull is offered without the marker');
  lStatus.CommittedAnalyzing := True;
  lItem.Status := lStatus;
  Assert.IsFalse(TRepoListModel.AllowsAction(lItem, TRepoListAction.rlaPull));
  lForm.AddStatusForTest(lStatus);
  lForm.RepoActionsPopup(nil);
  Assert.IsFalse(lForm.miRepoPull.Enabled, 'The marker alone withholds Pull');

  lStatus.CommittedAnalyzing := False;
  lStatus.Behind := 0;
  lStatus.Ahead := 1;
  lItem.Status := lStatus;
  Assert.IsTrue(TRepoListModel.AllowsAction(lItem, TRepoListAction.rlaPush), 'Ahead allows Push');
  lForm.AddStatusForTest(lStatus);
  lForm.RepoActionsPopup(nil);
  Assert.IsTrue(lForm.miRepoPush.Enabled, 'Push is offered without the marker');
  lStatus.CommittedAnalyzing := True;
  lItem.Status := lStatus;
  Assert.IsFalse(TRepoListModel.AllowsAction(lItem, TRepoListAction.rlaPush));
  lForm.AddStatusForTest(lStatus);
  lForm.RepoActionsPopup(nil);
  Assert.IsFalse(lForm.miRepoPush.Enabled, 'The marker alone withholds Push');

  lStatus.Ahead := 0;
  lStatus.IsDirty := True;
  lStatus.SubmoduleNeedsMainFastForward := True;
  lStatus.SubmoduleMainRemoteRef := 'origin/main';
  lStatus.CommittedAnalyzing := False;
  lForm.AddStatusForTest(lStatus);
  lForm.RepoActionsPopup(nil);
  Assert.IsTrue(lForm.miRepoCommit.Visible, 'Commit is offered for local changes without the marker');
  lStatus.CommittedAnalyzing := True;
  lForm.AddStatusForTest(lStatus);
  lForm.RepoActionsPopup(nil);
  Assert.IsFalse(lForm.miRepoCommit.Visible);
  Assert.IsFalse(lForm.miRepoFixSubmoduleMain.Visible);
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekActionResult;
  lEvent.ActionTag := Ord(TRepoAction.raRescan);
  lEvent.RepoRoot := lStatus.RepoRoot;
  lEvent.ActionError := 'fixture analysis failure';
  lForm.HandleEventForTest(lEvent);
  lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];
  Assert.Contains(lText, 'Analysis failed');
  Assert.IsFalse(lText.Contains('Committed, analyzing'), lText);
end;

procedure TUiFormTests.StatusFilter_SurvivesRestart;
var
  lForm: TTestMainForm;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfDirty);
    lForm.cboStatusFilterChange(nil);
  finally
    lForm.Free;
  end;
  lForm := TTestMainForm.Create(nil);
  try
    Assert.AreEqual(Integer(Ord(TRepoFilter.rfDirty)), lForm.cboStatusFilter.ItemIndex);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.StatusFilter_ReadsOldOrdinalAndDefaultsToAll;
var
  g: TGarbos;
  lSettings: TAppSettings;
  lForm: TTestMainForm;
begin
  GC(lSettings, TAppSettings.Create, g);
  TFile.WriteAllText(TAppSettings.GetSettingsFilePath, '[Scan]' + sLineBreak + 'StatusFilterIndex=8');
  lSettings.Load;
  Assert.AreEqual(Ord(TRepoFilter.rfDirty), lSettings.StatusFilterIndex);
  GC(lForm, TTestMainForm.Create(nil), g);
  Assert.AreEqual(Ord(TRepoFilter.rfDirty), lForm.cboStatusFilter.ItemIndex);
  g.Clear;
  TFile.WriteAllText(TAppSettings.GetSettingsFilePath, '[Scan]' + sLineBreak);
  GC(lForm, TTestMainForm.Create(nil), g);
  Assert.AreEqual(Ord(TRepoFilter.rfAll), lForm.cboStatusFilter.ItemIndex);
end;

procedure TUiFormTests.StatusFilter_ExplainsWaitingRows;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.FinishStartupForTest;
  for var i := 1 to 10 do
    lForm.AddRepoForTest('C:\RepoPulseFixture\Waiting' + IntToStr(i));
  lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfAttention);
  lForm.cboStatusFilterChange(nil);
  Assert.AreEqual('Needs attention (0)', lForm.cboStatusFilter.Items[0]);
  Assert.AreEqual('No issues (0)', lForm.cboStatusFilter.Items[10]);
  Assert.AreEqual('All (10)', lForm.cboStatusFilter.Items[11]);
  Assert.AreEqual('Not analyzed (10)', lForm.cboStatusFilter.Items[12]);
  Assert.AreEqual(Cardinal(0), lForm.RepoTree.RootNodeCount);
  Assert.Contains(lForm.stsMain.SimpleText, '10 not analyzed');
  Assert.Contains(lForm.stsMain.SimpleText, 'Select Not analyzed or All, then Analyze Repos (F5).');
  for var i := 1 to 3 do
  begin
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := 'C:\RepoPulseFixture\Waiting' + IntToStr(i);
    lStatus.IsDirty := i = 1;
    lStatus.HasProblem := lStatus.IsDirty;
    lForm.AddStatusForTest(lStatus);
  end;
  TThread.Sleep(110);
  lForm.tmrUiTimer(nil);
  Assert.AreEqual('Needs attention (1)', lForm.cboStatusFilter.Items[0]);
  Assert.AreEqual('No issues (2)', lForm.cboStatusFilter.Items[10]);
  Assert.AreEqual('All (10)', lForm.cboStatusFilter.Items[11]);
  Assert.AreEqual('Not analyzed (7)', lForm.cboStatusFilter.Items[12]);
end;

procedure TUiFormTests.StatusFilter_InvalidSavedIndexUsesAttention(const aIndex: Integer);
var
  lForm: TTestMainForm;
  lSettings: TAppSettings;
begin
  lSettings := TAppSettings.Create;
  try
    lSettings.StatusFilterIndex := aIndex;
    lSettings.Save;
  finally
    lSettings.Free;
  end;
  lForm := TTestMainForm.Create(nil);
  try
    Assert.AreEqual(0, lForm.cboStatusFilter.ItemIndex);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.Exclusions_ButtonReflectsSavedPatternsAndApply;
var
  g: TGarbos;
  lSettings: TAppSettings;
  lForm: TTestMainForm;
begin
  GC(lSettings, TAppSettings.Create, g);
  lSettings.Load;
  lSettings.RepositoryExclusions := ['*-workspace', '*-archive'];
  lSettings.Save;
  GC(lForm, TTestMainForm.Create(nil), g);
  Assert.AreEqual('&Exclusions (2)...', lForm.btnExclusions.Caption);
  lForm.ApplyExclusionsForTest([]);
  Assert.AreEqual('&Exclusions...', lForm.btnExclusions.Caption);
  lForm.ApplyExclusionsForTest(['one', 'two']);
  Assert.AreEqual('&Exclusions (2)...', lForm.btnExclusions.Caption);
end;

procedure TUiFormTests.Filters_ExplainEmptyResultsAndCanBeCleared;
var
  lButton: TButton;
  lForm: TTestMainForm;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lForm.AddRepoForTest('C:\RepoPulseFixture\Alpha');
    lForm.ApplyExclusionsForTest(['Alpha']);
    Assert.AreEqual('&Exclusions (1)...', lForm.btnExclusions.Caption);
    lForm.cboTargetName.Text := 'missing';
    lForm.cboTargetName.OnChange(lForm.cboTargetName);
    lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfDirty);
    lForm.cboStatusFilterChange(nil);
    Assert.IsTrue(Pos('No repositories match', lForm.stsMain.SimpleText) > 0);
    lButton := lForm.FindComponent('btnClearFilters') as TButton;
    Assert.IsNotNull(lButton, 'The empty state must offer a clear-filters action');
    lButton.Click;
    Assert.AreEqual(Cardinal(0), lForm.RepoTree.RootNodeCount);
    Assert.Contains(lForm.stsMain.SimpleText, 'Exclusions');
    Assert.AreEqual('&Exclusions (1)...', lForm.btnExclusions.Caption);
    Assert.AreEqual('', string(lForm.cboTargetName.Text));
    Assert.AreEqual(Integer(Ord(TRepoFilter.rfAll)), lForm.cboStatusFilter.ItemIndex);
    lForm.AddRepoForTest('C:\RepoPulseFixture\Beta');
    lForm.cboTargetName.Text := 'Beta';
    lForm.cboTargetName.OnChange(lForm.cboTargetName);
    lForm.RepoTree.FocusedNode := lForm.RepoTree.GetFirst;
    Assert.AreEqual('C:\RepoPulseFixture\Beta', lForm.SelectedRootForTest);
    lButton.Click;
    Assert.AreEqual('C:\RepoPulseFixture\Beta', lForm.SelectedRootForTest,
      'Clearing filters must preserve selection by root, not old row index');
  finally
    lForm.Free;
  end;
end;

procedure TTestMainForm.ApplyExclusionsForTest(const aPatterns: TArray<string>);
begin
  ApplyRepositoryExclusions(aPatterns);
end;

procedure TUiFormTests.Exclusions_ApplyToKnownRowsAndPersist;
var
  lForm: TTestMainForm;
  lSettings: TAppSettings;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lForm.cboTargetName.Text := '';
    lForm.cboTargetName.OnChange(lForm.cboTargetName);
    lForm.AddRepoForTest('C:\RepoPulseFixture\Alpha-workspace');
    lForm.AddRepoForTest('C:\RepoPulseFixture\Beta');
    Assert.IsNotNull(lForm.btnExclusions);
    Assert.IsTrue(Assigned(lForm.btnExclusions.OnClick));
    lForm.ApplyExclusionsForTest(['*-workspace']);
    Assert.AreEqual(Cardinal(1), lForm.RepoTree.RootNodeCount);
  finally
    lForm.Free;
  end;
  lSettings := TAppSettings.Create;
  try
    lSettings.Load;
    Assert.AreEqual(1, Length(lSettings.RepositoryExclusions));
    Assert.AreEqual('*-workspace', lSettings.RepositoryExclusions[0]);
  finally
    lSettings.Free;
  end;
  lForm := TTestMainForm.Create(nil);
  try
    lForm.AddRepoForTest('C:\RepoPulseFixture\Alpha-workspace');
    lForm.AddRepoForTest('C:\RepoPulseFixture\Beta');
    lForm.ApplyExclusionsForTest([]);
    Assert.AreEqual(Cardinal(2), lForm.RepoTree.RootNodeCount,
      'Removing exclusions restores known identities without discovery');
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.PreserveSettings;
var
  lSettings: TAppSettings;
  lRules: TArray<TFolderSelectionRule>;
  i: Integer;
begin
  fSettingsExisted := TFile.Exists(TAppSettings.GetSettingsFilePath);
  if fSettingsExisted then
    fSettingsBytes := TFile.ReadAllBytes(TAppSettings.GetSettingsFilePath);
  // Existing form cases exercise status/search behavior with local fixture roots.
  // Select drives explicitly so the new folder predicate does not hide their inputs.
  SetLength(lRules, 26);
  for i := 0 to High(lRules) do
  begin
    lRules[i].Path := Char(Ord('A') + i) + ':\';
    lRules[i].Included := True;
  end;
  lSettings := TAppSettings.Create;
  try
    lSettings.FolderSelectionRules := lRules;
    lSettings.Save;
  finally
    lSettings.Free;
  end;
end;

procedure TUiFormTests.RestoreSettings;
begin
  if fSettingsExisted then
    TFile.WriteAllBytes(TAppSettings.GetSettingsFilePath, fSettingsBytes)
  else if TFile.Exists(TAppSettings.GetSettingsFilePath) then
    TFile.Delete(TAppSettings.GetSettingsFilePath);
end;

procedure TUiFormTests.SearchFilter_SurvivesRestartWithoutStartingWork;
var
  lForm: TTestMainForm;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lForm.cboTargetName.Text := 'Alpha|Beta !workspace';
    lForm.cboTargetName.OnChange(lForm.cboTargetName);
  finally
    lForm.Free;
  end;
  lForm := TTestMainForm.Create(nil);
  try
    Assert.AreEqual('Alpha|Beta !workspace', string(lForm.cboTargetName.Text));
    Assert.AreEqual(Cardinal(0), lForm.RepoTree.RootNodeCount);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.SearchFilter_ProjectsKnownRowsImmediately;
var
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := 'C:\RepoPulseFixture\Alpha';
    lStatus.IsDirty := True;
    lStatus.HasProblem := True;
    lForm.AddStatusForTest(lStatus);
    lStatus.RepoRoot := 'C:\RepoPulseFixture\Beta';
    lForm.AddStatusForTest(lStatus);
    Assert.IsTrue(Assigned(lForm.cboTargetName.OnChange));
    lForm.cboTargetName.Text := 'Alpha';
    lForm.cboTargetName.OnChange(lForm.cboTargetName);
    Assert.AreEqual(Cardinal(1), lForm.RepoTree.RootNodeCount,
      'Typing must immediately filter known rows without a scan');
    lForm.cboTargetName.Text := 'no matches';
    lForm.cboTargetName.OnChange(lForm.cboTargetName);
    Assert.AreEqual(Cardinal(0), lForm.RepoTree.RootNodeCount);
    Assert.IsFalse(lForm.btnPushVisible.Enabled, 'Bulk action must use the same projection');
    lForm.cboTargetName.Text := '';
    lForm.cboTargetName.OnChange(lForm.cboTargetName);
    Assert.AreEqual(Cardinal(2), lForm.RepoTree.RootNodeCount,
      'Clearing search restores retained rows without discovery');
  finally
    lForm.Free;
  end;
end;

function TTestMainForm.HasMutationGlyphForTest(const aStatus: TRepoStatus): Boolean;
var
  lPull, lPush: Boolean;
begin
  GlyphsForTest(aStatus, lPull, lPush);
  Result := lPull or lPush;
end;

procedure TTestMainForm.GlyphsForTest(const aStatus: TRepoStatus; out aPull, aPush: Boolean);
var
  lItem: TRepoListItem;
  lPull, lPush, lMore: TRect;
begin
  lItem := Default(TRepoListItem);
  lItem.State := TRepoListItemState.rlisReady;
  lItem.Status := aStatus;
  GetRepoActionRects(lItem, Rect(0, 0, 800, 72), lPull, lPush, lMore);
  aPull := not IsRectEmpty(lPull);
  aPush := not IsRectEmpty(lPush);
end;

function TTestMainForm.RealignConfirmationForTest(const aStatus: TRepoStatus): string;
begin
  ConfirmRealignForTest(aStatus, Result);
end;

function TTestMainForm.ConfirmRealignForTest(const aStatus: TRepoStatus; out aText: string): TRealignState;
var
  lError: string;
begin
  Assert.IsTrue(TryBuildRealignConfirmation(aStatus, aText, Result, lError), lError);
end;

procedure TTestMainForm.FinishStartupForTest;
var
  lWatch: TStopwatch;
begin
  lWatch := TStopwatch.StartNew;
  repeat
    tmrUiTimer(nil);
    if btnScan.Enabled then
      Break;
    TThread.Sleep(10);
  until lWatch.ElapsedMilliseconds >= 8000;
  Assert.IsTrue(btnScan.Enabled, 'Repository actions need completed startup');
end;

procedure TUiFormTests.InlineActions_RequireFreshStatus(const aMode: Integer);
var
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lStatus := Default(TRepoStatus);
    lStatus.Branch := 'main';
    lStatus.IsDirty := True;
    lStatus.IsOutOfDate := True;
    lStatus.Behind := 1;
    lStatus.IsCached := aMode = 1;
    lStatus.ScanFailed := aMode = 2;
    Assert.AreEqual(aMode = 0, lForm.HasMutationGlyphForTest(lStatus),
      'Inline mutation buttons must use only successful current-session status');
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.Shutdown_FlushesPendingObservation;
var
  lForm: TTestMainForm;
  lCache: TRepoCache;
  lStatus: TRepoStatus;
  lRoot, lPath, lRepo, lError: string;
  lWatch: TStopwatch;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseShutdown-' + TPath.GetRandomFileName);
  ForceDirectories(lRoot);
  lPath := TPath.Combine(lRoot, 'cache.json');
  lRepo := TPath.Combine(lRoot, 'known');
  TTestMainForm.CachePathForTest := lPath;
  try
    lForm := TTestMainForm.Create(nil);
    try
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds > 2000;
      Assert.IsTrue(lForm.btnScan.Enabled);
      lStatus := Default(TRepoStatus);
      lStatus.RepoRoot := lRepo;
      lStatus.Branch := 'pending-at-shutdown';
      lForm.SharedCacheForTest.SetInventory('known', [lRepo]);
      lForm.SharedCacheForTest.StoreStatus(lStatus, '2026-09-19T12:34:56Z');
    finally
      lForm.Free;
    end;
    lCache := TRepoCache.Create;
    try
      Assert.IsTrue(lCache.LoadFromFile(lPath, lError), lError);
      Assert.IsTrue(lCache.TryGetStatus(lRepo, lStatus), 'Shutdown must flush the pending snapshot');
      Assert.AreEqual('pending-at-shutdown', lStatus.Branch);
      Assert.AreEqual('2026-09-19T12:34:56Z', lStatus.LastAnalyzedUtc);
    finally
      lCache.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

function TTestMainForm.SharedCacheForTest: TRepoCache;
begin
  Result := RepositoryCache;
end;

procedure TTestMainForm.PerformActionForTest(const aRequest: TRepoActionRequest);
begin
  PerformRepoAction(aRequest);
end;

function TUiFormTests.RunFixtureGit(const aGit: TGitClient; const aRepo: string;
  const aArgs: TArray<string>): string;
var
  lResult: TGitResult;
  lError: string;
begin
  Assert.IsTrue(aGit.TryRunGit(aRepo, aArgs, lResult, lError), lError);
  Assert.AreEqual(0, Integer(lResult.ExitCode), lResult.OutputText);
  Result := Trim(lResult.OutputText);
end;

procedure TUiFormTests.Startup_DisablesActionsBeforeCompletion;
var
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := 'Z:\Unavailable\StreamingRow';
    lStatus.IsCached := True;
    lStatus.HasProblem := True;
    lForm.AddStatusForTest(lStatus);
    lForm.RepoActionsPopup(nil);
    Assert.IsFalse(lForm.btnScan.Enabled);
    Assert.IsFalse(lForm.miRepoFetch.Enabled, 'Fetch must wait for startup completion');
    Assert.IsFalse(lForm.miRepoRescan.Enabled, 'Analysis must wait for startup completion');
    Assert.IsFalse(lForm.FolderPane.DiscoveryEnabled,
      'Folder discovery must wait for startup completion');
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.ActionWorker_UsesSharedObservation(const aMode: Integer);
var
  lForm: TTestMainForm;
  lGit: TGitClient;
  lCache: TRepoCache;
  lStatus: TRepoStatus;
  lRequest: TRepoActionRequest;
  lRoot, lRepo, lPath, lError, lHead: string;
  lWatch: TStopwatch;
  lLock: TFileStream;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseDispatch-' + TPath.GetRandomFileName);
  lRepo := TPath.Combine(lRoot, 'repo');
  lPath := TPath.Combine(lRoot, 'cache.json');
  ForceDirectories(lRepo);
  lGit := TGitClient.Create;
  try
    RunFixtureGit(lGit, lRepo, ['init', '--initial-branch=main']);
    RunFixtureGit(lGit, lRepo, ['config', 'user.name', 'RepoPulse Test']);
    RunFixtureGit(lGit, lRepo, ['config', 'user.email', 'repopulse@example.invalid']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'fixture']);
    lHead := RunFixtureGit(lGit, lRepo, ['rev-parse', 'HEAD']);
    TFile.WriteAllText(TPath.Combine(lRepo, 'new.txt'), 'pending work', TEncoding.UTF8);
    lCache := TRepoCache.Create;
    try
      lCache.SetInventory('fixture', [lRepo]);
      lStatus := Default(TRepoStatus);
      lStatus.RepoRoot := lRepo;
      lStatus.Branch := 'main';
      lStatus.IsDirty := True;
      lStatus.HasProblem := True;
      lCache.StoreStatus(lStatus, '2026-09-18T12:34:56Z');
      Assert.IsTrue(lCache.SaveToFile(lPath, 3600, lError), lError);
    finally
      lCache.Free;
    end;
    TTestMainForm.CachePathForTest := lPath;
    lForm := TTestMainForm.Create(nil);
    try
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds > 2000;
      Assert.IsTrue(lForm.btnScan.Enabled, 'Fixture startup must finish');
      if aMode = 1 then
      begin
        lForm.SharedCacheForTest.StoreStatus(lStatus, '2026-09-19T12:34:56Z');
        lStatus.ScanFailed := True;
        lStatus.ScanError := 'latest attempt failed after request capture';
        lForm.SharedCacheForTest.StoreStatus(lStatus, '');
      end;
      if aMode = 3 then
        lForm.SharedCacheForTest.StoreStatus(lStatus, '2026-09-19T12:34:56Z');
      lRequest := Default(TRepoActionRequest);
      lRequest.RepoRoot := lRepo;
      lRequest.MatchedFolders := [lRepo];
      lRequest.Action := TRepoAction.raCommit;
      lRequest.ActionName := 'Commit';
      lRequest.MessageText := 'must not commit stale status';
      if aMode = 2 then
      begin
        lStatus.RepoRoot := TPath.Combine(lRoot, 'pending');
        lStatus.Branch := 'pending-observation';
        lForm.SharedCacheForTest.StoreStatus(lStatus, '2026-09-19T12:34:56Z');
        lRequest.Action := TRepoAction.raRescan;
        lRequest.ActionName := 'Analyze';
      end;
      lLock := nil;
      try
        if aMode = 4 then
        begin
          lRequest.Action := TRepoAction.raRescan;
          lRequest.ActionName := 'Analyze';
          lLock := TFileStream.Create(lPath, fmOpenRead or fmShareDenyWrite);
        end;
        lForm.PerformActionForTest(lRequest);
        lForm.tmrUiTimer(nil);
        if aMode = 4 then
          Assert.IsTrue(Pos('Cache save failed', lForm.memLog.Text) > 0,
            'Successful analysis must report a failed cache write');
      finally
        lLock.Free;
      end;
      if aMode < 2 then
        Assert.AreEqual(lHead, RunFixtureGit(lGit, lRepo, ['rev-parse', 'HEAD']),
          'Final worker dispatch must reject stale mutation before Git changes HEAD')
      else if aMode = 3 then
        Assert.AreNotEqual(lHead, RunFixtureGit(lGit, lRepo, ['rev-parse', 'HEAD']),
          'A fresh observation must permit the requested commit')
      else if aMode = 2 then
      begin
        Assert.IsTrue(lForm.SharedCacheForTest.TryGetStatus(lRepo, lStatus));
        Assert.IsFalse(lStatus.IsCached, 'Action analysis must update the shared cache');
        lCache := TRepoCache.Create;
        try
          Assert.IsTrue(lCache.LoadFromFile(lPath, lError), lError);
          Assert.IsTrue(lCache.TryGetStatus(TPath.Combine(lRoot, 'pending'), lStatus),
            'Action refresh must retain unsaved observations from the shared cache');
          Assert.AreEqual('pending-observation', lStatus.Branch);
        finally
          lCache.Free;
        end;
      end;
    finally
      lForm.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := '';
    lGit.Free;
    TDirectory.Delete(lRoot, True);
  end;
end;

function TTestMainForm.RepositoryCachePath: string;
begin
  if CachePathForTest <> '' then
    Result := CachePathForTest
  else
    Result := inherited RepositoryCachePath;
end;

procedure TUiFormTests.Startup_RestoresUnavailableCachedAndUnanalyzedRepositories;
var
  lForm: TTestMainForm;
  lCache: TRepoCache;
  lStatus: TRepoStatus;
  lRoot, lPath, lCachedRoot, lKnownRoot, lError, lText: string;
  lWatch: TStopwatch;
  lCreateMilliseconds: Int64;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseStartup-' + TPath.GetRandomFileName);
  lPath := TPath.Combine(lRoot, 'cache.json');
  lCachedRoot := TPath.Combine(lRoot, 'AbsentCached');
  lKnownRoot := TPath.Combine(lRoot, 'AbsentKnown');
  ForceDirectories(lRoot);
  lCache := TRepoCache.Create;
  try
    lCache.SetInventory('old-filter-must-not-limit-startup', [lCachedRoot, lKnownRoot]);
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := lCachedRoot;
    lStatus.Branch := 'saved-main';
    lStatus.IsDirty := True;
    lStatus.HasProblem := True;
    lCache.StoreStatus(lStatus, '2026-09-18T12:34:56Z');
    Assert.IsTrue(lCache.SaveToFile(lPath, 3600, lError), lError);
  finally
    lCache.Free;
  end;
  TTestMainForm.CachePathForTest := lPath;
  try
    lWatch := TStopwatch.StartNew;
    lForm := TTestMainForm.Create(nil);
    lCreateMilliseconds := lWatch.ElapsedMilliseconds;
    try
      lForm.FinishStartupForTest;
      Assert.AreEqual(2, Integer(lForm.RepoTree.RootNodeCount), Format(
        'Startup must restore inventory without a scan. Create=%dms total=%dms ready=%s rules=%d included=%s log=%s',
        [lCreateMilliseconds, lWatch.ElapsedMilliseconds, BoolToStr(lForm.btnScan.Enabled, True),
        Length(lForm.FolderPane.Rules), BoolToStr(EvaluateFolderSelection(lCachedRoot, lForm.FolderPane.Rules), True),
        lForm.memLog.Text]));
      lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];
      Assert.Contains(lText, 'saved-main');
      Assert.Contains(lText, 'Last analyzed');
      Assert.Contains(lText, 'ago');
      Assert.IsFalse(lText.Contains('T12:34:56Z'));
      Assert.IsFalse(lText.Contains('[cached]'));
      lText := lForm.RepoTree.Text[lForm.RepoTree.GetNext(lForm.RepoTree.GetFirst), 0];
      Assert.Contains(lText, 'Not analyzed');
      Assert.IsFalse(lForm.btnPushVisible.Enabled);
      Assert.IsFalse(DirectoryExists(lCachedRoot));
      Assert.IsFalse(DirectoryExists(lKnownRoot));
    finally
      lForm.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.Startup_ReportsAndPreservesCorruptCache;
var
  lForm: TTestMainForm;
  lRoot, lPath, lOriginal: string;
  lWatch: TStopwatch;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseBadStartup-' + TPath.GetRandomFileName);
  ForceDirectories(lRoot);
  lPath := TPath.Combine(lRoot, 'cache.json');
  lOriginal := '{broken valuable cache';
  TFile.WriteAllText(lPath, lOriginal, TEncoding.UTF8);
  TTestMainForm.CachePathForTest := lPath;
  try
    lForm := TTestMainForm.Create(nil);
    try
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if Pos('Cache load failed', lForm.memLog.Text) > 0 then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds > 2000;
      Assert.Contains(lForm.memLog.Text, 'Cache load failed');
      Assert.AreEqual(0, Integer(lForm.RepoTree.RootNodeCount));
    finally
      lForm.Free;
    end;
    Assert.AreEqual(lOriginal, TFile.ReadAllText(lPath, TEncoding.UTF8));
  finally
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.StaleStatus_DisablesMutatingUiActions(const aCached, aFailed: Boolean);
var
  g: TGarbos;
  lCache: TRepoCache;
  lForm: TTestMainForm;
  lStatus, lAhead: TRepoStatus;
  lRoot, lPath, lError, lPreviousCachePath: string;
  lRoots: TArray<string>;
  lWatch: TStopwatch;
  i: Integer;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseStaleStartup-' + TPath.GetRandomFileName);
  lPath := TPath.Combine(lRoot, 'cache.json');
  lPreviousCachePath := TTestMainForm.CachePathForTest;
  ForceDirectories(lRoot);
  try
    // More than one 64-event UI batch keeps startup completion behind real inventory events.
    SetLength(lRoots, 100);
    for i := 0 to High(lRoots) do
      lRoots[i] := TPath.Combine(lRoot, 'Unanalyzed' + IntToStr(i));
    GC(lCache, TRepoCache.Create, g);
    lCache.SetInventory('stale-status-startup-fixture', lRoots);
    Assert.IsTrue(lCache.SaveToFile(lPath, 3600, lError), lError);
    TTestMainForm.CachePathForTest := lPath;
    lForm := TTestMainForm.Create(nil);
    try
      lStatus := Default(TRepoStatus);
      lStatus.RepoRoot := 'Z:\Unavailable\SavedRepo';
      lStatus.Branch := 'main';
      lStatus.IsDirty := True;
      lStatus.IsOutOfDate := True;
      lStatus.Behind := 1;
      lStatus.Upstream := 'origin/main';
      lStatus.HasProblem := True;
      lStatus.SubmoduleNeedsMainFastForward := True;
      lStatus.IsCached := aCached;
      lStatus.ScanFailed := aFailed;
      lForm.AddStatusForTest(lStatus);
      // Pull and Push exclude each other for one repository (RP-061), so a second one is ahead.
      lAhead := lStatus;
      lAhead.RepoRoot := 'Z:\Unavailable\SavedAheadRepo';
      lAhead.IsOutOfDate := False;
      lAhead.Behind := 0;
      lAhead.Ahead := 1;
      lAhead.HasUnpushed := True;
      lForm.AddStatusForTest(lAhead);
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds >= 2000;
      Assert.IsTrue(lForm.btnScan.Enabled, Format(
        'Valid inventory must finish loading before action checks. Elapsed=%dms rows=%d selected=%s log=%s',
        [lWatch.ElapsedMilliseconds, lForm.RepoTree.RootNodeCount,
        lForm.SelectedRootForTest, lForm.memLog.Text]));
      // The popup describes the focused row. Row order depends on where TEMP is, so pick the saved row.
      lForm.FocusRootForTest(lStatus.RepoRoot);
      lForm.RepoActionsPopup(nil);
      Assert.IsFalse(lForm.btnPullVisible.Enabled, 'Cached or failed status cannot enable bulk Pull');
      Assert.IsFalse(lForm.btnPushVisible.Enabled, 'Cached or failed status cannot enable bulk Push');
      Assert.IsFalse(lForm.miRepoCommit.Enabled, 'Commit needs current-session validation');
      Assert.IsFalse(lForm.miRepoFixSubmoduleMain.Enabled, 'Corrective action needs current-session validation');
      Assert.IsTrue(lForm.miRepoRescan.Enabled, Format(
        'Analysis must remain available. Ready=%s rows=%d selected=%s rules=%d log=%s',
        [BoolToStr(lForm.btnScan.Enabled, True), lForm.RepoTree.RootNodeCount,
        lForm.SelectedRootForTest, Length(lForm.FolderPane.Rules), lForm.memLog.Text]));
      lAhead.IsCached := False;
      lAhead.ScanFailed := False;
      lForm.AddStatusForTest(lAhead);
      lStatus.IsCached := False;
      lStatus.ScanFailed := False;
      lForm.AddStatusForTest(lStatus);
      TThread.Sleep(110);
      lForm.tmrUiTimer(nil);
      lForm.RepoActionsPopup(nil);
      Assert.AreEqual(lStatus.RepoRoot, lForm.SelectedRootForTest, 'Refresh must keep the focused row');
      Assert.IsTrue(lForm.btnPullVisible.Enabled, 'Fresh status must enable bulk Pull');
      Assert.IsTrue(lForm.btnPushVisible.Enabled, 'Fresh status must enable bulk Push');
      Assert.IsTrue(lForm.miRepoPull.Enabled, 'Fresh behind status must enable popup Pull');
      Assert.IsTrue(lForm.miRepoCommit.Enabled, 'Fresh status must enable Commit');
      Assert.IsTrue(lForm.miRepoFixSubmoduleMain.Enabled, 'Fresh status must enable the corrective action');
    finally
      lForm.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := lPreviousCachePath;
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TTestMainForm.HandleEventForTest(const aEvent: TUiEvent);
begin
  HandleUiEvent(aEvent);
end;

function TUiFormTests.ReadClipboardText: string;
var
  lStopwatch: TStopwatch;
begin
  lStopwatch := TStopwatch.StartNew;
  repeat
    try
      Exit(Clipboard.AsText);
    except
      on E: EClipboardException do
      begin
        if lStopwatch.ElapsedMilliseconds >= 2000 then
          raise;
      end;
    end;
    TThread.Sleep(10);
  until False;
end;

procedure TTestMainForm.AddRepoForTest(const aRepoRoot: string);
begin
  AddWaitingRepo(aRepoRoot);
  RefreshRepoTree(aRepoRoot);
end;

procedure TTestMainForm.FlushRepoViewForTest;
begin
  tmrUiTimer(nil);
  UpdateStatusFilterItems;
end;

procedure TTestMainForm.AddStatusForTest(const aStatus: TRepoStatus);
var
  lEvent: TUiEvent;
begin
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekRepoResult;
  lEvent.RepoStatus := aStatus;
  HandleUiEvent(lEvent);
  RefreshRepoTree(aStatus.RepoRoot);
end;

procedure TTestMainForm.SetSearchFilterCounts(const aMatchedCount, aDiscoveredCount: Integer;
  const aHasCounts: Boolean);
begin
  UpdateSearchFilterCaption(aMatchedCount, aDiscoveredCount, aHasCounts);
end;

procedure TTestMainForm.ShowBulkActionSummary(const aCaption, aText: string);
begin
  Inc(fBulkSummaryCount);
  fLastDialogCaption := aCaption;
  fLastDialogText := aText;
end;

procedure TTestMainForm.ShowImmediateActionError(const aCaption, aText: string);
begin
  Inc(fImmediateErrorCount);
  fLastDialogCaption := aCaption;
  fLastDialogText := aText;
end;

procedure TTestScanPathsDialog.SendKey(const aKey: Word);
var
  lKey: Word;
begin
  lKey := aKey;
  KeyDown(lKey, []);
end;

procedure TUiFormTests.AllApplicationButtons_AreSystemDrawnButtons;
var
  g: TGarbos;
  lForms: TList<TCustomForm>;
  lForm: TCustomForm;
  lProblems: TStringList;
  lChecked: Integer;
begin
  // Windows draws every state of a native button with the contrast theme's own colour pairs.
  GC(lForms, TList<TCustomForm>.Create, g);
  GC(lProblems, TStringList.Create, g);
  lChecked := 0;
  try
    lForms.Add(TfrmMain.Create(nil));
    lForms.Add(TfrmScanPathsDialog.Create(nil));
    lForms.Add(TRepositoryExclusionsDialog.Create(nil));
    lForms.Add(TfrmStatusFilterHelp.Create(nil));
    lForms.Add(TfrmTextDetailsDialog.Create(nil));
    for lForm in lForms do
      CollectOwnerDrawnButtons(lForm, lProblems, lChecked);
  finally
    for lForm in lForms do
      lForm.Free;
  end;
  Assert.IsTrue(lChecked >= 15, 'The command buttons must have been walked');
  Assert.AreEqual('', Trim(lProblems.Text));
end;

procedure TUiFormTests.DiscoveryEvents_PreserveSnapshotsAndReconcileMembership(const aCancelled: Boolean);
var
  g: TGarbos;
  lCache: TRepoCache;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lEvent: TUiEvent;
  lRoot, lPath, lExistingRoot, lKnownRoot, lNewRoot, lError, lPreviousCachePath: string;
  lWatch: TStopwatch;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseDiscoveryUi-' + TPath.GetRandomFileName);
  lPath := TPath.Combine(lRoot, 'cache.json');
  lExistingRoot := TPath.Combine(lRoot, 'AExisting');
  lKnownRoot := TPath.Combine(lRoot, 'BKnown');
  lNewRoot := TPath.Combine(lRoot, 'CProvisional');
  lPreviousCachePath := TTestMainForm.CachePathForTest;
  ForceDirectories(lRoot);
  try
    GC(lCache, TRepoCache.Create, g);
    lCache.SetInventory('discovery-ui-fixture', [lExistingRoot, lKnownRoot]);
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := lExistingRoot;
    lStatus.Branch := 'retained-branch';
    lStatus.IsDirty := True;
    lStatus.HasProblem := True;
    lCache.StoreStatus(lStatus, '2026-09-18T12:34:56Z');
    Assert.IsTrue(lCache.SaveToFile(lPath, 3600, lError), lError);
    TTestMainForm.CachePathForTest := lPath;
    lForm := TTestMainForm.Create(nil);
    try
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds >= 2000;
      Assert.IsTrue(lForm.btnScan.Enabled, 'Fixture inventory must finish loading');
      Assert.AreEqual(Cardinal(2), lForm.RepoTree.RootNodeCount);
      lEvent := Default(TUiEvent);
      lEvent.Kind := TUiEventKind.uekDiscoveryFound;
      lEvent.RepoRoot := lExistingRoot;
      lForm.HandleEventForTest(lEvent);
      lEvent.RepoRoot := lNewRoot;
      lForm.HandleEventForTest(lEvent);
      lForm.tmrUiTimer(nil);
      Assert.AreEqual(Cardinal(3), lForm.RepoTree.RootNodeCount,
        'Discovery adds a provisional row without clearing the existing inventory');
      Assert.Contains(lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0], 'retained-branch',
        'Rediscovery must preserve the previous snapshot');
      lEvent := Default(TUiEvent);
      lEvent.Kind := TUiEventKind.uekDiscoveryFinished;
      lEvent.OperationSucceeded := not aCancelled;
      lEvent.OperationCancelled := aCancelled;
      if aCancelled then
        lEvent.RepoRoots := [lExistingRoot, lKnownRoot]
      else
        lEvent.RepoRoots := [lExistingRoot, lNewRoot];
      lForm.HandleEventForTest(lEvent);
      lForm.tmrUiTimer(nil);
      Assert.AreEqual(Cardinal(2), lForm.RepoTree.RootNodeCount,
        'The terminal event restores the exact committed inventory');
      Assert.Contains(lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0], 'retained-branch');
      lForm.cboTargetName.Text := 'CProvisional';
      lForm.cboTargetNameChange(nil);
      Assert.AreEqual(Cardinal(Ord(not aCancelled)), lForm.RepoTree.RootNodeCount,
        'Only completed discovery retains provisional membership');
      lForm.cboTargetName.Text := 'BKnown';
      lForm.cboTargetNameChange(nil);
      Assert.AreEqual(Cardinal(Ord(aCancelled)), lForm.RepoTree.RootNodeCount,
        'Cancellation preserves the prior committed membership');
    finally
      lForm.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := lPreviousCachePath;
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.DiscoveryEvents_PreserveSelectedRootAcrossInsertionsAndTerminal(const aCancelled: Boolean);
var
  g: TGarbos;
  lCache: TRepoCache;
  lForm: TTestMainForm;
  lEvent: TUiEvent;
  lNode: PVirtualNode;
  lRoot, lPath, lFirst, lSelected, lInserted, lPending, lError, lPreviousCachePath: string;
  lWatch: TStopwatch;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseFocusUi-' + TPath.GetRandomFileName);
  lPath := TPath.Combine(lRoot, 'cache.json');
  lFirst := TPath.Combine(lRoot, 'A');
  lSelected := TPath.Combine(lRoot, 'B');
  lInserted := TPath.Combine(lRoot, 'AA');
  lPending := TPath.Combine(lRoot, 'AB');
  lPreviousCachePath := TTestMainForm.CachePathForTest;
  ForceDirectories(lRoot);
  try
    GC(lCache, TRepoCache.Create, g);
    lCache.SetInventory('focus-ui-fixture', [lFirst, lSelected]);
    Assert.IsTrue(lCache.SaveToFile(lPath, 3600, lError), lError);
    TTestMainForm.CachePathForTest := lPath;
    lForm := TTestMainForm.Create(nil);
    try
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds >= 2000;
      Assert.IsTrue(lForm.btnScan.Enabled, 'Fixture startup must complete');
      Assert.AreEqual(Cardinal(2), lForm.RepoTree.RootNodeCount);
      lNode := lForm.RepoTree.GetNext(lForm.RepoTree.GetFirst);
      lForm.RepoTree.FocusedNode := lNode;
      lForm.RepoTree.Selected[lNode] := True;
      Assert.AreEqual(lSelected, lForm.SelectedRootForTest, 'The fixture must initially select B');
      lEvent := Default(TUiEvent);
      lEvent.Kind := TUiEventKind.uekDiscoveryFound;
      lEvent.RepoRoot := lInserted;
      lForm.HandleEventForTest(lEvent);
      lForm.tmrUiTimer(nil);
      Assert.AreEqual(lSelected, lForm.SelectedRootForTest,
        'Inserting a sorted discovery before B must preserve B as the selected repository');
      lEvent.RepoRoot := lPending;
      lForm.HandleEventForTest(lEvent);
      lEvent := Default(TUiEvent);
      lEvent.Kind := TUiEventKind.uekDiscoveryFinished;
      lEvent.OperationSucceeded := not aCancelled;
      lEvent.OperationCancelled := aCancelled;
      if aCancelled then
        lEvent.RepoRoots := [lFirst, lSelected]
      else
        lEvent.RepoRoots := [lFirst, lInserted, lPending, lSelected];
      lForm.HandleEventForTest(lEvent);
      lForm.tmrUiTimer(nil);
      Assert.AreEqual(lSelected, lForm.SelectedRootForTest,
        'Terminal reconciliation must preserve B when another insertion is still pending');
    finally
      lForm.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := lPreviousCachePath;
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.Filters_PreserveSelectedRootWhileDiscoveryRefreshIsPending(const aFilter: Integer);
var
  g: TGarbos;
  lCache: TRepoCache;
  lSettings: TAppSettings;
  lForm: TTestMainForm;
  lEvent: TUiEvent;
  lNode: PVirtualNode;
  lFolderNode: TTreeNode;
  lRules: TArray<TFolderSelectionRule>;
  lRoot, lPath, lFirst, lSelected, lInserted, lOther, lError, lPreviousCachePath: string;
  lWatch: TStopwatch;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulsePendingFocusUi-' + TPath.GetRandomFileName);
  lPath := TPath.Combine(lRoot, 'cache.json');
  lFirst := TPath.Combine(lRoot, 'A');
  lSelected := TPath.Combine(lRoot, 'B');
  lInserted := TPath.Combine(lRoot, 'AA');
  lOther := lRoot + '-Other';
  lPreviousCachePath := TTestMainForm.CachePathForTest;
  ForceDirectories(lRoot);
  try
    GC(lCache, TRepoCache.Create, g);
    lCache.SetInventory('pending-focus-ui-fixture', [lFirst, lSelected]);
    Assert.IsTrue(lCache.SaveToFile(lPath, 3600, lError), lError);
    GC(lSettings, TAppSettings.Create, g);
    lSettings.Load;
    lSettings.TargetRepoName := 'RepoPulsePendingFocusUi';
    lSettings.StatusFilterIndex := Ord(TRepoFilter.rfNotAnalyzed);
    lSettings.RepositoryExclusions := [];
    SetLength(lRules, 2);
    lRules[0].Path := lRoot;
    lRules[0].Included := True;
    lRules[1].Path := lOther;
    lRules[1].Included := True;
    lSettings.FolderSelectionRules := lRules;
    lSettings.Save;
    TTestMainForm.CachePathForTest := lPath;
    lForm := TTestMainForm.Create(nil);
    try
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds >= 2000;
      Assert.IsTrue(lForm.btnScan.Enabled, 'Fixture startup must complete');
      Assert.AreEqual(Cardinal(2), lForm.RepoTree.RootNodeCount);
      lNode := lForm.RepoTree.GetNext(lForm.RepoTree.GetFirst);
      lForm.RepoTree.FocusedNode := lNode;
      lForm.RepoTree.Selected[lNode] := True;
      Assert.AreEqual(lSelected, lForm.SelectedRootForTest, 'The fixture must initially select B');
      lEvent := Default(TUiEvent);
      lEvent.Kind := TUiEventKind.uekDiscoveryFound;
      lEvent.RepoRoot := lInserted;
      lForm.HandleEventForTest(lEvent);
      Assert.AreEqual(Cardinal(2), lForm.RepoTree.RootNodeCount,
        'The insertion must remain pending until the user changes a filter');
      case aFilter of
        0:
          begin
            lForm.cboTargetName.Text := ExtractFileName(lRoot);
            lForm.cboTargetNameChange(nil);
          end;
        1:
          begin
            lFolderNode := TFolderTreeAccess(lForm.FolderPane).FindNode(lOther);
            Assert.IsNotNull(lFolderNode);
            lFolderNode.CheckState := TNodeCheckState.ncsUnchecked;
          end;
        2:
          begin
            lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfAll);
            lForm.cboStatusFilterChange(nil);
          end;
        3: lForm.ApplyExclusionsForTest(['*NeverMatchesThisFixture*']);
        4: lForm.btnClearFilters.Click;
      end;
      Assert.AreEqual(Cardinal(3), lForm.RepoTree.RootNodeCount,
        'Each filter change must retain all three fixture repositories');
      Assert.AreEqual(lSelected, lForm.SelectedRootForTest,
        'Changing a filter before the discovery timer must immediately preserve selected B');
      lForm.tmrUiTimer(nil);
      Assert.AreEqual(lSelected, lForm.SelectedRootForTest,
        'The subsequent timer must keep the same selected repository');
    finally
      lForm.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := lPreviousCachePath;
    TDirectory.Delete(lRoot, True);
  end;
end;
procedure TUiFormTests.Analysis_CapturesVisibleCachedAndWaitingRootsBeforeFilterChanges;
var
  g: TGarbos;
  lGit: TGitClient;
  lCache: TRepoCache;
  lSettings: TAppSettings;
  lForm: TTestMainForm;
  lAnalyze: TComponent;
  lStatus: TRepoStatus;
  lRoots, lObservations: TArray<string>;
  lNode: PVirtualNode;
  lRoot, lPath, lError, lPreviousCachePath: string;
  lWatch: TStopwatch;
  i: Integer;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseAnalysisUi-' + TPath.GetRandomFileName);
  lPath := TPath.Combine(lRoot, 'cache.json');
  lRoots := [TPath.Combine(lRoot, 'AlphaCached'), TPath.Combine(lRoot, 'AlphaWaiting'),
    TPath.Combine(lRoot, 'BetaHidden'), TPath.Combine(lRoot, 'AlphaExcluded')];
  lPreviousCachePath := TTestMainForm.CachePathForTest;
  ForceDirectories(lRoot);
  try
    GC(lGit, TGitClient.Create, g);
    for i := 0 to High(lRoots) do
    begin
      ForceDirectories(lRoots[i]);
      RunFixtureGit(lGit, lRoots[i], ['init', '--initial-branch=main']);
      RunFixtureGit(lGit, lRoots[i], ['config', 'user.name', 'RepoPulse Test']);
      RunFixtureGit(lGit, lRoots[i], ['config', 'user.email', 'repopulse@example.invalid']);
      RunFixtureGit(lGit, lRoots[i], ['commit', '--allow-empty', '-m', 'fixture']);
    end;
    GC(lCache, TRepoCache.Create, g);
    lCache.SetInventory('analysis-ui-fixture', lRoots);
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := lRoots[0];
    lStatus.Branch := 'old-observation';
    lCache.StoreStatus(lStatus, '2026-09-18T12:34:56Z');
    Assert.IsTrue(lCache.SaveToFile(lPath, 3600, lError), lError);
    GC(lSettings, TAppSettings.Create, g);
    lSettings.Load;
    lSettings.TargetRepoName := 'Alpha';
    lSettings.StatusFilterIndex := Ord(TRepoFilter.rfAll);
    lSettings.RepositoryExclusions := ['*Excluded'];
    lSettings.ThrottleLimit := 1;
    lSettings.Save;
    TTestMainForm.CachePathForTest := lPath;
    lForm := TTestMainForm.Create(nil);
    try
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds >= 2000;
      Assert.IsTrue(lForm.btnScan.Enabled, 'Fixture inventory must finish loading');
      Assert.AreEqual(Cardinal(2), lForm.RepoTree.RootNodeCount);
      lAnalyze := lForm.FindComponent('btnAnalyzeRepos');
      Assert.IsNotNull(lAnalyze, 'Visible repository analysis needs its own command');
      Assert.IsTrue(TButton(lAnalyze).Enabled, 'Cached and never-analyzed roots are eligible');
      TButton(lAnalyze).Click;
      Assert.IsTrue(lForm.cboTargetName.Enabled, 'Search stays usable during analysis');
      Assert.IsTrue(lForm.FolderPane.Enabled, 'Folder selection stays usable during analysis');
      Assert.IsFalse(lForm.FolderPane.DiscoveryEnabled,
        'Folder discovery must be disabled while analysis owns the job');
      lForm.cboTargetName.Text := 'Beta';
      lForm.cboTargetNameChange(nil);
      Assert.AreEqual(Cardinal(1), lForm.RepoTree.RootNodeCount);
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled and (lForm.btnScan.Caption = '&Update Repo list') then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds >= 10000;
      Assert.AreEqual('&Update Repo list', lForm.btnScan.Caption,
        'Analysis must finish its captured scope: ' + lForm.memLog.Text);
      Assert.IsTrue(lForm.SharedCacheForTest.TryGetStatus(lRoots[0], lStatus));
      Assert.IsFalse(lStatus.ScanFailed, lStatus.ScanError);
      Assert.AreNotEqual('2026-09-18T12:34:56Z', lStatus.LastAnalyzedUtc,
        'The originally visible cached root must be refreshed');
      Assert.IsTrue(lForm.SharedCacheForTest.TryGetStatus(lRoots[1], lStatus),
        'The originally visible never-analyzed root must be analyzed');
      Assert.IsFalse(lStatus.ScanFailed, lStatus.ScanError);
      Assert.IsFalse(lForm.SharedCacheForTest.TryGetStatus(lRoots[2], lStatus),
        'A root revealed after invocation must not enter the captured analysis');
      Assert.IsFalse(lForm.SharedCacheForTest.TryGetStatus(lRoots[3], lStatus),
        'An excluded root must remain outside analysis');
      lForm.cboTargetName.Text := 'NoSuchRepository';
      lForm.cboTargetNameChange(nil);
      Assert.IsFalse(TButton(lAnalyze).Enabled, 'Zero visible roots disable analysis');
      TButton(lAnalyze).Click;
      Assert.AreEqual('&Update Repo list', lForm.btnScan.Caption,
        'Invoking an empty analysis must not start a job');
      SetLength(lObservations, 2);
      for i := 0 to 1 do
      begin
        Assert.IsTrue(lForm.SharedCacheForTest.TryGetStatus(lRoots[i], lStatus));
        Assert.IsFalse(lStatus.IsDirty, 'The original analysis fixture must start clean');
        lObservations[i] := lStatus.LastAnalyzedUtc;
        TFile.WriteAllText(TPath.Combine(lRoots[i], 'changed-after-batch'), 'new worktree content');
        Assert.IsTrue(RunFixtureGit(lGit, lRoots[i], ['status', '--porcelain']) <> '',
          'Fixture worktree edits must be observable by Git');
      end;
      lForm.cboTargetName.Text := '';
      lForm.cboTargetNameChange(nil);
      Assert.AreEqual(Cardinal(3), lForm.RepoTree.RootNodeCount);
      lNode := lForm.RepoTree.GetNext(lForm.RepoTree.GetNext(lForm.RepoTree.GetFirst));
      lForm.RepoTree.FocusedNode := lNode;
      lForm.RepoTree.Selected[lNode] := True;
      Assert.AreEqual(lRoots[2], lForm.SelectedRootForTest);
      lForm.RepoActionsPopup(nil);
      Assert.IsTrue(lForm.miRepoRescan.Enabled);
      lForm.miRepoRescan.Click;
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled and (lForm.btnScan.Caption = '&Update Repo list') then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds >= 10000;
      Assert.AreEqual('&Update Repo list', lForm.btnScan.Caption,
        'Single-repository analysis must finish: ' + lForm.memLog.Text);
      Assert.IsTrue(lForm.SharedCacheForTest.TryGetStatus(lRoots[2], lStatus),
        'The popup analysis command must analyze the selected repository');
      Assert.IsFalse(lStatus.ScanFailed, lStatus.ScanError);
      for i := 0 to 1 do
      begin
        Assert.IsTrue(lForm.SharedCacheForTest.TryGetStatus(lRoots[i], lStatus));
        Assert.IsFalse(lStatus.IsDirty,
          'Single-repository analysis must not refresh other visible repositories');
        Assert.AreEqual(lObservations[i], lStatus.LastAnalyzedUtc);
      end;
      Assert.IsFalse(lForm.SharedCacheForTest.TryGetStatus(lRoots[3], lStatus),
        'The hidden excluded repository must remain unanalyzed');
    finally
      lForm.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := lPreviousCachePath;
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.FolderContext_DiscoveryKeepsUncheckedResultsHiddenAndPreservesRules;
var
  g: TGarbos;
  lCache: TRepoCache;
  lSettings: TAppSettings;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lRules, lBeforeRules: TArray<TFolderSelectionRule>;
  lInventory: TArray<string>;
  lRoot, lPath, lChecked, lUnchecked, lExisting, lFound, lError, lPreviousCachePath: string;
  lHasExisting, lHasFound: Boolean;
  lWatch: TStopwatch;
  i: Integer;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseContextUi-' + TPath.GetRandomFileName);
  lPath := TPath.Combine(lRoot, 'cache.json');
  lChecked := TPath.Combine(lRoot, 'Checked');
  lUnchecked := TPath.Combine(lRoot, 'Unchecked');
  lExisting := TPath.Combine(lChecked, 'Existing');
  lFound := TPath.Combine(lUnchecked, 'Found');
  lPreviousCachePath := TTestMainForm.CachePathForTest;
  ForceDirectories(lRoot);
  try
    ForceDirectories(TPath.Combine(lExisting, '.git'));
    ForceDirectories(TPath.Combine(lFound, '.git'));
    GC(lCache, TRepoCache.Create, g);
    lCache.SetInventory('context-ui-fixture', [lExisting]);
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := lExisting;
    lStatus.Branch := 'preserved-observation';
    lStatus.HasProblem := True;
    lCache.StoreStatus(lStatus, '2026-09-18T12:34:56Z');
    Assert.IsTrue(lCache.SaveToFile(lPath, 3600, lError), lError);
    GC(lSettings, TAppSettings.Create, g);
    lSettings.Load;
    SetLength(lRules, 1);
    lRules[0].Path := lChecked;
    lRules[0].Included := True;
    lSettings.FolderSelectionRules := lRules;
    lSettings.TargetRepoName := '*';
    lSettings.StatusFilterIndex := Ord(TRepoFilter.rfAll);
    lSettings.Save;
    TTestMainForm.CachePathForTest := lPath;
    lForm := TTestMainForm.Create(nil);
    try
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds >= 2000;
      Assert.IsTrue(lForm.btnScan.Enabled, 'Fixture startup must complete');
      Assert.AreEqual(Cardinal(1), lForm.RepoTree.RootNodeCount);
      lBeforeRules := lForm.FolderPane.Rules;
      Assert.IsTrue(Assigned(lForm.FolderPane.OnDiscoverHere),
        'The folder context command must invoke one-off discovery in the main form');
      lForm.FolderPane.OnDiscoverHere(lForm.FolderPane, lUnchecked);
      lWatch := TStopwatch.StartNew;
      repeat
        lForm.tmrUiTimer(nil);
        if lForm.btnScan.Enabled and (lForm.btnScan.Caption = '&Update Repo list') then
          Break;
        TThread.Sleep(10);
      until lWatch.ElapsedMilliseconds >= 5000;
      Assert.AreEqual('&Update Repo list', lForm.btnScan.Caption,
        'One-off discovery must finish: ' + lForm.memLog.Text);
      lRules := lForm.FolderPane.Rules;
      Assert.AreEqual(Length(lBeforeRules), Length(lRules));
      for i := 0 to High(lRules) do
      begin
        Assert.AreEqual(lBeforeRules[i].Path, lRules[i].Path);
        Assert.AreEqual(lBeforeRules[i].Included, lRules[i].Included);
      end;
      Assert.AreEqual('*', lForm.cboTargetName.Text);
      Assert.AreEqual(Cardinal(1), lForm.RepoTree.RootNodeCount,
        'The discovered unchecked repository must remain hidden');
      lInventory := lForm.SharedCacheForTest.GetInventory;
      Assert.AreEqual(2, Length(lInventory), 'Discovery must retain the unrelated cached repository');
      lHasExisting := False;
      lHasFound := False;
      for i := 0 to High(lInventory) do
      begin
        lHasExisting := lHasExisting or SameText(lInventory[i], lExisting);
        lHasFound := lHasFound or SameText(lInventory[i], lFound);
      end;
      Assert.IsTrue(lHasExisting);
      Assert.IsTrue(lHasFound, 'Unchecked context discovery must retain the new repository in cache');
      Assert.IsFalse(lForm.SharedCacheForTest.TryGetStatus(lFound, lStatus),
        'One-off discovery must not analyze the discovered repository');
      Assert.IsTrue(lForm.SharedCacheForTest.TryGetStatus(lExisting, lStatus));
      Assert.AreEqual('preserved-observation', lStatus.Branch);
      Assert.AreEqual('2026-09-18T12:34:56Z', lStatus.LastAnalyzedUtc);
      Assert.Contains(lForm.stsMain.SimpleText, '1 found');
      Assert.Contains(lForm.stsMain.SimpleText, '1 visible overall',
        'The summary must distinguish total visible inventory from the unchecked discoveries');
    finally
      lForm.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := lPreviousCachePath;
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.RepositoryAccessibilityText_OmitsAbsolutePath(const aCached: Boolean);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lRoot, lText: string;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lRoot := 'C:\RepoPulseFixture\Alpha';
  if aCached then
  begin
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := lRoot;
    lStatus.Branch := 'cached-main';
    lStatus.IsCached := True;
    lStatus.HasProblem := True;
    lStatus.LastAnalyzedUtc := '2026-09-18T12:34:56Z';
    lForm.AddStatusForTest(lStatus);
  end else
    lForm.AddRepoForTest(lRoot);
  Assert.AreEqual(Cardinal(1), lForm.RepoTree.RootNodeCount);
  lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];
  Assert.IsFalse(lText.ToLowerInvariant.Contains(lRoot.ToLowerInvariant),
    'Automatic row speech should not delay status behind the absolute repository path');
  Assert.IsTrue(lText.StartsWith('Alpha. '), lText);
  if aCached then
  begin
    Assert.Contains(lText, 'ago');
    Assert.IsFalse(lText.Contains('T12:34:56Z'));
    Assert.IsFalse(lText.Contains('[cached]'));
  end else
    Assert.AreEqual('Alpha. Not analyzed. In RepoPulseFixture', lText);
end;

procedure TUiFormTests.RepositoryAccessibilityText_UsesRelativeAge(const aMode: Integer);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lObservedLocal: TDateTime;
  lText, lExpected: string;
  lPreviousFormatSettings: TFormatSettings;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lStatus := Default(TRepoStatus);
  lStatus.RepoRoot := 'C:\RepoPulseFixture\Alpha';
  lStatus.Branch := 'main';
  lStatus.HasProblem := True;
  lStatus.IsCached := True;
  case aMode of
    0:
      begin
        lObservedLocal := Now - EncodeTime(0, 10, 30, 0);
        lExpected := '10 minutes ago';
      end;
    1:
      begin
        lObservedLocal := Now - EncodeTime(2, 0, 30, 0);
        lExpected := '2 hours ago';
      end;
    2:
      begin
        lObservedLocal := Now - 3 - EncodeTime(0, 0, 30, 0);
        lExpected := '3 days ago';
      end;
    3:
      begin
        lObservedLocal := Now - 65 - EncodeTime(0, 0, 30, 0);
        lExpected := '2 months ago';
      end;
    4:
      begin
        lObservedLocal := Now - 800 - EncodeTime(0, 0, 30, 0);
        lExpected := '2 years ago';
      end;
    5:
      begin
        lObservedLocal := Now - EncodeTime(0, 1, 30, 0);
        lExpected := '1 minute ago';
      end;
    6:
      begin
        lObservedLocal := Now - EncodeTime(1, 0, 30, 0);
        lExpected := '1 hour ago';
      end;
    7:
      begin
        lObservedLocal := Now - 1 - EncodeTime(0, 0, 30, 0);
        lExpected := '1 day ago';
      end;
    8:
      begin
        lObservedLocal := Now - 32 - EncodeTime(0, 0, 30, 0);
        lExpected := '1 month ago';
      end;
    9:
      begin
        lObservedLocal := Now - 400 - EncodeTime(0, 0, 30, 0);
        lExpected := '1 year ago';
      end;
  else
    begin
      lObservedLocal := Now - EncodeTime(0, 0, 30, 0);
      lExpected := 'just now';
    end;
  end;
  lStatus.LastAnalyzedUtc := DateToISO8601(TTimeZone.Local.ToUniversalTime(lObservedLocal), True);
  lForm.AddRepoForTest(lStatus.RepoRoot);
  lPreviousFormatSettings := FormatSettings;
  try
    if aMode = 4 then
      FormatSettings := TFormatSettings.Create('pl-PL');
    lForm.AddStatusForTest(lStatus);
    lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];
  finally
    FormatSettings := lPreviousFormatSettings;
  end;
  Assert.Contains(lText, 'Last analyzed');
  Assert.Contains(lText, lExpected);
  Assert.IsFalse(lText.Contains('[cached]'));
  Assert.IsFalse(lText.Contains('T00:00:00'));
end;

procedure TUiFormTests.RepositoryCommands_SeparateDiscoveryFromAnalysis;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lAnalyze: TComponent;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lAnalyze := lForm.FindComponent('btnAnalyzeRepos');
  Assert.IsNotNull(lAnalyze, 'Repository analysis needs a separate command from inventory discovery');
  Assert.IsTrue(lAnalyze is TButton, 'The analysis command must use the application button type');
  Assert.AreEqual('&Analyze Repos', TButton(lAnalyze).Caption);
  Assert.AreEqual('&Update Repo list', lForm.btnScan.Caption);
  Assert.AreEqual('&Analyze this repo', lForm.miRepoRescan.Caption);
  Assert.IsTrue(Assigned(TButton(lAnalyze).OnClick), 'The separate analysis command must be actionable');
end;

procedure TUiFormTests.Toolbar_ScanIsLeftmostAction;
var
  lForm: TfrmMain;
begin
  lForm := TfrmMain.Create(nil);
  try
    Assert.IsTrue(lForm.btnScan.Left < lForm.btnPullVisible.Left);
    Assert.IsTrue(lForm.btnPullVisible.Left < lForm.btnPushVisible.Left);
    Assert.IsTrue(lForm.btnPushVisible.Left < lForm.btnSettings.Left);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.Toolbar_AllActionsHaveDistinctSvgImages;
var
  lForm: TfrmMain;
begin
  lForm := TfrmMain.Create(nil);
  try
    Assert.IsNotNull(lForm.btnScan.Images);
    Assert.AreSame(lForm.btnScan.Images, lForm.btnPullVisible.Images);
    Assert.AreSame(lForm.btnScan.Images, lForm.btnPushVisible.Images);
    Assert.AreSame(lForm.btnScan.Images, lForm.btnSettings.Images);
    Assert.AreNotEqual(lForm.btnScan.ImageIndex, lForm.btnPullVisible.ImageIndex);
    Assert.AreNotEqual(lForm.btnScan.ImageIndex, lForm.btnPushVisible.ImageIndex);
    Assert.AreNotEqual(lForm.btnScan.ImageIndex, lForm.btnSettings.ImageIndex);
    Assert.AreNotEqual(lForm.btnPullVisible.ImageIndex, lForm.btnPushVisible.ImageIndex);
    Assert.AreNotEqual(lForm.btnPullVisible.ImageIndex, lForm.btnSettings.ImageIndex);
    Assert.AreNotEqual(lForm.btnPushVisible.ImageIndex, lForm.btnSettings.ImageIndex);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.ScanActivity_UsesSkillSearchAnimatedControl;
var
  lForm: TfrmMain;
  lAnimation: TComponent;
begin
  lForm := TfrmMain.Create(nil);
  try
    lAnimation := lForm.FindComponent('ScanAnimation');
    Assert.IsNotNull(lAnimation);
    Assert.AreEqual('TSkAnimatedImage', lAnimation.ClassName);
    Assert.IsNotNull(lForm.FindComponent('ActivityPanel'));
    // A slim strip (RP-068): at most 44 px at 96 DPI with a small animation.
    Assert.IsTrue(lForm.ActivityPanel.Height <= MulDiv(44, lForm.CurrentPPI, 96),
      IntToStr(lForm.ActivityPanel.Height));
    Assert.AreEqual(MulDiv(32, lForm.CurrentPPI, 96), lForm.ScanAnimation.Width);
    Assert.AreEqual(MulDiv(32, lForm.CurrentPPI, 96), lForm.ScanAnimation.Height);
    Assert.AreSame(TObject(lForm.ActivityPanel), TObject(lForm.pbProgress.Parent),
      'The progress bar is part of the strip');
    Assert.AreEqual('TStaticText', lForm.lblScanActivity.ClassName);
    Assert.IsFalse(lForm.lblScanActivity.TabStop, 'The caption never takes focus by itself');
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.BulkActivity_ShowsProgressStatusAndAnimation;
var
  lListTop: Integer;
  lAnimation: TControl;
  lEvent: TUiEvent;
  lForm: TTestMainForm;
  lWatch: TStopwatch;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lWatch := TStopwatch.StartNew;
    repeat
      lForm.tmrUiTimer(nil);
      if lForm.btnScan.Enabled then
        Break;
      TThread.Sleep(10);
    until lWatch.ElapsedMilliseconds >= 2000;
    Assert.IsTrue(lForm.btnScan.Enabled,
      'Startup must complete before a bulk job can begin: ' + lForm.memLog.Text);
    lAnimation := TControl(lForm.FindComponent('BulkAnimation'));
    Assert.IsNotNull(lAnimation);
    Assert.AreEqual('TSkAnimatedImage', lAnimation.ClassName);
    Assert.AreEqual(MulDiv(32, lForm.CurrentPPI, 96), lAnimation.Width);
    Assert.AreEqual(MulDiv(32, lForm.CurrentPPI, 96), lAnimation.Height);
    // Panels align only with window handles; the list's place on the form shows the strip's displacement.
    lForm.HandleNeeded;
    lListTop := RectInForm(lForm.RepoTree).Top;

    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekProgressStart;
    lEvent.ProgressMode := TProgressMode.pmDeterminate;
    lEvent.ProgressMax := 4;
    lEvent.Text := 'Pulling 0 of 4 repositories';
    lForm.HandleEventForTest(lEvent);
    Assert.IsTrue(lForm.ActivityPanel.Visible);
    Assert.AreEqual(lForm.ActivityPanel.Height, RectInForm(lForm.RepoTree).Top - lListTop,
      'The list moves down by the strip height');
    Assert.AreEqual(lEvent.Text, string(lForm.lblScanActivity.Caption));
    Assert.IsTrue(lForm.pbProgress.Visible);
    Assert.AreEqual(4, lForm.pbProgress.Max);
    Assert.AreEqual(0, lForm.pbProgress.Position);
    Assert.AreEqual(lEvent.Text, lForm.stsMain.SimpleText);
    Assert.IsTrue(lAnimation.Visible);
    Assert.IsFalse(lForm.btnScan.Enabled);
    Assert.IsFalse(lForm.btnSettings.Enabled);
    Assert.IsFalse(lForm.cboStatusFilter.Enabled);
    Assert.IsFalse(lForm.FolderPane.DiscoveryEnabled,
      'Folder discovery must be disabled while a mutation job is active');

    lEvent.Kind := TUiEventKind.uekProgressUpdate;
    lEvent.ProgressValue := 3;
    lEvent.Text := 'Pulling 3 of 4 repositories';
    lForm.HandleEventForTest(lEvent);
    Assert.AreEqual(3, lForm.pbProgress.Position);
    Assert.AreEqual(lEvent.Text, lForm.stsMain.SimpleText);
    Assert.AreEqual(lEvent.Text, string(lForm.lblScanActivity.Caption));

    lEvent.Kind := TUiEventKind.uekProgressEnd;
    lEvent.Text := 'Pull finished for 4 repositories.';
    lForm.HandleEventForTest(lEvent);
    Assert.IsFalse(lForm.pbProgress.Visible);
    Assert.IsFalse(lAnimation.Visible);
    Assert.IsFalse(lForm.ActivityPanel.Visible, 'The strip hides on completion');
    Assert.AreEqual(StatusWithAdvice(lForm, lEvent.Text), lForm.stsMain.SimpleText);
    Assert.AreEqual(lListTop, RectInForm(lForm.RepoTree).Top, 'The list moves back when the strip hides');
    Assert.IsTrue(lForm.btnScan.Enabled,
      'Bulk completion must restore discovery once startup and queued work are complete: ' + lForm.memLog.Text);
    Assert.IsTrue(lForm.btnSettings.Enabled);
    Assert.IsTrue(lForm.cboStatusFilter.Enabled);
    Assert.IsTrue(lForm.FolderPane.DiscoveryEnabled,
      'Folder discovery must be restored after mutation completion');
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.Settings_SeparatesScanAndActionThreadLimits;
var
  lActionEdit: TComponent;
  lActionLabel: TComponent;
  lForm: TfrmMain;
begin
  lForm := TfrmMain.Create(nil);
  try
    lActionEdit := lForm.FindComponent('edtActionThrottle');
    lActionLabel := lForm.FindComponent('lblActionThrottle');
    Assert.IsNotNull(lActionEdit);
    Assert.IsNotNull(lActionLabel);
    Assert.AreSame(lForm.edtThrottle, lForm.lblThrottle.FocusControl);
    Assert.AreSame(lActionEdit, TStaticText(lActionLabel).FocusControl);
    Assert.AreNotEqual(lForm.lblThrottle.Caption, TStaticText(lActionLabel).Caption);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.ScanPathsDialog_EscapeCancels;
var
  lForm: TTestScanPathsDialog;
begin
  lForm := TTestScanPathsDialog.Create(nil);
  try
    lForm.ModalResult := mrNone;
    lForm.SendKey(VK_ESCAPE);
    Assert.AreEqual(mrCancel, lForm.ModalResult);
  finally
    lForm.Free;
  end;
end;

procedure TTestScanPathsDialog.SetIgnorePath(const aPath: string);
begin
  fIgnorePath := aPath;
end;

procedure TUiFormTests.ScanPathsDialog_CombinesScanAndIgnoredPaths;
var
  lMainForm: TfrmMain;
  lScanForm: TfrmScanPathsDialog;
  lIgnoreMemo: TComponent;
  lIgnoreLabel: TComponent;
begin
  lMainForm := TfrmMain.Create(nil);
  lScanForm := TfrmScanPathsDialog.Create(nil);
  try
    lIgnoreMemo := lScanForm.FindComponent('memIgnorePaths');
    lIgnoreLabel := lScanForm.FindComponent('lblIgnorePaths');
    Assert.IsNotNull(lIgnoreMemo);
    Assert.IsNotNull(lIgnoreLabel);
    Assert.AreSame(lIgnoreMemo, TStaticText(lIgnoreLabel).FocusControl);
    Assert.IsNull(lMainForm.FindComponent('pnlIgnoreDirs'));
    Assert.IsNull(lMainForm.FindComponent('btnEditIgnoreDirs'));
  finally
    lScanForm.Free;
    lMainForm.Free;
  end;
end;

procedure TUiFormTests.ScanPathsDialog_SavePersistsIgnoreRules;
var
  lForm: TTestScanPathsDialog;
  lTempRoot: string;
  lIgnorePath: string;
  lSaved: TStringList;
begin
  lTempRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseDialogSave-' + TPath.GetRandomFileName);
  lIgnorePath := TPath.Combine(TPath.Combine(lTempRoot, 'settings'), '.ignoredirectory');
  ForceDirectories(lTempRoot);
  try
    lForm := TTestScanPathsDialog.Create(nil);
    try
      lForm.SetIgnorePath(lIgnorePath);
      lForm.memPaths.Lines.Text := lTempRoot;
      lForm.memIgnorePaths.Lines.Text := '.git' + sLineBreak + 'build/*';
      lForm.btnOkClick(nil);

      Assert.AreEqual(mrOk, lForm.ModalResult);
      Assert.IsTrue(FileExists(lIgnorePath));
      lSaved := TStringList.Create;
      try
        lSaved.LoadFromFile(lIgnorePath, TEncoding.UTF8);
        Assert.AreEqual(2, lSaved.Count);
        Assert.AreEqual('.git', lSaved[0]);
        Assert.AreEqual('build/*', lSaved[1]);
      finally
        lSaved.Free;
      end;
    finally
      lForm.Free;
    end;
  finally
    if DirectoryExists(lTempRoot) then
      TDirectory.Delete(lTempRoot, True);
  end;
end;

procedure TUiFormTests.RepositoryView_UsesVirtualStringTree;
var
  lForm: TfrmMain;
  lTree: TComponent;
begin
  lForm := TfrmMain.Create(nil);
  try
    lTree := lForm.FindComponent('RepoTree');
    Assert.IsNotNull(lTree);
    Assert.AreEqual('TVirtualStringTree', lTree.ClassName);
    Assert.IsNull(lForm.FindComponent('sbRepos'));
    Assert.IsNull(lForm.FindComponent('fpRepos'));
    Assert.AreEqual(72, lForm.RepoTree.DefaultNodeHeight);
    Assert.IsFalse(toAutoChangeScale in lForm.RepoTree.TreeOptions.AutoOptions);
    Assert.AreEqual('Repositories', lForm.RepoTree.AccessibleName);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.RepositoryView_WiresHoverAndCopiesSelectedPath;
var
  lClipboardHeld: TEvent;
  lClipboardThread: TThread;
  lForm: TTestMainForm;
  lKey: Word;
  lOpened: Boolean;
  lRepoRoot: string;
  lCellRect: TRect;
begin
  lForm := TTestMainForm.Create(nil);
  lClipboardHeld := TEvent.Create(nil, True, False, '');
  lClipboardThread := nil;
  try
    Assert.IsTrue(Assigned(lForm.RepoTree.OnMouseMove));
    Assert.IsTrue(Assigned(lForm.RepoTree.OnMouseLeave));
    Assert.IsTrue(Assigned(lForm.RepoTree.OnKeyDown));

    lRepoRoot := 'C:\Repositories\Selected Repo';
    lForm.AddRepoForTest(lRepoRoot);
    lCellRect := lForm.RepoTree.GetDisplayRect(lForm.RepoTree.FocusedNode, 0, False);
    lForm.RepoTree.OnMouseMove(lForm.RepoTree, [], lCellRect.Right - 20,
      (lCellRect.Top + lCellRect.Bottom) div 2);
    Assert.AreEqual(TCursor(crHandPoint), lForm.RepoTree.Cursor);
    lForm.RepoTree.OnMouseLeave(lForm.RepoTree);
    Assert.AreEqual(TCursor(crDefault), lForm.RepoTree.Cursor);

    lOpened := False;
    lClipboardThread := TThread.CreateAnonymousThread(
      procedure
      var
        i: Integer;
      begin
        for i := 1 to 100 do
        begin
          lOpened := OpenClipboard(0);
          if lOpened then
            Break;
          TThread.Sleep(5);
        end;
        lClipboardHeld.SetEvent;
        if not lOpened then
          Exit;
        try
          TThread.Sleep(75);
        finally
          CloseClipboard;
        end;
      end);
    lClipboardThread.FreeOnTerminate := False;
    lClipboardThread.Start;
    Assert.AreEqual(TWaitResult.wrSignaled, lClipboardHeld.WaitFor(2000));
    Assert.IsTrue(lOpened, 'The test worker could not acquire the real Windows clipboard.');
    lKey := Ord('C');
    lForm.RepoTree.OnKeyDown(lForm.RepoTree, lKey, [ssCtrl]);
    Assert.AreEqual(Word(0), lKey);
    lClipboardThread.WaitFor;
    Assert.AreEqual(lRepoRoot, ReadClipboardText);
  finally
    if lClipboardThread <> nil then
    begin
      lClipboardThread.WaitFor;
      lClipboardThread.Free;
    end;
    lClipboardHeld.Free;
    lForm.Free;
  end;
end;

procedure TUiFormTests.RepositoryAccessibilityText_DescribesFailureStates;
var
  lEvent: TUiEvent;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lText: string;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := 'C:\Repositories\Failed Repo';
    lStatus.Branch := 'main';
    lStatus.HasOrigin := True;
    lStatus.Upstream := 'origin/main';
    lStatus.ScanFailed := True;
    lStatus.ScanError := 'scan diagnostic';
    lForm.AddStatusForTest(lStatus);

    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekActionResult;
    lEvent.ActionIsBulk := True;
    lEvent.ActionSucceeded := False;
    lEvent.RepoRoot := lStatus.RepoRoot;
    lEvent.ActionTag := Ord(TRepoAction.raPull);
    lEvent.ActionError := 'pull diagnostic';
    lForm.HandleEventForTest(lEvent);
    lEvent.ActionTag := Ord(TRepoAction.raPush);
    lEvent.ActionError := 'push diagnostic';
    lForm.HandleEventForTest(lEvent);
    lForm.AddStatusForTest(lStatus);

    lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];

    Assert.IsTrue(lText.StartsWith('Failed Repo. Pull failed. Push failed. Analysis failed. In Repositories'), lText);
    Assert.IsFalse(lText.Contains('Branch:'));
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.RepositoryAccessibilityText_DescribesUnrelatedHistory;
var
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lText: string;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := 'C:\Repositories\Unrelated Repo';
    lStatus.Branch := 'main';
    lStatus.HasOrigin := True;
    lStatus.Upstream := 'origin/main';
    lStatus.UnrelatedHistory := True;
    lStatus.Ahead := 111;
    lStatus.Behind := 122;
    lStatus.IsOutOfDate := True;
    lStatus.HasUnpushed := True;
    lStatus.SubmoduleNeedsMainFastForward := True;
    lForm.AddStatusForTest(lStatus);

    lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];

    Assert.Contains(lText, 'Unrelated history');
    Assert.IsFalse(lText.Contains('Behind:'));
    Assert.IsFalse(lText.Contains('Ahead:'));
    Assert.IsFalse(lText.Contains('No fast-forward'));
    Assert.IsFalse(lText.Contains('Clean'));
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.RepositoryPopup_OffersTortoiseGitLogWhenInstalled;
var
  lForm: TfrmMain;
  lMenuItem: TComponent;
begin
  lForm := TfrmMain.Create(nil);
  try
    lMenuItem := lForm.FindComponent('miRepoTortoiseLog');
    Assert.IsNotNull(lMenuItem);
    Assert.AreEqual('TMenuItem', lMenuItem.ClassName);
    Assert.AreEqual(TTortoiseGit.DetectExecutable <> '', TMenuItem(lMenuItem).Visible);
    Assert.IsTrue(Assigned(TMenuItem(lMenuItem).OnClick));
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.RepositoryPopup_OffersPullAndPushForEligibleRow;
var
  lForm: TTestMainForm;
  lPull, lPush: TMenuItem;
  lStatus: TRepoStatus;
  lWatch: TStopwatch;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lPull := lForm.FindComponent('miRepoPull') as TMenuItem;
    lPush := lForm.FindComponent('miRepoPush') as TMenuItem;
    Assert.IsNotNull(lPull, 'The row popup must expose Pull');
    Assert.IsNotNull(lPush, 'The row popup must expose Push');
    Assert.AreEqual('&Pull', lPull.Caption);
    Assert.AreEqual('P&ush', lPush.Caption);
    Assert.IsTrue(Assigned(lPull.OnClick));
    Assert.IsTrue(Assigned(lPush.OnClick));

    lWatch := TStopwatch.StartNew;
    repeat
      lForm.tmrUiTimer(nil);
      if lForm.btnScan.Enabled then
        Break;
      TThread.Sleep(10);
    until lWatch.ElapsedMilliseconds >= 2000;
    Assert.IsTrue(lForm.btnScan.Enabled, 'Repository actions need completed startup');

    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := 'C:\Repositories\Action State';
    lStatus.Branch := 'main';
    lStatus.Upstream := 'origin/main';
    lStatus.IsOutOfDate := True;
    lStatus.Behind := 3;
    lStatus.IsDirty := True;
    lStatus.HasProblem := True;
    lForm.AddStatusForTest(lStatus);
    lForm.FocusRootAfterRefreshForTest(lStatus.RepoRoot);
    lForm.RepoActionsPopup(nil);
    Assert.IsTrue(lPull.Enabled, 'A fresh behind repository can Pull');
    Assert.IsFalse(lPush.Enabled, 'Uncommitted changes alone never enable Push (RP-061)');

    lStatus.IsOutOfDate := False;
    lStatus.Behind := 0;
    lStatus.Ahead := 2;
    lStatus.HasUnpushed := True;
    lStatus.SubmoduleMainRemoteRef := 'origin/main';
    lStatus.SubmoduleNeedsMainFastForward := True;
    lForm.AddStatusForTest(lStatus);
    lForm.RepoActionsPopup(nil);
    Assert.IsFalse(lForm.miRepoFixSubmoduleMain.Visible);
    Assert.IsFalse(lPull.Enabled, 'An ahead repository has nothing to Pull');
    Assert.IsTrue(lPush.Enabled, 'A fresh ahead repository can Push');

    lStatus.IsOutOfDate := True;
    lStatus.Behind := 1;
    lForm.AddStatusForTest(lStatus);
    lForm.RepoActionsPopup(nil);
    Assert.IsTrue(lForm.miRepoFixSubmoduleMain.Visible);
    Assert.IsFalse(lPull.Enabled, 'A diverged repository cannot fast-forward');
    Assert.IsFalse(lPush.Enabled, 'A diverged repository cannot Push');

    lStatus.UpstreamIsFallback := True;
    lStatus.Branch := 'feature';
    lForm.AddStatusForTest(lStatus);
    lForm.RepoActionsPopup(nil);
    Assert.IsFalse(lForm.miRepoFixSubmoduleMain.Visible);
    lStatus.UpstreamIsFallback := False;
    lStatus.Branch := 'main';

    // Each guard is checked on a row that would otherwise be pullable, then one that would be pushable.
    for var lGuard := 0 to 2 do
    begin
      lStatus.IsCached := lGuard = 0;
      lStatus.ScanFailed := lGuard = 1;
      lStatus.UnrelatedHistory := lGuard = 2;
      lStatus.Ahead := 0;
      lStatus.Behind := 1;
      lStatus.HasUnpushed := False;
      lStatus.IsOutOfDate := True;
      lForm.AddStatusForTest(lStatus);
      lForm.RepoActionsPopup(nil);
      Assert.IsFalse(lPull.Enabled, Format('Guard %d cannot authorize Pull', [lGuard]));
      lStatus.Ahead := 2;
      lStatus.Behind := 0;
      lStatus.HasUnpushed := True;
      lStatus.IsOutOfDate := False;
      lForm.AddStatusForTest(lStatus);
      lForm.RepoActionsPopup(nil);
      Assert.IsFalse(lPush.Enabled, Format('Guard %d cannot authorize Push', [lGuard]));
    end;

    lStatus.IsCached := False;
    lStatus.ScanFailed := False;
    lStatus.UnrelatedHistory := False;
    lStatus.Ahead := 0;
    lStatus.HasUnpushed := False;
    lStatus.IsDirty := False;
    lForm.AddStatusForTest(lStatus);
    lForm.RepoActionsPopup(nil);
    Assert.IsFalse(lPull.Enabled, 'A current repository has no pending Pull');
    Assert.IsFalse(lPush.Enabled, 'A clean repository has no pending Push');
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.RowActions_GlyphsPopupAndBulkAgree(const aAhead, aBehind: Integer;
  const aDirty, aCached: Boolean; const aBranch: string; const aPull, aPush: Boolean);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lPullGlyph, lPushGlyph: Boolean;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.FinishStartupForTest;
  lStatus := Default(TRepoStatus);
  lStatus.RepoRoot := 'C:\Repositories\Row Actions';
  lStatus.Branch := aBranch;
  if aBranch <> '(detached)' then
    lStatus.Upstream := 'origin/main';
  lStatus.Ahead := aAhead;
  lStatus.Behind := aBehind;
  lStatus.HasUnpushed := aAhead > 0;
  lStatus.IsOutOfDate := aBehind > 0;
  lStatus.IsDirty := aDirty;
  lStatus.IsCached := aCached;
  lStatus.HasProblem := True;
  lForm.AddStatusForTest(lStatus);
  lForm.FocusRootAfterRefreshForTest(lStatus.RepoRoot);
  lForm.RepoActionsPopup(nil);
  lForm.GlyphsForTest(lStatus, lPullGlyph, lPushGlyph);
  Assert.AreEqual(aPull, lPullGlyph, 'Pull glyph');
  Assert.AreEqual(aPush, lPushGlyph, 'Push glyph');
  Assert.AreEqual(aPull, lForm.miRepoPull.Enabled, 'Popup Pull');
  Assert.AreEqual(aPush, lForm.miRepoPush.Enabled, 'Popup Push');
  Assert.AreEqual(aPull, lForm.btnPullVisible.Enabled, 'Pull all');
  Assert.AreEqual(aPush, lForm.btnPushVisible.Enabled, 'Push all');
  if aDirty then
    Assert.IsTrue(lForm.miRepoCommit.Visible and lForm.miRepoCommit.Enabled, 'Commit stays offered');
end;

procedure TUiFormTests.Diverged_ShowsOneBadgeInRowText(const aMainRef: string; const aWarns: Boolean);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lText: string;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lStatus := Default(TRepoStatus);
  lStatus.RepoRoot := 'C:\Repositories\Diverged Repo';
  lStatus.Branch := 'main';
  lStatus.HasOrigin := True;
  lStatus.Upstream := 'origin/main';
  lStatus.Ahead := 1;
  lStatus.Behind := 1;
  lStatus.HasUnpushed := True;
  lStatus.IsOutOfDate := True;
  lStatus.HasProblem := True;
  lStatus.SubmoduleMainRemoteRef := aMainRef;
  lStatus.SubmoduleNeedsMainFastForward := True;
  lForm.AddStatusForTest(lStatus);
  lForm.FocusRootAfterRefreshForTest(lStatus.RepoRoot);
  lText := lForm.RepoTree.Text[lForm.RepoTree.FocusedNode, 0];
  Assert.Contains(lText, 'Diverged: 1 ahead, 1 behind');
  Assert.IsFalse(lText.Contains('Behind:'), lText);
  Assert.IsFalse(lText.Contains('Ahead:'), lText);
  Assert.AreEqual(aWarns, lText.Contains('No fast-forward to ' + aMainRef), lText);
end;

procedure TUiFormTests.Realign_ConfirmationNamesDiscardedCommitsAndUncommittedChanges;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lGit: TGitClient;
  lStatus: TRepoStatus;
  lRepo, lText: string;
begin
  lRepo := TPath.Combine(TPath.GetTempPath, 'RepoPulseRealign-' + TPath.GetRandomFileName);
  ForceDirectories(lRepo);
  try
    GC(lGit, TGitClient.Create, g);
    RunFixtureGit(lGit, lRepo, ['init', '--initial-branch=main']);
    RunFixtureGit(lGit, lRepo, ['config', 'user.name', 'RepoPulse Test']);
    RunFixtureGit(lGit, lRepo, ['config', 'user.email', 'repopulse@example.invalid']);
    TFile.WriteAllText(TPath.Combine(lRepo, 'tracked.txt'), 'published', TEncoding.ASCII);
    RunFixtureGit(lGit, lRepo, ['add', 'tracked.txt']);
    RunFixtureGit(lGit, lRepo, ['commit', '-m', 'published']);
    RunFixtureGit(lGit, lRepo, ['update-ref', 'refs/remotes/origin/main', 'HEAD']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'local one']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'local two']);
    GC(lForm, TTestMainForm.Create(nil), g);
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := lRepo;
    lStatus.SubmoduleMainRemoteRef := 'origin/main';
    // The tracked file is edited after the analysis, which still reports a clean repository.
    TFile.WriteAllText(TPath.Combine(lRepo, 'tracked.txt'), 'edited', TEncoding.ASCII);
    lText := lForm.RealignConfirmationForTest(lStatus);
    Assert.Contains(lText, '2 local commits will be discarded');
    Assert.Contains(lText, 'Uncommitted changes will be lost');
    // The local main branch is reset too, even when HEAD is elsewhere.
    RunFixtureGit(lGit, lRepo, ['checkout', '--force', '--detach', 'refs/remotes/origin/main']);
    lText := lForm.RealignConfirmationForTest(lStatus);
    Assert.Contains(lText, '2 local commits will be discarded');
    Assert.Contains(lText, 'no uncommitted changes');
  finally
    // Git marks object files read-only.
    for var lFile in TDirectory.GetFiles(lRepo, '*', TSearchOption.soAllDirectories) do
      SetFileAttributes(PChar(lFile), FILE_ATTRIBUTE_NORMAL);
    TDirectory.Delete(lRepo, True);
  end;
end;

procedure TUiFormTests.Realign_StopsWhenTheRepositoryDiffersFromTheConfirmation;
var
  g: TGarbos;
  lGit: TGitClient;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lState: TRealignState;
  lRoot, lRemote, lRepo, lOther, lTracked, lAdded, lText: string;

  procedure Configure(const aRepo: string);
  begin
    RunFixtureGit(lGit, aRepo, ['config', 'user.name', 'RepoPulse Test']);
    RunFixtureGit(lGit, aRepo, ['config', 'user.email', 'repopulse@example.invalid']);
    RunFixtureGit(lGit, aRepo, ['config', 'core.autocrlf', 'false']);
  end;

  function Head: string;
  begin
    Result := RunFixtureGit(lGit, lRepo, ['rev-parse', 'HEAD']);
  end;

  // Runs the confirmed action the way the form does and returns the log it produced.
  function Realign(const aState: TRealignState): string;
  var
    lRequest: TRepoActionRequest;
  begin
    lForm.SharedCacheForTest.StoreStatus(lStatus, '2026-12-05T10:00:00Z');
    lRequest := Default(TRepoActionRequest);
    lRequest.Action := TRepoAction.raFixSubmoduleMain;
    lRequest.ActionName := 'Realign';
    lRequest.RepoRoot := lRepo;
    lRequest.MatchedFolders := [lRepo];
    lRequest.Realign := aState;
    lForm.memLog.Clear;
    lForm.PerformActionForTest(lRequest);
    lForm.tmrUiTimer(nil);
    Result := lForm.memLog.Text;
  end;

  procedure AssertRefused(const aState: TRealignState; const aReason, aContent: string);
  var
    lBefore, lLog: string;
  begin
    lBefore := Head;
    lLog := Realign(aState);
    Assert.Contains(lLog, aReason);
    Assert.Contains(lLog, 'Nothing was reset');
    Assert.AreEqual(lBefore, Head, 'HEAD must stay');
    Assert.AreEqual(lBefore, RunFixtureGit(lGit, lRepo, ['rev-parse', 'refs/heads/main']), 'Branch must stay');
    Assert.AreEqual(aContent, TFile.ReadAllText(lTracked), 'Tracked file must stay');
  end;

begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseRealignGuard-' + TPath.GetRandomFileName);
  lRemote := TPath.Combine(lRoot, 'remote.git');
  lRepo := TPath.Combine(lRoot, 'work');
  lOther := TPath.Combine(lRoot, 'other');
  lTracked := TPath.Combine(lRepo, 'tracked.txt');
  lAdded := TPath.Combine(lRepo, 'added.txt');
  ForceDirectories(lRemote);
  ForceDirectories(lRepo);
  try
    GC(lGit, TGitClient.Create, g);
    RunFixtureGit(lGit, lRemote, ['init', '--bare', '--initial-branch=main']);
    RunFixtureGit(lGit, lRepo, ['init', '--initial-branch=main']);
    Configure(lRepo);
    TFile.WriteAllText(lTracked, 'published', TEncoding.ASCII);
    RunFixtureGit(lGit, lRepo, ['add', 'tracked.txt']);
    RunFixtureGit(lGit, lRepo, ['commit', '-m', 'published']);
    RunFixtureGit(lGit, lRepo, ['remote', 'add', 'origin', lRemote]);
    RunFixtureGit(lGit, lRepo, ['push', '-u', 'origin', 'main']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'local one']);
    RunFixtureGit(lGit, lRoot, ['clone', lRemote, lOther]);
    Configure(lOther);

    TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    lForm.SharedCacheForTest.SetInventory('fixture', [lRepo]);
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := lRepo;
    lStatus.Branch := 'main';
    lStatus.SubmoduleMainRemoteRef := 'origin/main';

    // A commit made after the confirmation.
    lState := lForm.ConfirmRealignForTest(lStatus, lText);
    Assert.Contains(lText, '1 local commit will be discarded');
    Assert.Contains(lText, 'no uncommitted changes');
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'local two']);
    AssertRefused(lState, 'changed after you confirmed', 'published');

    // A tracked edit made after the confirmation; the next confirmation states it.
    lState := lForm.ConfirmRealignForTest(lStatus, lText);
    TFile.WriteAllText(lTracked, 'edited', TEncoding.ASCII);
    AssertRefused(lState, 'changed after you confirmed', 'edited');
    lState := lForm.ConfirmRealignForTest(lStatus, lText);
    Assert.Contains(lText, '2 local commits will be discarded');
    Assert.Contains(lText, 'Uncommitted changes will be lost');

    // The remote is rewritten between the confirmation and the action.
    RunFixtureGit(lGit, lOther, ['commit', '--amend', '--allow-empty', '-m', 'rewritten']);
    RunFixtureGit(lGit, lOther, ['push', '--force', 'origin', 'main']);
    AssertRefused(lState, 'changed after you confirmed', 'edited');

    // An untracked file where the target commit has a tracked one.
    TFile.WriteAllText(TPath.Combine(lOther, 'added.txt'), 'remote', TEncoding.ASCII);
    RunFixtureGit(lGit, lOther, ['add', 'added.txt']);
    RunFixtureGit(lGit, lOther, ['commit', '-m', 'adds a file']);
    RunFixtureGit(lGit, lOther, ['push', 'origin', 'main']);
    RunFixtureGit(lGit, lRepo, ['fetch', 'origin']);
    TFile.WriteAllText(lAdded, 'precious', TEncoding.ASCII);
    lState := lForm.ConfirmRealignForTest(lStatus, lText);
    AssertRefused(lState, 'untracked file or folder "added.txt"', 'edited');
    Assert.AreEqual('precious', TFile.ReadAllText(lAdded));
    TFile.Delete(lAdded);

    // Unchanged inputs: Realign succeeds.
    lState := lForm.ConfirmRealignForTest(lStatus, lText);
    lText := Realign(lState);
    Assert.IsFalse(lText.Contains('Nothing was reset'), lText);
    Assert.AreEqual(RunFixtureGit(lGit, lOther, ['rev-parse', 'HEAD']), Head);
    Assert.AreEqual('main', RunFixtureGit(lGit, lRepo, ['rev-parse', '--abbrev-ref', 'HEAD']));
    Assert.AreEqual('origin/main', RunFixtureGit(lGit, lRepo, ['rev-parse', '--abbrev-ref', 'main@{upstream}']));
    Assert.AreEqual('published', TFile.ReadAllText(lTracked));
    Assert.AreEqual('remote', TFile.ReadAllText(lAdded));
  finally
    g.Clear;
    TTestMainForm.CachePathForTest := '';
    // Git marks object files read-only.
    for var lFile in TDirectory.GetFiles(lRoot, '*', TSearchOption.soAllDirectories) do
      SetFileAttributes(PChar(lFile), FILE_ATTRIBUTE_NORMAL);
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.Realign_KeepsUntrackedContentBehindATrackedPath(const aPath, aPrecious: string);
var
  g: TGarbos;
  lGit: TGitClient;
  lState: TRealignState;
  lRoot, lRemote, lRepo, lNested, lPrecious, lHead, lError: string;

  procedure Configure(const aRepo: string);
  begin
    RunFixtureGit(lGit, aRepo, ['config', 'user.name', 'RepoPulse Test']);
    RunFixtureGit(lGit, aRepo, ['config', 'user.email', 'repopulse@example.invalid']);
    RunFixtureGit(lGit, aRepo, ['config', 'core.autocrlf', 'false']);
  end;

begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseRealignPath-' + TPath.GetRandomFileName);
  lRemote := TPath.Combine(lRoot, 'remote.git');
  lRepo := TPath.Combine(lRoot, 'work');
  lNested := TPath.Combine(lRepo, 'm');
  lPrecious := TPath.Combine(lRepo, aPrecious);
  ForceDirectories(lRemote);
  ForceDirectories(TPath.Combine(lRepo, 'd'));
  try
    GC(lGit, TGitClient.Create, g);
    RunFixtureGit(lGit, lRemote, ['init', '--bare', '--initial-branch=main']);
    RunFixtureGit(lGit, lRepo, ['init', '--initial-branch=main']);
    Configure(lRepo);
    TFile.WriteAllText(TPath.Combine(lRepo, '.gitignore'), '*.log', TEncoding.ASCII);
    TFile.WriteAllText(TPath.Combine(lRepo, 'a.txt'), 'published', TEncoding.ASCII);
    TFile.WriteAllText(CombinePath([lRepo, 'd', 'f.txt']), 'published', TEncoding.ASCII);
    ForceDirectories(CombinePath([lRepo, 'n', 'd']));
    TFile.WriteAllText(CombinePath([lRepo, 'n', 'd', 'f.txt']), 'published', TEncoding.ASCII);
    TFile.WriteAllText(lNested, 'published', TEncoding.ASCII);
    TFile.WriteAllText(TPath.Combine(lRepo, 'h.txt'), 'published', TEncoding.ASCII);
    RunFixtureGit(lGit, lRepo, ['add', '.']);
    RunFixtureGit(lGit, lRepo, ['commit', '-m', 'published']);
    RunFixtureGit(lGit, lRepo, ['remote', 'add', 'origin', lRemote]);
    RunFixtureGit(lGit, lRepo, ['push', '-u', 'origin', 'main']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'local']);

    if aPath = 'a.txt' then
    begin
      TFile.Delete(TPath.Combine(lRepo, 'a.txt'));
      ForceDirectories(TPath.Combine(lRepo, 'a.txt'));
    end else if aPath = 'd' then
    begin
      TDirectory.Delete(TPath.Combine(lRepo, 'd'), True);
    end else if aPath = 'n/d' then
    begin
      TDirectory.Delete(CombinePath([lRepo, 'n', 'd']), True);
    end else if aPath = 'h.txt' then
    begin
      // Git status says nothing about this path any more.
      RunFixtureGit(lGit, lRepo, ['update-index', '--assume-unchanged', 'h.txt']);
      TFile.Delete(TPath.Combine(lRepo, 'h.txt'));
      ForceDirectories(TPath.Combine(lRepo, 'h.txt'));
    end else begin
      // A clean nested repository: its ignored file does not show in the status of either repository.
      RunFixtureGit(lGit, lRepo, ['rm', '--quiet', 'm']);
      ForceDirectories(lNested);
      RunFixtureGit(lGit, lNested, ['init', '--initial-branch=main']);
      Configure(lNested);
      TFile.WriteAllText(TPath.Combine(lNested, '.gitignore'), '*.log', TEncoding.ASCII);
      RunFixtureGit(lGit, lNested, ['add', '.gitignore']);
      RunFixtureGit(lGit, lNested, ['commit', '-m', 'nested']);
      RunFixtureGit(lGit, lRepo, ['add', 'm']);
      RunFixtureGit(lGit, lRepo, ['commit', '-m', 'm becomes a submodule']);
    end;
    TFile.WriteAllText(lPrecious, 'precious', TEncoding.ASCII);

    lHead := RunFixtureGit(lGit, lRepo, ['rev-parse', 'HEAD']);
    Assert.IsTrue(lGit.TryReadRealignState(lRepo, 'origin/main', lState, lError), lError);
    Assert.IsFalse(lGit.TryRealignConfirmed(lRepo, lState, lError), 'Realign must refuse');
    Assert.Contains(lError, 'untracked file or folder "' + aPath + '"');
    Assert.Contains(lError, 'Nothing was reset');
    Assert.AreEqual(lHead, RunFixtureGit(lGit, lRepo, ['rev-parse', 'HEAD']), 'HEAD must stay');
    Assert.AreEqual(lHead, RunFixtureGit(lGit, lRepo, ['rev-parse', 'refs/heads/main']), 'Branch must stay');
    Assert.AreEqual('precious', TFile.ReadAllText(lPrecious));
  finally
    // Git marks object files read-only.
    for var lFile in TDirectory.GetFiles(lRoot, '*', TSearchOption.soAllDirectories) do
      SetFileAttributes(PChar(lFile), FILE_ATTRIBUTE_NORMAL);
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.BadgeColours_HighContrastUsesSystemPairs(const aAlert, aSelected: Boolean);
var
  lColors: TBadgeColors;
  lBack, lText: TColor;
begin
  lBack := clWindow;
  lText := clWindowText;
  if aSelected then
  begin
    lBack := clHighlight;
    lText := clHighlightText;
  end;
  lColors := BadgeColors(True, aAlert, aSelected);
  Assert.AreEqual(Integer(lBack), Integer(lColors.Background));
  Assert.AreEqual(Integer(lText), Integer(lColors.Text));
  // Fills stay the system pair; the border (and the text marker) set an alert apart.
  if aAlert then
    Assert.AreEqual(Integer(lText), Integer(lColors.Border), 'Alert border must be visible')
  else
    Assert.AreEqual(Integer(lBack), Integer(lColors.Border), 'Neutral badge has no visible border');
end;

procedure TUiFormTests.BadgeColours_OrdinaryThemeKeepsReadableDistinctFills(const aSelected: Boolean);
var
  lAlert, lNeutral: TBadgeColors;
begin
  lAlert := BadgeColors(False, True, aSelected);
  lNeutral := BadgeColors(False, False, aSelected);
  // Explicit RGB pairs: a system text colour on a fixed fill is exactly the defect.
  Assert.IsTrue((Integer(lAlert.Background) >= 0) and (Integer(lAlert.Text) >= 0), 'Alert pair');
  Assert.IsTrue((Integer(lNeutral.Background) >= 0) and (Integer(lNeutral.Text) >= 0), 'Neutral pair');
  Assert.IsTrue(ContrastRatio(lAlert.Text, lAlert.Background) >= 4.5, 'Alert contrast');
  Assert.IsTrue(ContrastRatio(lNeutral.Text, lNeutral.Background) >= 4.5, 'Neutral contrast');
  Assert.AreNotEqual(Integer(lAlert.Background), Integer(lNeutral.Background));
  Assert.IsTrue(Abs(ContrastRatio(clBlack, clWhite) - 21) < 0.01, 'Contrast formula');
  if aSelected then
    Assert.AreEqual(Integer(clHighlightText), Integer(lAlert.Border), 'Badge edge must show on the highlight');
end;

procedure TUiFormTests.BadgeText_HighContrastMarksOnlyAlerts;
var
  lBadge: TRepoBadge;
begin
  lBadge.Caption := 'Behind: 1';
  lBadge.Alert := True;
  Assert.AreEqual('! Behind: 1', BadgePaintText(lBadge, True));
  Assert.AreEqual('Behind: 1', BadgePaintText(lBadge, False));
  lBadge.Alert := False;
  Assert.AreEqual('Behind: 1', BadgePaintText(lBadge, True));
end;

procedure TUiFormTests.CheckColourPairs(const aControl: TControl; const aBackground: TColor;
  const aProblems: TStrings; var aChecked: Integer);
var
  lAccess: TControlAccess;
  lBackground, lText: TColor;
  i: Integer;
begin
  // The folder frame is owned and tested separately; native status and tree controls paint themselves.
  if aControl is TFolderTreeFrame then
    Exit;
  lAccess := TControlAccess(aControl);
  lBackground := aBackground;
  if (aControl is TCustomForm) or (aControl is TCustomPanel) or (aControl is TCustomStaticText) or
    (aControl is TCustomEdit) or (aControl is TCustomCombo) then
  begin
    if not ((aControl is TCustomStaticText) and lAccess.ParentColor) then
      lBackground := lAccess.Color;
    lText := lAccess.Font.Color;
    Inc(aChecked);
    if not (((lBackground = clWindow) and (lText = clWindowText)) or
      ((lBackground = clBtnFace) and (lText = clBtnText))) then
      aProblems.Add(Format('%s: %s on %s', [aControl.Name, ColorToString(lText), ColorToString(lBackground)]));
  end;
  if aControl is TWinControl then
    for i := 0 to TWinControl(aControl).ControlCount - 1 do
      CheckColourPairs(TWinControl(aControl).Controls[i], lBackground, aProblems, aChecked);
end;

procedure TUiFormTests.Colours_PairEveryBackgroundWithItsTextColour(const aForm: Integer);
var
  g: TGarbos;
  lForm: TCustomForm;
  lProblems: TStringList;
  lChecked: Integer;
begin
  case aForm of
    0: GC(lForm, TTestMainForm.Create(nil), g);
    1: GC(lForm, TfrmScanPathsDialog.Create(nil), g);
    2: GC(lForm, TRepositoryExclusionsDialog.Create(nil), g);
    3: GC(lForm, TfrmStatusFilterHelp.Create(nil), g);
  else
    GC(lForm, TfrmTextDetailsDialog.Create(nil), g);
  end;
  GC(lProblems, TStringList.Create, g);
  lChecked := 0;
  CheckColourPairs(lForm, clWindow, lProblems, lChecked);
  Assert.IsTrue(lChecked > 1, 'The form tree must have been walked');
  Assert.AreEqual('', Trim(lProblems.Text));
end;

procedure TUiFormTests.Dfm_FilesContainNoTLabel;
var
  lFiles: TArray<string>;
  lFile: string;
begin
  lFiles := TDirectory.GetFiles(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\src'), '*.dfm');
  Assert.IsTrue(Length(lFiles) >= 5, 'The form definitions must be found');
  for lFile in lFiles do
    Assert.IsFalse(TFile.ReadAllText(lFile).Contains(': TLabel'),
      'Static captions must be TStaticText: ' + ExtractFileName(lFile));
end;

procedure TUiFormTests.AssertPullProjection(const aStatus: TRepoStatus; const aPullable: Boolean);
var
  g: TGarbos;
  lModel: TRepoListModel;
begin
  GC(lModel, TRepoListModel.Create, g);
  lModel.AddOrUpdate(aStatus, 'fixture');
  Assert.AreEqual(1, lModel.FilterCount(TRepoListFilter.rlfBehindOnly), 'Behind, not ahead');
  Assert.AreEqual(Integer(Ord(aPullable)), lModel.FilterCount(TRepoListFilter.rlfReadyToPull), 'Safe pull');
  lModel.SetFilter(TRepoListFilter.rlfAll);
  Assert.AreEqual(Integer(Ord(aPullable)), Integer(Length(lModel.VisibleActionRoots(TRepoListAction.rlaPull))), 'Pull all');
end;

procedure TUiFormTests.AssertNoPushOffered(const aStatus: TRepoStatus);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lPullGlyph, lPushGlyph: Boolean;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.FinishStartupForTest;
  lForm.AddStatusForTest(aStatus);
  lForm.FocusRootAfterRefreshForTest(aStatus.RepoRoot);
  lForm.RepoActionsPopup(nil);
  lForm.GlyphsForTest(aStatus, lPullGlyph, lPushGlyph);
  Assert.IsFalse(lPushGlyph, 'Push glyph');
  Assert.IsFalse(lForm.miRepoPush.Enabled, 'Popup Push');
  Assert.IsFalse(lForm.btnPushVisible.Enabled, 'Push all');
end;

procedure TUiFormTests.FetchFailed_KeepsTheLocallyComputedSyncBadges(const aAhead, aBehind: Integer;
  const aExpected: string);
var
  lBadge: TRepoBadge;
  lItem: TRepoListItem;
  lText: string;
begin
  lItem := Default(TRepoListItem);
  lItem.State := TRepoListItemState.rlisReady;
  lItem.Status.Branch := 'main';
  lItem.Status.HasOrigin := True;
  lItem.Status.Upstream := 'origin/main';
  lItem.Status.FetchFailed := True;
  lItem.Status.Ahead := aAhead;
  lItem.Status.Behind := aBehind;
  lItem.Status.SubmoduleMainRemoteRef := 'origin/main';
  lItem.Status.SubmoduleNeedsMainFastForward := (aAhead > 0) and (aBehind > 0);
  lText := '';
  for lBadge in BuildRepoBadges(lItem) do
    lText := lText + '[' + lBadge.Caption + ']';
  // A semicolon stands for the comma that would split the test case values.
  Assert.AreEqual('[Branch: main][Fetch failed]' + aExpected.Replace(';', ','), lText);
end;

procedure TTestMainForm.InvalidateRepositoryColors;
begin
  inherited;
  Inc(fColorInvalidations);
end;

procedure TUiFormTests.SystemColourMessages_RepaintTheRepositoryList(const aMessage: Integer);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lStatus := Default(TRepoStatus);
  lStatus.RepoRoot := 'C:\Repositories\Repaint';
  lStatus.HasProblem := True;
  lForm.AddStatusForTest(lStatus);
  lForm.FocusRootAfterRefreshForTest(lStatus.RepoRoot);
  // Observe the explicit repaint request independently of desktop visibility.
  lForm.fColorInvalidations := 0;
  // Sent to this form only; the machine's colours and contrast theme stay as they are.
  SendMessage(lForm.Handle, aMessage, 0, 0);
  Assert.AreEqual(1, lForm.fColorInvalidations, 'The list must repaint');
  // Colours stay symbolic system colours, so the repaint reads their current values.
  Assert.AreEqual(Integer(clWindow), Integer(BadgeColors(True, True, False).Background));
  Assert.AreEqual(Integer(clWindowText), Integer(BadgeColors(True, True, False).Text));
end;

procedure TUiFormTests.CollectOwnerDrawnButtons(const aControl: TControl; const aProblems: TStrings;
  var aChecked: Integer);
const
  cButtonTypeMask = $0F;
var
  i: Integer;
begin
  if aControl is TFolderTreeFrame then
    Exit;
  if aControl is TButtonControl then
  begin
    if not ((aControl is TCheckBox) or (aControl is TRadioButton)) then
    begin
      Inc(aChecked);
      if (aControl.ClassName <> 'TButton') or
        ((GetWindowLong(TWinControl(aControl).Handle, GWL_STYLE) and cButtonTypeMask) = BS_OWNERDRAW) then
        aProblems.Add(aControl.Name + ': ' + aControl.ClassName);
    end;
  end;
  if aControl is TWinControl then
    for i := 0 to TWinControl(aControl).ControlCount - 1 do
      CollectOwnerDrawnButtons(TWinControl(aControl).Controls[i], aProblems, aChecked);
end;

procedure TUiFormTests.PullAndPush_NeedATrackingUpstreamNotOnlyAComparisonRef;
var
  g: TGarbos;
  lGit: TGitClient;
  lCache: TRepoCache;
  lQueue: TUiEventQueue;
  lScanner: TRepoScanner;
  lRequest: TRepoAnalysisRequest;
  lItem: TRepoListItem;
  lRoot, lRemote, lRepo, lPath, lError: string;

  procedure Analyze(const aAhead, aBehind: Integer);
  var
    lResult: TRepoOperationResult;
  begin
    lResult := lScanner.AnalyzeRepositories(lRequest, lQueue, nil, 1);
    Assert.IsTrue(lResult.Succeeded, lResult.Error);
    lItem := Default(TRepoListItem);
    lItem.State := TRepoListItemState.rlisReady;
    Assert.IsTrue(lCache.TryGetStatus(lRepo, lItem.Status));
    Assert.AreEqual(aAhead, lItem.Status.Ahead, 'Fixture ahead count');
    Assert.AreEqual(aBehind, lItem.Status.Behind, 'Fixture behind count');
  end;

begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseUpstream-' + TPath.GetRandomFileName);
  lRemote := TPath.Combine(lRoot, 'remote.git');
  lRepo := TPath.Combine(lRoot, 'work');
  lPath := TPath.Combine(lRoot, 'cache.json');
  ForceDirectories(lRemote);
  ForceDirectories(lRepo);
  try
    GC(lGit, TGitClient.Create, g);
    RunFixtureGit(lGit, lRemote, ['init', '--bare', '--initial-branch=main']);
    RunFixtureGit(lGit, lRepo, ['init', '--initial-branch=main']);
    RunFixtureGit(lGit, lRepo, ['config', 'user.name', 'RepoPulse Test']);
    RunFixtureGit(lGit, lRepo, ['config', 'user.email', 'repopulse@example.invalid']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'published']);
    RunFixtureGit(lGit, lRepo, ['remote', 'add', 'origin', lRemote]);
    RunFixtureGit(lGit, lRepo, ['push', '-u', 'origin', 'main']);
    RunFixtureGit(lGit, lRepo, ['remote', 'set-head', 'origin', 'main']);
    // A new local branch: the scanner compares it with origin/main, but plain "git push" refuses it.
    RunFixtureGit(lGit, lRepo, ['checkout', '-b', 'feature']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'local']);
    GC(lCache, TRepoCache.Create, g);
    Assert.IsTrue(lCache.EnsureLoaded(lPath, lError), lError);
    lCache.SetInventory('', [lRepo]);
    GC(lQueue, TUiEventQueue.Create, g);
    GC(lScanner, TRepoScanner.Create(lGit, lCache, lPath), g);
    lRequest := Default(TRepoAnalysisRequest);
    lRequest.RepoRoots := [lRepo];
    lRequest.ThrottleLimit := 1;
    lRequest.CacheTtlSeconds := 3600;
    Analyze(1, 0);
    Assert.IsFalse(TRepoListModel.AllowsAction(lItem, TRepoListAction.rlaPush), 'No upstream, no Push');
    RunFixtureGit(lGit, lRepo, ['push', '-u', 'origin', 'feature']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'next']);
    Analyze(1, 0);
    Assert.IsTrue(TRepoListModel.AllowsAction(lItem, TRepoListAction.rlaPush), 'Tracked branch can Push');
    // A local branch one commit behind origin/main: plain "git pull" has nothing to pull from.
    RunFixtureGit(lGit, lRepo, ['checkout', 'main']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'second']);
    RunFixtureGit(lGit, lRepo, ['push']);
    RunFixtureGit(lGit, lRepo, ['checkout', '--no-track', '-b', 'old', 'HEAD~1']);
    Analyze(0, 1);
    Assert.IsFalse(TRepoListModel.AllowsAction(lItem, TRepoListAction.rlaPull), 'No upstream, no Pull');
    AssertPullProjection(lItem.Status, False);
    // Detached heads pull from an explicit remote branch (RP-033).
    RunFixtureGit(lGit, lRepo, ['checkout', '--detach']);
    Analyze(0, 1);
    Assert.IsTrue(TRepoListModel.AllowsAction(lItem, TRepoListAction.rlaPull), 'Detached and behind can Pull');
    AssertPullProjection(lItem.Status, True);
    // A branch named unlike its upstream: "git push" refuses it under push.default=simple.
    RunFixtureGit(lGit, lRepo, ['config', 'push.default', 'simple']);
    RunFixtureGit(lGit, lRepo, ['checkout', '-b', 'topic', '--track', 'origin/main']);
    RunFixtureGit(lGit, lRepo, ['commit', '--allow-empty', '-m', 'topic work']);
    Analyze(1, 0);
    Assert.AreEqual('origin/main', lItem.Status.Upstream);
    Assert.IsFalse(lItem.Status.UpstreamIsFallback, 'The fixture upstream is a real tracking upstream');
    Assert.IsFalse(lGit.TryPush(lRepo, lError), 'The fixture must be a push that Git refuses');
    AssertNoPushOffered(lItem.Status);
  finally
    g.Clear;
    // Git marks object files read-only.
    for var lFile in TDirectory.GetFiles(lRoot, '*', TSearchOption.soAllDirectories) do
      SetFileAttributes(PChar(lFile), FILE_ATTRIBUTE_NORMAL);
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.RepositoryPopup_OffersLastOperationErrors;
var
  lForm: TfrmMain;
  lPullErrorItem: TComponent;
  lPushErrorItem: TComponent;
begin
  lForm := TfrmMain.Create(nil);
  try
    lPullErrorItem := lForm.FindComponent('miRepoLastPullError');
    lPushErrorItem := lForm.FindComponent('miRepoLastPushError');
    Assert.IsNotNull(lPullErrorItem);
    Assert.IsNotNull(lPushErrorItem);
    Assert.AreEqual('TMenuItem', lPullErrorItem.ClassName);
    Assert.AreEqual('TMenuItem', lPushErrorItem.ClassName);
    Assert.IsTrue(Assigned(TMenuItem(lPullErrorItem).OnClick));
    Assert.IsTrue(Assigned(TMenuItem(lPushErrorItem).OnClick));
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.RepositoryPopup_ShowsFullScanErrorAndRecoveryPreservesActionError;
var
  lEvent: TUiEvent;
  lForm: TTestMainForm;
  lScanErrorItem: TComponent;
  lStatus: TRepoStatus;
  lText: string;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := 'C:\Repositories\Scan Failure';
    lStatus.Branch := '(unknown)';
    lStatus.ScanFailed := True;
    lStatus.ScanError := 'fatal: invalid index'#13#10'full diagnostic detail';
    lStatus.HasProblem := True;
    lForm.AddStatusForTest(lStatus);

    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekActionResult;
    lEvent.ActionIsBulk := True;
    lEvent.ActionSucceeded := False;
    lEvent.RepoRoot := lStatus.RepoRoot;
    lEvent.ActionTag := Ord(TRepoAction.raPull);
    lEvent.ActionError := 'pull diagnostic';
    lForm.HandleEventForTest(lEvent);

    lForm.RepoActionsPopup(nil);
    lScanErrorItem := lForm.FindComponent('miRepoLastScanError');
    Assert.IsNotNull(lScanErrorItem);
    if lScanErrorItem = nil then
      Exit;
    Assert.IsTrue(TMenuItem(lScanErrorItem).Visible);
    Assert.IsTrue(Assigned(TMenuItem(lScanErrorItem).OnClick));
    TMenuItem(lScanErrorItem).Click;
    Assert.AreEqual(1, lForm.fImmediateErrorCount);
    Assert.AreEqual(lStatus.ScanError, lForm.fLastDialogText);

    lStatus.Branch := 'main';
    lStatus.HasOrigin := True;
    lStatus.Upstream := 'origin/main';
    lStatus.ScanFailed := False;
    lStatus.ScanError := '';
    lStatus.HasProblem := False;
    lForm.AddStatusForTest(lStatus);
    lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];
    Assert.Contains(lText, 'Pull failed');
    Assert.IsFalse(lText.Contains('Analysis failed'));
    lForm.RepoActionsPopup(nil);
    Assert.IsFalse(TMenuItem(lScanErrorItem).Visible);
    Assert.IsTrue(lForm.miRepoLastPullError.Visible);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.DetailsDialog_IsScrollableCopyableAndEscapeCloseable;
var
  lCloseButton: TButton;
  lCopyButton: TButton;
  lDetailsMemo: TMemo;
  lDialog: TCustomForm;
  lFormClass: TPersistentClass;
begin
  lFormClass := GetClass('TfrmTextDetailsDialog');
  Assert.IsNotNull(lFormClass);
  lDialog := TFormClass(lFormClass).Create(nil);
  try
    Assert.AreEqual(TFormBorderStyle.bsSizeable, lDialog.BorderStyle);
    Assert.IsTrue(lDialog.KeyPreview);
    lDetailsMemo := lDialog.FindComponent('memDetails') as TMemo;
    lCopyButton := lDialog.FindComponent('btnCopy') as TButton;
    lCloseButton := lDialog.FindComponent('btnClose') as TButton;
    Assert.IsNotNull(lDetailsMemo);
    Assert.IsTrue(lDetailsMemo.ReadOnly);
    Assert.AreEqual(System.UITypes.TScrollStyle.ssBoth, lDetailsMemo.ScrollBars);
    Assert.IsNotNull(lCopyButton);
    Assert.IsTrue(Assigned(lCopyButton.OnClick));
    Assert.IsNotNull(lCloseButton);
    Assert.IsTrue(lCloseButton.Cancel);
  finally
    lDialog.Free;
  end;
end;

procedure TUiFormTests.DialogButtons_UseSharedSvgGlyphs;
var
  lCopyButton: TButton;
  lDetailsCloseButton: TButton;
  lDetailsForm: TCustomForm;
  lDetailsImages: TVirtualImageList;
  lFormClass: TPersistentClass;
  lHelpCloseButton: TButton;
  lHelpForm: TCustomForm;
  lHelpImages: TVirtualImageList;
begin
  lFormClass := GetClass('TfrmTextDetailsDialog');
  Assert.IsNotNull(lFormClass);
  lDetailsForm := TFormClass(lFormClass).Create(nil);
  try
    lFormClass := GetClass('TfrmStatusFilterHelp');
    Assert.IsNotNull(lFormClass);
    lHelpForm := TFormClass(lFormClass).Create(nil);
    try
      lCopyButton := lDetailsForm.FindComponent('btnCopy') as TButton;
      lDetailsCloseButton := lDetailsForm.FindComponent('btnClose') as TButton;
      lHelpCloseButton := lHelpForm.FindComponent('btnClose') as TButton;
      Assert.IsNotNull(lCopyButton.Images);
      Assert.IsNotNull(lDetailsCloseButton.Images);
      Assert.IsNotNull(lHelpCloseButton.Images);
      Assert.AreSame(lCopyButton.Images, lDetailsCloseButton.Images);
      lDetailsImages := lDetailsCloseButton.Images as TVirtualImageList;
      lHelpImages := lHelpCloseButton.Images as TVirtualImageList;
      Assert.AreEqual(lDetailsImages.GetIndexByName('copy'), lCopyButton.ImageIndex);
      Assert.AreEqual(lDetailsImages.GetIndexByName('close'), lDetailsCloseButton.ImageIndex);
      Assert.AreEqual(lHelpImages.GetIndexByName('close'), lHelpCloseButton.ImageIndex);
      Assert.AreEqual(lDetailsCloseButton.ImageIndex, lHelpCloseButton.ImageIndex);
      Assert.AreEqual(20, lDetailsImages.Width);
      Assert.AreEqual(20, lHelpImages.Width);
    finally
      lHelpForm.Free;
    end;
  finally
    lDetailsForm.Free;
  end;
end;

procedure TUiFormTests.BulkActionFailures_AreSummarizedWithoutIntermediateDialogs;
var
  lEvent: TUiEvent;
  lForm: TTestMainForm;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekProgressStart;
    lEvent.ProgressMode := TProgressMode.pmDeterminate;
    lEvent.ProgressMax := 2;
    lEvent.ActionTag := Ord(TRepoAction.raPull);
    lEvent.Text := 'Pulling 0 of 2 repositories...';
    lForm.HandleEventForTest(lEvent);

    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekActionResult;
    lEvent.ActionTag := Ord(TRepoAction.raPull);
    lEvent.ActionIsBulk := True;
    lEvent.ActionSucceeded := False;
    lEvent.RepoRoot := 'C:\Repo A';
    lEvent.ActionError := 'fatal: first' + sLineBreak + 'secondary A';
    lForm.HandleEventForTest(lEvent);
    lEvent.RepoRoot := 'C:\Repo B';
    lEvent.ActionError := sLineBreak + 'denied' + sLineBreak + 'secondary B';
    lForm.HandleEventForTest(lEvent);

    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekProgressEnd;
    lEvent.ActionTag := Ord(TRepoAction.raPull);
    lEvent.Text := 'Pull finished for 2 repositories.';
    lForm.HandleEventForTest(lEvent);

    Assert.AreEqual(0, lForm.fImmediateErrorCount);
    Assert.AreEqual(1, lForm.fBulkSummaryCount);
    Assert.Contains(lForm.fLastDialogCaption, 'Pull');
    Assert.Contains(lForm.fLastDialogText, 'C:\Repo A: fatal: first');
    Assert.Contains(lForm.fLastDialogText, 'C:\Repo B: denied');
    Assert.IsFalse(lForm.fLastDialogText.Contains('secondary'));
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.ActionFailureState_PersistsAcrossRescanAndClearsIndependently;
var
  lEvent: TUiEvent;
  lForm: TTestMainForm;
  lStatus: TRepoStatus;
  lText: string;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lStatus := Default(TRepoStatus);
    lStatus.RepoRoot := 'C:\Repositories\Action State';
    lStatus.Branch := 'main';
    lStatus.HasOrigin := True;
    lStatus.Upstream := 'origin/main';
    lStatus.HasProblem := False;
    lForm.AddStatusForTest(lStatus);

    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekActionResult;
    lEvent.ActionIsBulk := True;
    lEvent.ActionSucceeded := False;
    lEvent.RepoRoot := lStatus.RepoRoot;
    lEvent.ActionTag := Ord(TRepoAction.raPull);
    lEvent.ActionError := 'pull failed in test';
    lForm.HandleEventForTest(lEvent);
    lEvent.ActionTag := Ord(TRepoAction.raPush);
    lEvent.ActionError := 'push failed in test';
    lForm.HandleEventForTest(lEvent);

    lForm.AddStatusForTest(lStatus);
    lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];
    Assert.Contains(lText, 'Pull failed');
    Assert.Contains(lText, 'Push failed');
    lForm.RepoActionsPopup(nil);
    Assert.IsTrue(lForm.miRepoLastPullError.Visible);
    Assert.IsTrue(lForm.miRepoLastPushError.Visible);

    lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfAll);
    lForm.cboStatusFilterChange(nil);
    lEvent.ActionTag := Ord(TRepoAction.raPull);
    lEvent.ActionSucceeded := True;
    lEvent.ActionError := '';
    lForm.HandleEventForTest(lEvent);
    lForm.AddStatusForTest(lStatus);
    lText := lForm.RepoTree.Text[lForm.RepoTree.GetFirst, 0];
    Assert.IsFalse(lText.Contains('Pull failed'));
    Assert.Contains(lText, 'Push failed');
    lForm.RepoActionsPopup(nil);
    Assert.IsFalse(lForm.miRepoLastPullError.Visible);
    Assert.IsTrue(lForm.miRepoLastPushError.Visible);

    lEvent.ActionTag := Ord(TRepoAction.raPush);
    lForm.HandleEventForTest(lEvent);
    lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfAttention);
    lForm.cboStatusFilterChange(nil);
    Assert.AreEqual(Cardinal(0), lForm.RepoTree.RootNodeCount);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.SingleActionFailure_ShowsImmediateDialog;
var
  lEvent: TUiEvent;
  lForm: TTestMainForm;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekActionResult;
    lEvent.ActionTag := Ord(TRepoAction.raPush);
    lEvent.ActionSucceeded := False;
    lEvent.RepoRoot := 'C:\Repo';
    lEvent.ActionError := 'push failed';

    lForm.HandleEventForTest(lEvent);

    Assert.AreEqual(1, lForm.fImmediateErrorCount);
    Assert.AreEqual(0, lForm.fBulkSummaryCount);
    Assert.Contains(lForm.fLastDialogCaption, 'Push');
    Assert.AreEqual(lEvent.ActionError, lForm.fLastDialogText);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.SearchFilter_HasMnemonicAndHelpButton;
var
  lForm: TfrmMain;
  lHelp: TComponent;
begin
  lForm := TfrmMain.Create(nil);
  try
    Assert.AreEqual('Search &Filter', lForm.lblTargetName.Caption);
    Assert.AreSame(lForm.cboTargetName, lForm.lblTargetName.FocusControl);
    lHelp := lForm.FindComponent('btnFilterHelp');
    Assert.IsNotNull(lHelp);
    Assert.AreEqual('TButton', lHelp.ClassName);
    Assert.AreEqual('?', TButton(lHelp).Caption);
    Assert.IsTrue(Assigned(TButton(lHelp).OnClick));
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.SearchFilter_ShowsMatchedAndDiscoveredCounts;
var
  lForm: TTestMainForm;
begin
  lForm := TTestMainForm.Create(nil);
  try
    lForm.cboTargetName.Text := 'alpha !archive';
    lForm.SetSearchFilterCounts(30, 600, True);
    Assert.AreEqual('Search &Filter (30 of 600)', lForm.lblTargetName.Caption);

    lForm.cboTargetName.Text := '';
    lForm.SetSearchFilterCounts(30, 600, True);
    Assert.AreEqual('Search &Filter', lForm.lblTargetName.Caption);

    lForm.cboTargetName.Text := '*';
    lForm.SetSearchFilterCounts(0, 0, False);
    Assert.AreEqual('Search &Filter', lForm.lblTargetName.Caption);
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.StatusFilter_OffersActionableStatesAndHelp;
var
  lForm: TfrmMain;
  lHelp: TComponent;
begin
  lForm := TfrmMain.Create(nil);
  try
    Assert.AreEqual(13, lForm.cboStatusFilter.Items.Count);
    Assert.AreEqual('Needs attention (0)', lForm.cboStatusFilter.Items[0]);
    Assert.AreEqual('Operation failed (0)', lForm.cboStatusFilter.Items[1]);
    Assert.AreEqual('Analysis failed (0)', lForm.cboStatusFilter.Items[2]);
    Assert.AreEqual('Unrelated history (0)', lForm.cboStatusFilter.Items[3]);
    Assert.AreEqual('Safe pull: no local changes and behind (0)', lForm.cboStatusFilter.Items[4]);
    Assert.AreEqual('Behind, not ahead (0)', lForm.cboStatusFilter.Items[5]);
    Assert.AreEqual('Diverged (0)', lForm.cboStatusFilter.Items[6]);
    Assert.AreEqual('Ahead, not behind (0)', lForm.cboStatusFilter.Items[7]);
    Assert.AreEqual('Dirty (0)', lForm.cboStatusFilter.Items[8]);
    Assert.AreEqual('Detached (0)', lForm.cboStatusFilter.Items[9]);
    Assert.AreEqual('No issues (0)', lForm.cboStatusFilter.Items[10]);
    Assert.AreEqual('All (0)', lForm.cboStatusFilter.Items[11]);
    Assert.AreEqual('Not analyzed (0)', lForm.cboStatusFilter.Items[12]);
    lHelp := lForm.FindComponent('btnStatusFilterHelp');
    Assert.IsNotNull(lHelp);
    Assert.AreEqual('TButton', lHelp.ClassName);
    Assert.AreEqual('?', TButton(lHelp).Caption);
    Assert.IsTrue(Assigned(TButton(lHelp).OnClick));
  finally
    lForm.Free;
  end;
end;

procedure TUiFormTests.StatusFilterHelp_IsModalReadyAndExplainsEveryState;
var
  lCloseButton: TButton;
  lFormClass: TPersistentClass;
  lHelpForm: TCustomForm;
  lHelpMemo: TMemo;
begin
  lFormClass := GetClass('TfrmStatusFilterHelp');
  Assert.IsNotNull(lFormClass);
  lHelpForm := TFormClass(lFormClass).Create(nil);
  try
    Assert.AreEqual(TFormBorderStyle.bsDialog, lHelpForm.BorderStyle);
    Assert.IsTrue(lHelpForm.KeyPreview);
    lHelpMemo := lHelpForm.FindComponent('memStatusFilterHelp') as TMemo;
    lCloseButton := lHelpForm.FindComponent('btnClose') as TButton;
    Assert.IsNotNull(lHelpMemo);
    Assert.IsTrue(lHelpMemo.ReadOnly);
    Assert.Contains(lHelpMemo.Text, 'Needs attention');
    Assert.Contains(lHelpMemo.Text, 'Operation failed');
    Assert.Contains(lHelpMemo.Text, 'Analysis failed');
    Assert.Contains(lHelpMemo.Text, 'Unrelated history');
    Assert.Contains(lHelpMemo.Text, 'no common ancestor');
    Assert.Contains(lHelpMemo.Text, 'Pull all');
    Assert.Contains(lHelpMemo.Text, 'Safe pull: no local changes and behind');
    Assert.Contains(lHelpMemo.Text, 'Behind, not ahead');
    Assert.Contains(lHelpMemo.Text, 'includes dirty and detached repositories');
    Assert.Contains(lHelpMemo.Text, 'Diverged');
    Assert.Contains(lHelpMemo.Text, 'Ahead, not behind');
    Assert.Contains(lHelpMemo.Text, 'Dirty');
    Assert.Contains(lHelpMemo.Text, 'Detached');
    Assert.Contains(lHelpMemo.Text, 'No issues');
    Assert.Contains(lHelpMemo.Text, 'All');
    Assert.Contains(lHelpMemo.Text, 'Not analyzed');
    Assert.IsNotNull(lCloseButton);
    Assert.IsTrue(lCloseButton.Cancel);
  finally
    lHelpForm.Free;
  end;
end;

procedure TUiFormTests.BulkActions_ExplainVisibleScopeWithBalloonHints;
var
  lBalloonHint: TComponent;
  lForm: TfrmMain;
begin
  lForm := TfrmMain.Create(nil);
  try
    lBalloonHint := lForm.FindComponent('BalloonHint');
    Assert.IsNotNull(lBalloonHint);
    Assert.AreEqual('TBalloonHint', lBalloonHint.ClassName);
    Assert.AreSame(lBalloonHint, lForm.btnPullVisible.CustomHint);
    Assert.AreSame(lBalloonHint, lForm.btnPushVisible.CustomHint);
    Assert.AreSame(lBalloonHint, lForm.cboTargetName.CustomHint);
    Assert.AreSame(lBalloonHint, lForm.cboStatusFilter.CustomHint);
    Assert.IsTrue(lForm.btnPullVisible.ShowHint);
    Assert.IsTrue(lForm.btnPushVisible.ShowHint);
    Assert.IsTrue(lForm.cboTargetName.ShowHint);
    Assert.IsTrue(lForm.cboStatusFilter.ShowHint);
    Assert.AreEqual('Runs Pull for every visible repository with a Pull action. ' +
      'Search Filter and Status Filter define the visible subset.', lForm.btnPullVisible.Hint);
    Assert.AreEqual('Runs Push for every visible repository with a Push action. ' +
      'Search Filter and Status Filter define the visible subset.', lForm.btnPushVisible.Hint);
    Assert.Contains(lForm.cboTargetName.Hint, 'Only matching repositories are shown');
    Assert.Contains(lForm.cboStatusFilter.Hint, 'visible in this status');
  finally
    lForm.Free;
  end;
end;

procedure TTestMainForm.ShowSettingsError(const aText: string);
begin
  Inc(fSettingsErrorCount);
  fLastSettingsError := aText;
end;

function TTestMainForm.StoredSettingsForTest: TAppSettings;
begin
  Result := AppSettings;
end;

procedure TTestMainForm.WaitForIdleJobForTest(const aTimeoutMs: Integer);
var
  lWatch: TStopwatch;
begin
  lWatch := TStopwatch.StartNew;
  repeat
    tmrUiTimer(nil);
    if btnScan.Enabled and (btnScan.Caption = '&Update Repo list') then
      Exit;
    TThread.Sleep(10);
  until lWatch.ElapsedMilliseconds >= aTimeoutMs;
  Assert.Fail('The repository job did not finish: ' + memLog.Text);
end;

procedure TTestMainForm.CreateParams(var aParams: TCreateParams);
begin
  inherited;
  aParams.ExStyle := aParams.ExStyle or WS_EX_NOACTIVATE;
end;

procedure TTestMainForm.CMShowingChanged(var aMessage: TMessage);
begin
  // TCustomForm shows with SW_SHOWNORMAL and activates another window on hide; neither may happen in a test.
  if Showing then
    ShowWindow(Handle, SW_SHOWNOACTIVATE)
  else
    ShowWindow(Handle, SW_HIDE);
end;

const
  // Wider than any layout a test asks for, including 150 percent.
  cMaxTestWindowWidth = 8000;

procedure TTestMainForm.WMGetMinMaxInfo(var aMessage: TWMGetMinMaxInfo);
begin
  inherited;
  aMessage.MinMaxInfo.ptMaxTrackSize.X := cMaxTestWindowWidth;
end;

procedure TTestMainForm.ShowOffscreenForTest;
begin
  // Controls accept focus and align only on a visible form; keep it off screen and never activate it.
  // Show is not used: it also calls BringToFront, whose SetWindowPos activates the window.
  Position := poDesigned;
  SetBounds(-30000, -30000, Width, Height);
  Visible := True;
end;

procedure TTestMainForm.HideAfterTest;
begin
  Visible := False;
end;

procedure TUiFormTests.Vocabulary_UsesUpdateRepoListAndAnalyzeEverywhere;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lHelp: TfrmStatusFilterHelp;
  lComponent: TComponent;
  lTexts: TStringList;
  lText: string;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  GC(lHelp, TfrmStatusFilterHelp.Create(nil), g);
  GC(lTexts, TStringList.Create, g);
  Assert.AreEqual('RepoPulse', lForm.Caption);
  Assert.AreEqual('&Update Repo list', lForm.btnScan.Caption);
  Assert.AreEqual('&Analyze Repos', lForm.btnAnalyzeRepos.Caption);
  Assert.AreEqual('Folde&r depth for Update Repo list', lForm.lblMaxDepth.Caption);
  Assert.AreEqual('Anal&ysis threads', lForm.lblThrottle.Caption);
  Assert.AreEqual('Pull a&nd Push threads', lForm.lblActionThrottle.Caption);
  Assert.AreEqual('Fetch inter&val in seconds', lForm.lblCacheTtl.Caption);
  Assert.Contains(lForm.lblCacheTtlHelp.Caption, 'last fetch is older than this');
  Assert.AreSame(lForm.edtMaxDepth, lForm.lblMaxDepth.FocusControl);
  Assert.AreSame(lForm.edtCacheTtl, lForm.lblCacheTtl.FocusControl);
  Assert.AreEqual('Analysis failed (0)', lForm.cboStatusFilter.Items[Ord(TRepoFilter.rfScanFailed)]);
  Assert.AreEqual('Show last A&nalysis error...', lForm.miRepoLastScanError.Caption);
  for var i := 0 to lForm.ComponentCount - 1 do
  begin
    lComponent := lForm.Components[i];
    if lComponent is TButton then
      lTexts.Add(TButton(lComponent).Caption + ' ' + TButton(lComponent).Hint)
    else if lComponent is TStaticText then
      lTexts.Add(TStaticText(lComponent).Caption)
    else if lComponent is TCheckBox then
      lTexts.Add(TCheckBox(lComponent).Caption)
    else if lComponent is TMenuItem then
      lTexts.Add(TMenuItem(lComponent).Caption)
    else if lComponent is TComboBox then
      lTexts.Add(TComboBox(lComponent).Items.Text + ' ' + TComboBox(lComponent).Hint);
  end;
  lTexts.Add(lHelp.memStatusFilterHelp.Text);
  for lText in lTexts do
    Assert.IsFalse(lText.ToLower.Contains('scan'), 'User-visible text still says scan: ' + lText);
end;

// Collects the live accelerators of the main form and its Folders pane and fails on the first clash.
procedure AssertUniqueAccelerators(const aForm: TTestMainForm; const aState: string);
var
  g: TGarbos;
  lSeen: TStringList;
  lOwners: TArray<TComponent>;
  lComponent: TComponent;
  lCaption, lKey: string;
begin
  GC(lSeen, TStringList.Create, g);
  lOwners := [aForm, aForm.FolderPane];
  for var lOwner in lOwners do
    for var i := 0 to lOwner.ComponentCount - 1 do
    begin
      lComponent := lOwner.Components[i];
      if lComponent is TButton then
        lCaption := TButton(lComponent).Caption
      else if (lComponent is TStaticText) and (TStaticText(lComponent).FocusControl <> nil) then
        lCaption := TStaticText(lComponent).Caption
      else if lComponent is TCheckBox then
        lCaption := TCheckBox(lComponent).Caption
      else
        Continue;
      lKey := GetHotkey(lCaption).ToUpperInvariant;
      if lKey = '' then
        Continue;
      Assert.AreEqual(-1, lSeen.IndexOfName(lKey), Format('%s: Alt+%s is used by %s and %s (%s)',
        [aState, lKey, lSeen.Values[lKey], lComponent.Name, lCaption]));
      lSeen.Values[lKey] := lComponent.Name;
    end;
end;

procedure TUiFormTests.Accelerators_AreUniqueAcrossTheMainForm;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lCommands: TArray<TButton>;
  lLabels: TArray<TStaticText>;
  lRoot: string;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseKeys-' + TPath.GetRandomFileName);
  ForceDirectories(lRoot);
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    AssertUniqueAccelerators(lForm, 'idle');
    // The captions that change with the state are read as the user meets them.
    lForm.btnShowLog.Click;
    Assert.AreEqual('Hide &log', lForm.btnShowLog.Caption);
    lForm.ApplyExclusionsForTest(['RepoPulseNoSuchRepository']);
    Assert.AreEqual('&Exclusions (1)...', lForm.btnExclusions.Caption);
    lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfAll);
    lForm.cboStatusFilterChange(nil);
    lForm.AddRepoForTest(TPath.Combine(lRoot, 'missing'));
    lForm.btnAnalyzeRepos.Click;
    Assert.AreEqual('&Cancel', lForm.btnScan.Caption, 'A job is running');
    AssertUniqueAccelerators(lForm, 'job running, log shown, one exclusion');
    lForm.WaitForIdleJobForTest(15000);
  finally
    g.Clear;
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
  GC(lForm, TTestMainForm.Create(nil), g);
  lCommands := [lForm.btnScan, lForm.btnAnalyzeRepos, lForm.btnPullVisible, lForm.btnPushVisible,
    lForm.btnSettings, lForm.btnExclusions, lForm.btnClearFilters, lForm.btnShowLog, lForm.btnBrowseStart];
  for var lButton in lCommands do
    Assert.AreEqual(1, Length(GetHotkey(lButton.Caption)), lButton.Name + ' needs an Alt accelerator');
  lLabels := [lForm.lblTargetName, lForm.lblStatusFilter, lForm.lblMaxDepth, lForm.lblThrottle,
    lForm.lblActionThrottle, lForm.lblCacheTtl, lForm.lblDebugLogPath];
  for var lLabel in lLabels do
    Assert.AreEqual(1, Length(GetHotkey(lLabel.Caption)), lLabel.Name + ' needs an Alt accelerator');
  Assert.AreEqual(1, Length(GetHotkey(lForm.chkDebugLog.Caption)));
  Assert.AreEqual('T', GetHotkey(lForm.lblStatusFilter.Caption).ToUpperInvariant);
  Assert.AreEqual('I', GetHotkey(lForm.btnClearFilters.Caption).ToUpperInvariant);
  Assert.AreEqual('Y', GetHotkey(lForm.lblThrottle.Caption).ToUpperInvariant);
end;

procedure TUiFormTests.Keys_F6CyclesFoldersListAndSearch;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lKey: Word;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.ShowOffscreenForTest;
  try
    lForm.ActiveControl := lForm.RepoTree;
    lKey := VK_F6;
    lForm.FormKeyDown(lForm, lKey, []);
    Assert.AreEqual(0, Integer(lKey), 'F6 is handled by the form');
    Assert.AreSame(TObject(lForm.cboTargetName), TObject(lForm.ActiveControl), 'F6 from the list goes to Search Filter');
    lKey := VK_F6;
    lForm.FormKeyDown(lForm, lKey, [ssShift]);
    Assert.AreSame(TObject(lForm.RepoTree), TObject(lForm.ActiveControl), 'Shift+F6 goes back to the list');
    lKey := VK_F6;
    lForm.FormKeyDown(lForm, lKey, [ssShift]);
    Assert.AreSame(TObject(lForm.FolderPane.FolderTree), TObject(lForm.ActiveControl));
    lKey := VK_F6;
    lForm.FormKeyDown(lForm, lKey, [ssShift]);
    Assert.AreSame(TObject(lForm.cboTargetName), TObject(lForm.ActiveControl), 'Shift+F6 wraps to Search Filter');
    lKey := VK_F6;
    lForm.FormKeyDown(lForm, lKey, []);
    Assert.AreSame(TObject(lForm.FolderPane.FolderTree), TObject(lForm.ActiveControl), 'F6 wraps to Folders');
    lKey := VK_F6;
    lForm.FormKeyDown(lForm, lKey, []);
    Assert.AreSame(TObject(lForm.RepoTree), TObject(lForm.ActiveControl));
    // Typing keys pass through to the focused field.
    lForm.ActiveControl := lForm.cboTargetName;
    lKey := Ord('A');
    lForm.FormKeyDown(lForm, lKey, []);
    Assert.AreEqual(Integer(Ord('A')), Integer(lKey));
    Assert.AreSame(TObject(lForm.cboTargetName), TObject(lForm.ActiveControl));
  finally
    lForm.HideAfterTest;
  end;
end;

procedure TUiFormTests.Keys_F5AnalyzesOnceAndLogOmitsMetrics;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lKey: Word;
  lRoot: string;
  lStarted: Integer;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseF5-' + TPath.GetRandomFileName);
  ForceDirectories(lRoot);
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfAll);
    lForm.cboStatusFilterChange(nil);
    lForm.AddRepoForTest(TPath.Combine(lRoot, 'missing'));
    lForm.FocusRootAfterRefreshForTest(TPath.Combine(lRoot, 'missing'));
    Assert.IsTrue(lForm.btnAnalyzeRepos.Enabled);
    lKey := VK_F5;
    lForm.FormKeyDown(lForm, lKey, []);
    Assert.AreEqual(0, Integer(lKey));
    Assert.AreEqual('&Cancel', lForm.btnScan.Caption, 'F5 runs Analyze Repos');
    lKey := VK_F5;
    lForm.FormKeyDown(lForm, lKey, []);
    lStarted := 0;
    for var lLine in lForm.memLog.Lines do
      if lLine.StartsWith('Analysis started') then
        Inc(lStarted);
    Assert.AreEqual(1, lStarted, 'F5 while a job runs must not start another one');
    lForm.WaitForIdleJobForTest(15000);
    Assert.Contains(lForm.memLog.Text, 'Analysis completed');
    Assert.IsFalse(string(lForm.memLog.Text).Contains('UI event metrics'), lForm.memLog.Text);
    Assert.IsFalse(string(lForm.memLog.Text).Contains('queue peak'), lForm.memLog.Text);
  finally
    g.Clear;
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.Settings_InvalidValueIsReportedAndKeepsStoredSetting;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lStoredDepth: Integer;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.FinishStartupForTest;
  lStoredDepth := lForm.StoredSettingsForTest.MaxDepth;
  lForm.btnSettings.Click;
  Assert.IsTrue(lForm.pnlSettingsDrawer.Visible);
  lForm.edtMaxDepth.Text := 'abc';
  // Tab from the field: focus has moved on when OnExit runs.
  lForm.ActiveControl := lForm.edtThrottle;
  lForm.edtMaxDepth.OnExit(lForm.edtMaxDepth);
  Assert.AreEqual(1, lForm.fSettingsErrorCount);
  Assert.AreEqual('Folder depth must be a whole number of 0 or more.', lForm.fLastSettingsError);
  Assert.AreSame(TObject(lForm.edtMaxDepth), TObject(lForm.ActiveControl), 'Focus returns to the field');
  Assert.AreEqual(lStoredDepth, lForm.StoredSettingsForTest.MaxDepth, 'The stored setting is unchanged');

  // Closing Settings or starting a job reports the same value and keeps Settings open.
  lForm.ActiveControl := lForm.btnSettings;
  lForm.btnSettings.Click;
  Assert.AreEqual(2, lForm.fSettingsErrorCount);
  Assert.IsTrue(lForm.pnlSettingsDrawer.Visible);
  Assert.AreSame(TObject(lForm.edtMaxDepth), TObject(lForm.ActiveControl));
  lForm.btnScan.Click;
  Assert.AreEqual(3, lForm.fSettingsErrorCount);
  Assert.AreEqual('&Update Repo list', lForm.btnScan.Caption, 'No job starts with an invalid value');
  Assert.AreEqual(lStoredDepth, lForm.StoredSettingsForTest.MaxDepth);

  lForm.edtThrottle.Text := '0';
  lForm.edtThrottle.OnExit(lForm.edtThrottle);
  Assert.AreEqual('Analysis threads must be a whole number of 1 or more.', lForm.fLastSettingsError);
  lForm.edtThrottle.Text := '2';
  lForm.edtCacheTtl.Text := '-5';
  lForm.edtCacheTtl.OnExit(lForm.edtCacheTtl);
  Assert.AreEqual('Fetch interval must be a whole number of 0 or more.', lForm.fLastSettingsError);
  lForm.edtCacheTtl.Text := '60';
  lForm.edtMaxDepth.Text := '4';
  lForm.fSettingsErrorCount := 0;
  lForm.edtMaxDepth.OnExit(lForm.edtMaxDepth);
  Assert.AreEqual(0, lForm.fSettingsErrorCount);
  Assert.AreEqual(4, lForm.StoredSettingsForTest.MaxDepth);
  lForm.btnSettings.Click;
  Assert.AreEqual(0, lForm.fSettingsErrorCount);
  Assert.IsFalse(lForm.pnlSettingsDrawer.Visible, 'Valid values let Settings close');
end;

procedure TUiFormTests.ProgressStrip_AnalysisCaptionCountsFinishedAndFailed;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lEvent: TUiEvent;
  lActive: TWinControl;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  // Jobs start only after startup; its completion message would otherwise arrive with the view flush below.
  lForm.FinishStartupForTest;
  lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfAll);
  lForm.cboStatusFilterChange(nil);
  lForm.AddRepoForTest('C:\RepoPulseFixture\Waiting');
  lForm.FlushRepoViewForTest;
  lActive := lForm.ActiveControl;
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekProgressStart;
  lEvent.Generation := 7;
  lEvent.ProgressMode := TProgressMode.pmDeterminate;
  lEvent.ProgressMax := 8;
  lForm.HandleEventForTest(lEvent);
  Assert.AreEqual('Analyzing 0 of 8 repositories', string(lForm.lblScanActivity.Caption));
  lEvent.Kind := TUiEventKind.uekProgressUpdate;
  lEvent.ProgressValue := 3;
  lForm.HandleEventForTest(lEvent);
  Assert.AreEqual('Analyzing 3 of 8 repositories', string(lForm.lblScanActivity.Caption));
  Assert.AreEqual('Analyzing 3 of 8 repositories', lForm.stsMain.SimpleText);
  Assert.AreEqual(3, lForm.pbProgress.Position);
  for var i := 1 to 2 do
  begin
    lEvent := Default(TUiEvent);
    lEvent.Kind := TUiEventKind.uekRepoResult;
    lEvent.Generation := 7;
    lEvent.RepoStatus.RepoRoot := 'C:\RepoPulseFixture\Failed' + IntToStr(i);
    lEvent.RepoStatus.ScanFailed := True;
    lEvent.RepoStatus.HasProblem := True;
    lForm.HandleEventForTest(lEvent);
  end;
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekRepoResult;
  lEvent.Generation := 7;
  lEvent.RepoStatus.RepoRoot := 'C:\RepoPulseFixture\Fine';
  lForm.HandleEventForTest(lEvent);
  Assert.AreEqual('Analyzing 3 of 8 repositories, 2 failed', string(lForm.lblScanActivity.Caption));
  Assert.AreEqual('Analyzing 3 of 8 repositories, 2 failed', lForm.stsMain.SimpleText);
  // The throttled list refresh recounts the filters; it must not replace the progress text.
  lForm.FlushRepoViewForTest;
  Assert.AreEqual('Analyzing 3 of 8 repositories, 2 failed', lForm.stsMain.SimpleText, 'after the view is flushed');
  Assert.IsTrue(lActive = lForm.ActiveControl, 'Progress never moves focus');
end;

procedure TUiFormTests.ProgressStrip_BulkCaptionCountsFailures;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lEvent: TUiEvent;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.FinishStartupForTest;
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekProgressStart;
  lEvent.ProgressMode := TProgressMode.pmDeterminate;
  lEvent.ProgressMax := 12;
  lEvent.Text := 'Pulling 0 of 12 repositories';
  lForm.HandleEventForTest(lEvent);
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekActionResult;
  lEvent.RepoRoot := 'C:\RepoPulseFixture\Rejected';
  lEvent.ActionTag := Ord(TRepoAction.raPull);
  lEvent.ActionIsBulk := True;
  lEvent.ActionError := 'fixture failure';
  lForm.HandleEventForTest(lEvent);
  lEvent := Default(TUiEvent);
  lEvent.Kind := TUiEventKind.uekProgressUpdate;
  lEvent.ProgressMax := 12;
  lEvent.ProgressValue := 4;
  lEvent.Text := 'Pulling 4 of 12 repositories';
  lForm.HandleEventForTest(lEvent);
  Assert.AreEqual('Pulling 4 of 12 repositories, 1 failed', string(lForm.lblScanActivity.Caption));
  Assert.AreEqual('Pulling 4 of 12 repositories, 1 failed', lForm.stsMain.SimpleText);
  lEvent.Kind := TUiEventKind.uekProgressEnd;
  lEvent.Text := 'Pull finished for 12 repositories.';
  lForm.HandleEventForTest(lEvent);
  Assert.IsFalse(lForm.ActivityPanel.Visible);
  Assert.IsFalse(lForm.BulkAnimation.Animation.Enabled, 'The animation stops with the strip');
  Assert.AreEqual(StatusWithAdvice(lForm, 'Pull finished: 1 of 12 repositories failed.'), lForm.stsMain.SimpleText);
end;

procedure TUiFormTests.ProgressStrip_DiscoveryCountsFoundAndHides(const aCancel: Boolean);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lRoot, lTree: string;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseStrip-' + TPath.GetRandomFileName);
  lTree := TPath.Combine(lRoot, 'tree');
  for var i := 1 to 3 do
    ForceDirectories(CombinePath([lTree, 'repo' + IntToStr(i), '.git']));
  if aCancel then
    for var i := 1 to 400 do
      ForceDirectories(CombinePath([lTree, 'plain' + IntToStr(i), 'inner']));
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    lForm.FolderPane.OnDiscoverHere(lForm.FolderPane, lTree);
    Assert.IsTrue(lForm.ActivityPanel.Visible, 'The strip shows while the list is updated');
    Assert.IsTrue(lForm.ScanAnimation.Visible);
    Assert.IsTrue(lForm.ScanAnimation.Animation.Enabled);
    Assert.IsTrue(lForm.pbProgress.Style = pbstMarquee, 'The total is unknown during discovery');
    Assert.AreEqual('Updating repository list: 0 found', string(lForm.lblScanActivity.Caption));
    Assert.AreEqual('Updating repository list: 0 found', lForm.stsMain.SimpleText);
    if aCancel then
      lForm.btnScan.Click;
    lForm.WaitForIdleJobForTest(15000);
    Assert.IsFalse(lForm.ActivityPanel.Visible, 'The strip hides when the job ends');
    Assert.IsFalse(lForm.ScanAnimation.Animation.Enabled, 'The animation stops when the job ends');
    if aCancel then
      Assert.AreEqual(StatusWithAdvice(lForm, 'Update Repo list cancelled.'), lForm.stsMain.SimpleText)
    else
    begin
      Assert.AreEqual('Updating repository list: 3 found', string(lForm.lblScanActivity.Caption));
      Assert.Contains(lForm.stsMain.SimpleText, 'Repository list updated: 3 found');
    end;
  finally
    g.Clear;
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.ProgressStrip_ScalesWithoutClippingAt150Percent;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lBitmap: TBitmap;
  lText: string;
  lBasePpi: Integer;
begin
  lText := 'Analyzing 312 of 714 repositories, 3 failed';
  GC(lForm, TTestMainForm.Create(nil), g);
  GC(lBitmap, TBitmap.Create, g);
  // ScaleBy applies the same control and font scaling as a move to a 150 percent monitor.
  lBasePpi := MulDiv(lForm.CurrentPPI, 3, 2);
  lForm.ScaleBy(3, 2);
  Assert.IsTrue(lForm.ActivityPanel.Height <= MulDiv(44, lBasePpi, 96),
    IntToStr(lForm.ActivityPanel.Height));
  Assert.IsTrue(lForm.ActivityPanel.Height >= MulDiv(40, lBasePpi, 96) - 1, 'The strip scales');
  lBitmap.Canvas.Font.Assign(lForm.lblScanActivity.Font);
  lForm.lblScanActivity.Caption := lText;
  Assert.IsTrue(lBitmap.Canvas.TextHeight(lText) <= lForm.lblScanActivity.Height,
    Format('Caption clipped: text %d px, label %d px', [lBitmap.Canvas.TextHeight(lText),
    lForm.lblScanActivity.Height]));
  Assert.IsTrue(lBitmap.Canvas.TextWidth(lText) <= lForm.lblScanActivity.Width,
    Format('Caption clipped: text %d px, label %d px', [lBitmap.Canvas.TextWidth(lText),
    lForm.lblScanActivity.Width]));
end;

function IncludedFolderRule(const aPath: string): TFolderSelectionRule;
begin
  Result.Path := aPath;
  Result.Included := True;
end;

procedure TUiFormTests.EmptyList_ExplainsEachCauseAndWhatToDo;
const
  cNoFolder = 'No folder is included. Check folders in the Folders pane (Alt+D), ' +
    'then choose Update Repo list (Alt+U).';
  cNoRepositories = 'No repositories are known yet. Choose Update Repo list (Alt+U).';
var
  g: TGarbos;
  lForm: TTestMainForm;
  lRoot: string;
  lSettings: TAppSettings;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseEmpty-' + TPath.GetRandomFileName);
  ForceDirectories(lRoot);
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    // Cause 1: nothing is included and nothing is known.
    GC(lSettings, TAppSettings.Create, g);
    lSettings.Load;
    lSettings.FolderSelectionRules := [];
    lSettings.Save;
    lForm := TTestMainForm.Create(nil);
    try
      Assert.IsFalse(lForm.lblEmptyList.Visible, 'Nothing is said while saved repositories load');
      lForm.FinishStartupForTest;
      Assert.IsTrue(lForm.lblEmptyList.Visible);
      Assert.AreEqual(cNoFolder, string(lForm.lblEmptyList.Caption));
      Assert.IsTrue(lForm.lblEmptyList.TabStop, 'The visible message is reachable with Tab');
      Assert.IsTrue(lForm.lblEmptyList.Parent = lForm.pnlRepoArea, 'The message sits in the list area');
      Assert.IsTrue(lForm.ActiveControl <> lForm.lblEmptyList, 'The message never takes focus by itself');
      Assert.Contains(lForm.stsMain.SimpleText, cNoFolder);
      Assert.IsTrue(lForm.lblEmptyList.Height >= lForm.Canvas.TextHeight('Ag'),
        'The message is not clipped');
    finally
      lForm.Free;
    end;

    // Cause 2: folders are included but no repository is known yet.
    lSettings.Load;
    lSettings.FolderSelectionRules := [IncludedFolderRule(lRoot)];
    lSettings.Save;
    lForm := TTestMainForm.Create(nil);
    try
      lForm.FinishStartupForTest;
      Assert.IsTrue(lForm.lblEmptyList.Visible);
      Assert.AreEqual(cNoRepositories, string(lForm.lblEmptyList.Caption));
      Assert.Contains(lForm.stsMain.SimpleText, cNoRepositories);

      // Cause 3: known repositories are hidden by the filters; reuse the filter wording.
      lForm.AddRepoForTest(TPath.Combine(lRoot, 'Alpha'));
      lForm.FlushRepoViewForTest;
      Assert.IsFalse(lForm.lblEmptyList.Visible, 'A visible row hides the message');
      Assert.IsFalse(lForm.lblEmptyList.TabStop, 'A hidden message is not a tab stop');
      lForm.cboTargetName.Text := 'missing';
      lForm.cboTargetName.OnChange(lForm.cboTargetName);
      lForm.FlushRepoViewForTest;
      Assert.IsTrue(lForm.lblEmptyList.Visible);
      Assert.Contains(string(lForm.lblEmptyList.Caption), 'No repositories match the current filters.');
      Assert.AreEqual(string(lForm.lblEmptyList.Caption), lForm.stsMain.SimpleText,
        'The list area and the status bar use the same wording');
    finally
      lForm.Free;
    end;
  finally
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.EmptyList_HidesWhenRowsArriveWithoutMovingFocus;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lRoot, lTree: string;
  lSettings: TAppSettings;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseEmpty-' + TPath.GetRandomFileName);
  lTree := TPath.Combine(lRoot, 'tree');
  ForceDirectories(CombinePath([lTree, 'repo1', '.git']));
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    GC(lSettings, TAppSettings.Create, g);
    lSettings.Load;
    lSettings.FolderSelectionRules := [IncludedFolderRule(lRoot)];
    lSettings.TargetRepoName := '';
    lSettings.StatusFilterIndex := Ord(TRepoFilter.rfAll);
    lSettings.Save;
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    Assert.IsTrue(lForm.lblEmptyList.Visible);
    lForm.ShowOffscreenForTest;
    try
      lForm.ActiveControl := lForm.cboTargetName;
      lForm.FolderPane.OnDiscoverHere(lForm.FolderPane, lTree);
      Assert.IsFalse(lForm.lblEmptyList.Visible, 'Update Repo list hides the advice while it runs');
      lForm.WaitForIdleJobForTest(15000);
      Assert.IsTrue(lForm.RepoTree.RootNodeCount > 0, 'Discovery found the repository: ' + lForm.memLog.Text);
      Assert.IsFalse(lForm.lblEmptyList.Visible, 'The first row hides the message');
      Assert.IsTrue(lForm.ActiveControl = lForm.cboTargetName, 'Arriving rows never move focus');

      // When the message itself has focus and rows arrive, focus goes to the list it described.
      lForm.cboTargetName.Text := 'missing';
      lForm.cboTargetName.OnChange(lForm.cboTargetName);
      lForm.FlushRepoViewForTest;
      Assert.IsTrue(lForm.lblEmptyList.Visible);
      lForm.ActiveControl := lForm.lblEmptyList;
      lForm.cboTargetName.Text := '';
      lForm.cboTargetName.OnChange(lForm.cboTargetName);
      lForm.FlushRepoViewForTest;
      Assert.IsFalse(lForm.lblEmptyList.Visible);
      Assert.IsTrue(lForm.ActiveControl = lForm.RepoTree, 'Focus does not fall back to the window');
    finally
      lForm.HideAfterTest;
    end;
  finally
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure AssertToolbarLayout(const aForm: TTestMainForm; const aWidthName: string);
var
  lControls: TArray<TControl>;
  lToolbar, lFirst, lSecond, lOverlap: TRect;
  i, j: Integer;
begin
  lControls := [aForm.cboTargetName, aForm.btnFilterHelp, aForm.btnExclusions, aForm.lblStatusFilter,
    aForm.cboStatusFilter, aForm.btnStatusFilterHelp, aForm.btnScan, aForm.btnAnalyzeRepos,
    aForm.btnPullVisible, aForm.btnPushVisible, aForm.btnSettings];
  lToolbar := RectInForm(aForm.pnlToolbar);
  Assert.IsTrue(lToolbar.Right <= aForm.ClientWidth, aWidthName + ': toolbar wider than the window');
  for i := 0 to High(lControls) do
  begin
    lFirst := RectInForm(lControls[i]);
    Assert.IsTrue(lControls[i].Visible and (lFirst.Width > 0) and (lFirst.Height > 0),
      aWidthName + ': ' + lControls[i].Name + ' is not shown');
    Assert.IsTrue((lFirst.Left >= lToolbar.Left) and (lFirst.Right <= lToolbar.Right) and
      (lFirst.Top >= lToolbar.Top) and (lFirst.Bottom <= lToolbar.Bottom),
      Format('%s: %s is cut off (%d,%d,%d,%d) in toolbar (%d,%d,%d,%d)', [aWidthName, lControls[i].Name,
      lFirst.Left, lFirst.Top, lFirst.Right, lFirst.Bottom,
      lToolbar.Left, lToolbar.Top, lToolbar.Right, lToolbar.Bottom]));
    for j := i + 1 to High(lControls) do
    begin
      lSecond := RectInForm(lControls[j]);
      Assert.IsFalse(IntersectRect(lOverlap, lFirst, lSecond),
        aWidthName + ': ' + lControls[i].Name + ' overlaps ' + lControls[j].Name);
    end;
  end;
end;

procedure TUiFormTests.Toolbar_KeepsEveryControlVisibleAtNarrowWidths(const aScaleM, aScaleD: Integer);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lList: TList;
  lOrder: TStringList;
  lSingleRowHeight: Integer;
  lDesignedWidthFits: Boolean;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  // Alignment runs only on window handles, so the form is shown off screen briefly.
  lForm.ShowOffscreenForTest;
  try
    if aScaleM <> aScaleD then
      lForm.ScaleBy(aScaleM, aScaleD);
    // Windows caps a window at the screen size, so 150 percent may not reach the designed width.
    lForm.ClientWidth := MulDiv(1338, aScaleM, aScaleD);
    lDesignedWidthFits := lForm.ClientWidth = MulDiv(1338, aScaleM, aScaleD);
    AssertToolbarLayout(lForm, 'designed width');
    if lDesignedWidthFits then
      Assert.IsTrue(lForm.pnlToolbarActions.Align = alRight, 'One row fits at the designed width');
    lSingleRowHeight := MulDiv(68, aScaleM, aScaleD);

    lForm.ClientWidth := MulDiv(1044, aScaleM, aScaleD);
    AssertToolbarLayout(lForm, '1044 px');
    Assert.IsTrue(lForm.pnlToolbarActions.Align = alBottom, 'The commands move to a second row');
    Assert.IsTrue(lForm.pnlToolbar.Height > lSingleRowHeight + 1, 'The toolbar grows for the second row');

    lForm.Width := 1;
    Assert.AreEqual(Integer(lForm.Constraints.MinWidth), lForm.Width, 'The window has a minimum width');
    Assert.AreEqual(MulDiv(736, aScaleM, aScaleD), Integer(lForm.Constraints.MinWidth), 'The minimum width scales');
    AssertToolbarLayout(lForm, 'minimum width');

    lForm.ClientWidth := MulDiv(1338, aScaleM, aScaleD);
    AssertToolbarLayout(lForm, 'widened again');
    if lDesignedWidthFits then
    begin
      Assert.IsTrue(lForm.pnlToolbarActions.Align = alRight, 'Widening restores one row');
      Assert.AreEqual(lSingleRowHeight, lForm.pnlToolbar.Height);
    end;
  finally
    lForm.HideAfterTest;
  end;

  GC(lList, TList.Create, g);
  GC(lOrder, TStringList.Create, g);
  lForm.pnlToolbar.GetTabOrderList(lList);
  for var lItem in lList do
    if TWinControl(lItem).TabStop and not (TObject(lItem) is TPanel) then
      lOrder.Add(TWinControl(lItem).Name);
  Assert.AreEqual('cboTargetName,btnFilterHelp,btnExclusions,cboStatusFilter,btnStatusFilterHelp,' +
    'btnScan,btnAnalyzeRepos,btnPullVisible,btnPushVisible,btnSettings', lOrder.CommaText);
end;

procedure TUiFormTests.ToolbarIcons_FollowButtonTextColour;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lItem: TAdvSVGImageCollectionItem;
  i: Integer;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  Assert.AreEqual(4, lForm.ButtonSvgCollection.Images.Count);
  for i := 0 to lForm.ButtonSvgCollection.Images.Count - 1 do
  begin
    lItem := lForm.ButtonSvgCollection.Images[i];
    if SameText(lItem.Name, 'scan') or SameText(lItem.Name, 'settings') or IsHighContrastActive then
      Assert.AreEqual(Integer(ColorToRGB(clBtnText)), Integer(lItem.CustomStrokeColor), lItem.Name)
    else
      Assert.AreEqual(-1, Integer(lItem.CustomStrokeColor), lItem.Name + ' keeps its own colour');
  end;
end;

procedure TUiFormTests.Keys_FormKeysWaitWhileAFilterListIsOpen(const aStatusFilter: Boolean);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lCombo: TComboBox;
  lFocus: HWND;
  lRoot: string;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseDropDown-' + TPath.GetRandomFileName);
  ForceDirectories(lRoot);
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfAll);
    lForm.cboStatusFilterChange(nil);
    lForm.AddRepoForTest(TPath.Combine(lRoot, 'missing'));
    lForm.FocusRootAfterRefreshForTest(TPath.Combine(lRoot, 'missing'));
    Assert.IsTrue(lForm.btnAnalyzeRepos.Enabled, 'F5 could start Analyze');
    if aStatusFilter then
      lCombo := lForm.cboStatusFilter
    else
      lCombo := lForm.cboTargetName;
    lForm.ShowOffscreenForTest;
    try
      // This thread's own keyboard focus; the window on the user's desktop that has focus keeps it.
      Winapi.Windows.SetFocus(lCombo.Handle);
      lFocus := GetFocus;
      Assert.IsTrue(lForm.ActiveControl = lCombo, 'The filter has focus');
      lCombo.DroppedDown := True;
      Assert.IsTrue(lCombo.DroppedDown, 'The list is open');
      PressKey(VK_F5);
      PressKey(VK_F6);
      PressKey(VK_F6, True);
      Assert.AreEqual('&Update Repo list', lForm.btnScan.Caption, 'F5 starts nothing while the list is open');
      Assert.AreEqual(NativeUInt(lFocus), NativeUInt(GetFocus), 'F6 and Shift+F6 leave focus in the filter');
      Assert.IsTrue(lForm.ActiveControl = lCombo);
      Assert.IsTrue(lCombo.DroppedDown, 'The list stays open');

      // The same key with the list closed reaches the form, so the check above is not vacuous.
      lCombo.DroppedDown := False;
      PressKey(VK_F5);
      Assert.AreEqual('&Cancel', lForm.btnScan.Caption, 'With the list closed F5 runs Analyze');
      lForm.WaitForIdleJobForTest(15000);
    finally
      lForm.HideAfterTest;
    end;
  finally
    g.Clear;
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.Keys_F6ReachesTheEmptyListMessage;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lKey: Word;
  lRoot: string;
  lSettings: TAppSettings;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseEmpty-' + TPath.GetRandomFileName);
  ForceDirectories(lRoot);
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    GC(lSettings, TAppSettings.Create, g);
    lSettings.Load;
    lSettings.FolderSelectionRules := [];
    lSettings.Save;
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    Assert.IsTrue(lForm.lblEmptyList.Visible);
    lForm.ShowOffscreenForTest;
    try
      lForm.ActiveControl := lForm.FolderPane.FolderTree;
      lKey := VK_F6;
      lForm.FormKeyDown(lForm, lKey, []);
      Assert.IsTrue(lForm.ActiveControl = lForm.lblEmptyList, 'F6 reaches the message that explains the list');
      lKey := VK_F6;
      lForm.FormKeyDown(lForm, lKey, []);
      Assert.IsTrue(lForm.ActiveControl = lForm.cboTargetName);
      lKey := VK_F6;
      lForm.FormKeyDown(lForm, lKey, [ssShift]);
      Assert.IsTrue(lForm.ActiveControl = lForm.lblEmptyList, 'Shift+F6 comes back to the message');
      lKey := VK_F6;
      lForm.FormKeyDown(lForm, lKey, [ssShift]);
      Assert.IsTrue(lForm.ActiveControl = lForm.FolderPane.FolderTree);
    finally
      lForm.HideAfterTest;
    end;
  finally
    g.Clear;
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure TUiFormTests.StatusBar_JobProgressAndSummaryOutrankEmptyListAdvice;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lProgress, lRoot: string;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseStatus-' + TPath.GetRandomFileName);
  ForceDirectories(lRoot);
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    lForm.cboStatusFilter.ItemIndex := Ord(TRepoFilter.rfAll);
    lForm.cboStatusFilterChange(nil);
    lForm.AddRepoForTest(TPath.Combine(lRoot, 'missing'));
    lForm.btnAnalyzeRepos.Click;
    Assert.AreEqual('&Cancel', lForm.btnScan.Caption, 'Analyze runs');
    lProgress := lForm.stsMain.SimpleText;
    Assert.IsTrue(lProgress.StartsWith('Analyzing '), lProgress);
    // The filter hides every repository while the job runs: the list area explains it, the status bar keeps
    // the progress.
    lForm.cboTargetName.Text := 'RepoPulseNoSuchRepository';
    lForm.cboTargetName.OnChange(lForm.cboTargetName);
    Assert.IsTrue(lForm.lblEmptyList.Visible);
    Assert.AreEqual(lProgress, lForm.stsMain.SimpleText, 'Progress outranks the empty-list advice');
    lForm.WaitForIdleJobForTest(15000);
    Assert.IsTrue(lForm.stsMain.SimpleText.StartsWith('Analysis completed: '), lForm.stsMain.SimpleText);
    Assert.AreEqual(StatusWithAdvice(lForm, lForm.memLog.Lines[lForm.memLog.Lines.Count - 1]),
      lForm.stsMain.SimpleText, 'The summary stays first and the advice follows it');
    Assert.Contains(lForm.stsMain.SimpleText, 'No repositories match the current filters.');
  finally
    g.Clear;
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

procedure AssertSurfacesAgree(const aForm: TTestMainForm; const aStep: string);
begin
  if aForm.lblEmptyList.Visible then
    Assert.Contains(aForm.stsMain.SimpleText, string(aForm.lblEmptyList.Caption), aStep);
end;

procedure TUiFormTests.StatusBar_FollowsTheEmptyListMessageOnEveryTransition;
const
  cNoFolder = 'No folder is included.';
  cNoRepositories = 'No repositories are known yet.';
var
  g: TGarbos;
  lForm: TTestMainForm;
  lRoot, lTree: string;
  lSettings: TAppSettings;
begin
  lRoot := TPath.Combine(TPath.GetTempPath, 'RepoPulseStatus-' + TPath.GetRandomFileName);
  lTree := TPath.Combine(lRoot, 'tree');
  ForceDirectories(lTree);
  TTestMainForm.CachePathForTest := TPath.Combine(lRoot, 'cache.json');
  try
    GC(lSettings, TAppSettings.Create, g);
    lSettings.Load;
    lSettings.FolderSelectionRules := [];
    lSettings.TargetRepoName := '';
    lSettings.StatusFilterIndex := Ord(TRepoFilter.rfAll);
    lSettings.RepositoryExclusions := [];
    lSettings.Save;
    GC(lForm, TTestMainForm.Create(nil), g);
    lForm.FinishStartupForTest;
    Assert.Contains(string(lForm.lblEmptyList.Caption), cNoFolder);
    AssertSurfacesAgree(lForm, 'startup');

    // Checking the first folder changes the cause; both surfaces follow.
    lForm.FolderPane.Initialize([IncludedFolderRule(lTree)], []);
    lForm.FolderPane.OnSelectionChanged(lForm.FolderPane);
    Assert.Contains(string(lForm.lblEmptyList.Caption), cNoRepositories);
    AssertSurfacesAgree(lForm, 'folder checked');
    Assert.IsFalse(lForm.stsMain.SimpleText.Contains(cNoFolder), lForm.stsMain.SimpleText);

    // Update Repo list finds nothing: its summary comes first and the advice follows.
    lForm.btnScan.Click;
    lForm.WaitForIdleJobForTest(15000);
    Assert.IsTrue(lForm.stsMain.SimpleText.StartsWith('Repository list updated: 0 found'), lForm.stsMain.SimpleText);
    AssertSurfacesAgree(lForm, 'Update Repo list found nothing');

    // A repository arrives; exclusions hide it and show it again.
    lForm.AddRepoForTest(TPath.Combine(lTree, 'Alpha'));
    lForm.FlushRepoViewForTest;
    Assert.IsFalse(lForm.lblEmptyList.Visible);
    Assert.IsFalse(lForm.stsMain.SimpleText.Contains(cNoRepositories), lForm.stsMain.SimpleText);
    lForm.ApplyExclusionsForTest(['Alpha']);
    Assert.IsTrue(lForm.lblEmptyList.Visible);
    Assert.Contains(string(lForm.lblEmptyList.Caption), 'Exclusions');
    AssertSurfacesAgree(lForm, 'exclusion hides every row');
    lForm.ApplyExclusionsForTest([]);
    Assert.IsFalse(lForm.lblEmptyList.Visible);
    Assert.AreEqual('Showing 1 of 1 known repositories.', lForm.stsMain.SimpleText);

    // Unchecking every folder hides the known row again.
    lForm.FolderPane.Initialize([], []);
    lForm.FolderPane.OnSelectionChanged(lForm.FolderPane);
    Assert.IsTrue(lForm.lblEmptyList.Visible);
    AssertSurfacesAgree(lForm, 'folder unchecked');
  finally
    g.Clear;
    TTestMainForm.CachePathForTest := '';
    TDirectory.Delete(lRoot, True);
  end;
end;

// Resizes the window the way the user or Windows does, without going through the VCL's size properties.
procedure ResizeFromOutside(const aForm: TTestMainForm; const aClientWidth: Integer);
begin
  SetWindowPos(aForm.Handle, 0, 0, 0, aForm.Width + aClientWidth - aForm.ClientWidth, aForm.Height,
    SWP_NOMOVE or SWP_NOZORDER or SWP_NOACTIVATE or SWP_NOOWNERZORDER);
end;

procedure AssertPanelsBelowToolbar(const aForm: TTestMainForm; const aStep: string);
var
  lToolbarBottom: Integer;
  lPanels: TArray<TControl>;
begin
  lToolbarBottom := RectInForm(aForm.pnlToolbar).Bottom;
  Assert.IsTrue(RectInForm(aForm.btnSettings).Bottom <= lToolbarBottom, aStep + ': the commands fit the toolbar');
  lPanels := [aForm.ActivityPanel, aForm.FolderPane, aForm.pnlRepoArea];
  for var lPanel in lPanels do
    Assert.IsTrue(RectInForm(lPanel).Top >= lToolbarBottom, Format('%s: %s starts at %d, the toolbar ends at %d',
      [aStep, lPanel.Name, RectInForm(lPanel).Top, lToolbarBottom]));
end;

procedure TUiFormTests.Toolbar_PanelsStayBelowTheToolbarAfterAnOutsideResize(const aScaleM, aScaleD: Integer);
var
  g: TGarbos;
  lForm: TTestMainForm;
  lWide, lNarrow: Integer;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.ShowOffscreenForTest;
  try
    if aScaleM <> aScaleD then
      lForm.ScaleBy(aScaleM, aScaleD);
    lForm.ActivityPanel.Visible := True;
    // One row needs 1209 px at 96 DPI. The test form is not capped at the screen size, so both layouts and both
    // switches between them are reached at every scale.
    lWide := MulDiv(1300, aScaleM, aScaleD);
    lNarrow := MulDiv(1044, aScaleM, aScaleD);
    ResizeFromOutside(lForm, lWide);
    Assert.AreEqual(lWide, lForm.ClientWidth, 'precondition: the window reaches the wide size');
    Assert.IsTrue(lForm.pnlToolbarActions.Align = alRight, 'One row at the wide size');
    AssertPanelsBelowToolbar(lForm, 'wide');
    ResizeFromOutside(lForm, lNarrow);
    Assert.AreEqual(lNarrow, lForm.ClientWidth, 'precondition: the window reaches the narrow size');
    Assert.IsTrue(lForm.pnlToolbarActions.Align = alBottom, 'The commands move to a second row');
    AssertPanelsBelowToolbar(lForm, 'one row to two');
    ResizeFromOutside(lForm, lWide);
    Assert.IsTrue(lForm.pnlToolbarActions.Align = alRight, 'The commands return to one row');
    AssertPanelsBelowToolbar(lForm, 'two rows to one');
  finally
    lForm.HideAfterTest;
  end;
end;

procedure AssertAccessibleButton(const aButton: TButton; const aName, aStep: string);
var
  lAccessible: IAccessible;
  lName: WideString;
  lRole: OleVariant;
begin
  Assert.AreEqual(Integer(S_OK), Integer(AccessibleObjectFromWindow(aButton.Handle, DWORD(OBJID_CLIENT),
    IID_IAccessible, lAccessible)), aStep);
  Assert.AreEqual(Integer(S_OK), Integer(lAccessible.Get_accName(CHILDID_SELF, lName)), aStep);
  Assert.AreEqual(aName, string(lName), aStep);
  Assert.AreEqual(Integer(S_OK), Integer(lAccessible.Get_accRole(CHILDID_SELF, lRole)), aStep);
  Assert.AreEqual(Integer(ROLE_SYSTEM_PUSHBUTTON), Integer(lRole), aStep + ': role');
  Assert.AreEqual('?', aButton.Caption, aStep + ': the visible caption stays');
end;

procedure TUiFormTests.HelpButtons_HaveAccessibleNamesThatSurviveANewHandle;
var
  g: TGarbos;
  lForm: TTestMainForm;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  AssertAccessibleButton(lForm.btnFilterHelp, 'Search Filter help', 'Search Filter');
  AssertAccessibleButton(lForm.btnStatusFilterHelp, 'Status Filter help', 'Status Filter');
  // A new handle comes from the button itself (for example a style change) or from its window tree.
  lForm.btnStatusFilterHelp.RecreateWnd;
  lForm.btnStatusFilterHelp.HandleNeeded;
  AssertAccessibleButton(lForm.btnStatusFilterHelp, 'Status Filter help', 'Status Filter after RecreateWnd');
  lForm.RecreateWnd;
  lForm.HandleNeeded;
  AssertAccessibleButton(lForm.btnFilterHelp, 'Search Filter help', 'Search Filter after the form recreated');
  AssertAccessibleButton(lForm.btnStatusFilterHelp, 'Status Filter help', 'Status Filter after the form recreated');
end;

procedure TUiFormTests.SettingsDrawer_MovesFocusInAndBackOnlyOnCommand;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lList: TList;
  lSettingsIndex, lFieldIndex, lListIndex, lStatusIndex: Integer;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  GC(lList, TList.Create, g);
  lForm.FinishStartupForTest;
  lForm.ShowOffscreenForTest;
  try
    lForm.ActiveControl := lForm.RepoTree;
    lForm.FlushRepoViewForTest;
    Assert.IsTrue(lForm.ActiveControl = lForm.RepoTree, 'Nothing moves focus by itself');
    lForm.ActiveControl := lForm.btnSettings;
    lForm.btnSettings.Click;
    Assert.IsTrue(lForm.pnlSettingsDrawer.Visible);
    Assert.IsTrue(lForm.ActiveControl = lForm.edtMaxDepth, 'Opening Settings moves focus to its first field');
    lForm.btnSettings.Click;
    Assert.IsFalse(lForm.pnlSettingsDrawer.Visible);
    Assert.IsTrue(lForm.ActiveControl = lForm.btnSettings, 'Closing Settings returns focus to its button');

    // Tab from the Settings button reaches the drawer before the Folders pane, the list and the status bar.
    lForm.btnSettings.Click;
    lForm.ActiveControl := lForm.btnSettings;
    lForm.SelectNext(lForm.btnSettings, True, True);
    Assert.IsTrue(lForm.ActiveControl = lForm.edtMaxDepth, 'Tab from Settings goes to its first field');
    lForm.GetTabOrderList(lList);
    lSettingsIndex := lList.IndexOf(lForm.btnSettings);
    lFieldIndex := lList.IndexOf(lForm.edtDebugLogPath);
    lListIndex := lList.IndexOf(lForm.RepoTree);
    lStatusIndex := lList.IndexOf(lForm.btnShowLog);
    Assert.IsTrue((lSettingsIndex < lList.IndexOf(lForm.edtMaxDepth)) and (lFieldIndex < lList.IndexOf(
      lForm.FolderPane.FolderTree)) and (lFieldIndex < lListIndex) and (lFieldIndex < lStatusIndex),
      Format('Settings %d, last field %d, list %d, status bar %d', [lSettingsIndex, lFieldIndex, lListIndex,
      lStatusIndex]));
    lForm.ActiveControl := lForm.edtThrottle;
    lForm.btnSettings.Click;
    Assert.IsTrue(lForm.ActiveControl = lForm.btnSettings, 'Closing from inside the drawer returns to the button');
  finally
    lForm.HideAfterTest;
  end;
end;

procedure TUiFormTests.Settings_TabFromAnInvalidFieldReportsItAndReturnsFocus;
var
  g: TGarbos;
  lForm: TTestMainForm;
  lStoredDepth: Integer;
begin
  GC(lForm, TTestMainForm.Create(nil), g);
  lForm.FinishStartupForTest;
  lStoredDepth := lForm.StoredSettingsForTest.MaxDepth;
  lForm.ShowOffscreenForTest;
  try
    lForm.btnSettings.Click;
    // This thread's own keyboard focus; the window on the user's desktop that has focus keeps it.
    Winapi.Windows.SetFocus(lForm.edtMaxDepth.Handle);
    Assert.AreEqual(NativeUInt(lForm.edtMaxDepth.Handle), NativeUInt(GetFocus), 'The field has focus');
    lForm.edtMaxDepth.SelectAll;
    TypeText('abc');
    Assert.AreEqual('abc', lForm.edtMaxDepth.Text);
    PressKey(VK_TAB);
    Assert.AreEqual(1, lForm.fSettingsErrorCount, 'Leaving the field with Tab reports the value');
    Assert.AreEqual('Folder depth must be a whole number of 0 or more.', lForm.fLastSettingsError);
    Assert.AreEqual(NativeUInt(lForm.edtMaxDepth.Handle), NativeUInt(GetFocus), 'Focus returns to the field');
    Assert.IsTrue(lForm.ActiveControl = lForm.edtMaxDepth);
    Assert.AreEqual(lStoredDepth, lForm.StoredSettingsForTest.MaxDepth, 'The stored setting is unchanged');
    lForm.edtMaxDepth.SelectAll;
    TypeText('3');
    PressKey(VK_TAB);
    Assert.AreEqual(1, lForm.fSettingsErrorCount, 'A valid value is accepted');
    Assert.AreEqual(NativeUInt(lForm.btnBrowseStart.Handle), NativeUInt(GetFocus),
      'Tab moves on to Traversal options');
    Assert.AreEqual(3, lForm.StoredSettingsForTest.MaxDepth);
  finally
    lForm.HideAfterTest;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TUiFormTests);

end.
