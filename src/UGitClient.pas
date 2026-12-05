unit UGitClient;

interface

uses
  System.Classes, System.Diagnostics, System.Generics.Collections, System.IOUtils,
  System.StrUtils, System.SysUtils,

  Winapi.Windows,

  AutoFree, maxLogic.ioutils, maxLogic.StrUtils,
  UModels;

resourcestring
  rsBranchDetached = '(detached)';
  rsBranchUnknown = '(unknown)';
  rsSummaryMore = ' ...(+ %d)';
  rsDirtyStaged = 'Staged';
  rsDirtyUnstaged = 'Unstaged';
  rsDirtyUntracked = 'Untracked';
  rsDirtyMixed = 'Mixed';

type
  TWriteAccessInfo = record
    Exists: Boolean;
    Writable: Boolean;
    ReadOnly: Boolean;
    Error: string;
  end;

  TGitWriteDiagnostics = record
    GitMarkerPath: string;
    GitMarkerIsFile: Boolean;
    GitDirPath: string;
    GitDirInfo: TWriteAccessInfo;
    ModulesPath: string;
    ModulesInfo: TWriteAccessInfo;
  end;

  TGitStatusParse = record
    HasStaged: Boolean;
    HasUnstaged: Boolean;
    HasUntracked: Boolean;
    Summary: string;
  end;

  TGitCommitState = (gcsModified, gcsAdded, gcsDeleted, gcsRenamed, gcsUntracked, gcsConflicted);

  TGitCommitChange = record
    Path: string;
    OriginalPath: string;
    State: TGitCommitState;
  end;

  // The repository facts that a Realign confirmation states and the verified Realign checks again.
  TRealignState = record
    TargetRef: string;
    BranchName: string;
    TargetCommit: string;
    HeadRef: string;
    HeadCommit: string;
    LocalBranchCommit: string;
    TrackedChanges: string;
    DiscardedCommits: Integer;
    function Matches(const aOther: TRealignState): Boolean;
  end;

  TGitClient = class
  private
    function BuildCommandLine(const aExe: string; const aArgs: TArray<string>): string;
    function QuoteArg(const aArg: string): string;
    function TryReadAvailableFromPipe(const aPipe: THandle; out aBytes: TBytes; out aDidRead: Boolean; out aError: string): Boolean;
    function TryRunProcess(const aCommandLine: string; const aWorkDir: string;
      const aTimeoutMs: Cardinal; out aExitCode: Cardinal; out aOutput: TBytes; out aError: string;
      const aIndexFile: string = ''): Boolean;
    function TryRunGitWithIndex(const aRepo: string; const aArgs: TArray<string>; out aResult: TGitResult;
      out aError: string; aTimeoutMs: Cardinal; const aIndexFile: string): Boolean;
    function GetWriteAccessInfo(const aPath: string): TWriteAccessInfo;
    function TryGetDetachedPullTarget(const aRepoRoot: string; out aRemote,
      aBranch, aError: string): Boolean;
    function ShouldRetryFetch(const aOutput: string): Boolean;
    function TryRunRealignStep(const aRepoRoot: string; const aArgs: TArray<string>;
      const aTimeoutMs: Cardinal; out aError: string): Boolean;
    function TryReadRealignRef(const aRepoRoot: string; const aArgs: TArray<string>; out aValue: string;
      out aError: string): Boolean;
    function TryCheckUntrackedInTheWay(const aRepoRoot, aTargetCommit: string; out aError: string): Boolean;
    function TryReadRealignList(const aRepoRoot: string; const aArgs: TArray<string>; out aItems: TArray<string>;
      out aError: string): Boolean;
    function TryReadRewrittenPaths(const aRepoRoot, aTargetCommit: string;
      const aPaths, aReplacedSubmodules: TList<string>; out aError: string): Boolean;
  public
    function TryRunGit(const aRepo: string; const aArgs: TArray<string>; out aResult: TGitResult;
      out aError: string; const aTimeoutMs: Cardinal = 0): Boolean;
    function TryGetRepoRoot(const aPath: string; out aRepoRoot: string; out aError: string): Boolean;
    function TryGetSuperprojectRoot(const aRepoRoot: string; out aSuperprojectRoot: string;
      out aError: string): Boolean;
    function TryIsInsideWorkTree(const aRepoRoot: string; out aIsInside: Boolean; out aError: string): Boolean;
    function TryGetBranch(const aRepoRoot: string; out aBranch: string; out aError: string): Boolean;
    function TryGetUpstream(const aRepoRoot: string; out aUpstream: string; out aError: string): Boolean;
    function TryGetRemoteUrl(const aRepoRoot: string; const aRemote: string; out aRemoteUrl: string;
      out aError: string): Boolean;
    function TryGetOriginUrl(const aRepoRoot: string; out aOriginUrl: string; out aError: string): Boolean;
    function TryFetchRemote(const aRepoRoot: string; const aRemote: string; const aTimeoutMs: Cardinal;
      out aError: string): Boolean;
    function TryFetchOrigin(const aRepoRoot: string; const aTimeoutMs: Cardinal; out aError: string): Boolean;
    function TryGetStatusPorcelain(const aRepoRoot: string; out aLines: TArray<string>; out aError: string): Boolean;
    function TryGetAheadBehind(const aRepoRoot: string; const aUpstream: string; out aAhead: Integer;
      out aBehind: Integer; out aError: string): Boolean;
    function TryGetPreferredOriginMainRef(const aRepoRoot: string; out aMainRef: string; out aError: string): Boolean;
    function TryGetGitWriteDiagnostics(const aRepoRoot: string; out aDiag: TGitWriteDiagnostics;
      out aError: string): Boolean;
    function TryPull(const aRepoRoot: string; out aError: string): Boolean;
    function TryPush(const aRepoRoot: string; out aError: string): Boolean;
    function TryGetCommitChanges(const aRepoRoot: string; aLimit: Integer;
      out aChanges: TArray<TGitCommitChange>; out aTotal: Integer; out aError: string): Boolean;
    function TryCommitSelected(const aRepoRoot, aMessage: string; const aPaths: TArray<string>;
      out aError: string): Boolean;
    function TryCommit(const aRepoRoot: string; const aMessage: string; out aError: string): Boolean;
    function TryFixSubmoduleFastForwardToMain(const aRepoRoot: string; const aMainRef: string;
      out aError: string): Boolean;
    // Reads local data only; no network access.
    function TryReadRealignState(const aRepoRoot: string; const aMainRef: string; out aState: TRealignState;
      out aError: string): Boolean;
    // Realign that discards nothing beyond aConfirmed: it stops before "reset" when anything differs.
    function TryRealignConfirmed(const aRepoRoot: string; const aConfirmed: TRealignState;
      out aError: string): Boolean;
    class function ParseStatusPorcelain(const aLines: TArray<string>): TGitStatusParse; static;
    class function ParseAheadBehind(const aLine: string; out aAhead: Integer; out aBehind: Integer): Boolean; static;
    class function IsPullConflictError(const aError: string): Boolean; static;
  end;

implementation

const
  cGitExe = 'git';
  cDefaultNetworkTimeoutMs = 60000;
  cDefaultGitTimeoutMs = 20000;

type
  TEnvOverride = record
    Name: string;
    Value: string;
    class function Create(const aName: string; const aValue: string): TEnvOverride; static;
  end;

function BuildEnvBlock(const aOverrides: array of TEnvOverride): string;
var
  g: TGarbos;
  lEnv: PWideChar;
  lP: PWideChar;
  lEq: PWideChar;
  lName: string;
  lValue: string;
  lDict: TDictionary<string, string>;
  lExtra: TList<string>;
  lPair: TPair<string, string>;
  lLine: string;
  i: Integer;
