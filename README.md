# MyAutoHotKeyScripts

AutoHotKey v2.0+ スクリプト集の管理リポジトリです。
Windows 10/11 環境でのホットキー設定、キーリマップ、GUI自動化、常駐型ユーティリティスクリプトを扱います。

## 概要

このリポジトリは **OpenSpec SDD (Specification-Driven Development) × TDD (Test-Driven Development)** の手法で開発を進めています。

### 技術スタック

- **言語**: AutoHotKey v2.0+
- **対象OS**: Windows 10/11
- **開発手法**: OpenSpec SDD × TDD
- **テスト**: 自作テストフレームワーク (C0/C1/C2 網羅基準)
- **仕様管理**: OpenSpec (openspec-kit)

## ディレクトリ構成

```
MyAutoHotKeyScripts/
├── Scripts/              # 本番スクリプト
│   ├── hotkeys/          # ホットキー定義
│   ├── remap/            # キーリマップ
│   ├── automation/       # GUI自動化
│   ├── utils/            # 常駐型ユーティリティ
│   └── lib/              # 共通ライブラリ
├── Tests/                # テストコード
│   ├── unit/             # 単体テスト
│   ├── integration/      # 統合テスト
│   ├── e2e/              # E2Eテスト
│   ├── fixtures/         # テストデータ
│   ├── lib/              # テスト共通ライブラリ
│   └── TestRunner.ahk    # テストランナー
├── docs/                 # ドキュメント
├── openspec/             # OpenSpec 成果物
│   ├── specs/            # メイン仕様 (SSoT)
│   ├── changes/          # 変更単位成果物
│   ├── agents/           # サブエージェント定義
│   ├── templates/        # テンプレート
│   └── scripts/          # ゲート検証スクリプト
├── .opencode/            # OpenCode 設定・スキル
│   └── skills/           # SDD スキル (sdd-propose, sdd-apply, sdd-archive)
├── AGENTS.md             # プロジェクトルール (OpenSpec 運用ルール含む)
├── openspec/config.yaml  # OpenSpec 設定
└── .gitignore
```

## 開発ワークフロー

### ブランチ戦略

- `main`: リリース済みの安定版
- `develop`: 開発用統合ブランチ
- `feature/*`: 機能追加用トピックブランチ
- `fix/*`: バグ修正用トピックブランチ
- `refactor/*`: リファクタリング用トピックブランチ

### 変更フロー (OpenSpec SDD)

```
Explore → [Gate 0] → Propose (sdd-propose) → [Gate 1]
    → Apply (sdd-apply: Red→Green→Review→Gate 2) → DoD & Verify
    → UAT → Archive (sdd-archive) → [Gate 3] → PR → Merge
```

### 6ロール分業 (TDD 3権立)

| ロール | 担当 | モデル |
|--------|------|--------|
| qa-tester | 先行Redテスト実装 | flash/high |
| pg-implementer | Green実装・リファクタ | flash/medium |
| user-reviewer | 要件・UX・ブラインド比較 | pro/high (Read-only) |
| se-reviewer | 故障シミュレーション・Verify | pro/high (Read-only) |
| pg-reviewer | コード品質・30%削減提案 | pro/high (Read-only) |
| qa-reviewer | 破壊テスト・甘いアサーション検出 | pro/high |

## セットアップ

### 前提条件

- AutoHotKey v2.0+ インストール済み
- Git
- PowerShell 7+ (Windows) または Bash (WSL/Linux/macOS)
- Node.js (Prettier 用、オプション)

### 開発環境準備

```powershell
# リポジトリクローン
git clone <repository-url>
cd MyAutoHotKeyScripts

# develop ブランチへ切り替え
git checkout develop

# トピックブランチ作成例
git checkout -b feature/Improve_CapsLock develop
```

### OpenSpec 初期化 (初回のみ)

```powershell
# OpenSpec 構造作成
openspec init --tools opencode

# openspec-kit 導入 (6ロールスキル・ゲート・テンプレート)
pwsh ./openspec-kit/install.ps1 -TargetPath . -BaseBranch develop -EvidenceDir Tests/TestResults/ -AgentTargets opencode
```

## テスト実行

```powershell
# 全テスト実行
.\Tests\TestRunner.ahk

# 特定テストファイル実行
.\Tests\TestRunner.ahk Tests\unit\CapsLockEnhancerTests.ahk

# カバレッジ確認 (将来対応)
.\Tests\TestRunner.ahk -Coverage
```

### テスト網羅性基準

| 基準 | 全体目標 | 差分目標 |
|------|----------|----------|
| C0 (命令網羅) | 80%+ | 90%+ |
| C1 (分岐網羅) | 80%+ | 85%+ |
| C2 (条件網羅) | 100% | 100% |

境界値テスト・結合/E2Eテスト・Scenario 100% も必須。

## スクリプト開発ガイドライン

詳細: [AGENTS.md](AGENTS.md) - 実装ガイドライン参照

### 主な規約

- **ディレクティブ**: `#Requires AutoHotKey v2.0`, `#SingleInstance Force`, `#NoEnv`, `#Warn All`
- **常駐スクリプト**: `#Persistent` + 適切な `OnExit` 処理
- **エラーハンドリング**: `try/catch/finally`, 例外握りつぶし禁止
- **命名**: 関数・変数 PascalCase, 定数 UPPER_SNAKE_CASE
- **コメント**: JSDoc 風 `/** ... */`

## ドキュメント

- [開発ガイドライン](AGENTS.md)
- [スクリプト配置ルール](Scripts/README.md)
- [テスト戦略](Tests/README.md)
- [OpenSpec 仕様](openspec/specs/)
- [変更履歴](openspec/changes/)

## ライセンス

MIT License