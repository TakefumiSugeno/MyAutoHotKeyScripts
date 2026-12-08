#Requires AutoHotKey v2.0

; =============================================================================
; CapsLockIMELifecycleTests.ahk - ライフサイクル・共存・異常系ロールバックテスト
; =============================================================================

class CapsLockIMELifecycleTests {
    static Tests := [
        "IT_SC13_Init_RegistersHotkeysAndOnExit",
        "LC_SC13_01_InitAndSendPaths_CallSetKeyDelayMinusOne",
        "LC_SC13_02_SetKeyDelayFailure_LogsWarnAndContinues",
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

    LC_SC13_01_InitAndSendPaths_CallSetKeyDelayMinusOne() {
        Init()
        Assert.True(CapsLockIMEState.IsEnabled)
        Assert.Equal(1, CapsLockMocks.KeyDelayCalls.Length, "Init() must call SetKeyDelay(-1, -1) exactly once")
        Assert.Equal(-1, CapsLockMocks.KeyDelayCalls[1].Delay)
        Assert.Equal(-1, CapsLockMocks.KeyDelayCalls[1].PressDuration)
        Assert.True(CapsLockMocks.HasLogContaining("KeyDelayApplied=true"))

        CapsLockMocks.KeyDelayCalls := []
        CapsLockMocks.CallOrder := []
        SendIMEToggle()
        Assert.Equal(1, CapsLockMocks.KeyDelayCalls.Length, "SendIMEToggle() must call SetKeyDelay(-1, -1)")
        Assert.Equal(-1, CapsLockMocks.KeyDelayCalls[1].Delay)
        Assert.Equal(-1, CapsLockMocks.KeyDelayCalls[1].PressDuration)
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal(2, CapsLockMocks.CallOrder.Length)
        Assert.Equal("SetKeyDelay:-1:-1", CapsLockMocks.CallOrder[1])
        Assert.Equal("SendEvent:{vkF3sc029}", CapsLockMocks.CallOrder[2])

        CapsLockMocks.KeyDelayCalls := []
        CapsLockMocks.CallOrder := []
        SendEscape()
        Assert.Equal(1, CapsLockMocks.KeyDelayCalls.Length, "SendEscape() must call SetKeyDelay(-1, -1)")
        Assert.Equal(-1, CapsLockMocks.KeyDelayCalls[1].Delay)
        Assert.Equal(-1, CapsLockMocks.KeyDelayCalls[1].PressDuration)
        Assert.Equal(2, CapsLockMocks.SentKeys.Length)
        Assert.Equal(2, CapsLockMocks.CallOrder.Length)
        Assert.Equal("SetKeyDelay:-1:-1", CapsLockMocks.CallOrder[1])
        Assert.Equal("SendEvent:{Escape}", CapsLockMocks.CallOrder[2])

        ; カスタム SendKeyDelay / SendKeyDuration の反映検証
        origDelay := CapsLockIMEConfig.SendKeyDelay
        origDuration := CapsLockIMEConfig.SendKeyDuration
        CapsLockIMEConfig.SendKeyDelay := 5
        CapsLockIMEConfig.SendKeyDuration := 2
        try {
            CapsLockMocks.KeyDelayCalls := []
            CapsLockMocks.CallOrder := []
            SendIMEToggle()
            Assert.Equal(1, CapsLockMocks.KeyDelayCalls.Length)
            Assert.Equal(5, CapsLockMocks.KeyDelayCalls[1].Delay)
            Assert.Equal(2, CapsLockMocks.KeyDelayCalls[1].PressDuration)
            Assert.Equal(2, CapsLockMocks.CallOrder.Length)
            Assert.Equal("SetKeyDelay:5:2", CapsLockMocks.CallOrder[1])
            Assert.Equal("SendEvent:{vkF3sc029}", CapsLockMocks.CallOrder[2])
        } finally {
            CapsLockIMEConfig.SendKeyDelay := origDelay
            CapsLockIMEConfig.SendKeyDuration := origDuration
        }
    }

    LC_SC13_02_SetKeyDelayFailure_LogsWarnAndContinues() {
        CapsLockMocks.ThrowOnSetKeyDelay := true

        Assert.NotThrows(() => Init())
        Assert.True(CapsLockIMEState.IsEnabled)
        Assert.True(CapsLockMocks.HasLogContaining("[WARN]"))
        Assert.True(CapsLockMocks.HasLogContaining("SetKeyDelay failed"))
        Assert.True(CapsLockMocks.HasLogContaining("A_LastError"))
        Assert.True(CapsLockMocks.HasLogContaining("KeyDelayApplied=false"))

        CapsLockMocks.Logs := []
        Assert.NotThrows(() => SendIMEToggle())
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.True(CapsLockMocks.HasLogContaining("[WARN]"))
        Assert.True(CapsLockMocks.HasLogContaining("SetKeyDelay failed"))
        Assert.True(CapsLockMocks.HasLogContaining("A_LastError"))

        CapsLockMocks.Logs := []
        Assert.NotThrows(() => SendEscape())
        Assert.Equal(2, CapsLockMocks.SentKeys.Length)
        Assert.True(CapsLockMocks.HasLogContaining("[WARN]"))
        Assert.True(CapsLockMocks.HasLogContaining("SetKeyDelay failed"))
        Assert.True(CapsLockMocks.HasLogContaining("A_LastError"))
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
