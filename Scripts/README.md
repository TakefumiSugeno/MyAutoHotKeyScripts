# Scripts ディレクトリ

AutoHotKey v2.0+ スクリプトを配置します。

## ディレクトリ構成

```
Scripts/
├── hotkeys/        # ホットキー定義スクリプト
├── remap/          # キーリマップスクリプト
├── automation/     # GUI自動化スクリプト
├── utils/          # 常駐型ユーティリティスクリプト
└── lib/            # 共通ライブラリ・関数集
```

## スクリプトテンプレート

新規スクリプト作成時は以下のテンプレートを使用してください：

```autohotkey
#Requires AutoHotKey v2.0
#SingleInstance Force
#NoEnv
#Warn All

; =============================================================================
; スクリプト名: <説明的な名前>
; 概要: <このスクリプトが何をするか>
; 作成日: <YYYY-MM-DD>
; =============================================================================

/**
 * <関数/クラス/ホットキーの説明>
 * @param {type} paramName - パラメータの説明
 * @returns {type} 戻り値の説明
 */
FunctionName(paramName) {
    try {
        ; 実装
    } catch as err {
        Log("Error in FunctionName: " err.Message)
        throw
    }
}

; エントリーポイント
Main() {
    ; 初期化処理
}

Main()
```

## 命名規則

- ファイル名: PascalCase.ahk (例: `CapsLockEnhancer.ahk`)
- 関数・変数: PascalCase
- 定数: UPPER_SNAKE_CASE
- ホットキーラベル: 説明的な名前 (例: `CapsLock::EnhancedCapsLock`)