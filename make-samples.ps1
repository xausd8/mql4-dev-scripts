# make-samples.ps1  (pure ASCII, generated Chinese text comes from sample-content.txt)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$dir = Join-Path $here '_test'
$exp = Join-Path $dir 'Experts'
$inc = Join-Path $dir 'Include'
$lib = Join-Path $dir 'Libraries'
New-Item -ItemType Directory -Path $exp -Force | Out-Null
New-Item -ItemType Directory -Path $inc -Force | Out-Null
New-Item -ItemType Directory -Path $lib -Force | Out-Null

$utf8  = New-Object System.Text.UTF8Encoding($false)
$utf8b = New-Object System.Text.UTF8Encoding($true)
$gbk   = [System.Text.Encoding]::GetEncoding(936)

# Load three UTF-8 lines (with Chinese) from sample-content.txt
$lines = [System.IO.File]::ReadAllText((Join-Path $here 'sample-content.txt'), $utf8) -replace "`r`n","`n" -split "`n"
$crlfText = ($lines -join "`r`n") + "`r`n"     # ends with newline
$noNlText = ($lines -join "`r`n")              # no trailing newline

# 1) GBK + CRLF + trailing newline
[System.IO.File]::WriteAllText((Join-Path $exp 'test_gbk_crlf.mq4'), $crlfText, $gbk)
# 2) GBK + CRLF, NO trailing newline
[System.IO.File]::WriteAllText((Join-Path $exp 'test_gbk_no_nl.mq4'), $noNlText, $gbk)
# 3) UTF-8 BOM
[System.IO.File]::WriteAllText((Join-Path $inc 'test_utf8bom.mqh'), $crlfText, $utf8b)
# 4) UTF-8 no BOM + LF
[System.IO.File]::WriteAllText((Join-Path $inc 'test_utf8_lf.mqh'), (($lines -join "`n") + "`n"), $utf8)
# 5) plain ASCII
[System.IO.File]::WriteAllText((Join-Path $lib 'test_ascii.mqh'), "// pure ascii`r`nint a;`r`n", $gbk)

Write-Host "samples created under $dir"
Get-ChildItem $dir -Recurse -File | ForEach-Object {
    Write-Host ("  {0}  {1} bytes" -f $_.FullName.Substring($here.Length+1), $_.Length)
}
