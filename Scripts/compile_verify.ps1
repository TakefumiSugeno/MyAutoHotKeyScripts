<#
.SYNOPSIS
    AutoHotKey スクリプトのコンパイル検証スクリプト
    Ahk2Exe v2.0.33 既知バグ（サイレント失敗）対応版

.DESCRIPTION
    以下の順序で検証する：
    1. 構文チェック
    2. Ahk2Exe CLI コンパイル試行
    3. ファイル生成確認
    4. 失敗時の GUI 確認案内 / 代替手段提示

.PARAMETER ScriptPath
    対象 .ahk ファイルパス

.PARAMETER OutPath
    出力 .exe パス（省略時: build\<ScriptName>.exe）

.PARAMETER BaseExe
    ベース実行ファイル（省略時: C:\Program Files\AutoHotkey\v2\AutoHotkey.exe）

.PARAMETER Ahk2ExePath
    Ahk2Exe.exe パス（省略時: C:\Program Files\AutoHotkey\Compiler\Ahk2Exe.exe）

.EXAMPLE
    .\compile_verify.ps1 -ScriptPath "Scripts\utils\CapsLockIME.ahk"

.EXAMPLE
    .\compile_verify.ps1 -ScriptPath "Scripts\utils\CapsLockIME.ahk" -OutPath "build\CapsLockIME.exe"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$ScriptPath,

    [string]$OutPath = "",

    [string]$BaseExe = "C:\Program Files\AutoHotkey\v2\AutoHotkey.exe",

    [string]$Ahk2ExePath = "C:\Program Files\AutoHotkey\Compiler\Ahk2Exe.exe"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# パス解決
$ScriptFull = Resolve-Path $ScriptPath
$ScriptName = (Get-Item $ScriptFull).BaseName
if (-not $OutPath) {
    $ProjectRoot = Get-Location
    $OutPath = Join-Path $ProjectRoot "build" ($ScriptName + ".exe")
}
$OutFull = [System.IO.Path]::GetFullPath($OutPath)

# 出力ディレクトリ作成
$OutDir = Split-Path $OutFull -Parent
if (-not (Test-Path $OutDir)) {
    New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
}

Write-Host "=== Compile Verification ===" -ForegroundColor Cyan
Write-Host "Script:  $ScriptFull"
Write-Host "Output:  $OutFull"
Write-Host "Base:    $BaseExe"
Write-Host "Ahk2Exe: $Ahk2ExePath"
Write-Host ""

# 1. 構文チェック (Ahk2Exe で実施 - コンパイラ固有ディレクティブ対応)
Write-Host "[1/4] Syntax check (Ahk2Exe)..." -ForegroundColor Yellow
$proc = Start-Process -FilePath $Ahk2ExePath -ArgumentList "/in", "`"$ScriptFull`"", "/out", "`"$OutFull`"", "/base", "`"$BaseExe`"" -Wait -PassThru -NoNewWindow -RedirectStandardOutput "$env:TEMP\syntax_out.txt" -RedirectStandardError "$env:TEMP\syntax_err.txt"
$SyntaxExitCode = $proc.ExitCode
$SyntaxResult = Get-Content "$env:TEMP\syntax_err.txt" -Raw -ErrorAction SilentlyContinue
if ($SyntaxExitCode -ne 0) {
    Write-Host "[FAIL] Syntax error:" -ForegroundColor Red
    Write-Host $SyntaxResult -ForegroundColor Red
    exit 1
}
Write-Host "[PASS] Syntax OK" -ForegroundColor Green

# 2. 既存出力ファイル削除
if (Test-Path $OutFull) {
    Remove-Item $OutFull -Force
}

# 3. Ahk2Exe CLI コンパイル実行
Write-Host "[2/4] Ahk2Exe CLI compile..." -ForegroundColor Yellow
Write-Host "Command: $Ahk2ExePath /in $ScriptFull /out $OutFull /base $BaseExe" -ForegroundColor Gray
$proc = Start-Process -FilePath $Ahk2ExePath -ArgumentList "/in", "`"$ScriptFull`"", "/out", "`"$OutFull`"", "/base", "`"$BaseExe`"" -Wait -PassThru -NoNewWindow -RedirectStandardOutput "$env:TEMP\compile_out.txt" -RedirectStandardError "$env:TEMP\compile_err.txt"
$ExitCode = $proc.ExitCode
$CompileResult = Get-Content "$env:TEMP\compile_err.txt" -Raw -ErrorAction SilentlyContinue
Write-Host "Exit code: $ExitCode" -ForegroundColor Gray
if ($CompileResult) { Write-Host "Output: $CompileResult" -ForegroundColor Gray }

# 4. ファイル生成確認
Write-Host "[3/4] File existence check..." -ForegroundColor Yellow
if (Test-Path $OutFull) {
    $Size = (Get-Item $OutFull).Length
    Write-Host "[PASS] Executable generated: $OutFull ($Size bytes)" -ForegroundColor Green
    Write-Host "[4/4] Verification complete" -ForegroundColor Green
    exit 0
}

# 失敗時の詳細診断
Write-Host "[FAIL] Executable NOT generated (Exit code: $ExitCode)" -ForegroundColor Red
Write-Host ""
Write-Host "=== Diagnosis ===" -ForegroundColor Yellow
Write-Host "Ahk2Exe v2.0.33 has a known bug: silent failure (exit code 0 but no file)." -ForegroundColor Yellow
Write-Host ""
Write-Host "=== Recommended Actions ===" -ForegroundColor Cyan
Write-Host "1. Run Ahk2Exe GUI to see actual error:" -ForegroundColor Cyan
Write-Host "   Start-Process 'C:\Program Files\AutoHotkey\Compiler\Ahk2Exe.exe'" -ForegroundColor Gray
Write-Host "   -> File > Open: $ScriptFull" -ForegroundColor Gray
Write-Host "   -> Base file: $BaseExe" -ForegroundColor Gray
Write-Host "   -> Output: $OutFull" -ForegroundColor Gray
Write-Host "   -> [Convert] -> Check error dialog" -ForegroundColor Gray
Write-Host ""
Write-Host "2. Use alternative Ahk2Exe version:" -ForegroundColor Cyan
Write-Host "   - Download v2.0.18 portable (stable) or v2.0.40+ (fixed)" -ForegroundColor Gray
Write-Host "   - Place Ahk2Exe.exe in separate folder (e.g. C:\Tools\Ahk2Exe_fixed\)" -ForegroundColor Gray
Write-Host "   - Run: C:\Tools\Ahk2Exe_fixed\Ahk2Exe.exe /in $ScriptFull /out $OutFull /base $BaseExe" -ForegroundColor Gray
Write-Host ""
Write-Host "3. Fallback: Run .ahk directly (no compile needed):" -ForegroundColor Cyan
Write-Host "   $BaseExe $ScriptFull" -ForegroundColor Gray
Write-Host ""

exit 1