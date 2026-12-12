# FreeBuff record push. One pass. Safe to run again.
# Finds the finished report, checks it, copies it to this repo with a manifest,
# commits and pushes. It reads no env file and prints no file contents.

$ErrorActionPreference = 'Continue'
$ProgressPreference    = 'SilentlyContinue'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$log   = Join-Path $env:USERPROFILE "freebuff-push-$stamp.log"
$fail  = 0

function Say($m) {
  $l = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m
  Write-Host $l
  Add-Content -LiteralPath $log -Value $l -Encoding UTF8
}
function Bad($m) { $script:fail++; Say ("FAIL: " + $m) }

Say "FreeBuff record push"
Say ("Log: " + $log)
Say ("Node: " + $env:COMPUTERNAME + "   User: " + $env:USERNAME)

$git = Get-Command git -ErrorAction SilentlyContinue
if ($git) { Say ("git: " + (git --version)) } else { Bad "git not found in PATH" }

$report = $null
foreach ($d in @((Join-Path $env:USERPROFILE 'freebuff-leadgen\reports'), 'C:\freebuff-leadgen\reports')) {
  if (Test-Path -LiteralPath $d) {
    $f = Get-ChildItem -LiteralPath $d -Filter 'freebuff-JOB-*.md' -File -ErrorAction SilentlyContinue |
         Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($f) { $report = $f; break }
  }
}
if (-not $report) {
  Say "Known folder missed. Searching your profile."
  $f = Get-ChildItem -LiteralPath $env:USERPROFILE -Filter 'freebuff-JOB-*.md' -File -Recurse -Depth 4 -ErrorAction SilentlyContinue |
       Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($f) { $report = $f }
}

if ($report) {
  Say ("Report: " + $report.FullName)
  Say ("Size: " + $report.Length + " bytes   Changed: " + $report.LastWriteTime)
  $txt = Get-Content -LiteralPath $report.FullName -Raw
  $found = @()
  foreach ($w in @('secure','certified','mail-in','price','payout','donate','charit')) {
    if ($txt -match $w) { $found += $w }
  }
  if ($found.Count -gt 0) { Say ("Banned words found: " + ($found -join ', ')) }
  else { Say "Banned words: none" }
  Say ("First line: " + (Get-Content -LiteralPath $report.FullName -TotalCount 1))
} else {
  Bad "report not found"
  Say "This node has no report. Nothing was pushed. That is safe."
}

$repo = $null
if ($git -and $report) {
  $work = Join-Path $env:TEMP ("freebuff-record-" + $stamp)
  $repo = Join-Path $work 'freebuff-buffy'
  New-Item -ItemType Directory -Force -Path $work | Out-Null
  Say "Cloning the public record."
  git clone --depth 1 https://github.com/Trollz1004/freebuff-buffy.git $repo 2>&1 |
    ForEach-Object { Say ("  " + $_) }
  if (-not (Test-Path -LiteralPath (Join-Path $repo '.git'))) { Bad "clone failed"; $repo = $null }
}

if ($repo -and $report) {
  $out = Join-Path $repo 'reports'
  New-Item -ItemType Directory -Force -Path $out | Out-Null
  Copy-Item -LiteralPath $report.FullName -Destination $out -Force
  Say ("Copied to reports\" + $report.Name)

  $lines = New-Object System.Collections.Generic.List[string]
  $lines.Add('# Record manifest')
  $lines.Add('')
  $lines.Add('Taken: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'))
  $lines.Add('Node: ' + $env:COMPUTERNAME)
  $lines.Add('')
  $lines.Add('Files checked. Name, bytes, SHA256. No contents.')
  $lines.Add('')
  $root  = Split-Path -Parent (Split-Path -Parent $report.FullName)
  $skip  = 'env|key|secret|token|credential|\.pem|\.pfx|\.p12'
  $files = @()
  $files += (Get-Item -LiteralPath $report.FullName)
  $jobf   = Join-Path $root 'JOB.md'
  if (Test-Path -LiteralPath $jobf) { $files += (Get-Item -LiteralPath $jobf) }
  foreach ($f in $files) {
    if ($f.Name -notmatch $skip) {
      $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
      $rel = $f.FullName.Replace($root + '\', '')
      $lines.Add('- ' + $rel + ' | ' + $f.Length + ' bytes | ' + $h)
    }
  }
  $rec = Join-Path $repo 'records'
  New-Item -ItemType Directory -Force -Path $rec | Out-Null
  Set-Content -LiteralPath (Join-Path $rec ('manifest-' + $stamp + '.md')) -Value $lines -Encoding UTF8

  Push-Location $repo
  git config user.name 'FreeBuff Buffy'
  git config user.email '132442315+Trollz1004@users.noreply.github.com'
  git add --all
  git commit -m ('Record ' + $report.BaseName + ' from ' + $env:COMPUTERNAME) 2>&1 |
    ForEach-Object { Say ("  " + $_) }

  $env:GIT_TERMINAL_PROMPT = '0'
  Say "Pushing."
  git push origin main 2>&1 | ForEach-Object { Say ("  " + $_) }
  if ($LASTEXITCODE -ne 0) {
    Say "Push failed. One rebase, then one retry."
    git pull --rebase origin main 2>&1 | ForEach-Object { Say ("  " + $_) }
    git push origin main 2>&1 | ForEach-Object { Say ("  " + $_) }
  }
  if ($LASTEXITCODE -ne 0) {
    Bad "push failed"
    if (Get-Command gh -ErrorAction SilentlyContinue) {
      Say "GitHub CLI found. Checking login."
      gh auth status 2>&1 | ForEach-Object { Say ("  " + $_) }
      if ($LASTEXITCODE -eq 0) {
        gh auth setup-git
        git push origin main 2>&1 | ForEach-Object { Say ("  " + $_) }
      }
    }
  }
  Pop-Location
}

$msg = if ($fail -eq 0) { 'RESULT: PASS. No failures.' } elseif ($report) { 'RESULT: ' + $fail + ' failure(s). Send me the log.' } else { 'RESULT: no report on this node. Nothing pushed.' }
Say $msg
Say ("Log file: " + $log)
