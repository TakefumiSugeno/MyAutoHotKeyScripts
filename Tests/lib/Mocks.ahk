#Requires AutoHotKey v2.0

; =============================================================================
; Mocks.ahk - CapsLockIMEAdapter 向け AHK v2 モックヘルパー
; =============================================================================

class CapsLockMocks {
    static SentKeys := []
    static CapsLockSetCalls := []
    static KeyDelayCalls := []
    static CreatedHooks := []
    static StoppedHooks := []
    static CallOrder := []
    static RegisteredHotkeys := Map()
    static Timers := Map()
    static OnExitCallbacks := []
    static Logs := []
    static MockProcesses := Map()
    static MockWindows := Map()
    static MockRegistry := Map()
    static MockCapsLockToggleState := false
    static MockPhysicalCapsLockDown := false
    static MockTick := 1000
    static NextHookId := 1
    static FailSendEvent := false
    static FailSendInput := false
    static FailSetCapsLockState := false
    static FailSend := false
    static FailRegRead := false
    static FailHotkeyName := ""
    static ThrowOnSetKeyDelay := false
    static ThrowOnCreateHook := false
    static ThrowOnStopHook := false
    static ThrowOnCancelTimer := false
    static OnSendEvent := ""
    static OnCreateHook := ""

    static Install() {
        this.Reset()
        CapsLockIMEAdapter.SendEventFn := ObjBindMethod(this, "_SendEvent")
        CapsLockIMEAdapter.SendInputFn := ObjBindMethod(this, "_SendInput")
        CapsLockIMEAdapter.SendFn := ObjBindMethod(this, "_Send")
        CapsLockIMEAdapter.SetCapsLockStateFn := ObjBindMethod(this, "_SetCapsLockState")
        CapsLockIMEAdapter.GetKeyStateFn := ObjBindMethod(this, "_GetKeyState")
        CapsLockIMEAdapter.RegReadFn := ObjBindMethod(this, "_RegRead")
        CapsLockIMEAdapter.ProcessExistFn := ObjBindMethod(this, "_ProcessExist")
        CapsLockIMEAdapter.WinExistFn := ObjBindMethod(this, "_WinExist")
        CapsLockIMEAdapter.HotkeyFn := ObjBindMethod(this, "_Hotkey")
        CapsLockIMEAdapter.SetTimerFn := ObjBindMethod(this, "_SetTimer")
        CapsLockIMEAdapter.OnExitFn := ObjBindMethod(this, "_OnExit")
        CapsLockIMEAdapter.OutputDebugFn := ObjBindMethod(this, "_OutputDebug")
        CapsLockIMEAdapter.GetTickCountFn := ObjBindMethod(this, "_GetTickCount")
        if (CapsLockIMEAdapter.HasOwnProp("SetKeyDelayFn"))
            CapsLockIMEAdapter.SetKeyDelayFn := ObjBindMethod(this, "_SetKeyDelay")
        if (CapsLockIMEAdapter.HasOwnProp("CreateTapFlushHookFn"))
            CapsLockIMEAdapter.CreateTapFlushHookFn := ObjBindMethod(this, "_CreateTapFlushHook")
        if (CapsLockIMEAdapter.HasOwnProp("StopTapFlushHookFn"))
            CapsLockIMEAdapter.StopTapFlushHookFn := ObjBindMethod(this, "_StopTapFlushHook")
    }

    static Uninstall() {
        CapsLockIMEAdapter.Reset()
    }

    static Reset() {
        this.SentKeys := []
        this.CapsLockSetCalls := []
        this.KeyDelayCalls := []
        this.CreatedHooks := []
        this.StoppedHooks := []
        this.CallOrder := []
        this.RegisteredHotkeys := Map()
        this.Timers := Map()
        this.OnExitCallbacks := []
        this.Logs := []
        this.MockProcesses := Map()
        this.MockWindows := Map()
        this.MockRegistry := Map()
        this.MockCapsLockToggleState := false
        this.MockPhysicalCapsLockDown := false
        this.MockTick := 1000
        this.NextHookId := 1
        this.FailSendEvent := false
        this.FailSendInput := false
        this.FailSetCapsLockState := false
        this.FailSend := false
        this.FailRegRead := false
        this.FailHotkeyName := ""
        this.ThrowOnSetKeyDelay := false
        this.ThrowOnCreateHook := false
        this.ThrowOnStopHook := false
        this.ThrowOnCancelTimer := false
        this.OnSendEvent := ""
        this.OnCreateHook := ""
    }

