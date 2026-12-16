[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateRange(1, 3)][int]$Book,
    [switch]$KeepDiagnostics
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path -Parent $PSScriptRoot
$bookName = "Book$Book"
$bookDir = Join-Path $root $bookName
$buildDir = Join-Path $root "tmp/build/$bookName"
$relativeOutput = "../tmp/build/$bookName"
$logFile = Join-Path $buildDir "$bookName.log"
$texArguments = @('-interaction=nonstopmode', '-halt-on-error', '-synctex=1', '-recorder',
    "-output-directory=$relativeOutput", "$bookName.tex")
$indexNames = @('chinese', 'foreign', 'symbols')
$indexHashes = @{}

function Invoke-BuildStep {
    param([string]$Executable, [string[]]$Arguments, [string]$StepName)

    $tool = Get-Command $Executable -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $tool) {
        throw "Missing $Executable. Add the TeX Live bin directory to PATH."
    }
    Write-Host "[$bookName] $StepName"
    $stepLog = Join-Path $buildDir "$StepName.console.log"
    $savedPreference = $ErrorActionPreference
    try {
        # Windows PowerShell wraps redirected native stderr in error records.
        $ErrorActionPreference = 'Continue'
        $global:LASTEXITCODE = $null
        & $tool.Source @Arguments *> $stepLog
        $exitCode = $global:LASTEXITCODE
    } finally {
        $ErrorActionPreference = $savedPreference
    }
    if ($null -eq $exitCode -or $exitCode -ne 0) {
        Get-Content -LiteralPath $stepLog -Tail 20 | Write-Host
        throw "$StepName failed. See $stepLog"
    }
}

function Get-IndexInputHash {
    param([string]$Name)

    $inputFile = Join-Path $buildDir "$Name.idx"
    if ((Test-Path -LiteralPath $inputFile) -and (Get-Item -LiteralPath $inputFile).Length -gt 0) {
        return (Get-FileHash -LiteralPath $inputFile).Hash
    }
    return ''
}

function Publish-Artifact {
    param([string]$FileName, [string]$DestinationDirectory)

    $source = Join-Path $buildDir $FileName
    $destination = Join-Path $DestinationDirectory $FileName
    # Stage under the per-volume lock so an interrupted copy cannot truncate the published file.
    $staged = Join-Path $buildDir 'publish.pending'
    try {
        [System.IO.File]::Copy($source, $staged, $true)
        if ([System.IO.File]::Exists($destination)) {
            [System.IO.File]::Replace($staged, $destination, [NullString]::Value)
        } else {
            [System.IO.File]::Move($staged, $destination)
        }
    } finally {
        [System.IO.File]::Delete($staged)
    }
}

function Clear-PublishedBuildFiles {
    param([string]$FinalLog)

    # Remove only files produced by this script, while still holding its volume lock.
    $discard = @("$bookName.pdf", "$bookName.synctex.gz", "$bookName.bcf", "$bookName.run.xml")
    $discard += foreach ($indexName in $indexNames) { "$indexName.idx" }
    $discard += Get-ChildItem -LiteralPath $buildDir -File -Filter '*.console.log' |
        Where-Object { $_.Name -match '^(?:xelatex-[1-7]|biber|index-(?:chinese|foreign|symbols)-[2-7])\.console\.log$' } |
        Select-Object -ExpandProperty Name

    if (-not $KeepDiagnostics) {
        $discard += "$bookName.fls"
        $discard += foreach ($indexName in $indexNames) { "$indexName.ilg" }
        # These two packages emit routine setup and manual-index reminders on every build.
        $warningPattern = '(?m)^(Overfull \\[hv]box|LaTeX(?: Font)? Warning:|Package (?!unicode-math Warning: (?:Using \\overbracket|I.m going to overwrite)|imakeidx Warning: Remember to run xelatex).*? Warning:)'
        if ($FinalLog -match $warningPattern) {
            Write-Warning "Typesetting warnings remain. See $logFile"
        } else {
            $discard += "$bookName.log"
        }
        $biberLog = Join-Path $buildDir "$bookName.blg"
        if ((Test-Path -LiteralPath $biberLog) -and (Select-String -LiteralPath $biberLog -Pattern '\b(?:WARN|ERROR)\s+-' -Quiet)) {
            Write-Warning "Bibliography warnings remain. See $biberLog"
        } else {
            $discard += "$bookName.blg"
        }
    }
    foreach ($name in $discard) {
        $path = Join-Path $buildDir $name
        if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force }
    }
}

