unit URepoBadges;

// One wording source for the painted repository badges and the accessible row text.

interface

uses
  Vcl.Graphics,
  URepoListModel;

type
  TRepoBadge = record
    Caption: string;
    Alert: Boolean;
    IsBranch: Boolean;
  end;

  TBadgeColors = record
    Background: TColor;
    Text: TColor;
    Border: TColor;
  end;

function BuildRepoBadges(const aItem: TRepoListItem): TArray<TRepoBadge>;
function BadgeColors(const aHighContrast, aAlert, aSelected: Boolean): TBadgeColors;
function BadgePaintText(const aBadge: TRepoBadge; const aHighContrast: Boolean): string;
function ContrastRatio(const aFirst, aSecond: TColor): Double;
function IsHighContrastActive: Boolean;

implementation

uses
  System.Classes, System.Generics.Collections, System.Math, System.StrUtils, System.SysUtils,
  Winapi.Windows,
  AutoFree,
  UModels;

const
  cBadgeText = TColor($001A1A1A);
  cAlertFill = TColor($00B8DCFF);
  cAlertBorder = TColor($00145A9A);
  cNeutralFill = TColor($00F1F1F1);
  cNeutralBorder = TColor($00A0A0A0);
  cAlertMarker = '! ';

resourcestring
  rsBadgeWaiting = 'Not analyzed';
  rsBadgeCommittedAnalyzing = 'Committed, analyzing...';
  rsBadgeFallbackAhead = 'Ahead of %s: %d';
  rsBadgeFallbackBehind = 'Behind %s: %d';
  rsBadgeFallbackDiverged = 'Diverged from %s: %d ahead, %d behind';
  rsBadgeBranch = 'Branch: %s';
  rsBadgePullFailed = 'Pull failed';
  rsBadgePushFailed = 'Push failed';
  rsBadgeScanFailed = 'Analysis failed';
  rsBadgeUnrelatedHistory = 'Unrelated history';
  rsBadgeFetchFailed = 'Fetch failed';
  rsBadgeNoOrigin = 'No origin';
  rsBadgeNoUpstream = 'No upstream';
  rsBadgeDiverged = 'Diverged: %d ahead, %d behind';
  rsBadgeBehind = 'Behind: %d';
  rsBadgeAhead = 'Ahead: %d';
  rsBadgeSyncOk = 'Up to date';
  rsBadgeDirty = 'Dirty';
  rsBadgeSubmoduleNoFastForward = 'No fast-forward to %s';

function BuildDirtyBadge(const aDirtySummary: string): string;
var
  lText: string;
  lParts: TArray<string>;
  lFiles: TList<string>;
  g: TGarbos;
  lItem: string;
  lTrimmed: string;
  lOut: TStringList;
  lExtra: Integer;
  lToken: string;
  lPos: Integer;