begin
  Result := '';

  GC(lDict, TDictionary<string, string>.Create(TFastCaseAwareComparer.OrdinalIgnoreCase), g);
  GC(lExtra, TList<string>.Create, g);

  lEnv := GetEnvironmentStringsW;
  if lEnv <> nil then
  begin
    try
      lP := lEnv;
      while lP^ <> #0 do
      begin
        lLine := lP;
        lEq := StrScan(lP, '=');
        if lEq = lP then
        begin
          lExtra.Add(lLine);
        end else if lEq <> nil then
        begin
          SetString(lName, lP, lEq - lP);
          lValue := lEq + 1;
          lDict.AddOrSetValue(lName, lValue);
        end;
        Inc(lP, lstrlenW(lP) + 1);
      end;
    finally
      FreeEnvironmentStringsW(lEnv);
    end;
  end;

  for i := 0 to High(aOverrides) do
    lDict.AddOrSetValue(aOverrides[i].Name, aOverrides[i].Value);

  for lLine in lExtra do
    Result := Result + lLine + #0;
  for lPair in lDict do
    Result := Result + lPair.Key + '=' + lPair.Value + #0;

  Result := Result + #0;
  UniqueString(Result);
end;

class function TEnvOverride.Create(const aName: string; const aValue: string): TEnvOverride;
begin
  Result.Name := aName;
  Result.Value := aValue;
end;

function OpenNullInputHandle(out aError: string): THandle;
begin
  aError := '';
  Result := CreateFile('NUL', GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING,
    FILE_ATTRIBUTE_NORMAL, 0);
  if Result = INVALID_HANDLE_VALUE then
  begin
    aError := SysErrorMessage(GetLastError);
    Result := 0;
  end;
end;

function TGitClient.BuildCommandLine(const aExe: string; const aArgs: TArray<string>): string;
var
  g: TGarbos;
  i: Integer;
  lParts: TStringBuilder;
begin
  GC(lParts, TStringBuilder.Create, g);
  lParts.Append(QuoteArg(aExe));
  for i := 0 to Length(aArgs) - 1 do
  begin
    lParts.Append(' ');
    lParts.Append(QuoteArg(aArgs[i]));
  end;
  Result := lParts.ToString;
end;

function TGitClient.QuoteArg(const aArg: string): string;
var
  lNeedsQuote: Boolean;
  lValue: string;
  lBackslashCount: Integer;
  i: Integer;
  lChar: Char;
