#requires -Version 7.0
Set-StrictMode -Version Latest

function Write-StatusReport {
    param(
        [Parameter(Mandatory)] [string] $SourcePath,
        [Parameter(Mandatory)] [string] $ReportPath
    )

    # Keep the writer unchanged between the reproduction and the correction.
    # A relative destination deliberately reproduces the original behaviour.
    $marker = Get-Content -LiteralPath $SourcePath -Raw -Encoding utf8 -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($marker)) {
        throw [IO.InvalidDataException]::new('The input has no run ID.')
    }
    Set-Content -LiteralPath $ReportPath -Value $marker -NoNewline -Encoding utf8 -ErrorAction Stop
}

function Test-ReportFreshness {
    param(
        [Parameter(Mandatory)] [string] $ReportPath,
        [Parameter(Mandatory)] [AllowEmptyString()] [string] $ExpectedId,
        [Parameter(Mandatory)] [string] $PriorId,
        [Parameter(Mandatory)] [bool] $ExportSucceeded
    )

    # The scheduler supplies these values independently of the operator's file.
    if (-not $ExportSucceeded -or -not [IO.Path]::IsPathFullyQualified($ReportPath)) { return $false }
    if ([string]::IsNullOrWhiteSpace($ExpectedId) -or $ExpectedId.Equals($PriorId)) { return $false }
    if (-not (Test-Path -LiteralPath $ReportPath -PathType Leaf -ErrorAction Stop)) { return $false }

    # Read errors stop the check. Compare the entire marker, including case.
    $observed = Get-Content -LiteralPath $ReportPath -Raw -Encoding utf8 -ErrorAction Stop
    return $ExpectedId.Equals($observed)
}

Export-ModuleMember -Function Write-StatusReport, Test-ReportFreshness