begin
  lText := Trim(aDirtySummary);
  if lText = '' then
  begin
    Result := rsBadgeDirty;
    Exit;
  end;

  lText := StringReplace(lText, #13#10, ',', [rfReplaceAll]);
  lText := StringReplace(lText, #10, ',', [rfReplaceAll]);
  lText := StringReplace(lText, ';', ',', [rfReplaceAll]);
  lText := StringReplace(lText, '|', ',', [rfReplaceAll]);

  lParts := SplitString(lText, ',');
  GC(lFiles, TList<string>.Create, g);
  for lItem in lParts do
  begin
    lTrimmed := Trim(lItem);
    if lTrimmed = '' then
      Continue;
    if (Length(lTrimmed) >= 3) and (lTrimmed[3] = ' ') then
      lTrimmed := Trim(Copy(lTrimmed, 4, MaxInt))
    else begin
      lPos := LastDelimiter(' ', lTrimmed);
      if lPos > 0 then
      begin
        lToken := Trim(Copy(lTrimmed, lPos + 1, MaxInt));
        if lToken <> '' then
          lTrimmed := lToken;
      end;
    end;
    if lTrimmed <> '' then
      lFiles.Add(lTrimmed);
  end;

  if lFiles.Count = 0 then
  begin
    Result := rsBadgeDirty;
    Exit;
  end;

  GC(lOut, TStringList.Create, g);
  lOut.Delimiter := ',';
  lOut.StrictDelimiter := True;
  lExtra := 0;
  for lItem in lFiles do
  begin
    if lOut.Count < 3 then
      lOut.Add(lItem)
    else
      Inc(lExtra);
  end;

  Result := rsBadgeDirty + ': ' + StringReplace(lOut.CommaText, ',', ', ', [rfReplaceAll]);
  if lExtra > 0 then
    Result := Result + ' +' + IntToStr(lExtra);
end;

function LinearChannel(const aValue: Byte): Double;
var
  lValue: Double;
begin
  lValue := aValue / 255;
  if lValue <= 0.03928 then
    Result := lValue / 12.92
  else
    Result := Power((lValue + 0.055) / 1.055, 2.4);
end;

function RelativeLuminance(const aColor: TColor): Double;
var
  lRgb: Cardinal;
begin
  lRgb := ColorToRGB(aColor);
  Result := 0.2126 * LinearChannel(GetRValue(lRgb)) + 0.7152 * LinearChannel(GetGValue(lRgb)) +
    0.0722 * LinearChannel(GetBValue(lRgb));
end;

function ContrastRatio(const aFirst, aSecond: TColor): Double;
var
  lFirst, lSecond: Double;
begin
  lFirst := RelativeLuminance(aFirst);
  lSecond := RelativeLuminance(aSecond);
  Result := (Max(lFirst, lSecond) + 0.05) / (Min(lFirst, lSecond) + 0.05);
end;

function IsHighContrastActive: Boolean;
var
  lInfo: THighContrast;
begin
  lInfo := Default(THighContrast);
  lInfo.cbSize := SizeOf(lInfo);
  Result := SystemParametersInfo(SPI_GETHIGHCONTRAST, SizeOf(lInfo), @lInfo, 0) and
    ((lInfo.dwFlags and HCF_HIGHCONTRASTON) <> 0);
end;

function BadgeColors(const aHighContrast, aAlert, aSelected: Boolean): TBadgeColors;
begin
  if aHighContrast then
  begin
    // Contrast themes: system pairs only; the border and a text marker identify an alert.
    if aSelected then
    begin
      Result.Background := clHighlight;
      Result.Text := clHighlightText;
    end else
    begin
      Result.Background := clWindow;
      Result.Text := clWindowText;
    end;
    if aAlert then
      Result.Border := Result.Text
    else
      Result.Border := Result.Background;
    Exit;
  end;
  // Ordinary themes: fixed text on fixed fills, so neither side depends on the theme.
  Result.Text := cBadgeText;
  if aAlert then
  begin
    Result.Background := cAlertFill;
    Result.Border := cAlertBorder;
  end else
  begin
    Result.Background := cNeutralFill;
    Result.Border := cNeutralBorder;
  end;
  if aSelected then
    Result.Border := clHighlightText;
end;

function BadgePaintText(const aBadge: TRepoBadge; const aHighContrast: Boolean): string;
begin
  if aHighContrast and aBadge.Alert then
    Result := cAlertMarker + aBadge.Caption
  else
    Result := aBadge.Caption;
end;

procedure AddBadge(const aBadges: TList<TRepoBadge>; const aCaption: string; const aAlert: Boolean;
  const aIsBranch: Boolean = False);
var
  lBadge: TRepoBadge;
begin
  lBadge.Caption := aCaption;
  lBadge.Alert := aAlert;
  lBadge.IsBranch := aIsBranch;
  aBadges.Add(lBadge);
end;

procedure AddSyncBadges(const aBadges: TList<TRepoBadge>; const aStatus: TRepoStatus);
var
  lDivergedShown, lNoTracking: Boolean;
begin
  lDivergedShown := False;
  lNoTracking := aStatus.UpstreamIsFallback and not SameText(aStatus.Branch, cDetachedBranch);
  // A failed fetch leaves the locally computed counts valid, so their badge stays beside it.
  if aStatus.FetchFailed then
    AddBadge(aBadges, rsBadgeFetchFailed, True);
  if aStatus.HasOrigin and lNoTracking and (aStatus.Upstream <> '') then
    AddBadge(aBadges, rsBadgeNoUpstream, True);
  if not aStatus.HasOrigin then
    AddBadge(aBadges, rsBadgeNoOrigin, True)
  else if aStatus.Upstream = '' then
    AddBadge(aBadges, rsBadgeNoUpstream, True)
  else if aStatus.UnrelatedHistory then
    AddBadge(aBadges, rsBadgeUnrelatedHistory, True)
  else if (aStatus.Ahead > 0) and (aStatus.Behind > 0) then
  begin
    if lNoTracking then
      AddBadge(aBadges, Format(rsBadgeFallbackDiverged, [aStatus.Upstream, aStatus.Ahead, aStatus.Behind]), True)
    else
      AddBadge(aBadges, Format(rsBadgeDiverged, [aStatus.Ahead, aStatus.Behind]), True);
    lDivergedShown := True;
  end else if aStatus.Behind > 0 then
  begin
    if lNoTracking then
      AddBadge(aBadges, Format(rsBadgeFallbackBehind, [aStatus.Upstream, aStatus.Behind]), True)
    else
      AddBadge(aBadges, Format(rsBadgeBehind, [aStatus.Behind]), True);
  end else if aStatus.Ahead > 0 then
  begin
    if lNoTracking then
      AddBadge(aBadges, Format(rsBadgeFallbackAhead, [aStatus.Upstream, aStatus.Ahead]), True)
    else
      AddBadge(aBadges, Format(rsBadgeAhead, [aStatus.Ahead]), True);
  end
  else if not aStatus.FetchFailed and not lNoTracking then
    AddBadge(aBadges, rsBadgeSyncOk, False);

  // The Diverged badge already says that the upstream cannot be fast-forwarded to.
  if aStatus.NeedsRealign and
    not (lDivergedShown and SameText(aStatus.SubmoduleMainRemoteRef, aStatus.Upstream)) then
    AddBadge(aBadges, Format(rsBadgeSubmoduleNoFastForward, [aStatus.SubmoduleMainRemoteRef]), True);
end;

function BuildRepoBadges(const aItem: TRepoListItem): TArray<TRepoBadge>;
var
  g: TGarbos;
  lBadges: TList<TRepoBadge>;
begin
  GC(lBadges, TList<TRepoBadge>.Create, g);
  if aItem.State = TRepoListItemState.rlisWaiting then
    AddBadge(lBadges, rsBadgeWaiting, False)
  else if aItem.Status.CommittedAnalyzing then
  begin
    AddBadge(lBadges, Format(rsBadgeBranch, [aItem.Status.Branch]), False, True);
    AddBadge(lBadges, rsBadgeCommittedAnalyzing, False);
  end else
  begin
    if Trim(aItem.Status.LastPullError) <> '' then
      AddBadge(lBadges, rsBadgePullFailed, True);
    if Trim(aItem.Status.LastPushError) <> '' then
      AddBadge(lBadges, rsBadgePushFailed, True);
    if aItem.Status.ScanFailed then
      AddBadge(lBadges, rsBadgeScanFailed, True)
    else
    begin
      AddBadge(lBadges, Format(rsBadgeBranch, [aItem.Status.Branch]), False, True);
      AddSyncBadges(lBadges, aItem.Status);
      if aItem.Status.IsDirty then
        AddBadge(lBadges, BuildDirtyBadge(aItem.Status.DirtySummary), True);
    end;
  end;
  Result := lBadges.ToArray;
end;

end.
