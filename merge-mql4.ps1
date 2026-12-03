# ============================================================
# merge-mql4.ps1  ——  MQL4 文件合并工具
# 功能：指定一个目录（如 MQL4 根目录），递归收集其中的代码文件
#       （含 Experts / Include / Libraries 等所有子目录），
#       合并成一个 UTF-8 文本文件，用于上传给网页版 AI。
# 特点：
#   - 自动识别每个文件的编码（GBK / UTF-8 / UTF-8 BOM / UTF-16），
#     并在标记行里记录下来，保证拆分还原时逐字节回到原编码。
#   - 每个文件用成对的 <<<FILE ...>>> / <<<ENDFILE>>> 标记包裹，
#     AI 只需保持标记行不变即可，可以只返回修改过的文件。
# 用法：
#   直接双击 1-合并.bat，或命令行：
#   powershell -NoProfile -ExecutionPolicy Bypass -File merge-mql4.ps1 -SourceDir "D:\MT4\MQL4" -OutFile "D:\merged.txt"
# ============================================================

param(
    # 要合并的源目录（可以是 MQL4 根目录，也可以是其中任意子目录）
    [string]$SourceDir,
    # 输出的合并文本路径；不指定则默认生成在源目录下的 _MQL4合并_yyyyMMdd_HHmm.txt
    [string]$OutFile,
    # 参与合并的扩展名，逗号分隔
    [string]$Extensions = '.mq4,.mqh,.mqproj,.set',
    # 这些名字的子目录一律跳过（备份目录等），不区分大小写
    [string[]]$ExcludeDirs = @('backup','backups','_bak','_bak_*','备份','.git','.svn'),
    # 超过此大小(KB)的文件跳过不合并（一般是数据文件或编译产物），0=不限制
    [int]$MaxFileKB = 300,
    # 不弹目录选择框（脚本环境/自动化时使用）
    [switch]$NoPrompt
)

$ErrorActionPreference = 'Stop'

# ---------- 小工具函数 ----------

# 弹出文件夹选择框
function Select-FolderDialog([string]$Description) {
    Add-Type -AssemblyName System.Windows.Forms
    $fb = New-Object System.Windows.Forms.FolderBrowserDialog
    $fb.Description = $Description
    $fb.ShowNewFolderButton = $false
    if ($fb.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        Write-Host '已取消。'
        exit 1
    }
    return $fb.SelectedPath
}

# 识别编码并解码为字符串；返回 @{ Enc='GBK'; Text='...' }
# Enc 取值：GBK / UTF8 / UTF8-BOM / UTF16LE / UTF16BE
function Read-FileAsText([string]$Path) {
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $txt = [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
        return @{ Enc = 'UTF8-BOM'; Text = $txt }
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $txt = [System.Text.Encoding]::Unicode.GetString($bytes)
        $txt = $txt.TrimStart([char]0xFEFF)   # 去掉 BOM 字符本身
        return @{ Enc = 'UTF16LE'; Text = $txt }
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        $txt = [System.Text.Encoding]::BigEndianUnicode.GetString($bytes)
        $txt = $txt.TrimStart([char]0xFEFF)
        return @{ Enc = 'UTF16BE'; Text = $txt }
    }
    # 无 BOM：先严格试 UTF-8，失败则按 GBK（代码页 936）
    $strict = New-Object System.Text.UTF8Encoding($false, $true)
    try {
        $txt = $strict.GetString($bytes)
        return @{ Enc = 'UTF8'; Text = $txt }
    } catch { }
    $gbk = [System.Text.Encoding]::GetEncoding(936)
    return @{ Enc = 'GBK'; Text = $gbk.GetString($bytes) }
}

# 判断换行风格（在解码后的文本上判断）
function Get-EolTag([string]$Text) {
    if ($Text -match "`r`n") { return 'CRLF' }
    if ($Text -match "`r")   { return 'MIXED' }
    return 'LF'
}

# 是否命中排除目录（按路径分段匹配，支持 _bak_* 通配）
function Test-Excluded([string]$RelPath, [string[]]$Patterns) {
    foreach ($seg in ($RelPath -split '[\\/]+')) {
        foreach ($pat in $Patterns) {
            if ($seg -like $pat) { return $true }
        }
    }
    return $false
}

# ---------- 主流程 ----------

if (-not $SourceDir) {
    $SourceDir = Select-FolderDialog '请选择要合并的目录（如 MQL4 根目录）'
}
$SourceDir = (Resolve-Path -LiteralPath $SourceDir).Path.TrimEnd('\')
if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) {
    Write-Host "源目录不存在：$SourceDir" -ForegroundColor Red
    exit 1
}

