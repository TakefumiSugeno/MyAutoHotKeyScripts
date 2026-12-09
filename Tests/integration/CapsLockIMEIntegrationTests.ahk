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
        "IT_GUARD_01_DisabledState_IgnoresHandlers",
        "IT_SC17_01_OtherKeyDuringTapWait_FlushesImmediatelyAndPreventsDoubleTapMisfire",
        "IT_SC17_02_ModifierKeyDuringTapWait_IgnoredKeepsWaiting",
        "IT_SC17_03_KeyDownBeforeCapsLockUp_NoHookActive",
        "IT_SC18_CapsLockVkDuringTapWait_IgnoredAndDoubleTapSendsEscape",
        "IT_SC19_01_DelayedTapTimerAfterOtherKeyFlush_NoDuplicateSend",
        "IT_SC19_02_DelayedHookAfterTapTimer_NoDuplicateSend",
        "IT_SC19_03_StaleHookInstanceNotification_Ignored",
        "IT_SC19_04_NullHookZeroArg_MustNotFlush",
        "IT_SC19_05_DisabledHeldOrInvalidVk_MustNotFlushOrThrow",
        "IT_SC20_01_HookStartException_LogsWarnAndFallsBackToTapTimer",
        "IT_SC20_02_HookStopException_LogsWarnAndClearsReference",
        "IT_SC20_03_DuplicateStartTapFlushHook_StopsPreviousHookFirst",
        "IT_SC20_04_HookCreationInterruptedByCleanup_NoZombieHook",
        "IT_SC20_05_HookCreationInterruptedByNewTap_DoesNotClobberNewHook",
        "IT_SC23_NormalTapTimeout_StopsHookAndResetsState",
        "IT_SC24_WindowOverPressWhileHookActive_StopsHookFlushesAndStartsNewPress",
        "DT_F01_OnOtherKeyDown_AllGuardsPass_Flushes",
        "DT_F02_OnOtherKeyDown_TapTimerInactive_Ignored",
        "DT_F03_OnOtherKeyDown_KeyPressed_Ignored",
        "DT_F04_OnOtherKeyDown_HookMismatch_Ignored",
        "DT_F05_OnOtherKeyDown_IgnoredVk_Ignored"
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

    IT_SC17_01_OtherKeyDuringTapWait_FlushesImmediatelyAndPreventsDoubleTapMisfire() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length, "TapFlushHook must be started on Up with remaining wait")
        hook := CapsLockMocks.CreatedHooks[1]
        Assert.True(hook.InProgress)
        Assert.Equal(hook, CapsLockIMEState.TapFlushHook)
        Assert.True(CapsLockMocks.Timers.Has(TapTimerCallback))

        ; SendEvent 実行時点で先にフック停止・タイマー停止・状態リセットが完了していること
        stateResetBeforeSend := false
        CapsLockMocks.OnSendEvent := (keys) => (
            stateResetBeforeSend := (
                CapsLockIMEState.TapFlushHook == 0
                && CapsLockIMEState.TapTimer == 0
                && CapsLockIMEState.PressCount == 0
                && CapsLockIMEState.LastPressTime == 0
                && !hook.InProgress
            )
        )

        ; 待機中に通常物理キー ('a': vk=0x41) を押下 -> 即時フラッシュ
        CapsLockMocks.MockTick := 1080
        hook.OnKeyDown.Call(hook, 0x41, 0x1E)

        Assert.True(stateResetBeforeSend, "State and hook must be reset before SendIMEToggle()")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(0, CapsLockIMEState.TapTimer)
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.False(hook.InProgress)
        Assert.Equal("Stopped", hook.EndReason)
        Assert.Equal(1, CapsLockMocks.StoppedHooks.Length)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.True(CapsLockMocks.HasLogContaining("vk=0x41"))
        Assert.True(CapsLockMocks.HasLogContaining("result=Flushed"))

        ; 直後 200ms 以内に再押下しても二度押し Escape にならないこと
        CapsLockMocks.MockTick := 1120
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
    }

    IT_SC17_02_ModifierKeyDuringTapWait_IgnoredKeepsWaiting() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]

        modifierVks := [0x10, 0x11, 0x12, 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0x5B, 0x5C]
        CapsLockMocks.MockTick := 1080
        for vk in modifierVks {
            hook.OnKeyDown.Call(hook, vk, 0x2A)
        }

        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
        Assert.True(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.NotEqual(0, CapsLockIMEState.TapTimer)
        Assert.Equal(hook, CapsLockIMEState.TapFlushHook)
        Assert.True(hook.InProgress)
        Assert.Equal(0, CapsLockMocks.StoppedHooks.Length)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(1000, CapsLockIMEState.LastPressTime)
        Assert.True(CapsLockMocks.HasLogContaining("Ignored:IgnoredVk"))
    }

    IT_SC17_03_KeyDownBeforeCapsLockUp_NoHookActive() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        ; CapsLock 押下中 (離上前) は監視フックが起動されていないこと
        Assert.Equal(0, CapsLockMocks.CreatedHooks.Length)
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))

        ; 直接コールバックが呼ばれてもガードで無視されフラッシュしないこと
        OnOtherKeyDown({Id: 0, InProgress: true, EndReason: ""}, 0x41, 0x1E)
        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.True(CapsLockIMEState.IsPressed)

        ; その後の離上で正常に待機タイマーと監視フックが起動されること
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        Assert.True(CapsLockMocks.Timers.Has(TapTimerCallback))
    }

    IT_SC18_CapsLockVkDuringTapWait_IgnoredAndDoubleTapSendsEscape() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]

        ; 2回目押下前に CapsLock VK (0x14) のフック通知が来てもフラッシュしないこと
        CapsLockMocks.MockTick := 1150
        hook.OnKeyDown.Call(hook, 0x14, 0x3A)
        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
        Assert.True(hook.InProgress)
        Assert.Equal(hook, CapsLockIMEState.TapFlushHook)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.True(CapsLockMocks.HasLogContaining("Ignored:IgnoredVk"))

        ; 続けて 2回目 CapsLock Down -> Escape 送信、フック・タイマー全停止
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(hook.InProgress)
        Assert.Equal("Stopped", hook.EndReason)
        Assert.Equal(1, CapsLockMocks.StoppedHooks.Length)
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.Equal(0, CapsLockIMEState.TapTimer)
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.False(CapsLockMocks.Timers.Has(HoldTimerCallback))
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)

        ; 2回目離上後も追加送信されないこと
        CapsLockMocks.MockTick := 1180
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
    }

    IT_SC19_01_DelayedTapTimerAfterOtherKeyFlush_NoDuplicateSend() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]

        CapsLockMocks.MockTick := 1080
        hook.OnKeyDown.Call(hook, 0x41, 0x1E)
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)

        ; 遅延していた TapTimerCallback が発火しても二重送信しないこと
        CapsLockMocks.MockTick := 1200
        TapTimerCallback()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
    }

    IT_SC19_02_DelayedHookAfterTapTimer_NoDuplicateSend() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]

        ; 先に TapTimerCallback が発火して単押し確定
        CapsLockMocks.MockTick := 1200
        TapTimerCallback()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)

        ; 停止前に積まれていた遅延フック通知が後から届いても二重送信しないこと
        CapsLockMocks.MockTick := 1205
        hook.OnKeyDown.Call(hook, 0x41, 0x1E)
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.True(CapsLockMocks.HasLogContaining("Ignored:TapTimerInactive"))
    }

    IT_SC19_03_StaleHookInstanceNotification_Ignored() {
        ; 1回目単押しで oldHook 生成 -> タイムアウトで終了
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        oldHook := CapsLockMocks.CreatedHooks[1]

        CapsLockMocks.MockTick := 1200
        TapTimerCallback()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)

        ; 2回目単押しで newHook が稼働中
        CapsLockMocks.MockTick := 2000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 2050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        Assert.Equal(2, CapsLockMocks.CreatedHooks.Length)
        newHook := CapsLockMocks.CreatedHooks[2]
        Assert.Equal(newHook, CapsLockIMEState.TapFlushHook)

        ; 2回目待機中に旧フック oldHook からの遅延通知が来ても無視すること
        CapsLockMocks.MockTick := 2080
        oldHook.OnKeyDown.Call(oldHook, 0x41, 0x1E)

        Assert.Equal(1, CapsLockMocks.SentKeys.Length, "Stale hook notification must not trigger flush")
        Assert.Equal(newHook, CapsLockIMEState.TapFlushHook)
        Assert.True(newHook.InProgress)
        Assert.True(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.True(CapsLockMocks.HasLogContaining("Ignored:HookMismatch"))
    }

    IT_SC19_04_NullHookZeroArg_MustNotFlush() {
        ; ATK_G2_01: TapFlushHook == 0 (例: フック未起動で TapTimer のみ稼働) のとき OnOtherKeyDown(0, 0x41, 0) でフラッシュしない
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        ; TapFlushHook のみ 0 の状態を作る
        CapsLockIMEState.StopTapFlushHook()
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.NotEqual(0, CapsLockIMEState.TapTimer)

        CapsLockMocks.MockTick := 1080
        Assert.NotThrows(() => OnOtherKeyDown(0, 0x41, 0))

        Assert.Equal(0, CapsLockMocks.SentKeys.Length, "Null/zero ih must not flush when TapFlushHook is 0")
        Assert.NotEqual(0, CapsLockIMEState.TapTimer)
        Assert.Equal(1, CapsLockIMEState.PressCount)
    }

    IT_SC19_05_DisabledHeldOrInvalidVk_MustNotFlushOrThrow() {
        ; ATK_G2_02: IsEnabled == false のときフラッシュしない
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        hook := CapsLockMocks.CreatedHooks[1]

        CapsLockIMEState.IsEnabled := false
        CapsLockMocks.MockTick := 1080
        Assert.NotThrows(() => OnOtherKeyDown(hook, 0x41, 0x1E))
        Assert.Equal(0, CapsLockMocks.SentKeys.Length, "Disabled state must not flush")
        Assert.True(hook.InProgress)

        ; ATK_G2_03: IsHeld == true のときフラッシュしない
        CapsLockIMEState.Reset()
        CapsLockMocks.Reset()
        CapsLockIMEState.IsEnabled := true
        CapsLockMocks.MockTick := 2000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 2050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        hook2 := CapsLockMocks.CreatedHooks[1]

        CapsLockIMEState.IsHeld := true
        CapsLockMocks.MockTick := 2080
        Assert.NotThrows(() => OnOtherKeyDown(hook2, 0x41, 0x1E))
        Assert.Equal(0, CapsLockMocks.SentKeys.Length, "Held state must not flush")

        ; ATK_G2_09: 非数値 vk/sc ("", "") および vk=0 で例外送出せずフラッシュもしない
        CapsLockIMEState.Reset()
        CapsLockMocks.Reset()
        CapsLockIMEState.IsEnabled := true
        CapsLockMocks.MockTick := 3000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 3050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")
        hook3 := CapsLockMocks.CreatedHooks[1]

        CapsLockMocks.MockTick := 3080
        Assert.NotThrows(() => OnOtherKeyDown(hook3, "", ""))
        Assert.Equal(0, CapsLockMocks.SentKeys.Length, "Non-integer vk/sc must not flush")
        Assert.NotThrows(() => OnOtherKeyDown(hook3, 0, 0))
        Assert.Equal(0, CapsLockMocks.SentKeys.Length, "Zero vk must not flush")
    }

    IT_SC20_01_HookStartException_LogsWarnAndFallsBackToTapTimer() {
        CapsLockMocks.ThrowOnCreateHook := true

        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        Assert.NotThrows(() => CapsLockUpHandler("$CapsLock Up"))

        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.True(CapsLockMocks.HasLogContaining("[WARN]"))
        Assert.True(CapsLockMocks.HasLogContaining("A_LastError"))
        Assert.True(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(-150, CapsLockMocks.Timers[TapTimerCallback])

        ; TapTimer のみで正常に IME トグルへフォールバック継続できること
        CapsLockMocks.MockTick := 1200
        TapTimerCallback()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(0, CapsLockIMEState.PressCount)
    }

    IT_SC20_02_HookStopException_LogsWarnAndClearsReference() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        CapsLockMocks.ThrowOnStopHook := true

        CapsLockMocks.MockTick := 1200
        Assert.NotThrows(() => TapTimerCallback())

        Assert.Equal(0, CapsLockIMEState.TapFlushHook, "TapFlushHook reference must be cleared even when Stop throws")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.True(CapsLockMocks.HasLogContaining("[WARN]"))
        Assert.True(CapsLockMocks.HasLogContaining("A_LastError"))
        Assert.True(CapsLockMocks.HasLogContaining("InProgress=true"))
        Assert.True(CapsLockMocks.HasLogContaining("EndReason="))

        ; プロパティを持たない空オブジェクト {} 停止例外時のフォールバックログ分岐
        CapsLockMocks.Logs := []
        CapsLockIMEState.TapFlushHook := {}
        Assert.NotThrows(() => CapsLockIMEState.StopTapFlushHook())
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.True(CapsLockMocks.HasLogContaining("[WARN]"))
        Assert.True(CapsLockMocks.HasLogContaining("InProgress=unavailable"))
        Assert.True(CapsLockMocks.HasLogContaining("EndReason=unavailable"))
    }

    IT_SC20_03_DuplicateStartTapFlushHook_StopsPreviousHookFirst() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook1 := CapsLockMocks.CreatedHooks[1]
        Assert.True(hook1.InProgress)

        ; 停止せず重複して StartTapFlushHook() を呼び出した場合、旧フック hook1 を先に停止すること
        CapsLockIMEState.StartTapFlushHook()

        Assert.Equal(2, CapsLockMocks.CreatedHooks.Length)
        hook2 := CapsLockMocks.CreatedHooks[2]
        Assert.False(hook1.InProgress)
        Assert.Equal("Stopped", hook1.EndReason)
        Assert.Equal(1, CapsLockMocks.StoppedHooks.Length)
        Assert.Equal(hook1, CapsLockMocks.StoppedHooks[1])
        Assert.Equal(hook2, CapsLockIMEState.TapFlushHook)
        Assert.True(hook2.InProgress)
    }

    IT_SC20_04_HookCreationInterruptedByCleanup_NoZombieHook() {
        ; ATK_G2_11: フック生成中に Cleanup() が割り込んでもゾンビフックを残さない
        Init()
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        CapsLockMocks.OnCreateHook := (hookObj) => Cleanup("Exit", 0)
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.False(CapsLockIMEState.IsEnabled)
        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]
        Assert.True(CapsLockIMEState.TapFlushHook == 0, "TapFlushHook must be 0 when Cleanup interrupted hook creation")
        Assert.False(hook.InProgress, "Interrupted hook must be stopped immediately")
        Assert.Equal("Stopped", hook.EndReason)
        Assert.Equal(1, CapsLockMocks.StoppedHooks.Length)
    }

    IT_SC20_05_HookCreationInterruptedByNewTap_DoesNotClobberNewHook() {
        ; ATK_G2_14: 1回目のフック生成中に新規単押し＋離上が割り込んでも新世代フックを破壊・上書きしない
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        CapsLockMocks.OnCreateHook := (hookObj) => (
            CapsLockMocks.MockTick := 1250,
            CapsLockMocks.MockPhysicalCapsLockDown := true,
            CapsLockDownHandler("$CapsLock"),
            CapsLockMocks.MockTick := 1300,
            CapsLockMocks.MockPhysicalCapsLockDown := false,
            CapsLockUpHandler("$CapsLock Up")
        )
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(2, CapsLockMocks.CreatedHooks.Length)
        hook1 := CapsLockMocks.CreatedHooks[1]
        hook2 := CapsLockMocks.CreatedHooks[2]

        ; 1. 1回目が生成した旧フック hook1 は即座に停止されていること
        Assert.False(hook1.InProgress, "Interrupted old hook1 must be stopped immediately")
        Assert.Equal("Stopped", hook1.EndReason)

        ; 2. 新世代 hook2 が破壊・上書きされず維持されていること
        Assert.True(CapsLockIMEState.TapFlushHook == hook2, "New generation TapFlushHook must not be clobbered by aborted old start")
        Assert.True(hook2.InProgress, "New generation hook2 must remain active")
        Assert.NotEqual(0, CapsLockIMEState.TapTimer)
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)

        ; 3. その後 hook2 に対して他キー押下を行うと正常に IME トグルがフラッシュされ hook2 も停止されること
        CapsLockMocks.MockTick := 1330
        OnOtherKeyDown(hook2, 0x41, 0)
        Assert.Equal(2, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[2].Keys)
        Assert.False(hook2.InProgress)
        Assert.Equal("Stopped", hook2.EndReason)
        Assert.True(CapsLockIMEState.TapFlushHook == 0)
        Assert.Equal(0, CapsLockIMEState.TapTimer)
    }

    IT_SC23_NormalTapTimeout_StopsHookAndResetsState() {
        Assert.Equal(200, CapsLockIMEConfig.DoubleTapTimeout)

        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(-150, CapsLockMocks.Timers[TapTimerCallback])
        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]
        Assert.True(hook.InProgress)
        Assert.Equal(hook, CapsLockIMEState.TapFlushHook)

        ; 他キーも 2回目も押さずにタイムアウト発火
        CapsLockMocks.MockTick := 1200
        TapTimerCallback()

        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(hook.InProgress)
        Assert.Equal("Stopped", hook.EndReason)
        Assert.Equal(1, CapsLockMocks.StoppedHooks.Length)
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.Equal(0, CapsLockIMEState.TapTimer)
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.False(CapsLockIMEState.IsPressed)
        Assert.False(CapsLockIMEState.IsHeld)
    }

    IT_SC24_WindowOverPressWhileHookActive_StopsHookFlushesAndStartsNewPress() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook1 := CapsLockMocks.CreatedHooks[1]
        Assert.True(hook1.InProgress)

        ; 201ms 以上経過しても TapTimer と TapFlushHook が残存している状態で 2回目押下
        CapsLockMocks.MockTick := 1201
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")

        Assert.False(hook1.InProgress)
        Assert.Equal("Stopped", hook1.EndReason)
        Assert.Equal(1, CapsLockMocks.StoppedHooks.Length)
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.Equal(0, CapsLockIMEState.TapTimer)
        Assert.False(CapsLockMocks.Timers.Has(TapTimerCallback))
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.Equal(1, CapsLockIMEState.PressCount)
        Assert.Equal(1201, CapsLockIMEState.LastPressTime)
        Assert.True(CapsLockIMEState.IsPressed)
        Assert.False(CapsLockIMEState.IsHeld)
        Assert.True(CapsLockMocks.Timers.Has(HoldTimerCallback))
    }

    DT_F01_OnOtherKeyDown_AllGuardsPass_Flushes() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]

        resetBeforeSend := false
        CapsLockMocks.OnSendEvent := (keys) => (
            resetBeforeSend := (
                CapsLockIMEState.TapTimer == 0
                && CapsLockIMEState.TapFlushHook == 0
                && CapsLockIMEState.PressCount == 0
                && CapsLockIMEState.LastPressTime == 0
                && !hook.InProgress
            )
        )

        CapsLockMocks.MockTick := 1080
        OnOtherKeyDown(hook, 0x41, 0x1E)

        Assert.True(resetBeforeSend, "DT-F01: Reset() must complete before SendIMEToggle()")
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.False(hook.InProgress)
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.Equal(0, CapsLockIMEState.TapTimer)
        Assert.True(CapsLockMocks.HasLogContaining("result=Flushed"))
    }

    DT_F02_OnOtherKeyDown_TapTimerInactive_Ignored() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]

        ; 条件 TapTimer != 0 のみ False に設定 (他3条件は True)
        CapsLockIMEState.TapTimer := 0
        CapsLockMocks.MockTick := 1080
        OnOtherKeyDown(hook, 0x41, 0x1E)

        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
        Assert.Equal(hook, CapsLockIMEState.TapFlushHook)
        Assert.True(hook.InProgress)
        Assert.Equal(0, CapsLockMocks.StoppedHooks.Length)
        Assert.True(CapsLockMocks.HasLogContaining("Ignored:TapTimerInactive"))
    }

    DT_F03_OnOtherKeyDown_KeyPressed_Ignored() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]

        ; 条件 !IsPressed のみ False に設定 (他3条件は True)
        CapsLockIMEState.IsPressed := true
        CapsLockMocks.MockTick := 1080
        OnOtherKeyDown(hook, 0x41, 0x1E)

        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
        Assert.NotEqual(0, CapsLockIMEState.TapTimer)
        Assert.Equal(hook, CapsLockIMEState.TapFlushHook)
        Assert.True(hook.InProgress)
        Assert.True(CapsLockMocks.HasLogContaining("Ignored:KeyPressed"))
    }

    DT_F04_OnOtherKeyDown_HookMismatch_Ignored() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]
        staleHook := {Id: 999, OnKeyDown: OnOtherKeyDown, InProgress: true, EndReason: ""}

        ; 条件 ih == TapFlushHook のみ False に設定 (他3条件は True)
        CapsLockMocks.MockTick := 1080
        OnOtherKeyDown(staleHook, 0x41, 0x1E)

        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
        Assert.NotEqual(0, CapsLockIMEState.TapTimer)
        Assert.Equal(hook, CapsLockIMEState.TapFlushHook)
        Assert.True(hook.InProgress)
        Assert.True(CapsLockMocks.HasLogContaining("Ignored:HookMismatch"))
    }

    DT_F05_OnOtherKeyDown_IgnoredVk_Ignored() {
        CapsLockMocks.MockTick := 1000
        CapsLockMocks.MockPhysicalCapsLockDown := true
        CapsLockDownHandler("$CapsLock")
        CapsLockMocks.MockTick := 1050
        CapsLockMocks.MockPhysicalCapsLockDown := false
        CapsLockUpHandler("$CapsLock Up")

        Assert.Equal(1, CapsLockMocks.CreatedHooks.Length)
        hook := CapsLockMocks.CreatedHooks[1]

        ; 条件 !IsIgnoredFlushVk(vk) のみ False に設定 (他3条件は True)
        CapsLockMocks.MockTick := 1080
        OnOtherKeyDown(hook, 0x10, 0x2A)

        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
        Assert.NotEqual(0, CapsLockIMEState.TapTimer)
        Assert.Equal(hook, CapsLockIMEState.TapFlushHook)
        Assert.True(hook.InProgress)
        Assert.True(CapsLockMocks.HasLogContaining("Ignored:IgnoredVk"))
    }
}
