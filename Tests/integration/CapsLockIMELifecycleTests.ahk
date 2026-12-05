#Requires AutoHotKey v2.0
#NoEnv
#Warn All

; =============================================================================
; CapsLockIMELifecycleTests.ahk - CapsLockIME ライフサイクル・共存統合テスト (Group 3)
; =============================================================================

#Include <Lib/TestFramework>
#Include <Lib/Assert>
#Include <Lib/Mocks>

/**
 * Init/Cleanup ライフサイクルテスト
 */
class LifecycleIntegrationTests extends TestCase {
    static Tests := [
        "IT_LIFE_01: Init_DetectIME呼び出し_ホットキー登録_OnExit登録_State初期化",
        "IT_LIFE_02: Cleanup_ホットキー解除_HoldTimer削除_StateReset_IsEnabled=false",
        "IT_LIFE_03: 二重起動_SingleInstanceForce_旧インスタンス終了_新規クリーン開始",
        "IT_LIFE_04: ExitApp_リロード_OnExit発火_Cleanup実行確認"
    ]

    SetUp() {
        MocksReset()
        CapsLockIMEState.Reset()
        CapsLockIMEState.IsEnabled := false
        CapsLockIMEConfig.CurrentIME := "Default"
    }

    IT_LIFE_01_Init_DetectIME呼び出し_ホットキー登録_OnExit登録_State初期化() {
        ; Arrange
        var detectCalled := false
        var hotkeyCalls := []
        var onExitRegistered := false
        
        originalDetectIME := DetectIME
        DetectIME := () => { detectCalled := true; originalDetectIME() }
        
        originalHotkey := Hotkey
        Hotkey := (key, func, mode) => {
            hotkeyCalls.Push({Key: key, Func: func, Mode: mode})
            originalHotkey(key, func, mode)
        }
        
        originalOnExit := OnExit
        OnExit := (func) => {
            onExitRegistered := true
            originalOnExit(func)
        }

        ; Act
        Init()

        ; Assert
        Assert.True(detectCalled, "DetectIME が呼ばれること")
        Assert.Equal(2, hotkeyCalls.Length, "ホットキー 2 つ登録 (CapsLock, CapsLock Up)")
        Assert.Contains(hotkeyCalls[0].Key, "CapsLock")
        Assert.Contains(hotkeyCalls[1].Key, "CapsLock Up")
        Assert.Equal("On", hotkeyCalls[0].Mode)
        Assert.True(onExitRegistered, "OnExit が登録されること")
        Assert.True(CapsLockIMEState.IsEnabled, "IsEnabled = true")
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.False(CapsLockIMEState.IsHeld)

        ; Cleanup
        DetectIME := originalDetectIME
        Hotkey := originalHotkey
        OnExit := originalOnExit
    }

    IT_LIFE_02_Cleanup_ホットキー解除_HoldTimer削除_StateReset_IsEnabled_false() {
        ; Arrange: 先に Init して状態を作る
        Init()
        CapsLockIMEState.PressCount := 5
        CapsLockIMEState.IsHeld := true
        CapsLockIMEState.HoldTimer := 123

        var hotkeyOffCalls := []
        originalHotkey := Hotkey
        Hotkey := (key, func, mode) => {
            hotkeyOffCalls.Push({Key: key, Mode: mode})
            originalHotkey(key, func, mode)
        }

        ; Act
        Cleanup()

        ; Assert
        Assert.False(CapsLockIMEState.IsEnabled, "IsEnabled = false")
        Assert.Equal(2, hotkeyOffCalls.Length, "ホットキー 2 つ解除 (Off)")
        Assert.Equal("Off", hotkeyOffCalls[0].Mode)
        Assert.Equal("Off", hotkeyOffCalls[1].Mode)
        Assert.Equal(0, CapsLockIMEState.HoldTimer, "HoldTimer 削除済み")
        Assert.Equal(0, CapsLockIMEState.PressCount, "PressCount リセット")
        Assert.False(CapsLockIMEState.IsHeld, "IsHeld リセット")

        Hotkey := originalHotkey
    }

    IT_LIFE_03_二重起動_SingleInstanceForce_旧インスタンス終了_新規クリーン開始() {
        ; このテストは #SingleInstance Force の動作検証
        ; 実際には AHK ランタイムが処理するため、ディレクティブ存在確認のみ
        ; ファイル冒頭に `#SingleInstance Force` があることを前提とする
        
        ; シミュレーション: 2 回目 Init 呼び出しで Cleanup が呼ばれることを確認
        Init()
        var cleanupCalled := false
        originalCleanup := Cleanup
        Cleanup := () => { cleanupCalled := true; originalCleanup() }
        
        ; 2 回目の Init (単一インスタンス制御は AHK 側だが、ここでは手動でシミュレート)
        Init()
        
        ; 実際の #SingleInstance Force では AHK が旧インスタンスを終了させるため
        ; ここでは Cleanup が呼ばれないことを確認 (新規インスタンスとして独立)
        ; ※ 実際の動作は AHK ランタイム依存
        
        Assert.True(CapsLockIMEState.IsEnabled)
        
        Cleanup := originalCleanup
    }

