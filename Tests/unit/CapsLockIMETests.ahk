#Requires AutoHotKey v2.0

; =============================================================================
; CapsLockIMETests.ahk - 単体テスト (Config / State / DetectIME / Send / C2 / 境界値)
; =============================================================================

class CapsLockIMEUnitTests {
    static Tests := [
        "UT_CONFIG_01_IME_KeyCodes_AllEntriesExist",
        "UT_CONFIG_02_IME_KeyCodes_DefaultValues",
        "UT_STATE_01_Reset_ClearsAllFields",
        "UT_STATE_02_UpdateCapsLockState_SyncsFromAdapter",
        "UT_DETECT_01_GoogleIME_ProcessDetected",
        "UT_DETECT_02_MicrosoftIME_ProcessDetected",
        "UT_DETECT_03_ATOK_ProcessDetected",
        "UT_DETECT_04_RegistryFallback_Microsoft",
        "UT_DETECT_05_UnknownIME_FallbackDefault",
        "UT_IME_01_Microsoft_SendEvent_vkF3sc029",
        "UT_IME_02_Google_SendEvent_vkF3sc070",
        "UT_IME_03_UnknownIME_UsesDefaultKeyCode",
        "UT_IME_04_SendEventFail_FallbackToSendInput",
        "UT_IME_05_BothSendFail_LogsError",
        "UT_CAPS_01_OffToOn_SetCapsLockStateOn",
        "UT_CAPS_02_OnToOff_SetCapsLockStateOff",
        "UT_CAPS_03_SetCapsLockStateFail_FallbackToSend",
        "UT_CAPS_04_BothCapsFail_LogsError",
        "UT_ESC_01_SendEvent_Escape",
        "UT_ESC_02_SendEventFail_FallbackToSendInput",
        "UT_ESC_03_BothEscapeFail_LogsError",
        "UT_DT_01_IsHeldTrue_ReturnsCtrl",
        "UT_DT_02_DoubleTapWithinTimeout_ReturnsEscape",
        "UT_DT_03_DoubleTapOverTimeout_ReturnsToggle",
        "UT_DT_04_SingleTap_ReturnsToggle",
        "UT_DT_05_ZeroPress_ReturnsNone",
        "UT_BOUND_01_HoldDuration_499ms_False",
        "UT_BOUND_02_HoldDuration_500ms_True",
        "UT_BOUND_03_HoldDuration_501ms_True",
        "UT_BOUND_04_DoubleTap_299ms_Escape",
        "UT_BOUND_05_DoubleTap_300ms_Escape",
        "UT_BOUND_06_DoubleTap_301ms_Toggle",
        "UT_BOUND_07_DefaultDoubleTap_199ms_Escape",
        "UT_BOUND_08_DefaultDoubleTap_200ms_Escape",
        "UT_BOUND_09_DefaultDoubleTap_201ms_Toggle",
        "UT_WAIT_01_CalcTapWaitMs_NegativeClampedTo200",
        "UT_WAIT_02_CalcTapWaitMs_ZeroElapsedReturns200",
        "UT_WAIT_03_CalcTapWaitMs_199msReturns1",
        "UT_WAIT_04_CalcTapWaitMs_200msReturns0",
        "UT_WAIT_05_CalcTapWaitMs_201msReturns0",
        "UT_WAIT_06_CalcTapWaitMs_FloatRoundedUpToInteger",
        "UT_VK_01_IsIgnoredFlushVk_CapsLockReturnsTrue",
        "UT_VK_02_IsIgnoredFlushVk_AllModifierKeysReturnTrue",
        "UT_VK_03_IsIgnoredFlushVk_NormalKeysReturnFalse",
        "UT_VK_04_IsIgnoredFlushVk_InvalidAndBoundaryValuesReturnFalse"
    ]

    SetUp() {
        CapsLockMocks.Install()
        CapsLockIMEConfig.CurrentIME := "Default"
        CapsLockIMEState.Reset()
        CapsLockIMEState.IsEnabled := true
    }

    TearDown() {
        CapsLockIMEState.Reset()
        CapsLockMocks.Uninstall()
    }

