#requires -Version 7.0
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Report.psm1') -Scope Local

$script:checks = 0
function Assert-Equal($Case, $Expected, $Actual) {
    if (-not [object]::Equals($Expected, $Actual)) {
        throw "$Case | expected=$Expected | actual=$Actual"
    }
    $script:checks++
    Write-Output "PASS | $Case | $Actual"
}

$root = Join-Path ([IO.Path]::GetTempPath()) ('report-lab-' + [guid]::NewGuid().ToString('N'))
$reports = Join-Path $root 'operator reports'
$runner = Join-Path $root 'job runner'
$alternate = Join-Path $root 'alternate runner'
$source = Join-Path $root 'input.txt'
$missing = Join-Path $root 'missing.txt'
$reportName = 'status.txt'
$report = Join-Path $reports $reportName
$misplaced = Join-Path $runner $reportName
$stray = Join-Path $alternate $reportName

$null = New-Item -ItemType Directory -Path $root
try {
    $null = New-Item -ItemType Directory -Path $reports, $runner, $alternate

    # 1. Starting in the operator's folder masks the bug.
    Push-Location -LiteralPath $reports
    try {
        Set-Content -LiteralPath $source -Value 'run-001' -NoNewline
        Write-StatusReport $source $reportName
        Assert-Equal 'First export' 'run-001' (Get-Content -LiteralPath $report -Raw)
    } finally { Pop-Location }

    # 2. Try the suggested retries. Then change only the destination argument.
    Push-Location -LiteralPath $runner
    try {
        Set-Content -LiteralPath $source -Value 'run-002' -NoNewline
        Write-StatusReport $source $reportName
        Assert-Equal 'Operator sees stale data' 'run-001' (Get-Content -LiteralPath $report -Raw)
        Assert-Equal 'Job folder contains new data' 'run-002' (Get-Content -LiteralPath $misplaced -Raw)
        $seen = foreach ($attempt in 1..3) {
            Write-StatusReport $source $reportName
            Start-Sleep -Milliseconds 100
            Get-Content -LiteralPath $report -Raw
        }
        Assert-Equal 'Three retries' 'run-001,run-001,run-001' ($seen -join ',')
        Write-StatusReport $source $report
        Assert-Equal 'Full path' 'run-002' (Get-Content -LiteralPath $report -Raw)
    } finally { Pop-Location }

    # 3. Prove the fix survives a change of folder and a missing input.
    Push-Location -LiteralPath $alternate
    try {
        Set-Content -LiteralPath $source -Value 'run-003' -NoNewline
        Write-StatusReport $source $report
        Assert-Equal 'Third folder' 'run-003' (Get-Content -LiteralPath $report -Raw)
        Assert-Equal 'Stray copy' $false (Test-Path -LiteralPath $stray)
        $inputFailed = $false
        try { Write-StatusReport $missing $report }
        catch [System.Management.Automation.ItemNotFoundException] { $inputFailed = $true }
        Assert-Equal 'Missing input stopped the export' $true $inputFailed
        Assert-Equal 'Last good copy' 'run-003' (Get-Content -LiteralPath $report -Raw)
    } finally { Pop-Location }

    # 4. A matching filename or a recycled ID can disguise a failed export.
    $prior = 'run-003'
    $next = 'run-004'
    $succeeded = $false
    try {
        Write-StatusReport $missing $report
        $succeeded = $true
    } catch [System.Management.Automation.ItemNotFoundException] { $succeeded = $false }
    $observed = Get-Content -LiteralPath $report -Raw
    Assert-Equal 'New attempt succeeded' $false $succeeded
    Assert-Equal 'Old ID still readable' $prior $observed
    Assert-Equal 'Old report accepted for new run' $false (Test-ReportFreshness $report $next $prior $succeeded)
    Assert-Equal 'Equality alone accepts a recycled ID' $true ($prior.Equals($observed))
    Assert-Equal 'Recycled ID accepted even with a success signal' $false (Test-ReportFreshness $report $prior $prior $true)

    Set-Content -LiteralPath $source -Value $next -NoNewline
    Write-StatusReport $source $report
    Assert-Equal 'Fresh report accepted' $true (Test-ReportFreshness $report $next $prior $true)

    # 5. Exercise the consumer's rejection paths independently.
    Assert-Equal 'Failed export with a matching ID accepted' $false (Test-ReportFreshness $report $next $prior $false)
    Assert-Equal 'Wrong case accepted' $false (Test-ReportFreshness $report 'RUN-004' $prior $true)
    Assert-Equal 'Blank ID accepted' $false (Test-ReportFreshness $report ' ' $prior $true)
    Assert-Equal 'Missing report accepted' $false (Test-ReportFreshness $stray $next $prior $true)
    Assert-Equal 'Misplaced old report accepted' $false (Test-ReportFreshness $misplaced $next $prior $true)
    Push-Location -LiteralPath $reports
    try {
        Assert-Equal 'Relative path accepted' $false (Test-ReportFreshness $reportName $next $prior $true)
    } finally { Pop-Location }
    Set-Content -LiteralPath $source -Value '' -NoNewline
    $emptyRejected = $false
    try { Write-StatusReport $source $report }
    catch [IO.InvalidDataException] { $emptyRejected = $true }
    Assert-Equal 'Empty input rejected' $true $emptyRejected
    Assert-Equal 'Last good copy after empty input' $next (Get-Content -LiteralPath $report -Raw)
} finally {
    # Only remove the named fixtures in this run's new directory. Never recurse.
    foreach ($file in @($source, $report, $misplaced, $stray)) { [IO.File]::Delete($file) }
    foreach ($folder in @($reports, $runner, $alternate, $root)) {
        if ([IO.Directory]::Exists($folder)) { [IO.Directory]::Delete($folder, $false) }
    }
}
if ($script:checks -ne 23) { throw "Expected 23 checks, ran $script:checks." }
Write-Output "$script:checks checks passed."
