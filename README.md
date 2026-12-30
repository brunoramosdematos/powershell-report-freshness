# The job succeeded. Is the report current?

The next shift needs to decide whether to restart a service. The export says it finished, but the operator still sees `run-001`. An AI assistant suggests waiting briefly and retrying. What evidence would convince you to try a different fix?

## Run the exercise

You’ll need PowerShell 7 or later and a writable temporary directory. The lab runs offline with synthetic data. Run this command from the repository root.

```powershell
pwsh -NoProfile -File ./Test-ReportDestination.ps1
```

Look for these lines among the results.

```text
PASS | Three retries | run-001,run-001,run-001
PASS | Full path | run-002
PASS | Last good copy | run-003
PASS | Fresh report accepted | True
23 checks passed.
```

The first `PASS` above means you reproduced the problem. The operator’s copy stayed stale through all three retries. If an assertion fails, the script stops with an error. It cleans up its own temporary files on exit, though an interruption can leave files behind.

## Where did the export go?

| Test | Operator’s copy | What changed |
|---|---|---|
| First export | `run-001` | The job started in the report folder. |
| Three retries | `run-001` | The job started elsewhere and wrote `run-002` there each time. |
| Full path | `run-002` | Only the destination argument changed. |
| Third folder | `run-003` | The same full path still worked. |
| Missing input | `run-003` | The previous report survived the failed export. |
| Fresh input | `run-004` | The export succeeded and the new ID matched. |

In the [experiment](Test-ReportDestination.ps1), PowerShell resolves a bare filename relative to the job’s current folder. Passing the full destination path fixes delivery. But can a failed job leave a convincing report behind?

## What would you tell the next shift?

**Hold the restart if the export fails, even when the ID matches.** Have the scheduler issue a fresh ID independently of the file. The [reader](Report.psm1) also checks that the agreed path is absolute, the report contains exactly the expected ID and the ID differs from the previous one.

This example assumes one writer. It compares only the previous ID for reuse. Concurrent jobs and interrupted writes need separate tests. In staging, check the scheduled account’s access and make sure a missing input triggers an alert for the operator.

## About this edition

This independent, AI-assisted exercise extends [Bruno Ramos de Matos’s PowerShell lab](https://resources.brunomatos.dev/blog/test-an-ai-generated-fix/). The retry suggestion is illustrative. The original ZIP has 15 checks. This edition adds eight and includes a [workflow](.github/workflows/test.yml) configured for Windows and Linux.