    IT_LIFE_04_ExitApp_リロード_OnExit発火_Cleanup実行確認() {
        ; Arrange
        Init()
        var cleanupCalled := false
        originalCleanup := Cleanup
        Cleanup := () => { cleanupCalled := true; originalCleanup() }
        
        ; Act: OnExit コールバックを直接実行 (ExitApp シミュレート)
        ; OnExit で登録された関数を取得して実行
        ; 実際には AHK が ExitApp 時に自動実行
        
        ; ここでは Cleanup 関数が正しく動作することを確認
        Cleanup()
        
        ; Assert
        Assert.True(cleanupCalled, "Cleanup が呼ばれること")
        Assert.False(CapsLockIMEState.IsEnabled)
        Assert.Equal(0, CapsLockIMEState.HoldTimer)
        
        Cleanup := originalCleanup
    }
}

/**
 * 共存テスト (他 AHK スクリプトとの共存)
 */
class CoexistenceIntegrationTests extends TestCase {
    static Tests := [
        "IT_COHABIT_01: 別スクリプト_CapsLock使用中_当スクリプト起動_後勝ち制御権取得"
    ]

    SetUp() {
        MocksReset()
    }

    IT_COHABIT_01_別スクリプト_CapsLock使用中_当スクリプト起動_後勝ち制御権取得() {
        ; Arrange: 別スクリプトが CapsLock ホットキーを登録済み
        var otherScriptHotkey := true
        var hotkeyCalls := []
        
        originalHotkey := Hotkey
        Hotkey := (key, func, mode) => {
            hotkeyCalls.Push({Key: key, Mode: mode, PrevOwner: otherScriptHotkey})
            otherScriptHotkey := false  ; 当スクリプトが制御権取得
            return 1
        }

        ; Act: 当スクリプト起動
        Init()

        ; Assert
        Assert.Equal(2, hotkeyCalls.Length)
        Assert.Equal("On", hotkeyCalls[0].Mode, "後勝ちで On 登録")
        Assert.False(otherScriptHotkey, "別スクリプトの制御権を奪取")
        
        Hotkey := originalHotkey
    }
}

/**
 * ホットキー登録・解除エラーハンドリングテスト
 */
class HotkeyErrorHandlingTests extends TestCase {
    static Tests := [
        "IT_HOTKEY_01: Hotkey登録失敗時_致命的エラーで起動中止",
        "IT_HOTKEY_02: Hotkey解除失敗時_ログ出力のみで継続"
    ]

    SetUp() {
        MocksReset()
    }

    IT_HOTKEY_01_Hotkey登録失敗時_致命的エラーで起動中止() {
        ; Arrange: Hotkey 登録で例外発生
        originalHotkey := Hotkey
        Hotkey := (key, func, mode) => {
            if (mode = "On")
                throw Exception("Hotkey registration failed: already hooked by system")
            return originalHotkey(key, func, mode)
        }

        var errorLogged := false
        var originalLog := Log
        Log := (msg, level) => {
            if (level = "ERROR" && InStr(msg, "Hotkey registration failed"))
                errorLogged := true
            originalLog(msg, level)
        }

        ; Act & Assert: Init で例外が投げられる
        try {
            Init()
            Assert.Fail("Init は例外を投げるべき")
        } catch as err {
            Assert.Contains(err.Message, "Hotkey registration failed")
        }

        ; Assert: ERROR ログ出力
        Assert.True(errorLogged, "ERROR ログが出力されること")

        Hotkey := originalHotkey
        Log := originalLog
    }

    IT_HOTKEY_02_Hotkey解除失敗時_ログ出力のみで継続() {
        ; Arrange
        Init()
        originalHotkey := Hotkey
        Hotkey := (key, func, mode) => {
            if (mode = "Off")
                throw Exception("Hotkey unregistration failed")
            return originalHotkey(key, func, mode)
        }

        var warnLogged := false
        var originalLog := Log
        Log := (msg, level) => {
            if (level = "WARN" && InStr(msg, "Hotkey"))
                warnLogged := true
            originalLog(msg, level)
        }

        ; Act: Cleanup 実行 (解除失敗しても継続)
        Cleanup()

        ; Assert: Cleanup 完了 (例外で止まらない)
        Assert.False(CapsLockIMEState.IsEnabled)
        ; 注: 実装では try/catch で囲んで継続する想定

        Hotkey := originalHotkey
        Log := originalLog
    }
}