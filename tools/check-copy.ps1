# FreeBuff copy checker.
# Reads reports, checks the rules, prints errors and warnings.
# It prints line numbers and the bad word, never whole files.

param(
  [string]$Path  = ".\reports",
  [string]$Facts = ".\notes\facts.md"
)

$ErrorActionPreference = 'Continue'
$errors = 0
$warns  = 0

function Line($m) { Write-Host $m }

$banned = @('secure','certified','mail-in','price','pricing','payout','donate','donation','charity','insured','guaranteed')

$files = @()
if (Test-Path -LiteralPath $Path -PathType Container) {
  $files = Get-ChildItem -LiteralPath $Path -Filter '*.md' -File -ErrorAction SilentlyContinue | Sort-Object Name
} elseif (Test-Path -LiteralPath $Path) {
  $files = Get-Item -LiteralPath $Path
} else {
  Line ("FAIL: path not found: " + $Path)
  exit 1
}
if ($files.Count -eq 0) { Line ("FAIL: no .md files in " + $Path); exit 1 }

$allowed = @{}
if (Test-Path -LiteralPath $Facts) {
  $ft = Get-Content -LiteralPath $Facts -Raw
  foreach ($m in [regex]::Matches($ft, '\d[\d,\.]*')) {
    $v = $m.Value.TrimEnd('.')
    $allowed[$v] = $true
    $allowed[($v -replace ',','')] = $true
  }
  Line ("Facts: " + $Facts + "  (" + $allowed.Count + " allowed numbers)")
} else {
  Line ("WARN: fact list not found: " + $Facts + ". Every number will warn.")
  $warns++
}

foreach ($f in $files) {
  Line ""
  Line ("File: " + $f.Name)
  $lines = Get-Content -LiteralPath $f.FullName
  if ($lines.Count -eq 0) { Line "  empty file"; $warns++; continue }

  if ($lines[0] -notmatch '(?i)buffy') { Line "  line 1: does not name Buffy"; $errors++ }

  for ($i = 0; $i -lt $lines.Count; $i++) {
    $t = $lines[$i]
    if ([string]::IsNullOrWhiteSpace($t)) { continue }

    foreach ($w in $banned) {
      if ($t -match ('(?i)\b' + [regex]::Escape($w))) {
        Line ("  line " + ($i + 1) + ": banned word: " + $w)
        $errors++
      }
    }

    if ($t -match '!') { Line ("  line " + ($i + 1) + ": exclamation mark"); $errors++ }

    foreach ($m in [regex]::Matches($t, '\d[\d,\.]*')) {
      $v = $m.Value.TrimEnd('.')
      $v2 = $v -replace ',',''
      if (-not $allowed.ContainsKey($v) -and -not $allowed.ContainsKey($v2)) {
        Line ("  line " + ($i + 1) + ": number not in facts: " + $v)
        $warns++
      }
    }

    if ($t -notmatch '^\s*(#|\||-|\*|>)') {
      $n = ($t -split '\s+').Count
      if ($n -gt 40) { Line ("  line " + ($i + 1) + ": long line, " + $n + " words"); $warns++ }
    }
  }
}

Line ""
Line ("Errors: " + $errors)
Line ("Warnings: " + $warns)
$msg = if ($errors -eq 0) { 'RESULT: PASS' } else { 'RESULT: FAIL' }
Line $msg