begin
  lValue := aArg;
  if lValue = '' then
    Exit('""');

  lNeedsQuote := lValue.Contains(' ') or lValue.Contains(#9) or lValue.Contains('"');
  if not lNeedsQuote then
    Exit(lValue);

  Result := '"';
  lBackslashCount := 0;
  for i := 1 to Length(lValue) do
  begin
    lChar := lValue[i];
    if lChar = '\' then
    begin
      Inc(lBackslashCount);
      Continue;
    end;

    if lChar = '"' then
    begin
      Result := Result + StringOfChar('\', lBackslashCount * 2 + 1) + '"';
      lBackslashCount := 0;
      Continue;
    end;

    if lBackslashCount > 0 then
    begin
      Result := Result + StringOfChar('\', lBackslashCount);
      lBackslashCount := 0;
    end;
    Result := Result + lChar;
  end;

  if lBackslashCount > 0 then
    Result := Result + StringOfChar('\', lBackslashCount * 2);
  Result := Result + '"';
end;

function TGitClient.TryReadAvailableFromPipe(const aPipe: THandle; out aBytes: TBytes; out aDidRead: Boolean; out aError: string): Boolean;
var
  lBuffer: array[0..4095] of Byte;
  lRead: Cardinal;
  lAvail: Cardinal;
begin
  aError := '';
  aDidRead := False;
  aBytes := [];
  Result := True;

  lAvail := 0;
  if not PeekNamedPipe(aPipe, nil, 0, nil, @lAvail, nil) then
  begin
    if GetLastError = ERROR_BROKEN_PIPE then
      Exit(True);
    aError := SysErrorMessage(GetLastError);
    Exit(False);
  end;
  if lAvail = 0 then
    Exit(True);

  lRead := 0;
  if not ReadFile(aPipe, lBuffer, SizeOf(lBuffer), lRead, nil) then
  begin
    if GetLastError = ERROR_BROKEN_PIPE then
      Exit(True);
    aError := SysErrorMessage(GetLastError);
    Exit(False);
  end;
  if lRead = 0 then
    Exit(True);

  SetLength(aBytes, lRead);
  Move(lBuffer[0], aBytes[0], lRead);
  aDidRead := True;
end;

function TGitClient.TryRunProcess(const aCommandLine: string; const aWorkDir: string;
  const aTimeoutMs: Cardinal; out aExitCode: Cardinal; out aOutput: TBytes; out aError: string;
  const aIndexFile: string): Boolean;
var
  lSecAttr: TSecurityAttributes;
  lRead: THandle;
  lWrite: THandle;
  lStartInfo: TStartupInfoW;
  lProcInfo: TProcessInformation;
  lWait: Cardinal;
  lSw: TStopwatch;
  lTimedOut: Boolean;
  lExit: Cardinal;
  lCmd: string;
  lPipeError: string;
  lDidRead: Boolean;
  lChunk: TBytes;
  lOut: TBytesStream;
  lNullIn: THandle;
  lNullErr: string;
  lOverrides: TArray<TEnvOverride>;
  lEnvBlock: string;
  lEnvPtr: Pointer;
  lEffectiveTimeout: Cardinal;
  g: TGarbos;
begin
  Result := False;
  aError := '';
  aExitCode := 0;
  aOutput := [];

  if aTimeoutMs > 0 then
    lEffectiveTimeout := aTimeoutMs
  else
    lEffectiveTimeout := cDefaultGitTimeoutMs;

  GC(lOut, TBytesStream.Create, g);

  lSecAttr.nLength := SizeOf(lSecAttr);
  lSecAttr.lpSecurityDescriptor := nil;
  lSecAttr.bInheritHandle := True;

  if not CreatePipe(lRead, lWrite, @lSecAttr, 0) then
  begin
    aError := SysErrorMessage(GetLastError);
    Exit(False);
  end;

  SetHandleInformation(lRead, HANDLE_FLAG_INHERIT, 0);

  lNullIn := OpenNullInputHandle(lNullErr);
  if lNullIn = 0 then
  begin
    CloseHandle(lWrite);
    CloseHandle(lRead);
    aError := lNullErr;
    Exit(False);
  end;

  ZeroMemory(@lStartInfo, SizeOf(lStartInfo));
  lStartInfo.cb := SizeOf(lStartInfo);
  lStartInfo.dwFlags := STARTF_USESTDHANDLES;
  lStartInfo.hStdOutput := lWrite;
  lStartInfo.hStdError := lWrite;
  lStartInfo.hStdInput := lNullIn;

  ZeroMemory(@lProcInfo, SizeOf(lProcInfo));
  lCmd := aCommandLine;
  UniqueString(lCmd);

  lOverrides := [
    TEnvOverride.Create('GIT_TERMINAL_PROMPT', '0'),
    TEnvOverride.Create('GCM_INTERACTIVE', 'Never'),
    TEnvOverride.Create('GIT_OPTIONAL_LOCKS', '0')
  ];
  if aIndexFile <> '' then
    lOverrides := lOverrides + [TEnvOverride.Create('GIT_INDEX_FILE', aIndexFile)];
  lEnvBlock := BuildEnvBlock(lOverrides);
  lEnvPtr := PWideChar(lEnvBlock);

  if not CreateProcessW(nil, PWideChar(lCmd), nil, nil, True, CREATE_NO_WINDOW or CREATE_UNICODE_ENVIRONMENT,
    lEnvPtr, PWideChar(aWorkDir), lStartInfo, lProcInfo) then
  begin
    aError := SysErrorMessage(GetLastError);
    CloseHandle(lNullIn);
    CloseHandle(lWrite);
    CloseHandle(lRead);
    Exit(False);
  end;

  CloseHandle(lWrite);
  CloseHandle(lNullIn);

  lTimedOut := False;
  lSw := TStopwatch.StartNew;

  repeat
    repeat
      if not TryReadAvailableFromPipe(lRead, lChunk, lDidRead, lPipeError) then
      begin
        aError := lPipeError;
        Break;
      end;
      if lDidRead and (Length(lChunk) > 0) then
        lOut.WriteBuffer(lChunk[0], Length(lChunk));
    until not lDidRead or (lSw.ElapsedMilliseconds >= lEffectiveTimeout);

    if aError <> '' then
      Break;

    lWait := WaitForSingleObject(lProcInfo.hProcess, 50);
    if (lEffectiveTimeout > 0) and (lSw.ElapsedMilliseconds > lEffectiveTimeout) then
    begin
      TerminateProcess(lProcInfo.hProcess, 1);
      lTimedOut := True;
      Break;
    end;
  until lWait <> WAIT_TIMEOUT;

  while not lTimedOut do
  begin
    if not TryReadAvailableFromPipe(lRead, lChunk, lDidRead, lPipeError) then
    begin
      if aError = '' then
        aError := lPipeError
      else begin
        if lPipeError <> '' then
          aError := aError + ' | ' + lPipeError;
      end;
      Break;
    end;
    if not lDidRead then
      Break;
    lOut.WriteBuffer(lChunk[0], Length(lChunk));
  end;

  if GetExitCodeProcess(lProcInfo.hProcess, lExit) then
    aExitCode := lExit;

  CloseHandle(lProcInfo.hProcess);
  CloseHandle(lProcInfo.hThread);
  CloseHandle(lRead);

  if lTimedOut then
  begin
    if aError <> '' then
      aError := aError + ' | process timeout'
    else
      aError := 'process timeout';
  end;

  aOutput := lOut.Bytes;
  SetLength(aOutput, lOut.Size);

  Result := not lTimedOut and (aError = '');
end;

function TGitClient.TryRunGit(const aRepo: string; const aArgs: TArray<string>; out aResult: TGitResult;
  out aError: string; const aTimeoutMs: Cardinal): Boolean;
begin
  Result := TryRunGitWithIndex(aRepo, aArgs, aResult, aError, aTimeoutMs, '');
end;

function TGitClient.TryRunGitWithIndex(const aRepo: string; const aArgs: TArray<string>;
  out aResult: TGitResult; out aError: string; aTimeoutMs: Cardinal; const aIndexFile: string): Boolean;
var
  lCmd: string;
  lBytes: TBytes;
  lText: string;
  lExit: Cardinal;
begin
  aResult := Default(TGitResult);
  aError := '';

  lCmd := BuildCommandLine(cGitExe, aArgs);
  if not TryRunProcess(lCmd, aRepo, aTimeoutMs, lExit, lBytes, aError, aIndexFile) then
    Exit(False);

  aResult.ExitCode := lExit;
  if Length(lBytes) > 0 then
  begin
    try
      lText := TEncoding.UTF8.GetString(lBytes);
    except
      lText := TEncoding.Default.GetString(lBytes);
    end;
  end else begin
    lText := '';
  end;

  aResult.OutputText := lText;
  if lText <> '' then
    aResult.OutputLines := lText.Replace(#13, '').Split([#10])
  else
    aResult.OutputLines := [];

  Result := True;
end;

function TGitClient.TryGetRepoRoot(const aPath: string; out aRepoRoot: string; out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
begin
  aRepoRoot := '';
  aError := '';

  if not TryRunGit(aPath, ['rev-parse', '--show-toplevel'], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;

  if lRes.ExitCode <> 0 then
  begin
    aError := lRes.OutputText.Trim;
    Exit(False);
  end;

  if Length(lRes.OutputLines) > 0 then
    aRepoRoot := lRes.OutputLines[0].Trim;
  Result := aRepoRoot <> '';
  if not Result then
    aError := 'empty repo root';
end;

function TGitClient.TryGetSuperprojectRoot(const aRepoRoot: string; out aSuperprojectRoot: string;
  out aError: string): Boolean;
var
  lResult: TGitResult;
  lError: string;
begin
  aSuperprojectRoot := '';
  aError := '';

  if not TryRunGit(aRepoRoot, ['rev-parse', '--show-superproject-working-tree'], lResult, lError, 0) then
  begin
    aError := lError;
    Exit(False);
  end;
  if lResult.ExitCode <> 0 then
  begin
    aError := lResult.OutputText.Trim;
    Exit(False);
  end;

  if (Length(lResult.OutputLines) > 0) and (lResult.OutputLines[0].Trim <> '') then
    aSuperprojectRoot := ExcludeTrailingPathDelimiter(
      TPath.GetFullPath(lResult.OutputLines[0].Trim.Replace('/', PathDelim)));
  Result := True;
end;

function TGitClient.TryIsInsideWorkTree(const aRepoRoot: string; out aIsInside: Boolean; out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
begin
  aIsInside := False;
  if not TryRunGit(aRepoRoot, ['rev-parse', '--is-inside-work-tree'], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;
  if lRes.ExitCode <> 0 then
  begin
    aError := lRes.OutputText.Trim;
    Exit(False);
  end;
  if Length(lRes.OutputLines) > 0 then
    aIsInside := SameText(lRes.OutputLines[0].Trim, 'true');
  Result := True;
end;

function TGitClient.TryGetBranch(const aRepoRoot: string; out aBranch: string; out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
begin
  aBranch := rsBranchUnknown;
  if not TryRunGit(aRepoRoot, ['rev-parse', '--abbrev-ref', 'HEAD'], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;
  if lRes.ExitCode = 0 then
  begin
    if Length(lRes.OutputLines) > 0 then
      aBranch := lRes.OutputLines[0].Trim;
  end;
  if SameText(aBranch, 'HEAD') then
    aBranch := rsBranchDetached;
  Result := True;
end;

function TGitClient.TryGetUpstream(const aRepoRoot: string; out aUpstream: string; out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
begin
  aUpstream := '';
  if not TryRunGit(aRepoRoot, ['rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}'], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;
  if lRes.ExitCode = 0 then
  begin
    if Length(lRes.OutputLines) > 0 then
      aUpstream := lRes.OutputLines[0].Trim;
  end;
  Result := True;
end;

function TGitClient.TryGetRemoteUrl(const aRepoRoot: string; const aRemote: string; out aRemoteUrl: string;
  out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
begin
  aRemoteUrl := '';
  aError := '';
  if aRemote.Trim = '' then
  begin
    aError := 'remote name is required';
    Exit(False);
  end;

  if not TryRunGit(aRepoRoot, ['remote', 'get-url', aRemote], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;
  if lRes.ExitCode = 0 then
  begin
    if Length(lRes.OutputLines) > 0 then
      aRemoteUrl := lRes.OutputLines[0].Trim;
  end;
  Result := True;
end;

function TGitClient.TryGetOriginUrl(const aRepoRoot: string; out aOriginUrl: string; out aError: string): Boolean;
begin
  Result := TryGetRemoteUrl(aRepoRoot, 'origin', aOriginUrl, aError);
end;

function TGitClient.TryFetchRemote(const aRepoRoot: string; const aRemote: string; const aTimeoutMs: Cardinal;
  out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
  lRetry: Boolean;
begin
  aError := '';
  if aRemote.Trim = '' then
  begin
    aError := 'remote name is required';
    Exit(False);
  end;
  if not TryRunGit(aRepoRoot, ['fetch', '--prune', aRemote], lRes, lErr, aTimeoutMs) then
  begin
    aError := lErr;
    Exit(False);
  end;
  if lRes.ExitCode = 0 then
    Exit(True);

  aError := lRes.OutputText.Trim;
  lRetry := ShouldRetryFetch(lRes.OutputText);
  if lRetry then
  begin
    Sleep(3000);
    if not TryRunGit(aRepoRoot, ['fetch', '--prune', aRemote], lRes, lErr, aTimeoutMs) then
    begin
      aError := lErr;
      Exit(False);
    end;
    if lRes.ExitCode = 0 then
      Exit(True);
    aError := aError + ' | retry: ' + lRes.OutputText.Trim;
  end;
  Result := False;
end;

function TGitClient.TryFetchOrigin(const aRepoRoot: string; const aTimeoutMs: Cardinal; out aError: string): Boolean;
begin
  Result := TryFetchRemote(aRepoRoot, 'origin', aTimeoutMs, aError);
end;

function TGitClient.TryGetStatusPorcelain(const aRepoRoot: string; out aLines: TArray<string>; out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
  lList: TList<string>;
  g: TGarbos;
  lTokens: TArray<string>;
  lIndex: Integer;
  lToken: string;
  lLine: string;
  lPath: string;
  lX: Char;
  lY: Char;
begin
  aError := '';
  aLines := [];

  if not TryRunGit(aRepoRoot, ['status', '--porcelain', '-z'], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;

  if lRes.ExitCode <> 0 then
  begin
    aError := lRes.OutputText.Trim;
    Exit(False);
  end;

  GC(lList, TList<string>.Create, g);
  if lRes.OutputText <> '' then
  begin
    lTokens := lRes.OutputText.Split([#0], TStringSplitOptions.ExcludeEmpty);
    lIndex := 0;
    while lIndex < Length(lTokens) do
    begin
      lToken := lTokens[lIndex];
      if (Length(lToken) < 3) or (lToken[3] <> ' ') then
      begin
        Inc(lIndex);
        Continue;
      end;

      lX := lToken[1];
      lY := lToken[2];
      lPath := lToken.Substring(3);

      if ((lX = 'R') or (lX = 'C') or (lY = 'R') or (lY = 'C')) and (lIndex + 1 < Length(lTokens)) then
      begin
        lPath := lTokens[lIndex + 1];
        Inc(lIndex);
      end;

      lLine := lToken.Substring(0, 3) + lPath;
      if lLine.Trim <> '' then
        lList.Add(lLine);
      Inc(lIndex);
    end;
  end;

  aLines := lList.ToArray;
  Result := True;
end;

function TGitClient.TryGetAheadBehind(const aRepoRoot: string; const aUpstream: string; out aAhead: Integer;
  out aBehind: Integer; out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
  lLine: string;
begin
  aAhead := 0;
  aBehind := 0;
  aError := '';

  if not TryRunGit(aRepoRoot, ['rev-list', '--left-right', '--count', 'HEAD...' + aUpstream], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;

  if lRes.ExitCode <> 0 then
  begin
    aError := lRes.OutputText.Trim;
    Exit(False);
  end;

  lLine := '';
  if Length(lRes.OutputLines) > 0 then
    lLine := lRes.OutputLines[0].Trim;

  Result := ParseAheadBehind(lLine, aAhead, aBehind);
  if not Result then
    aError := 'failed to parse ahead/behind';
end;

function TGitClient.TryGetPreferredOriginMainRef(const aRepoRoot: string; out aMainRef: string;
  out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
begin
  aMainRef := '';
  aError := '';

  if not TryRunGit(aRepoRoot, ['show-ref', '--verify', '--quiet', 'refs/remotes/origin/main'], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;
  if lRes.ExitCode = 0 then
  begin
    aMainRef := 'origin/main';
    Exit(True);
  end;

  if not TryRunGit(aRepoRoot, ['show-ref', '--verify', '--quiet', 'refs/remotes/origin/master'], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;
  if lRes.ExitCode = 0 then
    aMainRef := 'origin/master';

  Result := True;
end;

function TGitClient.GetWriteAccessInfo(const aPath: string): TWriteAccessInfo;
var
  g: TGarbos;
  lAttr: Cardinal;
  lTmp: string;
  lDir: string;
  lStream: TFileStream;
  lPath: string;
begin
  Result := Default(TWriteAccessInfo);
  if aPath = '' then
  begin
    Result.Error := 'no path';
    Exit;
  end;

  lPath := NormalizePath(aPath);
  if not FileExists(lPath) and not DirectoryExists(lPath) then
  begin
    Result.Exists := False;
    Result.Error := 'missing';
    Exit;
  end;

  Result.Exists := True;
  lAttr := GetFileAttributes(PChar(lPath));
  if lAttr = INVALID_FILE_ATTRIBUTES then
  begin
    Result.Error := SysErrorMessage(GetLastError);
    Result.Writable := False;
    Exit;
  end;
  Result.ReadOnly := (lAttr and FILE_ATTRIBUTE_READONLY) <> 0;

  if Result.ReadOnly then
    Exit;

  try
    if DirectoryExists(lPath) then
      lDir := lPath
    else
      lDir := ExtractFilePath(lPath);
    lTmp := TPath.Combine(lDir, '.permcheck_' + TGuid.NewGuid.ToString);
    GC(lStream, TFileStream.Create(lTmp, fmCreate or fmShareExclusive), g);
    Result.Writable := True;
    g.Clear; // we release the handle before cleanup to avoid self-locking
    if FileExists(lTmp) then
      TFile.Delete(lTmp);
  except
    on E: Exception do
    begin
      Result.Error := E.Message;
      Result.Writable := False;
    end;
  end;
end;

function TGitClient.TryGetGitWriteDiagnostics(const aRepoRoot: string; out aDiag: TGitWriteDiagnostics;
  out aError: string): Boolean;
var
  lGitMarkerPath: string;
  lGitDirPath: string;
  lLine: string;
  lResolved: string;
  lModulesPath: string;
  lModulesRoot: string;
  lNorm: string;
  lTokenPos: Integer;
  lToken: string;
  lRel: string;
  g: TGarbos;
  lLines: TStringList;
begin
  aError := '';
  aDiag := Default(TGitWriteDiagnostics);

  lGitMarkerPath := TPath.Combine(aRepoRoot, '.git');
  aDiag.GitMarkerPath := lGitMarkerPath;

  if DirectoryExists(lGitMarkerPath) then
  begin
    aDiag.GitDirPath := lGitMarkerPath;
  end else if FileExists(lGitMarkerPath) then
  begin
    aDiag.GitMarkerIsFile := True;
    GC(lLines, TStringList.Create, g);
    try
      lLines.LoadFromFile(lGitMarkerPath, TEncoding.UTF8);
      if lLines.Count > 0 then
      begin
        lLine := lLines[0];
        if StartsText('gitdir:', lLine.Trim) then
        begin
          lRel := lLine.Trim.Substring(7).Trim;
          lResolved := TPath.Combine(aRepoRoot, lRel);
          lResolved := TPath.GetFullPath(lResolved);
          lGitDirPath := lResolved;
        end;
      end;
    except
      lGitDirPath := '';
    end;
    aDiag.GitDirPath := lGitDirPath;
  end;

  if aDiag.GitDirPath <> '' then
    aDiag.GitDirInfo := GetWriteAccessInfo(aDiag.GitDirPath);

  lModulesPath := CombinePath([aRepoRoot, '.git', 'modules']);
  lModulesRoot := '';
  if aDiag.GitDirPath <> '' then
  begin
    lNorm := aDiag.GitDirPath.Replace('/', '\');
    lToken := '\.git\modules\';
    lTokenPos := lNorm.ToLowerInvariant.IndexOf(lToken);
    if lTokenPos >= 0 then
      lModulesRoot := lNorm.Substring(0, lTokenPos + lToken.Length - 1).TrimRight(['\']);
  end;

  if DirectoryExists(lModulesPath) then
    aDiag.ModulesPath := lModulesPath
  else if (lModulesRoot <> '') and DirectoryExists(lModulesRoot) then
    aDiag.ModulesPath := lModulesRoot;

  if aDiag.ModulesPath <> '' then
    aDiag.ModulesInfo := GetWriteAccessInfo(aDiag.ModulesPath);

  Result := True;
end;

function TGitClient.ShouldRetryFetch(const aOutput: string): Boolean;
var
  lText: string;
begin
  lText := aOutput.ToLowerInvariant;
  Result := (lText.Contains('failed to connect')) or
    (lText.Contains('could not resolve host')) or
    (lText.Contains('connection timed out')) or
    (lText.Contains('timed out')) or
    (lText.Contains('connection reset')) or
    (lText.Contains('proxy')) or
    (lText.Contains('rate limit')) or
    (lText.Contains('error: 429')) or
    (lText.Contains('temporary failure')) or
    (lText.Contains('recv failure')) or
    (lText.Contains('schannel')) or
    (lText.Contains('gnutls')) or
    (lText.Contains('ssl'));
end;

function TGitClient.TryPull(const aRepoRoot: string; out aError: string): Boolean;
var
  lArgs: TArray<string>;
  lBranch: string;
  lRes: TGitResult;
  lErr: string;
  lPullBranch: string;
  lRemote: string;
begin
  aError := '';
  lArgs := ['pull', '--ff-only'];
  if TryGetBranch(aRepoRoot, lBranch, lErr) and SameText(lBranch, rsBranchDetached) then
  begin
    if not TryGetDetachedPullTarget(aRepoRoot, lRemote, lPullBranch, aError) then
      Exit(False);
    lArgs := ['pull', '--ff-only', lRemote, lPullBranch];
  end;
  if not TryRunGit(aRepoRoot, lArgs, lRes, lErr, cDefaultNetworkTimeoutMs) then
  begin
    aError := lErr;
    Exit(False);
  end;
  Result := lRes.ExitCode = 0;
  if not Result then
    aError := lRes.OutputText.Trim;
end;

function TGitClient.TryGetDetachedPullTarget(const aRepoRoot: string; out aRemote,
  aBranch, aError: string): Boolean;
const
  cRemoteRefPrefix = 'refs/remotes/';
var
  lError: string;
  lRef: string;
  lResult: TGitResult;
  lSlashPos: Integer;
begin
  aRemote := '';
  aBranch := '';
  aError := '';
  lRef := '';
  if TryRunGit(aRepoRoot, ['symbolic-ref', '-q', 'refs/remotes/origin/HEAD'],
    lResult, lError, 0) and (lResult.ExitCode = 0) and
    (Length(lResult.OutputLines) > 0) then
    lRef := Trim(lResult.OutputLines[0]);
  if lRef.StartsWith(cRemoteRefPrefix) then
    Delete(lRef, 1, Length(cRemoteRefPrefix))
  else
    lRef := '';
  if (lRef = '') and not TryGetPreferredOriginMainRef(aRepoRoot, lRef, lError) then
    lRef := '';
  lSlashPos := lRef.IndexOf('/');
  if lSlashPos <= 0 then
  begin
    aError := 'Detached HEAD has no remote default branch to pull.';
    Exit(False);
  end;
  aRemote := lRef.Substring(0, lSlashPos);
  aBranch := lRef.Substring(lSlashPos + 1);
  Result := aBranch <> '';
  if not Result then
    aError := 'Detached HEAD has no remote default branch to pull.';
end;

function TGitClient.TryPush(const aRepoRoot: string; out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
begin
  aError := '';
  if not TryRunGit(aRepoRoot, ['push'], lRes, lErr, cDefaultNetworkTimeoutMs) then
  begin
    aError := lErr;
    Exit(False);
  end;
  Result := lRes.ExitCode = 0;
  if not Result then
    aError := lRes.OutputText.Trim;
end;

function TGitClient.TryGetCommitChanges(const aRepoRoot: string; aLimit: Integer;
  out aChanges: TArray<TGitCommitChange>; out aTotal: Integer; out aError: string): Boolean;
const
  cStatusTimeoutMs = 5000;
var
  lRes: TGitResult;
  lChanges: TList<TGitCommitChange>;
  lChange: TGitCommitChange;
  lOutput: string;
  lEnd: Integer;
  i: Integer;
  x, y: Char;
begin
  Result := False;
  aChanges := [];
  aTotal := 0;
  if not TryRunGit(aRepoRoot, ['-c', 'status.renames=true', 'status', '--porcelain=v1', '-z',
    '--untracked-files=all', '--ignore-submodules=dirty'], lRes, aError, cStatusTimeoutMs) then
    Exit;
  if lRes.ExitCode <> 0 then
  begin
    aError := lRes.OutputText.Trim;
    Exit;
  end;

  lOutput := lRes.OutputText;
  lChanges := TList<TGitCommitChange>.Create;
  try
    i := 1;
    while i <= Length(lOutput) do
    begin
      lEnd := Pos(#0, lOutput, i);
      if (lEnd < i + 4) or (lOutput[i + 2] <> ' ') then
      begin
        aError := 'Git returned an invalid changed-file record.';
        Exit;
      end;
      x := lOutput[i];
      y := lOutput[i + 1];
      lChange := Default(TGitCommitChange);
      if aTotal < aLimit then
        lChange.Path := Copy(lOutput, i + 3, lEnd - i - 3);
      i := lEnd + 1;
      if (x = 'R') or (y = 'R') or (x = 'C') or (y = 'C') then
      begin
        lEnd := Pos(#0, lOutput, i);
        if lEnd <= i then
        begin
          aError := 'Git returned a changed-file record without its original path.';
          Exit;
        end;
        if (x = 'R') or (y = 'R') then
        begin
          lChange.State := gcsRenamed;
          if aTotal < aLimit then
            lChange.OriginalPath := Copy(lOutput, i, lEnd - i);
        end else begin
          lChange.State := gcsAdded;
        end;
        i := lEnd + 1;
      end else if (x = '?') and (y = '?') then
        lChange.State := gcsUntracked
      else if (x = 'U') or (y = 'U') or ((x = y) and CharInSet(x, ['A', 'D'])) then
        lChange.State := gcsConflicted
      else if (x = 'D') or (y = 'D') then
        lChange.State := gcsDeleted
      else if (x = 'A') or (y = 'A') then
        lChange.State := gcsAdded
      else
        lChange.State := gcsModified;

      if aTotal < aLimit then
        lChanges.Add(lChange);
      Inc(aTotal);
    end;
    aChanges := lChanges.ToArray;
    Result := True;
  finally
    lChanges.Free;
  end;
end;

function TGitClient.TryCommitSelected(const aRepoRoot, aMessage: string;
  const aPaths: TArray<string>; out aError: string): Boolean;
var
  lRes: TGitResult;
  lChanges: TArray<TGitCommitChange>;
  lChange: TGitCommitChange;
  lRequested, lMatched: TDictionary<string, Byte>;
  lNewPaths: TList<string>;
  lPath, lIndexPath, lIndexLock, lPathsFile, lMessageFile: string;
  lTotal: Integer;
  lLockHandle: THandle;
  lIndexWriteTime: TFileTime;
  lLockStream: THandleStream;
  lIndexStream: TFileStream;
  lOwnsLock: Boolean;
  lHasPath, lHasOriginal: Boolean;

  function Run(const aArgs: TArray<string>; const aIndexFile: string = '';
    aTimeoutMs: Cardinal = 0): Boolean;
  begin
    Result := TryRunGitWithIndex(aRepoRoot, aArgs, lRes, aError, aTimeoutMs, aIndexFile);
    if Result and (lRes.ExitCode <> 0) then
    begin
      aError := lRes.OutputText.Trim;
      if aError = '' then
        aError := Format('Git exited with code %d.', [lRes.ExitCode]);
      Result := False;
    end;
  end;

begin
  Result := False;
  aError := '';
  if aMessage.Trim = '' then
  begin
    aError := 'Enter a commit message.';
    Exit;
  end;
  if Pos(#0, aMessage) <> 0 then
  begin
    aError := 'The commit message contains a NUL character.';
    Exit;
  end;
  if Length(aPaths) = 0 then
  begin
    aError := 'Select at least one file to commit.';
    Exit;
  end;
  lRequested := nil;
  lMatched := nil;
  lNewPaths := nil;
  lIndexLock := '';
  lPathsFile := '';
  lMessageFile := '';
  lOwnsLock := False;
  try
    try
      lRequested := TDictionary<string, Byte>.Create(TFastCaseAwareComparer.Ordinal);
      lMatched := TDictionary<string, Byte>.Create(TFastCaseAwareComparer.Ordinal);
      lNewPaths := TList<string>.Create;
      for lPath in aPaths do
      begin
        if (lPath = '') or lPath.EndsWith('/') or (Pos(#0, lPath) <> 0) then
        begin
          aError := 'Select individual Git file paths to commit.';
          Exit;
        end;
        lRequested.AddOrSetValue(lPath, 0);
      end;

      if not Run(['rev-parse', '--path-format=absolute', '--git-path', 'index']) then
        Exit;
      lIndexPath := lRes.OutputText.TrimRight;
      lIndexLock := lIndexPath + '.lock';

      // Git already uses index.lock to exclude concurrent index writers. Use
      // that path as the alternate index so a failure leaves the real index
      // intact and a successful partial commit can publish it atomically.
      lLockHandle := CreateFileW(PWideChar(lIndexLock), GENERIC_WRITE, 0, nil,
        CREATE_NEW, FILE_ATTRIBUTE_NORMAL, 0);
      if lLockHandle = INVALID_HANDLE_VALUE then
      begin
        aError := 'Cannot lock the Git index. ' + SysErrorMessage(GetLastError);
        Exit;
      end;
      lOwnsLock := True;
      try
        if TFile.Exists(lIndexPath) then
        begin
          lLockStream := THandleStream.Create(lLockHandle);
          try
            lIndexStream := TFileStream.Create(lIndexPath, fmOpenRead or fmShareDenyWrite);
            try
              // Git uses the index mtime to detect worktree edits that
              // share a timestamp with a newly cached entry.
              if not GetFileTime(lIndexStream.Handle, nil, nil, @lIndexWriteTime) then
                RaiseLastOSError;
              lLockStream.CopyFrom(lIndexStream, 0);
              if not SetFileTime(lLockHandle, nil, nil, @lIndexWriteTime) then
                RaiseLastOSError;
            finally
              lIndexStream.Free;
            end;
          finally
            lLockStream.Free;
          end;
        end;
      finally
        CloseHandle(lLockHandle);
      end;

      // Validate exact changed file names, not directory pathspecs. A rename
      // is one choice in the dialog and must include its old and new names.
      if not TryGetCommitChanges(aRepoRoot, MaxInt, lChanges, lTotal, aError) then
        Exit;
      for lChange in lChanges do
      begin
        lHasPath := lRequested.ContainsKey(lChange.Path);
        lHasOriginal := (lChange.OriginalPath <> '') and lRequested.ContainsKey(lChange.OriginalPath);
        if (lChange.OriginalPath <> '') and (lHasPath <> lHasOriginal) then
        begin
          aError := 'Select both paths of the renamed file ' + lChange.Path + '.';
          Exit;
        end;
        if (lHasPath and not lMatched.TryAdd(lChange.Path, 0)) or
          (lHasOriginal and not lMatched.TryAdd(lChange.OriginalPath, 0)) then
        begin
          aError := 'The selected path has more than one Git change: ' + lChange.Path;
          Exit;
        end;
        if lHasPath and (lChange.State = gcsUntracked) then
          lNewPaths.Add(lChange.Path);
      end;
      for lPath in lRequested.Keys do
        if not lMatched.ContainsKey(lPath) then
        begin
          aError := 'The selected path is no longer a changed file: ' + lPath;
          Exit;
        end;

      if not TFile.Exists(lIndexPath) then
        if not Run(['read-tree', '--empty'], lIndexLock) then
          Exit;
      lPathsFile := TPath.GetTempFileName;
      lMessageFile := TPath.GetTempFileName;
      // --only excludes other staged changes. Intent-to-add is needed only
      // for untracked files. A rename's removed source may exist only in HEAD.
      if lNewPaths.Count > 0 then
      begin
        TFile.WriteAllBytes(lPathsFile, TEncoding.UTF8.GetBytes(string.Join(#0, lNewPaths.ToArray) + #0));
        if not Run(['--literal-pathspecs', 'add', '--intent-to-add',
          '--pathspec-from-file=' + lPathsFile, '--pathspec-file-nul'], lIndexLock) then
          Exit;
      end;
      TFile.WriteAllBytes(lPathsFile, TEncoding.UTF8.GetBytes(string.Join(#0, aPaths) + #0));
      TFile.WriteAllBytes(lMessageFile, TEncoding.UTF8.GetBytes(aMessage));
      if not Run(['--literal-pathspecs', '-c', 'i18n.commitEncoding=UTF-8', 'commit', '--only',
        '--cleanup=verbatim', '--file=' + lMessageFile, '--pathspec-from-file=' + lPathsFile,
        '--pathspec-file-nul'], lIndexLock, 120000) then
        Exit;

      Result := True;
      if MoveFileExW(PWideChar(lIndexLock), PWideChar(lIndexPath), MOVEFILE_REPLACE_EXISTING) then
        lOwnsLock := False
      else
        aError := 'Git created the commit, but could not publish the updated index. ' +
          SysErrorMessage(GetLastError);
    except
      on E: Exception do
        aError := E.Message;
    end;
  finally
    if lOwnsLock then
      DeleteFileW(PWideChar(lIndexLock));
    if lPathsFile <> '' then
      DeleteFileW(PWideChar(lPathsFile));
    if lMessageFile <> '' then
      DeleteFileW(PWideChar(lMessageFile));
    lNewPaths.Free;
    lMatched.Free;
    lRequested.Free;
  end;
end;
function TGitClient.TryCommit(const aRepoRoot: string; const aMessage: string; out aError: string): Boolean;
var
  lStatusLines: TArray<string>;
  lParse: TGitStatusParse;
  lRes: TGitResult;
  lErr: string;
begin
  aError := '';

  if aMessage.Trim = '' then
  begin
    aError := 'commit message is required';
    Exit(False);
  end;

  if not TryGetStatusPorcelain(aRepoRoot, lStatusLines, lErr) then
  begin
    aError := lErr;
    Exit(False);
  end;

  lParse := ParseStatusPorcelain(lStatusLines);
  if (not lParse.HasStaged) and (not lParse.HasUnstaged) and (not lParse.HasUntracked) then
  begin
    aError := 'nothing to commit';
    Exit(False);
  end;

  if not lParse.HasStaged then
  begin
    if not TryRunGit(aRepoRoot, ['add', '-A'], lRes, lErr, 0) then
    begin
      aError := lErr;
      Exit(False);
    end;
    if lRes.ExitCode <> 0 then
    begin
      aError := lRes.OutputText.Trim;
      Exit(False);
    end;
  end;

  if not TryRunGit(aRepoRoot, ['commit', '-m', aMessage], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;
  Result := lRes.ExitCode = 0;
  if not Result then
    aError := lRes.OutputText.Trim;
end;

resourcestring
  rsRealignNotConfirmed = 'Realign was not confirmed. Nothing was reset.';
  rsRealignChanged = 'The repository or %s changed after you confirmed Realign. Nothing was reset. ' +
    'Analyze the repository and confirm Realign again.';
  rsRealignUntrackedInTheWay = 'Realign would overwrite the untracked file or folder "%s". Nothing was reset. ' +
    'Move it, then analyze the repository and confirm Realign again.';

function TryGetRealignBranch(const aMainRef: string; out aBranchName: string; out aError: string): Boolean;
var
  lSlashPos: Integer;
begin
  aBranchName := '';
  aError := '';
  if aMainRef.Trim = '' then
  begin
    aError := 'target ref is required';
    Exit(False);
  end;

  lSlashPos := aMainRef.IndexOf('/');
  if lSlashPos < 0 then
  begin
    aError := 'target ref must be in remote/branch format';
    Exit(False);
  end;

  aBranchName := aMainRef.Substring(lSlashPos + 1).Trim;
  Result := aBranchName <> '';
  if not Result then
    aError := 'target branch is required';
end;

function TRealignState.Matches(const aOther: TRealignState): Boolean;
begin
  Result := (TargetRef = aOther.TargetRef) and (TargetCommit = aOther.TargetCommit) and
    (HeadRef = aOther.HeadRef) and (HeadCommit = aOther.HeadCommit) and
    (LocalBranchCommit = aOther.LocalBranchCommit) and (TrackedChanges = aOther.TrackedChanges) and
    (DiscardedCommits = aOther.DiscardedCommits);
end;

function TGitClient.TryRunRealignStep(const aRepoRoot: string; const aArgs: TArray<string>;
  const aTimeoutMs: Cardinal; out aError: string): Boolean;
var
  lRes: TGitResult;
begin
  if not TryRunGit(aRepoRoot, aArgs, lRes, aError, aTimeoutMs) then
    Exit(False);
  Result := lRes.ExitCode = 0;
  if not Result then
    aError := lRes.OutputText.Trim;
end;

function TGitClient.TryReadRealignRef(const aRepoRoot: string; const aArgs: TArray<string>;
  out aValue: string; out aError: string): Boolean;
var
  lRes: TGitResult;
begin
  // Exit code 1 of a quiet query means "no such ref": success with an empty value.
  aValue := '';
  if not TryRunGit(aRepoRoot, aArgs, lRes, aError, 0) then
    Exit(False);
  if (lRes.ExitCode = 0) and (Length(lRes.OutputLines) > 0) then
    aValue := lRes.OutputLines[0].Trim;
  Result := lRes.ExitCode in [0, 1];
  if not Result then
    aError := lRes.OutputText.Trim;
end;

function TGitClient.TryReadRealignState(const aRepoRoot: string; const aMainRef: string;
  out aState: TRealignState; out aError: string): Boolean;
var
  lArgs, lLines: TArray<string>;
  lCount, lLine: string;
begin
  aState := Default(TRealignState);
  if not TryGetRealignBranch(aMainRef, aState.BranchName, aError) then
    Exit(False);
  aState.TargetRef := aMainRef;
  if not TryReadRealignRef(aRepoRoot, ['rev-parse', '--verify', '--quiet',
    'refs/remotes/' + aMainRef + '^{commit}'], aState.TargetCommit, aError) then
    Exit(False);
  if aState.TargetCommit = '' then
  begin
    aError := 'target ref does not exist: ' + aMainRef;
    Exit(False);
  end;
  if not TryReadRealignRef(aRepoRoot, ['rev-parse', '--verify', '--quiet', 'HEAD^{commit}'],
    aState.HeadCommit, aError) then
    Exit(False);
  if aState.HeadCommit = '' then
  begin
    aError := 'HEAD has no commit';
    Exit(False);
  end;
  if not TryReadRealignRef(aRepoRoot, ['symbolic-ref', '--quiet', 'HEAD'], aState.HeadRef, aError) then
    Exit(False);
  if not TryReadRealignRef(aRepoRoot, ['rev-parse', '--verify', '--quiet',
    'refs/heads/' + aState.BranchName + '^{commit}'], aState.LocalBranchCommit, aError) then
    Exit(False);

  if not TryGetStatusPorcelain(aRepoRoot, lLines, aError) then
    Exit(False);
  for lLine in lLines do
  begin
    if not lLine.StartsWith('??') then
      aState.TrackedChanges := aState.TrackedChanges + lLine + #10;
  end;

  // "reset --hard" moves HEAD and "checkout -B" moves the local branch; count what either leaves behind.
  lArgs := ['rev-list', '--count', aState.HeadCommit];
  if aState.LocalBranchCommit <> '' then
    lArgs := lArgs + [aState.LocalBranchCommit];
  lArgs := lArgs + ['^' + aState.TargetCommit, '--'];
  if not TryReadRealignRef(aRepoRoot, lArgs, lCount, aError) then
    Exit(False);
  Result := TryStrToInt(lCount, aState.DiscardedCommits);
  if not Result then
    aError := 'failed to count the local commits';
end;

function TGitClient.TryReadRealignList(const aRepoRoot: string; const aArgs: TArray<string>;
  out aItems: TArray<string>; out aError: string): Boolean;
var
  lRes: TGitResult;
begin
  // For commands run with -z: NUL-separated items.
  aItems := [];
  if not TryRunGit(aRepoRoot, aArgs, lRes, aError, 0) then
    Exit(False);
  Result := lRes.ExitCode = 0;
  if Result then
    aItems := lRes.OutputText.Split([#0], TStringSplitOptions.ExcludeEmpty)
  else begin
    aError := lRes.OutputText.Trim;
  end;
end;

function TGitClient.TryReadRewrittenPaths(const aRepoRoot, aTargetCommit: string;
  const aPaths, aReplacedSubmodules: TList<string>; out aError: string): Boolean;
const
  cGitLinkMode = '160000';
var
  g: TGarbos;
  lNotInTarget: THashSet<string>;
  lRaw, lChanged, lMeta: TArray<string>;
  lPath: string;
  i: Integer;
begin
  // The target paths "reset --hard" can write: those where the index differs from the target, and those
  // changed in the working tree. Paths equal in all three stay untouched, which bounds the check.
  if not TryReadRealignList(aRepoRoot, ['diff-index', '--cached', '--raw', '--no-renames', '-z', aTargetCommit,
    '--'], lRaw, aError) then
    Exit(False);
  GC(lNotInTarget, THashSet<string>.Create(TFastCaseAwareComparer.OrdinalIgnoreCase), g);
  i := 0;
  while i < Length(lRaw) do
  begin
    // ":<target mode> <index mode> <target id> <index id> <status>", then the path.
    lMeta := lRaw[i].Split([' ']);
    if (Length(lMeta) <> 5) or (i + 1 >= Length(lRaw)) then
    begin
      aError := 'failed to compare the index with the target commit';
      Exit(False);
    end;
    lPath := lRaw[i + 1];
    if lMeta[4] = 'A' then
      lNotInTarget.Add(lPath)
    else begin
      aPaths.Add(lPath);
      if (lMeta[1] = cGitLinkMode) and (lMeta[0] <> ':' + cGitLinkMode) then
        aReplacedSubmodules.Add(lPath);
    end;
    Inc(i, 2);
  end;

  if not TryReadRealignList(aRepoRoot, ['diff-files', '--name-only', '--no-renames', '-z'], lChanged, aError) then
    Exit(False);
  for lPath in lChanged do
  begin
    if not lNotInTarget.Contains(lPath) then
      aPaths.Add(lPath);
  end;

  // Neither comparison reports an "assume unchanged" path (lower-case tag), yet the reset can replace it.
  if not TryReadRealignList(aRepoRoot, ['ls-files', '-v', '-z'], lChanged, aError) then
    Exit(False);
  for lPath in lChanged do
  begin
    if (Length(lPath) > 2) and CharInSet(lPath[1], ['a'..'z']) and not lNotInTarget.Contains(lPath.Substring(2)) then
      aPaths.Add(lPath.Substring(2));
  end;
  Result := True;
end;

function TGitClient.TryCheckUntrackedInTheWay(const aRepoRoot, aTargetCommit: string;
  out aError: string): Boolean;
var
  g: TGarbos;
  lPaths, lReplacedSubmodules: TList<string>;
  lIndex, lUntracked: TArray<string>;
  lTracked: THashSet<string>;
  lPath, lPart, lPrefix, lFullPath: string;
  lParts: TArray<string>;
  i: Integer;
begin
  // "reset --hard" silently replaces untracked and ignored files where the target has a tracked path.
  GC(lPaths, TList<string>.Create, g);
  GC(lReplacedSubmodules, TList<string>.Create, g);
  if not TryReadRewrittenPaths(aRepoRoot, aTargetCommit, lPaths, lReplacedSubmodules, aError) then
    Exit(False);
  if not TryReadRealignList(aRepoRoot, ['ls-files', '-z'], lIndex, aError) then
    Exit(False);
  GC(lTracked, THashSet<string>.Create(TFastCaseAwareComparer.OrdinalIgnoreCase), g);
  for lPath in lIndex do
    lTracked.Add(lPath);

  for lPath in lPaths do
  begin
    lPrefix := '';
    lParts := lPath.Split(['/']);
    for i := 0 to High(lParts) do
    begin
      lPart := lParts[i];
      if lPrefix = '' then
        lPrefix := lPart
      else
        lPrefix := lPrefix + '/' + lPart;
      lFullPath := TPath.Combine(aRepoRoot, lPrefix.Replace('/', '\'));
      if FileExists(lFullPath) and not lTracked.Contains(lPrefix) then
      begin
        aError := Format(rsRealignUntrackedInTheWay, [lPrefix]);
        Exit(False);
      end;
    end;
    if DirectoryExists(lFullPath) then
    begin
      // Git does not list what a submodule holds, and replacing a submodule removes its whole folder.
      if lReplacedSubmodules.Contains(lPath) and not TDirectory.IsEmpty(lFullPath) then
      begin
        aError := Format(rsRealignUntrackedInTheWay, [lPath]);
        Exit(False);
      end;
      if not TryReadRealignList(aRepoRoot, ['ls-files', '--others', '-z', '--', ':(literal)' + lPath], lUntracked,
        aError) then
        Exit(False);
      if Length(lUntracked) > 0 then
      begin
        aError := Format(rsRealignUntrackedInTheWay, [lPath]);
        Exit(False);
      end;
    end;
  end;
  Result := True;
end;

function TGitClient.TryRealignConfirmed(const aRepoRoot: string; const aConfirmed: TRealignState;
  out aError: string): Boolean;
var
  lCurrent: TRealignState;
begin
  if aConfirmed.TargetCommit = '' then
  begin
    aError := rsRealignNotConfirmed;
    Exit(False);
  end;
  if not TryRunRealignStep(aRepoRoot, ['fetch', '--prune', 'origin'], cDefaultNetworkTimeoutMs, aError) then
    Exit(False);
  if not TryReadRealignState(aRepoRoot, aConfirmed.TargetRef, lCurrent, aError) then
    Exit(False);
  if not aConfirmed.Matches(lCurrent) then
  begin
    aError := Format(rsRealignChanged, [aConfirmed.TargetRef]);
    Exit(False);
  end;
  if not TryCheckUntrackedInTheWay(aRepoRoot, aConfirmed.TargetCommit, aError) then
    Exit(False);
  // The confirmed commit, not the ref name, so a concurrent fetch cannot change the target.
  Result := TryRunRealignStep(aRepoRoot, ['reset', '--hard', aConfirmed.TargetCommit], 0, aError) and
    TryRunRealignStep(aRepoRoot, ['checkout', '-B', aConfirmed.BranchName, aConfirmed.TargetCommit], 0, aError) and
    TryRunRealignStep(aRepoRoot, ['branch', '--set-upstream-to=' + aConfirmed.TargetRef,
      aConfirmed.BranchName], 0, aError);
end;

function TGitClient.TryFixSubmoduleFastForwardToMain(const aRepoRoot: string; const aMainRef: string;
  out aError: string): Boolean;
var
  lRes: TGitResult;
  lErr: string;
  lBranchName: string;
begin
  if not TryGetRealignBranch(aMainRef, lBranchName, aError) then
    Exit(False);

  if not TryRunGit(aRepoRoot, ['fetch', '--prune', 'origin'], lRes, lErr, cDefaultNetworkTimeoutMs) then
  begin
    aError := lErr;
    Exit(False);
  end;
  if lRes.ExitCode <> 0 then
  begin
    aError := lRes.OutputText.Trim;
    Exit(False);
  end;

  if not TryRunGit(aRepoRoot, ['reset', '--hard', aMainRef], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;
  if lRes.ExitCode <> 0 then
  begin
    aError := lRes.OutputText.Trim;
    Exit(False);
  end;

  if not TryRunGit(aRepoRoot, ['checkout', '-B', lBranchName, aMainRef], lRes, lErr, 0) then
  begin
    aError := lErr;
    Exit(False);
  end;
  Result := lRes.ExitCode = 0;
  if not Result then
    aError := lRes.OutputText.Trim;
end;

class function TGitClient.IsPullConflictError(const aError: string): Boolean;
var
  lText: string;
begin
  lText := aError.ToLowerInvariant;
  Result := lText.Contains('conflict') or
    lText.Contains('automatic merge failed') or
    lText.Contains('merge conflict') or
    lText.Contains('not possible to fast-forward') or
    lText.Contains('cannot fast-forward') or
    lText.Contains('please commit your changes or stash them before you merge') or
    lText.Contains('would be overwritten by merge') or
    lText.Contains('rebase in progress') or
    lText.Contains('could not apply');
end;

class function TGitClient.ParseStatusPorcelain(const aLines: TArray<string>): TGitStatusParse;
var
  lLine: string;
  x: Char;
  y: Char;
  g: TGarbos;
  lPath: string;
  lName: string;
  lFilePath: string;
  lSummary: string;
  lArrowPos: Integer;
  lFiles: TStringList;
  lItems: TArray<string>;
  i: Integer;
begin
  Result := Default(TGitStatusParse);
  if Length(aLines) = 0 then
    Exit;

  GC(lFiles, TStringList.Create, g);
  lFiles.Sorted := True;
  lFiles.Duplicates := dupIgnore;

  for lLine in aLines do
  begin
    if lLine.Trim = '' then
      Continue;
    if Length(lLine) < 2 then
      Continue;

    x := lLine[1];
    y := lLine[2];

    if (x <> ' ') and (x <> '?') then
      Result.HasStaged := True;
    if (y <> ' ') and (y <> '?') then
      Result.HasUnstaged := True;
    if (x = '?') and (y = '?') then
      Result.HasUntracked := True;

    if Length(lLine) >= 4 then
      lPath := lLine.Substring(3).Trim
    else
      lPath := lLine.Trim;
    if lPath = '' then
      Continue;

    lArrowPos := lPath.LastIndexOf(' -> ');
    if lArrowPos >= 0 then
      lPath := lPath.Substring(lArrowPos + 4).Trim;
    if (Length(lPath) >= 2) and (lPath[1] = '"') and (lPath[Length(lPath)] = '"') then
      lPath := AnsiDequotedStr(lPath, '"');
    lFilePath := lPath.Replace('/', '\');
    lName := ExtractFileName(lFilePath);
    if lName <> '' then
    begin
      if lFiles.IndexOf(lName) < 0 then
        lFiles.Add(lName);
    end;
  end;

  lSummary := '';
  if lFiles.Count > 0 then
  begin
    SetLength(lItems, lFiles.Count);
    for i := 0 to lFiles.Count - 1 do
      lItems[i] := lFiles[i];
    lSummary := String.Join(', ', lItems);
  end else if Result.HasStaged and (not Result.HasUnstaged) and (not Result.HasUntracked) then
  begin
    lSummary := rsDirtyStaged;
  end else if Result.HasUntracked and (not Result.HasStaged) and (not Result.HasUnstaged) then
  begin
    lSummary := rsDirtyUntracked;
  end else if Result.HasUnstaged and (not Result.HasStaged) and (not Result.HasUntracked) then
  begin
    lSummary := rsDirtyUnstaged;
  end else if Result.HasStaged or Result.HasUnstaged or Result.HasUntracked then
  begin
    lSummary := rsDirtyMixed;
  end;

  Result.Summary := lSummary;
end;

class function TGitClient.ParseAheadBehind(const aLine: string; out aAhead: Integer; out aBehind: Integer): Boolean;
var
  lParts: TArray<string>;
begin
  aAhead := 0;
  aBehind := 0;
  lParts := aLine.Trim.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
  if Length(lParts) < 2 then
    Exit(False);
  if not TryStrToInt(lParts[0], aAhead) then
    Exit(False);
  if not TryStrToInt(lParts[1], aBehind) then
    Exit(False);
  Result := True;
end;

end.
