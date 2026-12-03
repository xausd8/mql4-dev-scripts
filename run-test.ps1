$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$test = Join-Path $here '_test'
$restored = Join-Path $here '_restored'
$merged = Join-Path $here '_test_merged.txt'
$reply  = Join-Path $here '_test_ai_reply.txt'

if (Test-Path $restored) { Remove-Item $restored -Recurse -Force }

# 1) re-merge (now with sanitized header, no spurious sample block)
powershell -NoProfile -ExecutionPolicy Bypass -File "$here\merge-mql4.ps1" -SourceDir $test -OutFile $merged
if ($LASTEXITCODE -ne 0) { throw 'merge failed' }

# 2) build a fake AI reply from the real blocks
$u8bom = New-Object System.Text.UTF8Encoding($true)
$t = [System.IO.File]::ReadAllText($merged, $u8bom)
$pat = '(?s)<<<FILE[ \t]+path="[^"]+"[^>\r\n]*>>>[ \t]*\r?\n.*?\r?\n[ \t]*<<<ENDFILE>>>'
$ms = [regex]::Matches($t, $pat)
Write-Host ('blocks matched in merged: ' + $ms.Count)

# modify block index 3 content
$mod = $ms[3].Value
$mod = $mod -replace '(\r?\n[ \t]*<<<ENDFILE>>>)', "`r`n// AI added comment`$1"
# strip extra attrs on block 4 (keep only path)
$b4 = $ms[4].Value -replace '<<<FILE path="([^"]+)"[^>]*>>>', '<<<FILE path="$1">>>'

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('Here are the files I changed:')
[void]$sb.AppendLine('```mq4')
[void]$sb.AppendLine($ms[0].Value)   # unchanged, inside fence
[void]$sb.AppendLine('```')
[void]$sb.AppendLine($ms[1].Value)   # unchanged no-trailing-newline case
[void]$sb.AppendLine($mod)           # modified utf8bom
[void]$sb.AppendLine($ms[2].Value)   # unchanged utf8 lf
[void]$sb.AppendLine($b4)            # ascii, attrs stripped
[void]$sb.AppendLine('Done.')
[System.IO.File]::WriteAllText($reply, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))

# 3) split into _restored
powershell -NoProfile -ExecutionPolicy Bypass -File "$here\split-mql4.ps1" -SourceTxt $reply -DestDir $restored
if ($LASTEXITCODE -ne 0) { throw 'split failed' }

# 4) byte-compare restored vs original for the UNCHANGED files
Write-Host ''
Write-Host '=== byte comparison (unchanged files must be identical) ==='
$cmp = @(
    'Experts\test_gbk_crlf.mq4',
    'Experts\test_gbk_no_nl.mq4',
    'Include\test_utf8_lf.mqh',
    'Libraries\test_ascii.mqh'
)
$allPass = $true
foreach ($rel in $cmp) {
    $a = [System.IO.File]::ReadAllBytes((Join-Path $test $rel))
    $b = [System.IO.File]::ReadAllBytes((Join-Path $restored $rel))
    $same = ($a.Length -eq $b.Length)
    if ($same) { for ($i=0; $i -lt $a.Length; $i++){ if($a[$i] -ne $b[$i]){ $same=$false; break } } }
    if ($same) { Write-Host ("  IDENTICAL  {0}  ({1} B)" -f $rel, $a.Length) -ForegroundColor Green }
    else { Write-Host ("  DIFF !!!   {0}  orig={1}B restored={2}B" -f $rel, $a.Length, $b.Length) -ForegroundColor Red; $allPass=$false }
}

# modified file should differ (by the added comment line only)
$ra = [System.IO.File]::ReadAllText((Join-Path $test 'Include\test_utf8bom.mqh'), $u8bom)
$rb = [System.IO.File]::ReadAllText((Join-Path $restored 'Include\test_utf8bom.mqh'), $u8bom)
if ($rb -match 'AI added comment') { Write-Host '  MODIFIED file restored with AI change: OK' -ForegroundColor Green }
else { Write-Host '  MODIFIED file missing AI change!' -ForegroundColor Red; $allPass=$false }

Write-Host ''
if ($allPass) { Write-Host 'ROUNDTRIP TEST PASSED' -ForegroundColor Green }
else { Write-Host 'ROUNDTRIP TEST FAILED' -ForegroundColor Red }