New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
$lockFile = Join-Path $buildDir 'build.lock'
$buildLock = [System.IO.File]::Open($lockFile, 'OpenOrCreate', 'ReadWrite', 'None')
try {
    Push-Location -LiteralPath $bookDir
    try {
        Invoke-BuildStep 'xelatex' $texArguments 'xelatex-1'
        $bcf = Join-Path $buildDir "$bookName.bcf"
        $hasCitations = (Get-Content -Raw -LiteralPath $bcf) -match '<bcf:citekey(?:\s|>)'
        if ($hasCitations) {
            # Relative arguments avoid Biber's Windows Unicode absolute-path issue.
            Invoke-BuildStep 'biber' @("--output-directory=$relativeOutput",
                "$relativeOutput/$bookName") 'biber'
        } else {
            Write-Host "[$bookName] No citations; skipping Biber."
            foreach ($extension in @('bbl', 'blg')) {
                $staleFile = Join-Path $buildDir "$bookName.$extension"
                if (Test-Path -LiteralPath $staleFile) {
                    Remove-Item -LiteralPath $staleFile -Force
                }
            }
        }

        # The first typesetting pass may create indexes before the contents and
        # references settle. Repeat until the indexed page numbers also stabilize.
        $rerunPattern = 'Label\(s\) may have changed|Rerun to get cross-references right|Please rerun LaTeX'
        for ($pass = 2; $pass -le 7; $pass++) {
            foreach ($indexName in $indexNames) {
                $inputHash = Get-IndexInputHash $indexName
                if ($indexHashes[$indexName] -eq $inputHash) { continue }
                $indexHashes[$indexName] = $inputHash
                if ($inputHash) {
                    Push-Location -LiteralPath $buildDir
                    try {
                        Invoke-BuildStep 'makeindex' @('-q', '-s', '../../../Shared/numbertheory.ist',
                            "$indexName.idx") "index-$indexName-$pass"
                    } finally { Pop-Location }
                    $indexLog = Get-Content -Raw -LiteralPath (Join-Path $buildDir "$indexName.ilg")
                    $indexOutput = Join-Path $buildDir "$indexName.ind"
                    if (-not (Test-Path -LiteralPath $indexOutput) -or
                        (Get-Item -LiteralPath $indexOutput).Length -eq 0 -or
                        $indexLog -notmatch '\b0 rejected\b' -or $indexLog -notmatch '\b0 warnings\b') {
                        throw "$indexName index failed validation. See $buildDir"
                    }
                } else {
                    foreach ($extension in @('ind', 'ilg')) {
                        $staleFile = Join-Path $buildDir "$indexName.$extension"
                        if (Test-Path -LiteralPath $staleFile) {
                            Remove-Item -LiteralPath $staleFile -Force
                        }
                    }
                }
            }

            Invoke-BuildStep 'xelatex' $texArguments "xelatex-$pass"
            $buildLog = Get-Content -Raw -LiteralPath $logFile
            $changedIndexes = @($indexNames | Where-Object { (Get-IndexInputHash $_) -ne $indexHashes[$_] })
            if ($changedIndexes.Count -eq 0 -and $buildLog -notmatch $rerunPattern) { break }
        }
        if ($pass -gt 7) { throw "References or indexes did not stabilize. See $logFile" }

        $fatalPatterns = @('(?m)^! ', 'There were undefined references',
            'Citation .* undefined', 'Missing character', 'multiply-defined',
            'Token not allowed in a PDF string')
        if ($hasCitations) { $fatalPatterns += 'Please \(re\)run Biber' }
        foreach ($pattern in $fatalPatterns) {
            if ($buildLog -match $pattern) { throw "Unresolved build diagnostic: $pattern. See $logFile" }
        }
        foreach ($indexName in $indexNames) {
            if ($indexHashes[$indexName] -and -not $buildLog.Contains("$indexName.ind")) {
                throw "$indexName index was generated but not included. See $logFile"
            }
        }
        foreach ($extension in @('pdf', 'synctex.gz')) {
            $artifact = Join-Path $buildDir "$bookName.$extension"
            if (-not (Test-Path -LiteralPath $artifact) -or (Get-Item -LiteralPath $artifact).Length -eq 0) {
                throw "Missing or empty build artifact: $artifact"
            }
        }
        Publish-Artifact "$bookName.pdf" $bookDir
        Publish-Artifact "$bookName.synctex.gz" $bookDir
        Publish-Artifact "$bookName.pdf" $root
        Clear-PublishedBuildFiles $buildLog
        Write-Host "[$bookName] $((Join-Path $root "$bookName.pdf"))" -ForegroundColor Green
    } finally { Pop-Location }
} finally {
    $buildLock.Dispose()
}