    UT_CONFIG_01_IME_KeyCodes_AllEntriesExist() {
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "Microsoft")
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "Google")
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "GoogleAlt")
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "ATOK")
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "Default")
    }

    UT_CONFIG_02_IME_KeyCodes_DefaultValues() {
        Assert.Equal("{vkF3sc029}", CapsLockIMEConfig.IME_KeyCodes["Microsoft"])
        Assert.Equal("{vkF3sc070}", CapsLockIMEConfig.IME_KeyCodes["Google"])
        Assert.Equal("{vk1Dsc07B}", CapsLockIMEConfig.IME_KeyCodes["GoogleAlt"])
        Assert.Equal("{vkF3sc029}", CapsLockIMEConfig.IME_KeyCodes["ATOK"])
        Assert.Equal("{vkF3sc029}", CapsLockIMEConfig.IME_KeyCodes["Default"])
    }

    UT_STATE_01_Reset_ClearsAllFields() {
        CapsLockIMEState.LastPressTime := 12345
        CapsLockIMEState.PressCount := 2
        CapsLockIMEState.HoldTimer := HoldTimerCallback
        CapsLockIMEState.TapTimer := TapTimerCallback
        CapsLockIMEState.TapFlushHook := {Id: 1, InProgress: true, EndReason: ""}
        CapsLockIMEState.HoldTimerFired := true
        CapsLockIMEState.IsPressed := true
        CapsLockIMEState.IsHeld := true

        CapsLockIMEState.Reset()

        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.HoldTimer)
        Assert.Equal(0, CapsLockIMEState.TapTimer)
        Assert.Equal(0, CapsLockIMEState.TapFlushHook)
        Assert.False(CapsLockIMEState.HoldTimerFired)
        Assert.False(CapsLockIMEState.IsPressed)
        Assert.False(CapsLockIMEState.IsHeld)
    }

    UT_STATE_02_UpdateCapsLockState_SyncsFromAdapter() {
        CapsLockMocks.MockCapsLockToggleState := true
        CapsLockIMEState.UpdateCapsLockState()
        Assert.True(CapsLockIMEState.CapsLockState)

        CapsLockMocks.MockCapsLockToggleState := false
        CapsLockIMEState.UpdateCapsLockState()
        Assert.False(CapsLockIMEState.CapsLockState)
    }

    UT_DETECT_01_GoogleIME_ProcessDetected() {
        CapsLockMocks.MockProcesses["GoogleIMEJaRenderer.exe"] := 4321
        DetectIME()
        Assert.Equal("Google", CapsLockIMEConfig.CurrentIME)
    }

    UT_DETECT_02_MicrosoftIME_ProcessDetected() {
        CapsLockMocks.MockProcesses["msime.exe"] := 2222
        DetectIME()
        Assert.Equal("Microsoft", CapsLockIMEConfig.CurrentIME)
    }

    UT_DETECT_03_ATOK_ProcessDetected() {
        CapsLockMocks.MockProcesses["ATOK32.exe"] := 3333
        DetectIME()
        Assert.Equal("ATOK", CapsLockIMEConfig.CurrentIME)
    }

    UT_DETECT_04_RegistryFallback_Microsoft() {
        CapsLockMocks.MockRegistry["HKCU\Keyboard Layout\Preload\1"] := "00000411"
        DetectIME()
        Assert.Equal("Microsoft", CapsLockIMEConfig.CurrentIME)
    }

    UT_DETECT_05_UnknownIME_FallbackDefault() {
        CapsLockMocks.FailRegRead := true
        Assert.NotThrows(() => DetectIME())
        Assert.Equal("Default", CapsLockIMEConfig.CurrentIME)
    }

    UT_IME_01_Microsoft_SendEvent_vkF3sc029() {
        CapsLockIMEConfig.CurrentIME := "Microsoft"
        SendIMEToggle()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("SendEvent", CapsLockMocks.SentKeys[1].Func)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
    }

    UT_IME_02_Google_SendEvent_vkF3sc070() {
        CapsLockIMEConfig.CurrentIME := "Google"
        SendIMEToggle()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("SendEvent", CapsLockMocks.SentKeys[1].Func)
        Assert.Equal("{vkF3sc070}", CapsLockMocks.SentKeys[1].Keys)
    }

    UT_IME_03_UnknownIME_UsesDefaultKeyCode() {
        CapsLockIMEConfig.CurrentIME := "NonExistentIME"
        SendIMEToggle()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
    }

    UT_IME_04_SendEventFail_FallbackToSendInput() {
        CapsLockIMEConfig.CurrentIME := "Microsoft"
        CapsLockMocks.FailSendEvent := true
        SendIMEToggle()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("SendInput", CapsLockMocks.SentKeys[1].Func)
        Assert.Equal("{vkF3sc029}", CapsLockMocks.SentKeys[1].Keys)
        Assert.True(CapsLockMocks.HasLogContaining("[WARN]"))
        Assert.True(CapsLockMocks.HasLogContaining("A_LastError"))
    }

    UT_IME_05_BothSendFail_LogsError() {
        CapsLockIMEConfig.CurrentIME := "Microsoft"
        CapsLockMocks.FailSendEvent := true
        CapsLockMocks.FailSendInput := true
        SendIMEToggle()
        Assert.Equal(0, CapsLockMocks.SentKeys.Length)
        Assert.True(CapsLockMocks.HasLogContaining("[ERROR]"))
        Assert.True(CapsLockMocks.HasLogContaining("SendIMEToggle"))
    }

    UT_CAPS_01_OffToOn_SetCapsLockStateOn() {
        CapsLockMocks.MockCapsLockToggleState := false
        ToggleNativeCapsLock()
        Assert.Equal(1, CapsLockMocks.CapsLockSetCalls.Length)
        Assert.Equal("On", CapsLockMocks.CapsLockSetCalls[1])
        Assert.True(CapsLockIMEState.CapsLockState)
    }

    UT_CAPS_02_OnToOff_SetCapsLockStateOff() {
        CapsLockMocks.MockCapsLockToggleState := true
        ToggleNativeCapsLock()
        Assert.Equal(1, CapsLockMocks.CapsLockSetCalls.Length)
        Assert.Equal("Off", CapsLockMocks.CapsLockSetCalls[1])
        Assert.False(CapsLockIMEState.CapsLockState)
    }

    UT_CAPS_03_SetCapsLockStateFail_FallbackToSend() {
        CapsLockMocks.MockCapsLockToggleState := false
        CapsLockMocks.FailSetCapsLockState := true
        ToggleNativeCapsLock()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("Send", CapsLockMocks.SentKeys[1].Func)
        Assert.Equal("{CapsLock}", CapsLockMocks.SentKeys[1].Keys)
        Assert.True(CapsLockMocks.HasLogContaining("[WARN]"))
    }

    UT_CAPS_04_BothCapsFail_LogsError() {
        CapsLockMocks.FailSetCapsLockState := true
        CapsLockMocks.FailSend := true
        ToggleNativeCapsLock()
        Assert.True(CapsLockMocks.HasLogContaining("[ERROR]"))
        Assert.True(CapsLockMocks.HasLogContaining("ToggleNativeCapsLock"))
    }

    UT_ESC_01_SendEvent_Escape() {
        SendEscape()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("SendEvent", CapsLockMocks.SentKeys[1].Func)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[1].Keys)
    }

    UT_ESC_02_SendEventFail_FallbackToSendInput() {
        CapsLockMocks.FailSendEvent := true
        SendEscape()
        Assert.Equal(1, CapsLockMocks.SentKeys.Length)
        Assert.Equal("SendInput", CapsLockMocks.SentKeys[1].Func)
        Assert.Equal("{Escape}", CapsLockMocks.SentKeys[1].Keys)
        Assert.True(CapsLockMocks.HasLogContaining("[WARN]"))
    }

    UT_ESC_03_BothEscapeFail_LogsError() {
        CapsLockMocks.FailSendEvent := true
        CapsLockMocks.FailSendInput := true
        SendEscape()
        Assert.True(CapsLockMocks.HasLogContaining("[ERROR]"))
        Assert.True(CapsLockMocks.HasLogContaining("SendEscape"))
    }

    UT_DT_01_IsHeldTrue_ReturnsCtrl() {
        Assert.Equal("Ctrl", DetermineAction(1, 100, true, CapsLockIMEConfig))
        Assert.Equal("Ctrl", DetermineAction(2, 100, true, CapsLockIMEConfig))
        Assert.Equal("Ctrl", DetermineAction(0, 0, true, CapsLockIMEConfig))
    }

    UT_DT_02_DoubleTapWithinTimeout_ReturnsEscape() {
        Assert.Equal("Escape", DetermineAction(2, 100, false, CapsLockIMEConfig))
        Assert.Equal("Escape", DetermineAction(2, 0, false, CapsLockIMEConfig))
    }

    UT_DT_03_DoubleTapOverTimeout_ReturnsToggle() {
        Assert.Equal("Toggle", DetermineAction(2, 301, false, CapsLockIMEConfig))
        Assert.Equal("Toggle", DetermineAction(2, 500, false, CapsLockIMEConfig))
    }

    UT_DT_04_SingleTap_ReturnsToggle() {
        Assert.Equal("Toggle", DetermineAction(1, 100, false, CapsLockIMEConfig))
        Assert.Equal("Toggle", DetermineAction(1, 500, false, CapsLockIMEConfig))
    }

    UT_DT_05_ZeroPress_ReturnsNone() {
        Assert.Equal("None", DetermineAction(0, 100, false, CapsLockIMEConfig))
    }

    UT_BOUND_01_HoldDuration_499ms_False() {
        Assert.False(IsHoldDuration(499, CapsLockIMEConfig))
    }

    UT_BOUND_02_HoldDuration_500ms_True() {
        Assert.True(IsHoldDuration(500, CapsLockIMEConfig))
    }

    UT_BOUND_03_HoldDuration_501ms_True() {
        Assert.True(IsHoldDuration(501, CapsLockIMEConfig))
    }

    UT_BOUND_04_DoubleTap_299ms_Escape() {
        customCfg := {DoubleTapTimeout: 300}
        Assert.Equal("Escape", DetermineAction(2, 299, false, customCfg))
    }

    UT_BOUND_05_DoubleTap_300ms_Escape() {
        customCfg := {DoubleTapTimeout: 300}
        Assert.Equal("Escape", DetermineAction(2, 300, false, customCfg))
    }

    UT_BOUND_06_DoubleTap_301ms_Toggle() {
        customCfg := {DoubleTapTimeout: 300}
        Assert.Equal("Toggle", DetermineAction(2, 301, false, customCfg))
    }

    UT_BOUND_07_DefaultDoubleTap_199ms_Escape() {
        Assert.Equal(200, CapsLockIMEConfig.DoubleTapTimeout)
        Assert.Equal("Escape", DetermineAction(2, 199, false))
    }

    UT_BOUND_08_DefaultDoubleTap_200ms_Escape() {
        Assert.Equal(200, CapsLockIMEConfig.DoubleTapTimeout)
        Assert.Equal("Escape", DetermineAction(2, 200, false))
    }

    UT_BOUND_09_DefaultDoubleTap_201ms_Toggle() {
        Assert.Equal(200, CapsLockIMEConfig.DoubleTapTimeout)
        Assert.Equal("Toggle", DetermineAction(2, 201, false))
    }

    UT_WAIT_01_CalcTapWaitMs_NegativeClampedTo200() {
        Assert.Equal(200, CalcTapWaitMs(-1))
    }

    UT_WAIT_02_CalcTapWaitMs_ZeroElapsedReturns200() {
        Assert.Equal(200, CalcTapWaitMs(0))
        Assert.Equal(250, CalcTapWaitMs(50, {DoubleTapTimeout: 300}))
    }

    UT_WAIT_03_CalcTapWaitMs_199msReturns1() {
        Assert.Equal(1, CalcTapWaitMs(199))
    }

    UT_WAIT_04_CalcTapWaitMs_200msReturns0() {
        Assert.Equal(0, CalcTapWaitMs(200))
    }

    UT_WAIT_05_CalcTapWaitMs_201msReturns0() {
        Assert.Equal(0, CalcTapWaitMs(201))
    }

    UT_WAIT_06_CalcTapWaitMs_FloatRoundedUpToInteger() {
        waitMs := CalcTapWaitMs(199.6)
        Assert.True(IsInteger(waitMs), "CalcTapWaitMs must return an Integer")
        Assert.Equal(1, waitMs)
    }

    UT_VK_01_IsIgnoredFlushVk_CapsLockReturnsTrue() {
        Assert.Equal(true, IsIgnoredFlushVk(0x14), "CapsLock (0x14) must be ignored")
    }

    UT_VK_02_IsIgnoredFlushVk_AllModifierKeysReturnTrue() {
        modifierVks := [0x10, 0x11, 0x12, 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0x5B, 0x5C]
        for vk in modifierVks {
            Assert.Equal(true, IsIgnoredFlushVk(vk), Format("Modifier VK 0x{:02X} must be ignored", vk))
        }
    }

    UT_VK_03_IsIgnoredFlushVk_NormalKeysReturnFalse() {
        normalVks := [0x41, 0x20, 0x0D, 0x08, 0x1B]
        for vk in normalVks {
            Assert.Equal(false, IsIgnoredFlushVk(vk), Format("Normal VK 0x{:02X} must not be ignored", vk))
        }
    }

    UT_VK_04_IsIgnoredFlushVk_InvalidAndBoundaryValuesReturnFalse() {
        boundaryVks := [0, 0x0F, 0x13, 0x15, 0x5A, 0x5D, 0x9F, 0xA6]
        for vk in boundaryVks {
            Assert.Equal(false, IsIgnoredFlushVk(vk), Format("Boundary VK 0x{:02X} must return false", vk))
        }
        invalidVks := ["", "0x14", "A", 1.5, {}]
        for val in invalidVks {
            Assert.Equal(false, IsIgnoredFlushVk(val), "Non-integer VK must safely return false")
        }
    }
}
