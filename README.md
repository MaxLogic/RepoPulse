# RepoPulse

## What it does
RepoPulse keeps an inventory of Git repositories and their last analyzed status. Update the repository list when folders change, then analyze the repositories currently shown in the list.

It shows whether each repo is clean or dirty and whether it is ahead or behind its upstream. Actions are run per repo when selected.

## Main features
- **Update Repo list** discovers repositories under checked folders without running Git status or fetching. **Analyze Repos** checks the visible repository snapshot captured when the command starts, including matching rows below the scroll position.
- Filter known repositories immediately with the Search Filter and Status Filter. Exclusions match repository folder names or full paths and keep hidden repositories cached.
- Identify clean/dirty and ahead/behind status, while distinguishing repositories whose local and upstream histories have no common ancestor.
- Per-repo actions: Commit..., Fetch, Pull, Push, Analyze this repo, and Open folder. Pull is offered only when the repository is behind, not ahead, and has an upstream to pull from; Push only when it is ahead, not behind, and tracks an upstream branch with the same name. Drawn row actions highlight on hover, and `Ctrl+C` copies the selected repository path. Failed Pull, Push, and analysis diagnostics remain available from the popup while their badges are present. When TortoiseGit is installed, its Commit, Sync, and Log dialogs are also available.
- **Commit...** opens a dialog with a checkbox for each changed file and a multiline message; unchecked changes stay as they are. The line below the message says what is missing before Commit is available, and Tab reaches it. While the commit runs, focus stays on a visible `Committing...` line. Afterwards the row shows `Committed, analyzing...` until fresh status arrives.
- Bulk Pull/Push actions target only repositories visible after search, status, folder selection, and exclusions are applied. They show completed/total progress, use a separate concurrency limit that defaults to 3, and collect failures into one bounded summary instead of interrupting the run.
- Settings are remembered between runs.
- A persistent Folders pane supports inherited checkboxes, excluded children, and explicitly re-included descendants. Nodes below a root show only the folder name; `Ctrl+C` or **Copy path** copies the full path.
- Status badges for branch, Up to date, behind, ahead, diverged, No upstream, unrelated history, dirty, and failed operations or analysis. A repository whose Git status cannot be read remains visible under Needs attention and Analysis failed; a later successful analysis clears only the analysis error.
- Status Filter shows counts for Needs attention, Operation failed, Analysis failed, Unrelated history, Safe pull: no local changes and behind, Behind, not ahead, Diverged, Ahead, not behind, Dirty, Detached, No issues, All, and Not analyzed. It defaults to All. Its adjacent `?` button explains each state.
- Startup restores known repositories and saved statuses without discovery or Git commands. New rows show Not analyzed; saved observations show their UTC analysis time, age, and cached state.
- During analysis, local status appears before any stale remote fetch completes. **Fetch interval in seconds** is independent of the time of the local observation.
- While a job runs, a slim strip above the list shows a small animation and a count, for example `Analyzing 3 of 8 repositories, 2 failed`; the status bar shows the same text.
- An empty list explains why and what to do next: no folder is included, no repository is known yet, or the filters hide every known repository. The advice names the keys, for example `Update Repo list (Alt+U)` or `Analyze Repos (F5)`. The status bar repeats it after the latest message; while a job runs, the status bar shows only the job's progress.

## Requirements
- Windows.
- Git installed and available on PATH.
- `sk4d.dll` beside `ScanGitRepos.exe`; Delphi deployment metadata copies the Win32 Skia runtime when deploying from the IDE.

## How to run
After a build, the executable is expected at `bin/ScanGitRepos.exe`. Start it by double-clicking the file or by running it from a command prompt.

## First-time setup
1. Open the Folders pane and check the folders to include. Scan paths from older versions migrate on the first launch with the new folder settings.
2. Choose **Update Repo list**. Discovery retains repository identities even when the current filters hide them.
3. Adjust Search Filter, Status Filter, and Exclusions to show the repositories to analyze.
4. Choose **Analyze Repos**. Changes to filters or checkboxes during the job affect the display, while the captured work list stays unchanged.

## UI overview
- Top toolbar: Search Filter, Exclusions, Status Filter, Update Repo list/Cancel, Analyze Repos, Pull all, Push all, and Settings. When the window is too narrow for one row, the command buttons move to a second row.
- Folders: arrows navigate and expand; Space changes inclusion. A mixed parent has child exceptions. Changing a parent clears its descendant exceptions. Expanding or selecting a folder does not start repository work.
- The Folders splitter width, expanded branches, and check rules survive restart. Known disconnected folders remain available in the tree.
- The folder popup's **Update Repo list here** discovers the pointed-to folder, or the selected folder for a keyboard popup. It leaves checkboxes and filters unchanged, so discovered repositories can remain hidden until the view includes them.
- Settings holds **Folder depth for Update Repo list** and **Traversal options** for `.ignoredirectory` rules, which control discovery; Exclusions controls visibility. It also holds **Analysis threads**, **Pull and Push threads**, **Fetch interval in seconds** (Analyze fetches a remote again when its last fetch is older; 0 fetches every time), **Debug log**, and **Debug log path**. An invalid value is named in a message, focus returns to that field, and the stored value stays unchanged. Opening Settings moves focus to its first field, and closing it returns focus to the Settings button. While Settings is open, Tab from the Settings button reaches its fields before the Folders pane, the list and the status bar.
- Results use a virtual two-line list with a relative path and status badges. The repository popup offers **Analyze this repo** independently of batch analysis.
- Cached or failed observations cannot authorize Pull/Push/Commit. Analyze the repository successfully before using those actions.
- Status and log drawers report progress, completion, cancellation, and errors. The log records when Update Repo list and Analysis start. Double-click the status bar to copy its text. NVDA desktop users can press NVDA+End to read the current status without moving focus.