    static _SendEvent(keys) {
        if (this.FailSendEvent)
            throw Error("Mock SendEvent failed")
        this.SentKeys.Push({Func: "SendEvent", Keys: keys})
        this.CallOrder.Push("SendEvent:" keys)
        if (this.OnSendEvent != "") {
            cb := this.OnSendEvent
            this.OnSendEvent := ""
            cb.Call(keys)
        }
    }

    static _SendInput(keys) {
        if (this.FailSendInput)
            throw Error("Mock SendInput failed")
        this.SentKeys.Push({Func: "SendInput", Keys: keys})
    }

    static _Send(keys) {
        if (this.FailSend)
            throw Error("Mock Send failed")
        this.SentKeys.Push({Func: "Send", Keys: keys})
    }

    static _SetCapsLockState(state) {
        if (this.FailSetCapsLockState)
            throw Error("Mock SetCapsLockState failed")
        this.CapsLockSetCalls.Push(state)
        this.MockCapsLockToggleState := (state = "On")
    }

    static _GetKeyState(key, mode := "") {
        if (mode = "T")
            return this.MockCapsLockToggleState ? 1 : 0
        if (mode = "P")
            return this.MockPhysicalCapsLockDown ? 1 : 0
        return this.MockPhysicalCapsLockDown ? 1 : 0
    }

    static _RegRead(keyName, valueName := "") {
        if (this.FailRegRead)
            throw Error("Mock RegRead access denied")
        fullKey := keyName "\" valueName
        if (this.MockRegistry.Has(fullKey))
            return this.MockRegistry[fullKey]
        throw Error("Mock RegRead key not found: " fullKey)
    }

    static _ProcessExist(name) {
        return this.MockProcesses.Has(name) ? this.MockProcesses[name] : 0
    }

    static _WinExist(criteria) {
        return this.MockWindows.Has(criteria) ? this.MockWindows[criteria] : 0
    }

    static _Hotkey(keyName, action, options := "") {
        if (this.FailHotkeyName != "" && keyName = this.FailHotkeyName)
            throw Error("Mock Hotkey failed: " keyName)
        this.RegisteredHotkeys[keyName] := {Action: action, Options: options}
    }

    static _SetTimer(funcObj, period) {
        if (period == 0) {
            if (this.ThrowOnCancelTimer)
                throw Error("Mock CancelTimer failed")
            if (this.Timers.Has(funcObj))
                this.Timers.Delete(funcObj)
        } else {
            this.Timers[funcObj] := period
        }
    }

    static _OnExit(funcObj) {
        this.OnExitCallbacks.Push(funcObj)
    }

    static _OutputDebug(text) {
        this.Logs.Push(text)
    }

    static _GetTickCount() {
        return this.MockTick
    }

    static _SetKeyDelay(delay := -1, pressDuration := -1) {
        if (this.ThrowOnSetKeyDelay)
            throw Error("Mock SetKeyDelay failed")
        this.KeyDelayCalls.Push({Delay: delay, PressDuration: pressDuration})
        this.CallOrder.Push("SetKeyDelay:" delay ":" pressDuration)
    }

    static _CreateTapFlushHook(onKeyDown) {
        if (this.ThrowOnCreateHook)
            throw Error("Mock CreateTapFlushHook failed")
        hookObj := {
            Id: this.NextHookId++,
            OnKeyDown: onKeyDown,
            InProgress: true,
            EndReason: ""
        }
        this.CreatedHooks.Push(hookObj)
        if (this.OnCreateHook != "") {
            cb := this.OnCreateHook
            this.OnCreateHook := ""
            cb.Call(hookObj)
        }
        return hookObj
    }

    static _StopTapFlushHook(hookObj) {
        if (this.ThrowOnStopHook)
            throw Error("Mock StopTapFlushHook failed")
        if (IsObject(hookObj)) {
            hookObj.InProgress := false
            hookObj.EndReason := "Stopped"
        }
        this.StoppedHooks.Push(hookObj)
    }

    static HasLogContaining(needle) {
        for logLine in this.Logs {
            if (InStr(logLine, needle))
                return true
        }
        return false
    }
}
