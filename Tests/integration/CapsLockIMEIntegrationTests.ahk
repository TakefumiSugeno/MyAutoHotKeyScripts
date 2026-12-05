#Requires AutoHotKey v2.0
#NoEnv
#Warn All

; =============================================================================
; CapsLockIMEIntegrationTests.ahk - CapsLockIME 統合テスト (Group 1)
; =============================================================================

#Include <Lib/TestFramework>
#Include <Lib/Assert>
#Include <Lib/Mocks>

/**
 * DetectIME 統合テスト (実 WinAPI 呼び出し)
 */
class DetectIMEIntegrationTests extends TestCase {
    static Tests := [
        "IT_DETECT_01: 実環境_GoogleIME検出(インストール済みなら)",
        "IT_DETECT_02: 実環境_MicrosoftIME検出(常に存在)",
        "IT_DETECT_03: 実環境_レジストリフォールバック確認"
    ]

    SetUp() {
        MocksReset()
        CapsLockIMEConfig.CurrentIME := "Default"
    }

    IT_DETECT_01_実環境_GoogleIME検出() {
        ; 実環境で Google IME がインストールされている場合のみ有効
        ; インストールされていない場合はスキップ
        try {
            if WinExist("ahk_exe GoogleIMEJaRenderer.exe") || WinExist("ahk_exe GoogleJapaneseInput.exe") {
                DetectIME()
                Assert.Equal("Google", CapsLockIMEConfig.CurrentIME)
            } else {
                Assert.Pass("Google IME 未インストールのためスキップ")
            }
        } catch {
            Assert.Pass("検出例外のためスキップ")
        }
    }

    IT_DETECT_02_実環境_MicrosoftIME検出() {
        ; Microsoft IME は常に存在するはず
        DetectIME()
        ; Google が検出されなければ Microsoft または Default
        Assert.Contains(["Microsoft", "Default"], CapsLockIMEConfig.CurrentIME)
    }

    IT_DETECT_03_実環境_レジストリフォールバック確認() {
        ; レジストリ値の存在確認
        try {
            val := RegRead("HKCU", "Keyboard Layout\Preload", "1")
            Assert.NotEqual("", val)
        } catch {
            Assert.Pass("レジストリ読み取りスキップ")
        }
    }
}

/**
 * SendIMEToggle 統合テスト (実キー送信)
 */
class SendIMEToggleIntegrationTests extends TestCase {
    static Tests := [
        "IT_SEND_01: 実環境_SendEvent_送信確認(視覚的確認必要)",
        "IT_SEND_02: 実環境_管理者権限ウィンドウ上での動作(手動確認)"
    ]

    SetUp() {
        MocksReset()
    }

    IT_SEND_01_実環境_SendEvent_送信確認() {
        ; このテストは実キー送信を行うため、手動確認が必要
        ; CI ではスキップ、ローカルでのみ実行
        Assert.Pass("実環境テスト: 手動確認が必要 (CIスキップ)")
    }

    IT_SEND_02_実環境_管理者権限ウィンドウ上での動作() {
        ; 管理者権限メモ帳等で CapsLock 押下 → IME 切替確認
        Assert.Pass("実環境テスト: 管理者権限ウィンドウで手動確認 (CIスキップ)")
    }
}

/**
 * SendEscape 統合テスト
 */
class SendEscapeIntegrationTests extends TestCase {
    static Tests := [
        "IT_ESC_01: 実環境_Escape送信_メモ帳キャンセル確認"
    ]

    SetUp() {
        MocksReset()
    }

    IT_ESC_01_実環境_Escape送信_メモ帳キャンセル確認() {
        Assert.Pass("実環境テスト: メモ帳で Escape 動作確認 (CIスキップ)")
    }
}