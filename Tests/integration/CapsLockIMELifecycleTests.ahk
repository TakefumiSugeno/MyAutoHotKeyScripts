#Requires AutoHotKey v2.0

; =============================================================================
; CapsLockIMELifecycleTests.ahk - ライフサイクル・共存・異常系ロールバックテスト
; =============================================================================

class CapsLockIMELifecycleTests {
    static Tests := [
        "IT_SC13_Init_RegistersHotkeysAndOnExit",
        "IT_SC14_Cleanup_DisablesHotkeysAndResetsState",
        "IT_SC15_Init_CohabitOverwritesWithOnOption",
        "IT_LIFE_01_Init_SecondHotkeyFails_RollsBackFirst"
    ]

    SetUp() {
        CapsLockMocks.Install()
        CapsLockIMEConfig.CurrentIME := "Default"
        CapsLockIMEState.Reset()
        CapsLockIMEState.IsEnabled := false
    }

    TearDown() {
        CapsLockIMEState.Reset()
        CapsLockMocks.Uninstall()
    }

    IT_SC13_Init_RegistersHotkeysAndOnExit() {
        CapsLockMocks.MockProcesses["msime.exe"] := 111
        Init()

        Assert.True(CapsLockIMEState.IsEnabled)
        Assert.Equal("Microsoft", CapsLockIMEConfig.CurrentIME)
        Assert.True(CapsLockMocks.RegisteredHotkeys.Has("$CapsLock"))
        Assert.True(CapsLockMocks.RegisteredHotkeys.Has("$CapsLock Up"))
        Assert.Equal("On", CapsLockMocks.RegisteredHotkeys["$CapsLock"].Options)
        Assert.Equal("On", CapsLockMocks.RegisteredHotkeys["$CapsLock Up"].Options)
        Assert.Equal(1, CapsLockMocks.OnExitCallbacks.Length)
    }

    IT_SC14_Cleanup_DisablesHotkeysAndResetsState() {
        Init()
        CapsLockIMEState.PressCount := 1
        CapsLockIMEState.HoldTimer := HoldTimerCallback

        Cleanup("Exit", 0)

        Assert.False(CapsLockIMEState.IsEnabled)
        Assert.Equal("Off", CapsLockMocks.RegisteredHotkeys["$CapsLock"].Options)
        Assert.Equal("Off", CapsLockMocks.RegisteredHotkeys["$CapsLock Up"].Options)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.HoldTimer)
    }

    IT_SC15_Init_CohabitOverwritesWithOnOption() {
        ; 他スクリプトが登録済みの前提でも "On" で後勝ち登録できること
        CapsLockMocks.RegisteredHotkeys["$CapsLock"] := {Action: "OtherHandler", Options: "On"}
        Init()
        Assert.Equal(CapsLockDownHandler, CapsLockMocks.RegisteredHotkeys["$CapsLock"].Action)
        Assert.Equal("On", CapsLockMocks.RegisteredHotkeys["$CapsLock"].Options)
    }

    IT_LIFE_01_Init_SecondHotkeyFails_RollsBackFirst() {
        CapsLockMocks.FailHotkeyName := "$CapsLock Up"
        Assert.Throws(() => Init())
        Assert.False(CapsLockIMEState.IsEnabled)
        ; 1つ目のホットキーが Off にロールバックされていること
        Assert.Equal("Off", CapsLockMocks.RegisteredHotkeys["$CapsLock"].Options)
    }
}
