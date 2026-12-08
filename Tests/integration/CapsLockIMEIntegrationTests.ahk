#Requires AutoHotKey v2.0

; =============================================================================
; CapsLockIMEIntegrationTests.ahk - 統合テスト (状態遷移・タイマー・レース・境界)
; =============================================================================

class CapsLockIMEIntegrationTests {
    static Tests := [
        "IT_SC01_SingleTap_MicrosoftIME_SendsToggleAfterWindow",
        "IT_SC02_SingleTap_TwiceWithGapOver200ms_TogglesTwice",
        "IT_SC03_SingleTap_GoogleIME_SendsGoogleKeyCode",
        "IT_SC04_Hold500ms_TogglesNativeCapsLock_NoIMEToggle",
        "IT_SC06_DoubleTap_150ms_SendsEscapeImmediately",
        "IT_SC09_DoubleTap_299ms_SendsEscapeWithoutTapConflict",
        "IT_SC10_DoubleTap_301ms_TreatedAsSingleTap",
        "IT_SC21_DefaultDoubleTap_199msAnd200ms_SendsEscape",
        "IT_SC22_DefaultDoubleTap_201ms_TreatedAsSingleTap",
        "IT_SC16_01_ReleaseAt199ms_StartsTapTimerWith1ms",
        "IT_SC16_02_ReleaseAt200msAnd250ms_ImmediateConfirmNoDoubleTapMisfire",
        "IT_SC16_03_ReleaseAt510msWithoutHoldTimerFired_ImmediateConfirmAndReset",
        "IT_RACE_01_UpBeforeHoldTimer_HoldCallbackIgnored",
        "IT_RACE_02_KeyRepeatDuringHold_Ignored",
        "IT_RACE_03_MissedUpEvent_RecoversViaPhysicalKeyCheck",
        "IT_RACE_04_DelayedTapTimerDuringSecondPress_DoesNotCorruptState",
        "IT_RACE_05_01_SingleTapSendInterrupt_DoesNotMisfireEscapeOrCorruptHoldTimer",
        "IT_RACE_05_02_WindowOverFlushUpInterrupt_GuardPreventsStalePressState",
        "IT_RACE_05_03_WindowOverFlushABAReentry_DoesNotCorruptState",
        "IT_BOUND_TICK0_DoubleTap_SendsEscape",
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

        ; HoldTimer はキャンセルされ、TapTimer は残余 150ms で設定される (DoubleTapTimeout=200ms)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.True(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(-150, CapsLockMocks.Timers[TapTimerCallback])

        ; 200ms 経過後に TapTimer 発火 -> IME トグル送信
        CapsLockMocks.MockTick := 1200
        TapTimerCallback()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(0, CapsLockIMEState.PressCount)
    }

    IT_SC02_SingleTap_TwiceWithGapOver200ms_TogglesTwice() {
        ; 1回目単押し
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        CapsLockMocks.MockTick := 1200
        TapTimerCallback()

        ; 2回目単押し (250ms 後 > 200ms)
        CapsLockMocks.MockTick := 1250
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1300
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        CapsLockMocks.MockTick := 1450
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
        Assert.Equal(-160, CapsLockMocks.Timers[TapTimerCallback])
        CapsLockMocks.MockTick := 1200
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

    IT_SC06_DoubleTap_150ms_SendsEscapeImmediately() {
        ; 1回目押下・離上
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; 150ms 後 (既定 200ms 以内) に 2回目押下 -> 即座に Escape
        CapsLockMocks.MockTick := 1150
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
    }

    IT_SC09_DoubleTap_299ms_SendsEscapeWithoutTapConflict() {
        ; カスタム DoubleTapTimeout = 300ms での 299ms 境界検証
        origTimeout := CapsLockIMEConfig.DoubleTapTimeout
        CapsLockIMEConfig.DoubleTapTimeout := 300
        try {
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
        } finally {
            CapsLockIMEConfig.DoubleTapTimeout := origTimeout
        }
    }

    IT_SC10_DoubleTap_301ms_TreatedAsSingleTap() {
        ; カスタム DoubleTapTimeout = 300ms での 301ms 境界検証
        origTimeout := CapsLockIMEConfig.DoubleTapTimeout
        CapsLockIMEConfig.DoubleTapTimeout := 300
        try {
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
        } finally {
            CapsLockIMEConfig.DoubleTapTimeout := origTimeout
        }
    }

    IT_SC21_DefaultDoubleTap_199msAnd200ms_SendsEscape() {
        Assert.Equal(200, CapsLockIMEConfig.DoubleTapTimeout)

        ; 199ms 境界
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        CapsLockMocks.MockTick := 1199
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))

        ; 2回目離上後の状態リセット完了検証
        CapsLockMocks.MockTick := 1230
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.False(CapsLockIMEState.IsPressed)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))

        ; 200ms 境界
        CapsLockIMEState.Reset()
        CapsLockMocks.SentKeys := []

        CapsLockMocks.MockTick := 2000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 2050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        CapsLockMocks.MockTick := 2200
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))

        ; 2回目離上後の状態リセット完了検証
        CapsLockMocks.MockTick := 2230
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.False(CapsLockIMEState.IsPressed)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
    }

    IT_SC22_DefaultDoubleTap_201ms_TreatedAsSingleTap() {
        Assert.Equal(200, CapsLockIMEConfig.DoubleTapTimeout)

        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; 201ms 後に 2回目押下 -> 1回目単押しをフラッシュし、2回目は PressCount=1 で開始
        CapsLockMocks.MockTick := 1201
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(1201, CapsLockIMEState.LastPressTime)
        Assert.True(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
    }

    IT_SC16_01_ReleaseAt199ms_StartsTapTimerWith1ms() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        ; 199ms で離上 -> 残余 1ms で TapTimer 起動し、即時送信しない
        CapsLockMocks.MockTick := 1199
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
        Assert.True(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(-1, CapsLockMocks.Timers[TapTimerCallback])
        Assert.Equal(TapTimerCallback, CapsLockIMEState.TapTimer)

        ; 残余 1ms 満了で TapTimerCallback 発火 -> IME トグル 1 回送信・状態リセット完了
        CapsLockMocks.MockTick := 1200
        TapTimerCallback()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(0, CapsLockIMEState.TapTimer)
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
    }

    IT_SC16_02_ReleaseAt200msAnd250ms_ImmediateConfirmNoDoubleTapMisfire() {
        ; 200ms 離上: TapTimer 未起動・即時 IME トグル 1 回送信・状態リセット・直後再押下で Escape 誤爆なし
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1200
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(0, CapsLockIMEState.TapTimer)
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.False(CapsLockIMEState.IsPressed)

        ; 直後 50ms (< 100ms) で再押下しても Escape にならない
        CapsLockMocks.MockTick := 1250
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal(1, CapsLockIMEState.PressCount)

        ; 250ms 離上でも同様に即時確定し、直後 80ms の再押下で Escape 誤爆しない
        CapsLockIMEState.Reset()
        CapsLockMocks.SentKeys := []

        CapsLockMocks.MockTick := 2000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 2250
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(0, CapsLockIMEState.TapTimer)
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.Equal(0, CapsLockIMEState.PressCount)

        CapsLockMocks.MockTick := 2330
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal(1, CapsLockIMEState.PressCount)
    }

    IT_SC16_03_ReleaseAt510msWithoutHoldTimerFired_ImmediateConfirmAndReset() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        ; HoldTimer 遅延想定で IsHeld = false のまま 510ms で離上
        CapsLockMocks.MockTick := 1510
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(0, CapsLockMocks.CapsLockSetCalls.Length)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.False(CapsLockIMEState.IsPressed)
        Assert.False(CapsLockIMEState.IsHeld)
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

        ; ATK-03: HoldTimerCallback 発火 (IsHeld=true) 後に Up 欠落 -> 次の単押しで IsHeld がクリアされ正常に IME トグル送信
        CapsLockIMEState.Reset()
        CapsLockMocks.SentKeys := []
        CapsLockMocks.CapsLockSetCalls := []
        CapsLockMocks.Logs := []

        CapsLockMocks.MockTick := 3000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 3500
        HoldTimerCallback()
        Assert.True(CapsLockIMEState.IsHeld)
        Assert.Equal(1, CapsLockMocks.CapsLockSetCalls.Length)

        ; Up 欠落後に物理離上済み (GetKeyState("P") == 0) 状態で次の単押しが到達
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockMocks.MockTick := 4000
        CapsLockDownHandler("$CapsLock")

        Assert.False(CapsLockIMEState.IsHeld)
        Assert.False(CapsLockIMEState.HoldTimerFired)
        Assert.Equal(1, CapsLockIMEState.PressCount)

        CapsLockMocks.MockTick := 4050
        CapsLockUpHandler("$CapsLock Up")
        Assert.True(CapsLockMocks.Timers.Has(TapTimerCallback))

        CapsLockMocks.MockTick := 4200
        TapTimerCallback()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
    }

    IT_RACE_04_DelayedTapTimerDuringSecondPress_DoesNotCorruptState() {
        ; 1回目押下・離上
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; 201ms 後に 2回目押下 (HoldTimer 開始、TapTimer はキャンセル済み)
        CapsLockMocks.MockTick := 1201
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        ; キュー残留していた 1回目分の TapTimerCallback が遅延発火しても 2回目状態を破壊しないこと
        TapTimerCallback()

        Assert.True(CapsLockIMEState.IsPressed)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(1201, CapsLockIMEState.LastPressTime)
        Assert.True(CapsLockMocks.Timers.Has(HoldTimerCallback))
    }

    IT_RACE_05_01_SingleTapSendInterrupt_DoesNotMisfireEscapeOrCorruptHoldTimer() {
        ; 経路1: 200ms 即時確定の SendEventFn 実行中に次の CapsLockDownHandler が割り込む
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        CapsLockMocks.OnSendEvent := (keys) => (
            CapsLockMocks.MockTick := 1200,
            CapsLockMocks.MockPhysicalCapsLockDown := true,
            CapsLockDownHandler("$CapsLock")
        )
        CapsLockMocks.MockTick := 1200
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.True(CapsLockIMEState.IsPressed)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(1200, CapsLockIMEState.LastPressTime)
        Assert.True(CapsLockMocks.Timers.Has(HoldTimerCallback))

        ; 経路2: TapTimerCallback の SendEventFn 実行中に次の CapsLockDownHandler が割り込む
        CapsLockIMEState.Reset()
        CapsLockMocks.SentKeys := []

        CapsLockMocks.MockTick := 2000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 2050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        CapsLockMocks.OnSendEvent := (keys) => (
            CapsLockMocks.MockTick := 2250,
            CapsLockMocks.MockPhysicalCapsLockDown := true,
            CapsLockDownHandler("$CapsLock")
        )
        CapsLockMocks.MockTick := 2250
        TapTimerCallback()

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.True(CapsLockIMEState.IsPressed)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(2250, CapsLockIMEState.LastPressTime)
        Assert.True(CapsLockMocks.Timers.Has(HoldTimerCallback))
    }

    IT_RACE_05_02_WindowOverFlushUpInterrupt_GuardPreventsStalePressState() {
        ; 1回目単押し後、TapTimer が残存した状態で窓超過 (250ms) の再押下 -> 遅延フラッシュ中の物理離上割り込み
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        CapsLockMocks.OnSendEvent := (keys) => (
            CapsLockMocks.MockTick := 1260,
            CapsLockMocks.MockPhysicalCapsLockDown := false,
            CapsLockUpHandler("$CapsLock Up")
        )
        CapsLockMocks.MockTick := 1250
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(CapsLockIMEState.IsPressed)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.Equal(0, CapsLockIMEState.HoldTimer)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
    }

    IT_RACE_05_03_WindowOverFlushABAReentry_DoesNotCorruptState() {
        ; ATK-01/ATK-02 パターン1: 窓超過フラッシュ中に Up -> Down が再入割り込み
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        CapsLockMocks.OnSendEvent := (keys) => (
            CapsLockMocks.MockTick := 1260,
            CapsLockMocks.MockPhysicalCapsLockDown := false,
            CapsLockUpHandler("$CapsLock Up"),
            CapsLockMocks.MockTick := 1280,
            CapsLockMocks.MockPhysicalCapsLockDown := true,
            CapsLockDownHandler("$CapsLock")
        )
        CapsLockMocks.MockTick := 1250
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.True(CapsLockIMEState.IsPressed)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(1280, CapsLockIMEState.LastPressTime)
        Assert.True(CapsLockMocks.Timers.Has(HoldTimerCallback))

        ; ATK-01/ATK-02 パターン2: 窓超過フラッシュ中に Up -> Down -> Up -> Down (二度押し Escape) が再入割り込み
        CapsLockIMEState.Reset()
        CapsLockMocks.SentKeys := []

        CapsLockMocks.MockTick := 2000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 2050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        CapsLockMocks.OnSendEvent := (keys) => (
            CapsLockMocks.MockTick := 2260,
            CapsLockMocks.MockPhysicalCapsLockDown := false,
            CapsLockUpHandler("$CapsLock Up"),
            CapsLockMocks.MockTick := 2280,
            CapsLockMocks.MockPhysicalCapsLockDown := true,
            CapsLockDownHandler("$CapsLock"),
            CapsLockMocks.MockTick := 2300,
            CapsLockMocks.MockPhysicalCapsLockDown := false,
            CapsLockUpHandler("$CapsLock Up"),
            CapsLockMocks.MockTick := 2320,
            CapsLockMocks.MockPhysicalCapsLockDown := true,
            CapsLockDownHandler("$CapsLock")
        )
        CapsLockMocks.MockTick := 2250
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(2, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[2].Keys)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))

        ; 二度押し後の離上で余計な TapTimer 起動・IME トグル誤爆が起きないこと
        CapsLockMocks.MockTick := 2350
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(2, CapsLockMocks.SentKeys.Length)
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
    }

    IT_BOUND_TICK0_DoubleTap_SendsEscape() {
        ; ATK-04: A_TickCount = 0 起点での二度押しでも Escape が送信されること
        CapsLockMocks.MockTick := 0
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        CapsLockMocks.MockTick := 50
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        CapsLockMocks.MockTick := 100
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))

        CapsLockMocks.MockTick := 130
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
    }

    IT_GUARD_01_DisabledState_IgnoresHandlers() {
        CapsLockIMEState.IsEnabled := false
        CapsLockDownHandler("$CapsLock")
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
    }
}
