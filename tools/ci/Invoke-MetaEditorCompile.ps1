# Native MetaEditor compile with an evidence-grade verdict.
#
# The compiler verdict comes from the transcript, never from the process exit
# code and never from the mere existence of an EX5:
#   * the transcript must contain exactly one "Result:" line reporting
#     0 errors and 0 warnings, and no ": error " / ": warning " lines;
#   * any pre-existing EX5 is deleted first, and the EX5 must be (re)written
#     after compilation started.
# The MetaEditor process exit code is preserved verbatim. Characterisation
# (MetaEditor 5.0.0.6410, tools/native_compile_e1_stoplimit_wine.sh): exit 1
# after a successful compile, exit 0 after a failed compile. A run whose exit
# code contradicts the transcript is recorded as a discrepancy and fails.
param(
  [Parameter(Mandatory=$true)][string]$MetaEditor,
  [Parameter(Mandatory=$true)][string]$Source,
  [Parameter(Mandatory=$true)][string]$Ex5,
  [Parameter(Mandatory=$true)][string]$Log,
  [Parameter(Mandatory=$true)][string]$VerdictFile
)
$ErrorActionPreference = "Stop"
if (Test-Path $Ex5) { Remove-Item $Ex5 -Force }
if (Test-Path $Log) { Remove-Item $Log -Force }
$start = (Get-Date).ToUniversalTime()
$process = Start-Process -FilePath $MetaEditor -ArgumentList @("/compile:$Source", "/log:$Log") -Wait -PassThru
$exitCode = $process.ExitCode
if (-not (Test-Path $Log)) { throw "MetaEditor transcript missing. Exit=$exitCode" }
$text = Get-Content $Log -Raw
$results = @([regex]::Matches($text, "Result:\s*(\d+)\s+errors?,\s*(\d+)\s+warnings?"))
$errorLines = @($text -split "\r?\n" | Where-Object { $_ -match ":\s+error\s" })
$warningLines = @($text -split "\r?\n" | Where-Object { $_ -match ":\s+warning\s" })
$errors = -1; $warnings = -1
if ($results.Count -eq 1) { $errors = [int]$results[0].Groups[1].Value; $warnings = [int]$results[0].Groups[2].Value }
$cleanTranscript = ($results.Count -eq 1 -and $errors -eq 0 -and $warnings -eq 0 -and $errorLines.Count -eq 0 -and $warningLines.Count -eq 0)
$ex5Fresh = $false
if (Test-Path $Ex5) { $ex5Fresh = ((Get-Item $Ex5).LastWriteTimeUtc -ge $start.AddSeconds(-2)) }
$exitConsistent = (($cleanTranscript -and $exitCode -eq 1) -or ((-not $cleanTranscript) -and $exitCode -ne 1))
$lines = @(
  "Source: $Source",
  "Source SHA256: $((Get-FileHash $Source -Algorithm SHA256).Hash)",
  "Result lines found: $($results.Count)",
  "Compiler errors: $errors",
  "Compiler warnings: $warnings",
  "Transcript error lines: $($errorLines.Count)",
  "Transcript warning lines: $($warningLines.Count)",
  "MetaEditor process exit code: $exitCode (preserved; 1=success, 0=failure per characterisation)",
  "Exit code consistent with transcript: $exitConsistent",
  "EX5 freshly written by this compile: $ex5Fresh"
)
if ($ex5Fresh) {
  $lines += "EX5 SHA256: $((Get-FileHash $Ex5 -Algorithm SHA256).Hash)"
  $lines += "EX5 bytes: $((Get-Item $Ex5).Length)"
}
$lines += "Source commit: $env:GITHUB_SHA"
$lines | Set-Content $VerdictFile -Encoding utf8
if (-not $cleanTranscript) { Write-Output $text; throw "Compiler transcript does not prove 0 errors / 0 warnings for $Source." }
if (-not $ex5Fresh) { throw "EX5 was not freshly produced by this compile for $Source." }
if (-not $exitConsistent) { throw "MetaEditor exit code $exitCode contradicts a clean transcript for $Source (discrepancy recorded in $VerdictFile)." }
Write-Output ($lines -join [Environment]::NewLine)
