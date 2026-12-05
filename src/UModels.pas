unit UModels;

interface

uses
  System.SysUtils;

{$SCOPEDENUMS ON}

const
  cDetachedBranch = '(detached)';

type
  TProgressMode = (pmIndeterminate, pmDeterminate);

  TGitResult = record
    ExitCode: Cardinal;
    OutputText: string;
    OutputLines: TArray<string>;
  end;

  TRepoCacheEntry = record
    OriginUrl: string;
    LastFetchUtc: string;
    LastFetchOk: Boolean;
    LastFetchError: string;
  end;

  TRepoCacheUpdate = record
    Key: string;
    OriginUrl: string;
    LastFetchUtc: string;
    LastFetchOk: Boolean;
    LastFetchError: string;
    HasLastFetchOk: Boolean;
  end;

  TRepoStatus = record
    RepoRoot: string;
    LastAnalyzedUtc: string;
    IsCached: Boolean;
    // UI-only: the previous observation is stale after a successful commit.
    CommittedAnalyzing: Boolean;
    MatchedFolders: TArray<string>;
    Branch: string;
    IsSubmodule: Boolean;
    SuperprojectRoot: string;
    SubmoduleMainRemoteRef: string;
    SubmoduleNeedsMainFastForward: Boolean;
    HasOrigin: Boolean;
    Upstream: string;
    // Upstream is only a comparison ref: the branch tracks nothing, so plain "git pull/push" fails.
    UpstreamIsFallback: Boolean;
    CanCompare: Boolean;
    UnrelatedHistory: Boolean;
    Behind: Integer;
    Ahead: Integer;
    IsOutOfDate: Boolean;
    HasUnpushed: Boolean;
    IsDirty: Boolean;
    DirtySummary: string;
    FetchFailed: Boolean;
    FetchError: string;
    LastPullError: string;
    LastPushError: string;
    ScanFailed: Boolean;
    ScanError: string;
    HasProblem: Boolean;
    GitDirPath: string;
    GitDirWritable: Boolean;
    GitDirReadOnly: Boolean;
    GitDirError: string;
    ModulesDirPath: string;
    ModulesDirWritable: Boolean;
    ModulesDirReadOnly: Boolean;
    ModulesDirError: string;
    CacheUpdate: TRepoCacheUpdate;
    function NeedsRealign: Boolean;
  end;

  TScanSummary = record
    CandidateCount: Integer;
    DiscoveredCount: Integer;
    RepoCount: Integer;
    ProblemCount: Integer;
    CleanCount: Integer;
    SkippedDueToCap: Boolean;
    ElapsedMs: Int64;
  end;

implementation

function TRepoStatus.NeedsRealign: Boolean;
begin
  Result := SubmoduleNeedsMainFastForward and not UnrelatedHistory and not CommittedAnalyzing and
    (not UpstreamIsFallback or SameText(Branch, cDetachedBranch)) and
    not ((Ahead > 0) and (Behind = 0) and not UpstreamIsFallback and
      SameText(Upstream, SubmoduleMainRemoteRef));
end;

end.
