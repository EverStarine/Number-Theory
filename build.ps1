# Build all three volumes, or select one or more with -Book.
[CmdletBinding()]
param(
    [ValidateRange(1, 3)][int[]]$Book = @(1, 2, 3),
    [switch]$KeepDiagnostics
)

$ErrorActionPreference = 'Stop'
foreach ($bookNumber in ($Book | Select-Object -Unique)) {
    & (Join-Path $PSScriptRoot 'scripts/Build-Book.ps1') -Book $bookNumber -KeepDiagnostics:$KeepDiagnostics
}
