#Requires AutoHotKey v2.0

; =============================================================================
; CapsLockIMEIntegrationTests.ahk - 統合テスト (状態遷移・タイマー・レース・境界)
; =============================================================================

class CapsLockIMEIntegrationTests {
    static Tests := [
        "IT_SC01_SingleTap_MicrosoftIME_SendsToggleAfterWindow",
        "IT_SC02_SingleTap_TwiceWithGapOver300ms_TogglesTwice",
        "IT_SC03_SingleTap_GoogleIME_SendsGoogleKeyCode",
        "IT_SC04_Hold500ms_TogglesNativeCapsLock_NoIMEToggle",
        "IT_SC06_DoubleTap_250ms_SendsEscapeImmediately",
        "IT_SC09_DoubleTap_299ms_SendsEscapeWithoutTapConflict",
        "IT_SC10_DoubleTap_301ms_TreatedAsSingleTap",
        "IT_RACE_01_UpBeforeHoldTimer_HoldCallbackIgnored",
        "IT_RACE_02_KeyRepeatDuringHold_Ignored",
        "IT_RACE_03_MissedUpEvent_RecoversViaPhysicalKeyCheck",
        "IT_RACE_04_DelayedTapTimerDuringSecondPress_DoesNotCorruptState",
        "IT_GUARD_01_DisabledState_IgnoresHandlers"
    ]

    SetUp() {
        CapsLockMocks.Install()
        CapsLockIMEConfig.CurrentIME := "Microsoft"
        CapsLockIMEState.Reset()
        CapsLockIMEState.IsEnabled := true
    }

    TearDown() {
        CapsLockIMEState.Reset()
        CapsLockMocks.Uninstall()
    }

    IT_SC01_SingleTap_MicrosoftIME_SendsToggleAfterWindow() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.True(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.Equal(-500, CapsLockMocks.Timers[HoldTimerCallback])

        ; 50ms 後に離上
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; HoldTimer はキャンセルされ、TapTimer は残余 250ms で設定される
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.True(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(-250, CapsLockMocks.Timers[TapTimerCallback])

        ; 300ms 経過後に TapTimer 発火 -> IME トグル送信
        CapsLockMocks.MockTick := 1300
        TapTimerCallback()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(0, CapsLockIMEState.PressCount)
    }

    IT_SC02_SingleTap_TwiceWithGapOver300ms_TogglesTwice() {
        ; 1回目単押し
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        CapsLockMocks.MockTick := 1300
        TapTimerCallback()

        ; 2回目単押し (350ms 後)
        CapsLockMocks.MockTick := 1650
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1700
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        CapsLockMocks.MockTick := 1950
        TapTimerCallback()

        Assert.Equal(2, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[2].Keys)
    }

    IT_SC03_SingleTap_GoogleIME_SendsGoogleKeyCode() {
        CapsLockMocks.MockProcesses["GoogleIMEJaRenderer.exe"] := 999
        DetectIME()
        Assert.Equal("Google", CapsLockIMEConfig.CurrentIME)

        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1040
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        CapsLockMocks.MockTick := 1300
        TapTimerCallback()

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc070}", CapsLockMocks.SentKeys[1].Keys)
    }

    IT_SC04_Hold500ms_TogglesNativeCapsLock_NoIMEToggle() {
        CapsLockMocks.MockCapsLockToggleState := false
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        ; 500ms 経過して HoldTimerCallback 発火
        CapsLockMocks.MockTick := 1500
        HoldTimerCallback()

        Assert.True(CapsLockIMEState.IsHeld)
        Assert.True(CapsLockIMEState.HoldTimerFired)
        Assert.Equal(1, CapsLockMocks.CapsLockSetCalls.Length)
        Assert.Equal("On", CapsLockMocks.CapsLockSetCalls[1])
        Assert.Equal(0, CapsLockMocks.SentKeys.Length)

        ; 離上時はクリーンアップのみ (TapTimer 設定されない)
        CapsLockMocks.MockTick := 1600
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        Assert.False(CapsLockIMEState.IsHeld)
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
    }

    IT_SC06_DoubleTap_250ms_SendsEscapeImmediately() {
        ; 1回目押下・離上
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; 250ms 後 (200ms 超・300ms 以内) に 2回目押下 -> 即座に Escape
        CapsLockMocks.MockTick := 1250
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
    }

    IT_SC09_DoubleTap_299ms_SendsEscapeWithoutTapConflict() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1060
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; 299ms 後に 2回目押下 (TapTimer 待機時間は 240ms なので 1300ms まで未発火)
        CapsLockMocks.MockTick := 1299
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[1].Keys)
    }

    IT_SC10_DoubleTap_301ms_TreatedAsSingleTap() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; 301ms 後に 2回目押下 -> 未確定の1回目単押しを完結(IME切替)し、2回目は PressCount=1 で開始
        CapsLockMocks.MockTick := 1301
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
    }

    IT_RACE_01_UpBeforeHoldTimer_HoldCallbackIgnored() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        ; すぐに離上
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; キュー残留等で HoldTimerCallback が遅延発火しても無害化されること
        HoldTimerCallback()
        Assert.False(CapsLockIMEState.IsHeld)
        Assert.Equal(0, CapsLockMocks.CapsLockSetCalls.Length)
    }

    IT_RACE_02_KeyRepeatDuringHold_Ignored() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        ; 押し続け中の OS キーリピート
        CapsLockMocks.MockTick := 1150
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1200
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
    }

    IT_RACE_03_MissedUpEvent_RecoversViaPhysicalKeyCheck() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        ; Up イベントが欠落したが物理キーはすでに離されている状態をシミュレート
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockMocks.MockTick := 2000
        CapsLockDownHandler("$CapsLock")

        Assert.True(CapsLockIMEState.IsPressed)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.True(CapsLockMocks.HasLogContaining("missed CapsLock Up"))
    }

    IT_RACE_04_DelayedTapTimerDuringSecondPress_DoesNotCorruptState() {
        ; 1回目押下・離上
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; 301ms 後に 2回目押下 (HoldTimer 開始、TapTimer はキャンセル済み)
        CapsLockMocks.MockTick := 1301
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        ; キュー残留していた 1回目分の TapTimerCallback が遅延発火しても 2回目状態を破壊しないこと
        TapTimerCallback()

        Assert.True(CapsLockIMEState.IsPressed)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(1301, CapsLockIMEState.LastPressTime)
        Assert.True(CapsLockMocks.Timers.Has(HoldTimerCallback))
    }

    IT_GUARD_01_DisabledState_IgnoresHandlers() {
        CapsLockIMEState.IsEnabled := false
        CapsLockDownHandler("$CapsLock")
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
    }
}