## Inventory and saved status
Discovery streams provisional rows and commits membership only after successful completion. Cancellation, inaccessible directories, candidate limits, and save failures discard provisional additions. Existing identities are retained conservatively when traversal cannot prove absence; discovery never deletes folders or repositories on disk.

Filtering never removes cached identities. Analysis updates observations without replacing inventory membership. A failed analysis retains the last successful observation and timestamp with the new error; a failed remote fetch is reported separately from a successful local observation. Completed analysis results are flushed on cancellation and normal shutdown. Cache writes replace the previous file atomically; an unreadable or unsupported cache is reported and preserved.

## Live filters and exclusions
Type in Search Filter to update rows and counts without starting Update Repo list or Analysis. Search keeps its existing syntax: spaces combine terms, `|` separates alternatives, `!` excludes a term, quotes preserve spaces, and `*`/`?` are wildcards. An empty search includes every known repository allowed by the other filters.

Open **Exclusions** to enter one pattern per line. Patterns match both the repository folder name and its full path, ignoring case and accepting either slash direction. `*` matches any sequence, including path separators; `?` matches one character. Blank lines are ignored; other characters and spaces are literal. For example, `*-workspace` hides workspace folders, and `*\_obselete\*` hides that folder and repositories below it. These are visibility rules, separate from traversal ignores.

The preview includes all matching known repositories, even those hidden by another filter. Apply updates the list; removing an exclusion restores cached rows. The button reads **Exclusions (N)...** while N patterns are active. **Clear filters** empties the search and sets the Status Filter to All; it keeps the exclusions, which change only in the Exclusions dialog. Search, exclusions, and status selection are restored on the next launch.

## Settings storage
Settings are saved alongside the executable in the `bin` directory.

**Analysis threads** and **Pull and Push threads** are configured separately. The Pull and Push limit defaults to 3 so bulk Git work does not saturate the machine.

## Accessibility
Main window access keys: Alt+F Search Filter, Alt+E Exclusions, Alt+T Status Filter, Alt+D Folders, Alt+U Update Repo list (Alt+C Cancel while it runs), Alt+A Analyze Repos, Alt+P Pull all, Alt+H Push all, Alt+S Settings, Alt+I Clear filters, and Alt+L Show log. In Settings: Alt+R Folder depth, Alt+O Traversal options, Alt+Y Analysis threads, Alt+N Pull and Push threads, Alt+V Fetch interval, Alt+B Debug log, and Alt+G Debug log path. The repository menu has its own access keys, for example C for Commit and A for Analyze this repo.

F5 runs Analyze Repos. F6 moves from the Folders pane to the repository list to Search Filter, and Shift+F6 moves back; while the list is empty, F6 reaches the message that explains it instead. While the list of Search Filter or Status Filter is open, F5 and F6 do nothing. Space changes a folder checkbox; arrows navigate without changing inclusion. Menu or Shift+F10 opens the focused folder or repository popup. Ctrl+C copies the selected path. Repository accessibility text starts with the folder name and its problems, then branch, parent folder, and last analysis time. Progress is shown without announcements per step; read it from the status bar. Screen readers name the two `?` buttons **Search Filter help** and **Status Filter help**.

With a Windows contrast theme on, every caption, field and button uses the theme's colour pairs, and buttons are standard Windows buttons. Badges use the theme's window colours (highlight colours on the selected row); an alert badge is marked by a border and a leading `!` instead of a fill colour. The toolbar icons follow the button text colour. Changing the theme while RepoPulse runs repaints the window without a restart.

## Troubleshooting
### crash or invalid pointer operation
- Check Show log for a reported repository-operation error. madExcept saves crash reports locally as `bugreport.txt` beside the executable; retain the exception and source-line callstack for diagnosis.
- For unattended verification, set `MAXLOGIC_MADEXCEPT_AI=1` before launching either Debug or Release. This opts into a fresh, trimmed local report and exit code 207 without a crash dialog. Reports are not sent automatically.
- Build through the supplied DAK wrappers so the madExcept patch step runs. Release builds generate a fresh detailed map; keep the matching executable and map together for diagnosis.
- The application and test runner use FastMM5 from `F:\projects\3rdParty\FastMM5\FastMM5\FastMM5.pas`. The test runner records memory diagnostics in `FastMM5-errors.log` in its working directory instead of showing shutdown dialogs.

### where to find logs
- Use the **Show log** button in the status bar to open the log drawer.
- The status bar shows the progress of the running job or the most recent result, followed by the empty-list advice when the list is empty.

### git not found
- Install Git for Windows and ensure `git.exe` is on PATH.
- Close and reopen the app after updating PATH.

### no repos found
- The empty list says why it is empty and what to do next.
- Check a folder containing Git repositories and run Update Repo list.
- Check folder selection and the search, status, and exclusion filters. Clear filters empties the search and sets the Status Filter to All; exclusions stay until you change them with Exclusions, and folder inclusion remains under the Folders checkboxes.

### repo has no upstream configured
- Set an upstream on the current branch, for example:
  - `git push -u origin BRANCH`
  - `git branch --set-upstream-to origin/BRANCH`

### permissions / authentication issues
- Verify repository access rights.
- Refresh credentials (HTTPS) or SSH keys and agent (SSH).
