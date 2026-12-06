# Tests ディレクトリ

AutoHotKey スクリプトのテストコードを配置します。

## ディレクトリ構成

```
Tests/
├── unit/           # 単体テスト（純粋関数・ロジック）
├── integration/    # 統合テスト（GUI操作・OS API 呼び出し）
├── e2e/            # E2Eテスト（シナリオベース）
├── fixtures/       # テスト用データ・モック
├── lib/            # テスト共通ライブラリ・ヘルパー
└── TestRunner.ahk  # テスト実行ランナー
```

## テスト命名規則

- テストファイル: `<対象スクリプト名>Tests.ahk` (例: `CapsLockEnhancerTests.ahk`)
- テスト関数: `Test_<機能名>_<条件>_<期待結果>` (例: `Test_CapsLockEnhancer_WhenPressed_TogglesState`)

## テスト実行

```powershell
# 全テスト実行
.\Tests\TestRunner.ahk

# 特定テストファイル実行
.\Tests\TestRunner.ahk Tests\unit\CapsLockEnhancerTests.ahk

# カバレッジ付き実行（将来対応）
.\Tests\TestRunner.ahk -Coverage
```

## テスト網羅性基準（C0/C1/C2）

| 基準 | 全体目標 | 差分目標 | 説明 |
|------|----------|----------|------|
| C0 (命令網羅) | 80%+ | 90%+ | 全命令が実行される |
| C1 (分岐網羅) | 80%+ | 85%+ | 全分岐（if/else/switch）が通る |
| C2 (条件網羅) | 100% | 100% | 複合条件の全組み合わせ |

### 境界値テスト必須項目

- 数値: `min-1`, `min`, `max`, `max+1`
- コレクション: 空(0件), 1件, 複数件
- 文字列: 空文字, 空白のみ, 最大長, 特殊文字含む
- 日時: 境界日, 閏年, タイムゾーン切り替わり
- OS固有: キーコード境界, ウィンドウハンドル 0/無効値

## モック規約

- 外部 I/O（ファイル、レジストリ、ネットワーク、OS API）のみモック可
- 純粋関数・内部ロジックはモックせず実実行で検証
- モックは `Tests/lib/Mocks.ahk` に集約