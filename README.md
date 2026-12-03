# MQL4 Dev Scripts（MQL4 开发辅助工具链）

一组配合网页版 AI 改代码使用的本地辅助脚本，外加一个 MT4 对象列表导出脚本。核心流程：把整个 MQL4 目录合并成一个文本文件上传给 AI，AI 改完后再拆分还原回目录。

## 工具清单（Scripts）

| 文件 | 说明 |
| --- | --- |
| `merge-mql4.ps1` | 合并工具：递归收集目录下 `.mq4/.mqh/.mqproj/.set` 等代码文件，打包成带 `<<<FILE ...>>>` / `<<<ENDFILE>>>` 标记的文本，供上传给 AI。 |
| `split-mql4.ps1` | 拆分还原工具：解析 AI 回复中的标记块，按原相对路径写回目标目录；按记录编码还原，GBK 文件还原后仍是 GBK，中文注释不乱码。 |
| `1-合并.bat` | 双击入口：弹出目录选择框，调用 `merge-mql4.ps1`。 |
| `2-拆分还原.bat` | 双击入口：先选 AI 回复文本，再选还原目标目录，调用 `split-mql4.ps1`。 |
| `对象列表导出.mq4` | MT4 脚本（Script）：把当前图表的全部对象（类型、名称、说明、提示及颜色/坐标/线型等属性）导出为文本文件，写入 `MQL4\Files` 目录。 |
| `make-samples.ps1` | 开发辅助：生成 `_test` 样例目录，供合并/拆分自检使用。 |
| `run-test.ps1` | 开发辅助：在本地样例上跑合并 → 回复 → 还原的自检流程。 |
| `使用说明.md` | 合并 / 拆分还原的详细使用步骤与行为规则。 |

## 快速开始（Quick Start）

### 合并（上传给 AI 前）

双击 `1-合并.bat`，选择 MQL4 根目录（或某个子目录），脚本递归收集代码文件并输出合并文本。也可命令行调用：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File merge-mql4.ps1 -SourceDir "D:\MT4\MQL4" -OutFile "D:\给AI.txt"
```

### 拆分还原（AI 回复之后）

双击 `2-拆分还原.bat`，先选 AI 回复文本，再选还原目标目录。未在回复中出现的文件不会被动；同名文件默认跳过，加 `-Overwrite` 可覆盖（旧文件自动备份到 `_还原备份_时间` 子目录）。

### 对象列表导出

把 `对象列表导出.mq4` 复制到 `MQL4\Scripts\`，在 MetaEditor 编译后，于工具箱「脚本」中双击运行一次，导出文件位于 `MQL4\Files`。

## 编码说明（Encoding）

- 合并时识别 UTF-8（含 BOM）、UTF-16、GBK 等编码并在标记头记录；还原时按记录编码写回。
- `.ps1` 脚本建议用 PowerShell 7（pwsh）执行；在旧版 Windows PowerShell 5.1 下读取含中文变量名的脚本可能出现乱码。

## 环境要求（Requirements）

- Windows + PowerShell（脚本）
- MetaTrader 4（仅对象列表导出脚本需要）
- 纯本地脚本，**无 DLL、无外部服务依赖**

## 许可证（License）

MIT License，详见 [LICENSE](LICENSE)。
