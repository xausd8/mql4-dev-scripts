# ============================================================
# split-mql4.ps1  ——  AI 回复拆分还原工具
# 功能：把 AI 修改后返回的文本（含 <<<FILE ...>>> / <<<ENDFILE>>>
#       标记块）拆分还原成一个个文件，写入指定目录（如 MQL4 根目录）。
# 特点：
#   - 按合并时记录的编码写回（GBK 文件还原后仍是 GBK，中文注释不乱码）。
#   - AI 只返回修改过的文件也能正常拆分；未修改的文件不用返回。
#   - 即使 AI 丢掉了 enc/eol 属性、只保留了 path，也能还原
#     （编码自动按 UTF-8/GBK 猜测，换行默认 CRLF）。
#   - 默认不覆盖已存在的文件；用 -Overwrite 覆盖并自动备份原件。
# 用法：
#   直接双击 2-拆分还原.bat，或命令行：
#   powershell -NoProfile -ExecutionPolicy Bypass -File split-mql4.ps1 -SourceTxt "D:\ai回复.txt" -DestDir "D:\MT4\MQL4" [-Overwrite] [-DryRun]
#   -DryRun：只预览将写入哪些文件，不实际写入。
# ============================================================

param(
    # AI 回复另存的文本文件路径
    [string]$SourceTxt,
    # 还原目标目录（MQL4 根目录或任意子目录）
    [string]$DestDir,
    # 覆盖已存在的文件（覆盖前自动备份到 _还原备份_时间戳 目录）
    [switch]$Overwrite,
    # 只预览，不写文件
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

# ---------- 小工具函数 ----------

function Select-FileDialog([string]$Title, [string]$Filter) {
    Add-Type -AssemblyName System.Windows.Forms
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Title = $Title
    $ofd.Filter = $Filter
    if ($ofd.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        Write-Host '已取消。'
        exit 1
    }
    return $ofd.FileName
}

function Select-FolderDialog([string]$Description) {
    Add-Type -AssemblyName System.Windows.Forms
    $fb = New-Object System.Windows.Forms.FolderBrowserDialog
    $fb.Description = $Description
    $fb.ShowNewFolderButton = $true
    if ($fb.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        Write-Host '已取消。'
        exit 1
    }
    return $fb.SelectedPath
}

# 读取回复文本：先严格 UTF-8，失败按 GBK
function Read-TextSmart([string]$Path) {
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        return [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $t = [System.Text.Encoding]::Unicode.GetString($bytes)
        return $t.TrimStart([char]0xFEFF)
    }
    $strict = New-Object System.Text.UTF8Encoding($false, $true)
    try { return $strict.GetString($bytes) } catch { }
    return [System.Text.Encoding]::GetEncoding(936).GetString($bytes)
}

# 猜测内容编码（仅当 AI 丢了 enc 属性时兜底）：
# 纯 ASCII 无所谓；含中文则按 MT4 生态惯例猜 GBK，并在提示里告知用户核查。
function Guess-Enc([string]$Text) {
    if ($Text -match '[^\x00-\x7F]') { return 'GBK' }
    return 'UTF8'
}

function Get-Encoder([string]$Enc) {
    switch ($Enc) {
        'GBK'      { return [System.Text.Encoding]::GetEncoding(936) }
        'UTF8'     { return (New-Object System.Text.UTF8Encoding($false)) }
        'UTF8-BOM' { return (New-Object System.Text.UTF8Encoding($true)) }
        'UTF16LE'  { return [System.Text.Encoding]::Unicode }
        'UTF16BE'  { return [System.Text.Encoding]::BigEndianUnicode }
        default    { return (New-Object System.Text.UTF8Encoding($false)) }
    }
}

# 清洗文件相对路径：去掉开头的 / 或 \，拒绝盘符和 ..，统一成分段
function Clean-RelPath([string]$Raw) {
    $p = $Raw.Trim().Trim('"').TrimStart([char]0xEF, [char]0xBB, [char]0xBF)
    $p = $p -replace '^(\./)+', ''
    $segs = @($p -split '[\\/]+') | Where-Object { $_ -ne '' -and $_ -ne '.' }
    foreach ($s in $segs) {
        if ($s -eq '..') { return $null }          # 禁止跳出目标目录
        if ($s -match ':') { return $null }        # 禁止绝对路径盘符
    }
    if ($segs.Count -eq 0) { return $null }
    return ($segs -join '\')
}

# ---------- 主流程 ----------

if (-not $SourceTxt) {
    $SourceTxt = Select-FileDialog '选择 AI 回复另存的文本文件' '文本文件|*.txt;*.md;*.log;*.txt.md|所有文件|*.*'
}
$SourceTxt = (Resolve-Path -LiteralPath $SourceTxt).Path
if (-not $DestDir) {
    $DestDir = Select-FolderDialog '请选择还原目标目录（如 MQL4 根目录）'
}
$DestDir = $DestDir.TrimEnd('\')
if (-not (Test-Path -LiteralPath $DestDir -PathType Container)) {
    New-Item -ItemType Directory -Path $DestDir -Force | Out-Null
}

$text = Read-TextSmart $SourceTxt
Write-Host "回复文本：$SourceTxt" -ForegroundColor Cyan
Write-Host "还原目录：$DestDir" -ForegroundColor Cyan
if ($DryRun) { Write-Host '【预览模式，不会写入任何文件】' -ForegroundColor Yellow }
Write-Host ''

# 匹配标记块：起始标记行 + 内容（含文件原有末尾换行）+ 结束标记
$pattern = '(?s)<<<FILE[ \t]+path="([^"]+)"([^>\r\n]*)>>>[ \t]*\r?\n(.*?)<<<ENDFILE>>>'
$matches2 = [regex]::Matches($text, $pattern)

if ($matches2.Count -eq 0) {
    Write-Host '没有在任何位置找到 <<<FILE ...>>> / <<<ENDFILE>>> 标记块。' -ForegroundColor Red
    Write-Host '请确认 AI 返回的内容保留了完整标记行（尤其是引号内的 path）。'
    exit 1
}

# 覆盖前备份用的目录
$backupDir = $null

$ok = 0; $warn = 0; $bad = 0
foreach ($m in $matches2) {
    $relRaw  = $m.Groups[1].Value
    $attrs   = $m.Groups[2].Value
    $body    = $m.Groups[3].Value

    $rel = Clean-RelPath $relRaw
    if ($null -eq $rel) {
        Write-Host "  [跳过] 非法路径：$relRaw" -ForegroundColor Yellow
        $bad++; continue
    }

    # 解析属性
    $enc = $null; $eol = 'CRLF'; $bytesOrig = 0
    if ($attrs -match 'enc="([^"]+)"')  { $enc = $Matches[1] }
    if ($attrs -match 'eol="([^"]+)"')  { $eol = $Matches[1] }
    if ($attrs -match 'bytes="(\d+)"')  { $bytesOrig = [int]$Matches[1] }

    $encNote = ''
    if (-not $enc) {
        $enc = Guess-Enc $body
        $encNote = '（AI 未保留 enc 属性，按 ' + $enc + ' 还原）'
    }

    # 内容归一化为 LF，再按原换行风格写回
    $norm = $body -replace "`r`n", "`n"
    $norm = $norm -replace "`r", "`n"
    if ($eol -eq 'CRLF' -or $eol -eq 'MIXED') {
        $final = $norm -replace "`n", "`r`n"
    } else {
        $final = $norm
    }

    $encObj = Get-Encoder $enc
    $outBytes = $encObj.GetBytes($final)

    # 末尾换行修正：合并时若正文缺末尾换行会补一个，导致还原结果可能多出
    # 1~2 字节（一个 CRLF）。若多出的部分恰好全是换行符，则裁回原字节数，
    # 保证未修改的文件与原文件逐字节一致；多出更多字节说明是 AI 真实改动，不裁。
    if ($bytesOrig -gt 0 -and $outBytes.Length -gt $bytesOrig) {
        $diff = $outBytes.Length - $bytesOrig
        if ($diff -le 2) {
            $onlyNewlines = $true
            for ($i = $bytesOrig; $i -lt $outBytes.Length; $i++) {
                if ($outBytes[$i] -ne 0x0A -and $outBytes[$i] -ne 0x0D) { $onlyNewlines = $false; break }
            }
            if ($onlyNewlines) {
                $newB = New-Object byte[] $bytesOrig
                [Array]::Copy($outBytes, $newB, $bytesOrig)
                $outBytes = $newB
            }
        }
    }

    $destPath = Join-Path $DestDir $rel
    $msg = ''
    if ($bytesOrig -gt 0 -and $outBytes.Length -ne $bytesOrig) {
        $msg = "  [注意: 与原件差 $([math]::Abs($outBytes.Length - $bytesOrig)) 字节，应为 AI 修改所致]"
        $warn++
    } else {
        $ok++
    }

    # 写入（或预览）
    if ($DryRun) {
        Write-Host "  [预览] $rel  ($($outBytes.Length) B, $enc, $eol)$encNote$msg" -ForegroundColor Cyan
        continue
    }

    # 已存在文件处理
    if (Test-Path -LiteralPath $destPath) {
        if ($Overwrite) {
            if (-not $backupDir) {
                $backupDir = Join-Path $DestDir ('_还原备份_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
                New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
            }
            $bk = Join-Path $backupDir $rel
            $bkParent = Split-Path $bk -Parent
            if (-not (Test-Path -LiteralPath $bkParent)) { New-Item -ItemType Directory -Path $bkParent -Force | Out-Null }
            Move-Item -LiteralPath $destPath -Destination $bk -Force
        } else {
            Write-Host "  [已存在,跳过] $rel  （如需覆盖请加 -Overwrite，旧文件会自动备份）" -ForegroundColor Yellow
            $bad++
            continue
        }
    }

    $parent = Split-Path $destPath -Parent
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [System.IO.File]::WriteAllBytes($destPath, $outBytes)

    $color = 'Green'
    if ($msg) { $color = 'DarkGreen' }
    Write-Host "  [写入] $rel  ($($outBytes.Length) B, $enc, $eol)$encNote$msg" -ForegroundColor $color
}

Write-Host ''
Write-Host ("完成：共 {0} 个标记块，一致 {1} 个，有改动 {2} 个，未处理 {3} 个。" -f $matches2.Count, $ok, $warn, $bad) -ForegroundColor Green
if ($backupDir) { Write-Host "旧文件备份在：$backupDir" -ForegroundColor Yellow }
