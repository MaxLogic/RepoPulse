unit URepoBadges;

// One wording source for the painted repository badges and the accessible row text.

interface

uses
  URepoListModel;

type
  TRepoBadge = record
    Caption: string;
    Alert: Boolean;
  end;

function BuildRepoBadges(const aItem: TRepoListItem): TArray<TRepoBadge>;

implementation

uses
  System.Classes, System.Generics.Collections, System.StrUtils, System.SysUtils,
  AutoFree,
  UModels;

resourcestring
  rsBadgeWaiting = 'Not analyzed';
  rsBadgeBranch = 'Branch: %s';
  rsBadgePullFailed = 'Pull failed';
  rsBadgePushFailed = 'Push failed';
  rsBadgeScanFailed = 'Scan failed';
  rsBadgeUnrelatedHistory = 'Unrelated history';
  rsBadgeFetchFailed = 'Fetch failed';
  rsBadgeNoOrigin = 'No origin';
  rsBadgeNoUpstream = 'No upstream';
  rsBadgeDiverged = 'Diverged: %d ahead, %d behind';
  rsBadgeBehind = 'Behind: %d';
  rsBadgeAhead = 'Ahead: %d';
  rsBadgeSyncOk = 'Clean';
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

procedure AddBadge(const aBadges: TList<TRepoBadge>; const aCaption: string; const aAlert: Boolean);
var
  lBadge: TRepoBadge;
begin
  lBadge.Caption := aCaption;
  lBadge.Alert := aAlert;
  aBadges.Add(lBadge);
end;

procedure AddSyncBadges(const aBadges: TList<TRepoBadge>; const aStatus: TRepoStatus);
var
  lDivergedShown: Boolean;
begin
  lDivergedShown := False;
  if aStatus.FetchFailed then
    AddBadge(aBadges, rsBadgeFetchFailed, True)
  else if not aStatus.HasOrigin then
    AddBadge(aBadges, rsBadgeNoOrigin, True)
  else if aStatus.Upstream = '' then
    AddBadge(aBadges, rsBadgeNoUpstream, True)
  else if aStatus.UnrelatedHistory then
    AddBadge(aBadges, rsBadgeUnrelatedHistory, True)
  else if (aStatus.Ahead > 0) and (aStatus.Behind > 0) then
  begin
    AddBadge(aBadges, Format(rsBadgeDiverged, [aStatus.Ahead, aStatus.Behind]), True);
    lDivergedShown := True;
  end else if aStatus.Behind > 0 then
    AddBadge(aBadges, Format(rsBadgeBehind, [aStatus.Behind]), True)
  else if aStatus.Ahead > 0 then
    AddBadge(aBadges, Format(rsBadgeAhead, [aStatus.Ahead]), True)
  else
    AddBadge(aBadges, rsBadgeSyncOk, False);

  // The Diverged badge already says that the upstream cannot be fast-forwarded to.
  if aStatus.SubmoduleNeedsMainFastForward and (not aStatus.UnrelatedHistory) and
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
  else
  begin
    if Trim(aItem.Status.LastPullError) <> '' then
      AddBadge(lBadges, rsBadgePullFailed, True);
    if Trim(aItem.Status.LastPushError) <> '' then
      AddBadge(lBadges, rsBadgePushFailed, True);
    if aItem.Status.ScanFailed then
      AddBadge(lBadges, rsBadgeScanFailed, True)
    else
    begin
      AddBadge(lBadges, Format(rsBadgeBranch, [aItem.Status.Branch]), False);
      AddSyncBadges(lBadges, aItem.Status);
      if aItem.Status.IsDirty then
        AddBadge(lBadges, BuildDirtyBadge(aItem.Status.DirtySummary), True);
    end;
  end;
  Result := lBadges.ToArray;
end;

end.