$extList = $Extensions -split ',' | ForEach-Object { $_.Trim().ToLower() }

if (-not $OutFile) {
    $OutFile = Join-Path $SourceDir ("_MQL4合并_{0}.txt" -f (Get-Date -Format 'yyyyMMdd_HHmm'))
}

Write-Host "源目录：$SourceDir" -ForegroundColor Cyan
Write-Host "扩展名：$($extList -join ' ')"
Write-Host ''

# 收集文件：按相对路径排序，保证每次输出顺序一致
$allFiles = Get-ChildItem -LiteralPath $SourceDir -Recurse -File |
    Where-Object { $extList -contains $_.Extension.ToLower() } |
    Sort-Object { $_.FullName.Substring($SourceDir.Length + 1) }

$sb = New-Object System.Text.StringBuilder
$fmt = "UTF-8"

$head = @"
================================================================
 MQL4 合并文本（merge-mql4.ps1 生成）
 源目录   : $SourceDir
 生成时间 : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
 格式版本 : v1（编码 $fmt）
----------------------------------------------------------------
 【给 AI 的说明】
 1. 每个文件被成对标记包裹，起始标记由四部分组成：
      <<<FILE  +  path="相对路径"  +  enc="编码" eol="换行" bytes="字节数"  +  >>>
    结束标记固定为：<<<ENDFILE>>>
 2. 修改代码时，请【原样保留】起始行和结束行，包括 path 属性；
    起始行的 enc / eol / bytes 属性不要改动。
 3. 可以只返回你修改过的文件的完整标记块，未修改的文件不用重复输出。
 4. 不要更改文件的相对路径名；返回的每个 path 都必须带 .mq4 或 .mqh 等扩展名。
================================================================

"@
[void]$sb.Append($head)

$count = 0
$skipped = New-Object System.Collections.Generic.List[string]

foreach ($f in $allFiles) {
    $rel = $f.FullName.Substring($SourceDir.Length + 1) -replace '\\', '/'

    if (Test-Excluded $rel $ExcludeDirs) {
        $skipped.Add("$rel  （位于排除目录）")
        continue
    }
    if ($MaxFileKB -gt 0 -and $f.Length -gt ($MaxFileKB * 1KB)) {
        $skipped.Add("$rel  （$([math]::Round($f.Length/1KB)) KB，超过 $MaxFileKB KB）")
        continue
    }

    try {
        $r = Read-FileAsText $f.FullName
    } catch {
        $skipped.Add("$rel  （读取失败：$($_.Exception.Message)）")
        continue
    }

    $eol = Get-EolTag $r.Text
    # 统一换成 \n 写入合并文本
    $body = $r.Text -replace "`r`n", "`n"
    $body = $body -replace "`r", "`n"

    [void]$sb.Append("<<<FILE path=`"$rel`" enc=`"$($r.Enc)`" eol=`"$eol`" bytes=`"$($f.Length)`">>>`n")
    [void]$sb.Append($body)
    # 正文若不以换行结尾，补一个换行再写结束标记（还原脚本会按 bytes 字节数自动去掉这个补的换行）
    if (-not $body.EndsWith("`n")) { [void]$sb.Append("`n") }
    [void]$sb.Append('<<<ENDFILE>>>' + "`n`n")
    $count++
    Write-Host ("  [+] $rel  ({0} KB, {1})" -f [math]::Round($f.Length/1KB, 1), $r.Enc)
}

[void]$sb.AppendLine("=== 合并结束：共 $count 个文件 ===")

# 输出为 UTF-8 带 BOM，方便 Windows 记事本直接查看
$utf8bom = New-Object System.Text.UTF8Encoding($true)
[System.IO.File]::WriteAllText($OutFile, $sb.ToString(), $utf8bom)

Write-Host ''
Write-Host "完成！已合并 $count 个文件。" -ForegroundColor Green
Write-Host "输出文件：$OutFile" -ForegroundColor Green
if ($skipped.Count -gt 0) {
    Write-Host ''
    Write-Host "跳过 $($skipped.Count) 个文件：" -ForegroundColor Yellow
    foreach ($s in $skipped) { Write-Host "  [-] $s" -ForegroundColor Yellow }
}
Write-Host ''
Write-Host '提示：把这个 txt 上传给网页 AI 即可。让 AI 只返回修改过的文件的标记块，' 
Write-Host '      然后用 split-mql4.ps1 拆分还原到指定目录。'
