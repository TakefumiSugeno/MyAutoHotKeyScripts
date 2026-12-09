#Requires AutoHotKey v2.0
#SingleInstance Force
#Warn All
Persistent()

; =============================================================================
; CapsLockIME.ahk - CapsLock キーで IME 切替 + 本来機能両立
; =============================================================================
; 概要:
;   - 単押し: IME ON/OFF 切替 (Microsoft IME / Google IME 両対応)
;   - 長押し (500ms以上): CapsLock 本来のトグル (英大文字固定 ON/OFF)
;   - 二度押し (200ms以内): Escape キーとして機能
; 対応 IME: Microsoft IME (vkF3sc029), Google IME (vkF3sc070 / vk1Dsc07B 等)
; 作成日: 2026-12-06
; =============================================================================

/**
 * 設定値一元管理
 */
class CapsLockIMEConfig {
    ; 判定タイムアウト (ms)
    static DoubleTapTimeout := 200     ; 二度押し判定窓 (単押し確定待ち上限)
    static HoldThreshold := 500        ; 長押し判定閾値

    ; SendEvent キー送信遅延設定 (-1: 完全無遅延、環境に応じて 0 や 10 等へ調整可能)
    static SendKeyDelay := -1
    static SendKeyDuration := -1

    ; IME 切替キーコード (環境別)
    static IME_KeyCodes := Map(
        "Microsoft", "{vkF3sc029}",
        "Google",    "{vkF3sc070}",
        "GoogleAlt", "{vk1Dsc07B}",
        "ATOK",      "{vkF3sc029}",
        "Default",   "{vkF3sc029}"
    )

    ; 現在検出された IME タイプ
    static CurrentIME := "Default"
}

/**
 * 外部 OS / AHK ランタイム境界アダプタ (テスト時にモック差し替え可能)
 */
class CapsLockIMEAdapter {
    static __New() => this.Reset()

    /**
     * 既定の非破壊他キー監視フックを作成・起動
     * V(非破壊通過) / L0(バッファ無効) / I1(SendLevel>=1 のみ対象) で自己送信を除外する
     * @param {Func} onKeyDown - キー押下時コールバック (ih, vk, sc) => void
     * @returns {InputHook} 起動済み InputHook インスタンス
     */
    static _CreateDefaultTapFlushHook(onKeyDown) {
        ih := InputHook("V L0 I1")
        ih.KeyOpt("{All}", "N")
        ih.KeyOpt("{CapsLock}{LShift}{RShift}{LCtrl}{RCtrl}{LAlt}{RAlt}{LWin}{RWin}", "-N")
        ih.OnKeyDown := onKeyDown
        ih.Start()
        return ih
    }

    static Reset() {
        this.SendEventFn := (keys) => SendEvent(keys)
        this.SendInputFn := (keys) => SendInput(keys)
        this.SendFn := (keys) => Send(keys)
        this.SetCapsLockStateFn := (state) => SetCapsLockState(state)
        this.GetKeyStateFn := (key, mode := "") => GetKeyState(key, mode)
        this.RegReadFn := (keyName, valueName := "") => RegRead(keyName, valueName)
        this.ProcessExistFn := (name) => ProcessExist(name)
        this.WinExistFn := (criteria) => WinExist(criteria)
        this.HotkeyFn := (keyName, action, options := "") => Hotkey(keyName, action, options)
        this.SetTimerFn := (funcObj, period) => SetTimer(funcObj, period)
        this.OnExitFn := (funcObj) => OnExit(funcObj)
        this.OutputDebugFn := (text) => OutputDebug(text)
        this.GetTickCountFn := () => A_TickCount
        this.SetKeyDelayFn := (delay := -1, pressDuration := -1) => SetKeyDelay(delay, pressDuration)
        this.CreateTapFlushHookFn := (onKeyDown) => CapsLockIMEAdapter._CreateDefaultTapFlushHook(onKeyDown)
        this.StopTapFlushHookFn := (hookObj) => hookObj.Stop()
    }
}

/**
 * 状態管理
 */
class CapsLockIMEState {
    static IsEnabled := false
    static LastPressTime := 0
    static PressCount := 0
    static HoldTimer := 0
    static HoldTimerFired := false    ; レースコンディション対策: 発火済みフラグ
    static TapTimer := 0              ; 単押し確定用タイマー
    static TapFlushHook := 0          ; 単押し待機中の非破壊他キー監視フック
    static IsPressed := false         ; キーリピート抑制フラグ
    static IsHeld := false
    static CapsLockState := false
    static StateEpoch := 0            ; 世代トークン: 外部 I/O 中の再入割り込み (ABA) 検出用

    static CancelHoldTimer() {
        this.HoldTimer := 0
        try {
            CapsLockIMEAdapter.SetTimerFn.Call(HoldTimerCallback, 0)
        } catch as err {
            Log("CancelHoldTimer failed: " err.Message " (A_LastError: " A_LastError ")", "WARN")
        }
    }

    static StartTapFlushHook() {
        ; 重複起動によるゾンビフック防止のため既存フックを先に停止
        this.StopTapFlushHook()
        epochBeforeCreate := this.StateEpoch
        createdHook := 0
        try {
            createdHook := CapsLockIMEAdapter.CreateTapFlushHookFn.Call(OnOtherKeyDown)
        } catch as err {
            if (this.StateEpoch == epochBeforeCreate)
                this.TapFlushHook := 0
            Log("StartTapFlushHook failed: " err.Message " (A_LastError: " A_LastError ")", "WARN")
            return
        }

        if (!IsObject(createdHook)) {
            if (this.StateEpoch == epochBeforeCreate)
                this.TapFlushHook := 0
            Log("StartTapFlushHook failed: CreateTapFlushHookFn returned non-object", "WARN")
            return
        }

        ; フック生成中に Cleanup / Reset / 状態遷移が割り込んだ場合はゾンビ化を防ぐため即座に停止破棄
        if (!this.IsEnabled || !this.TapTimer || this.StateEpoch != epochBeforeCreate) {
            if (this.StateEpoch == epochBeforeCreate)
                this.TapFlushHook := 0
            Log("StartTapFlushHook aborted: state changed during hook creation (IsEnabled=" (this.IsEnabled ? "true" : "false") ", TapTimer=" (this.TapTimer ? "active" : "inactive") ")", "DEBUG")
            try {
                CapsLockIMEAdapter.StopTapFlushHookFn.Call(createdHook)
            } catch as stopErr {
                Log("StopTapFlushHook failed during aborted start: " stopErr.Message " (A_LastError: " A_LastError ")", "WARN")
            }
            return
        }

        this.TapFlushHook := createdHook
    }

    static StopTapFlushHook() {
        if (!this.TapFlushHook)
            return
        hookObj := this.TapFlushHook
        ; 再入・例外時でも参照リークしないよう先にクリア
        this.TapFlushHook := 0
        try {
            CapsLockIMEAdapter.StopTapFlushHookFn.Call(hookObj)
        } catch as err {
            inProgress := "unavailable"
            endReason := "unavailable"
            if (IsObject(hookObj)) {
                try inProgress := hookObj.InProgress ? "true" : "false"
                try endReason := hookObj.EndReason
            }
            Log("StopTapFlushHook failed: " err.Message " (A_LastError: " A_LastError ", InProgress=" inProgress ", EndReason=" endReason ")", "WARN")
        }
    }

    static CancelTapTimer() {
        this.TapTimer := 0
        try {
            CapsLockIMEAdapter.SetTimerFn.Call(TapTimerCallback, 0)
        } catch as err {
            Log("CancelTapTimer failed: " err.Message " (A_LastError: " A_LastError ")", "WARN")
        }
        this.StopTapFlushHook()
    }

    static _StartOneShotTimer(propName, callback, delayMs, label) {
        this.%propName% := callback
        try {
            CapsLockIMEAdapter.SetTimerFn.Call(callback, -delayMs)
        } catch as err {
            this.%propName% := 0
            Log("Failed to start " label ": " err.Message " (A_LastError: " A_LastError ")", "WARN")
        }
    }

    static Reset() {
        this.LastPressTime := 0
        this.PressCount := 0
        this.CancelHoldTimer()
        this.CancelTapTimer()
        this.HoldTimerFired := false
        this.IsPressed := false
        this.IsHeld := false
        this.StateEpoch++
    }

    static UpdateCapsLockState() {
        this.CapsLockState := !!CapsLockIMEAdapter.GetKeyStateFn.Call("CapsLock", "T")
    }
}

/**
 * 純粋関数: アクション判定 (C2 デシジョンテーブル対象)
 * @param {Integer} pressCount
 * @param {Integer} timeSinceLastPress
 * @param {Boolean} isHeld
 * @param {Object} config
 * @returns {String} "Ctrl" | "Escape" | "Toggle" | "None"
 */
DetermineAction(pressCount, timeSinceLastPress, isHeld, config := "") {
    cfg := (config != "") ? config : CapsLockIMEConfig
    if (isHeld)
        return "Ctrl"
    if (pressCount >= 2 && timeSinceLastPress <= cfg.DoubleTapTimeout)
        return "Escape"
    if (pressCount >= 1)
        return "Toggle"
    return "None"
}

/**
 * 純粋関数: 長押し閾値判定 (境界値テスト対象)
 * @param {Integer} pressDurationMs
 * @param {Object} config
 * @returns {Boolean}
 */
IsHoldDuration(pressDurationMs, config := "") {
    cfg := (config != "") ? config : CapsLockIMEConfig
    return pressDurationMs >= cfg.HoldThreshold
}

/**
 * 純粋関数: 単押し確定までの残余待機時間 (ms) を算出
 * @param {Integer} elapsedMs - 押下開始からの経過時間 (ms)
 * @param {Object} config - 設定オブジェクト (省略時は CapsLockIMEConfig)
 * @returns {Integer} 残余待機時間 (0 以上の整数 ms)
 */
CalcTapWaitMs(elapsedMs, config := "") {
    cfg := (config != "") ? config : CapsLockIMEConfig
    waitMs := cfg.DoubleTapTimeout - Max(0, elapsedMs)
    return (waitMs <= 0) ? 0 : Integer(Ceil(waitMs))
}

/**
 * SendEvent 無遅延設定を現スレッドへ適用
 * @returns {Boolean} 適用成功時は true、失敗時は false
 */
ApplyFastKeyDelay() {
    try {
        CapsLockIMEAdapter.SetKeyDelayFn.Call(CapsLockIMEConfig.SendKeyDelay, CapsLockIMEConfig.SendKeyDuration)
        return true
    } catch as err {
        Log("SetKeyDelay failed: " err.Message " (A_LastError: " A_LastError ")", "WARN")
        return false
    }
}

/**
 * 統一ログ出力
 * @param {String} message
 * @param {String} level - INFO, WARN, ERROR, DEBUG
 */
Log(message, level := "INFO") {
    try {
        timestamp := FormatTime(, "yyyy-MM-dd HH:mm:ss") "." A_MSec
        CapsLockIMEAdapter.OutputDebugFn.Call("[" timestamp "] [CapsLockIME] [" level "] " message)
    } catch {
        ; OutputDebug 失敗時はアプリ継続を優先
    }
}

/**
 * IME 種別検出
 * プロセス名・ウィンドウクラス・レジストリから現在の IME を推定
 */
DetectIME() {
    prevHidden := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    try {
        ; 1. 動作中の IME プロセス名・ウィンドウクラスで判定
        if (CapsLockIMEAdapter.ProcessExistFn.Call("GoogleIMEJaRenderer.exe")
            || CapsLockIMEAdapter.ProcessExistFn.Call("GoogleJapaneseInput.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_exe GoogleIMEJaRenderer.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_exe GoogleJapaneseInput.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class GoogleIMEJaRenderer")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class GoogleJapaneseInput")) {
            CapsLockIMEConfig.CurrentIME := "Google"
            Log("Detected IME: Google IME")
            return
        }

        if (CapsLockIMEAdapter.ProcessExistFn.Call("msime.exe")
            || CapsLockIMEAdapter.ProcessExistFn.Call("imekr.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_exe msime.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_exe imekr.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class MSIME")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class imekr")) {
            CapsLockIMEConfig.CurrentIME := "Microsoft"
            Log("Detected IME: Microsoft IME")
            return
        }

        if (CapsLockIMEAdapter.ProcessExistFn.Call("ATOK32.exe")
            || CapsLockIMEAdapter.ProcessExistFn.Call("ATOK31.exe")
            || CapsLockIMEAdapter.ProcessExistFn.Call("ATOK.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class ATOK")) {
            CapsLockIMEConfig.CurrentIME := "ATOK"
            Log("Detected IME: ATOK")
            return
        }
    } finally {
        DetectHiddenWindows(prevHidden)
    }

    ; 2. フォールバック: レジストリの既定 IME から推定
    try {
        imeID := CapsLockIMEAdapter.RegReadFn.Call("HKCU\Keyboard Layout\Preload", "1")
        if (imeID = "00000411") {
            CapsLockIMEConfig.CurrentIME := "Microsoft"
            Log("Detected IME via registry: Microsoft IME")
            return
        }
    } catch as err {
        Log("RegRead failed, using default: " err.Message, "DEBUG")
    }

    ; 3. 最終フォールバック
    CapsLockIMEConfig.CurrentIME := "Default"
    Log("Detected IME: Default (fallback)")
}

/**
 * SendEvent → SendInput フォールバック付きキー送信共通ヘルパー
 * @param {String} keyCode - 送信する AHK キーシーケンス
 * @param {String} fnName - ログ識別用呼び出し元関数名 ("SendIMEToggle" | "SendEscape")
 * @param {String} desc - ログ用説明 ("IME toggle" | "Escape")
 */
SendKeyWithFallback(keyCode, fnName, desc) {
    ApplyFastKeyDelay()

    try {
        CapsLockIMEAdapter.SendEventFn.Call(keyCode)
        Log("SendEvent succeeded for " desc)
        return
    } catch as err {
        Log(fnName " SendEvent failed, trying SendInput: " err.Message " (A_LastError: " A_LastError ")", "WARN")
    }

    try {
        CapsLockIMEAdapter.SendInputFn.Call(keyCode)
        Log("SendInput succeeded for " desc " (fallback)")
        return
    } catch as err {
        Log(fnName " SendInput also failed: " err.Message " (A_LastError: " A_LastError ")", "ERROR")
    }
}

/**
 * IME 切替キー送信
 * 検出された IME に応じた適切なキーコードを送る
 * 優先順位: SendEvent (UIPI 回避) → SendInput (フォールバック)
 */
SendIMEToggle() {
    keyCode := CapsLockIMEConfig.IME_KeyCodes.Get(CapsLockIMEConfig.CurrentIME, CapsLockIMEConfig.IME_KeyCodes["Default"])

    Log("Sending IME toggle key: " keyCode " (IME: " CapsLockIMEConfig.CurrentIME ")")
    SendKeyWithFallback(keyCode, "SendIMEToggle", "IME toggle")
}

/**
 * CapsLock 本来のトグル (長押し時)
 * 優先: SetCapsLockState (確実) → Send "{CapsLock}" (フォールバック)
 */
ToggleNativeCapsLock() {
    CapsLockIMEState.UpdateCapsLockState()
    newState := !CapsLockIMEState.CapsLockState
    Log("Toggling native CapsLock: " (newState ? "ON" : "OFF"))

    try {
        CapsLockIMEAdapter.SetCapsLockStateFn.Call(newState ? "On" : "Off")
        CapsLockIMEState.CapsLockState := newState
        Log("SetCapsLockState succeeded")
        return
    } catch as err {
        Log("SetCapsLockState failed, fallback to Send: " err.Message " (A_LastError: " A_LastError ")", "WARN")
    }

    try {
        CapsLockIMEAdapter.SendFn.Call("{CapsLock}")
        CapsLockIMEState.CapsLockState := newState
        Log("Send {CapsLock} succeeded (fallback)")
        return
    } catch as err {
        Log("ToggleNativeCapsLock Send also failed: " err.Message " (A_LastError: " A_LastError ")", "ERROR")
    }
}

/**
 * Escape 送信 (二度押し時)
 * 優先: SendEvent → SendInput
 */
SendEscape() {
    Log("Sending Escape (double tap)")
    SendKeyWithFallback("{Escape}", "SendEscape", "Escape")
}

/**
 * CapsLock 押下ハンドラ
 */
CapsLockDownHandler(*) {
    if !CapsLockIMEState.IsEnabled
        return

    ; 長押し中の OS キーリピートを無視 (ただし物理キー離上済みなら Up 欠落フェイルセーフで完全リセット回復)
    if (CapsLockIMEState.IsPressed) {
        if (CapsLockIMEAdapter.GetKeyStateFn.Call("CapsLock", "P"))
            return
        Log("Detected missed CapsLock Up event; recovering state", "WARN")
        CapsLockIMEState.Reset()
    }
    CapsLockIMEState.IsPressed := true

    currentTime := CapsLockIMEAdapter.GetTickCountFn.Call()
    timeSinceLastPress := (CapsLockIMEState.PressCount > 0)
        ? (currentTime - CapsLockIMEState.LastPressTime)
        : (CapsLockIMEConfig.DoubleTapTimeout + 1)
    if (timeSinceLastPress < 0)
        timeSinceLastPress := CapsLockIMEConfig.DoubleTapTimeout + 1

    ; 二度押し判定窓を超えていれば未確定の単押しを完結させてからカウントリセット
    if (timeSinceLastPress > CapsLockIMEConfig.DoubleTapTimeout) {
        if (CapsLockIMEState.TapTimer) {
            shouldFlush := (!CapsLockIMEState.IsHeld && CapsLockIMEState.PressCount == 1)
            CapsLockIMEState.Reset()
            CapsLockIMEState.IsPressed := true
            epochBeforeSend := CapsLockIMEState.StateEpoch
            if (shouldFlush) {
                Log("Flushing pending single tap before new press", "DEBUG")
                SendIMEToggle()
            }
            if (!CapsLockIMEState.IsEnabled || !CapsLockIMEState.IsPressed || CapsLockIMEState.StateEpoch != epochBeforeSend) {
                Log("DownHandler aborted: state changed during pending tap flush", "DEBUG")
                return
            }
        } else {
            CapsLockIMEState.PressCount := 0
        }
    }

    CapsLockIMEState.StateEpoch++
    CapsLockIMEState.PressCount++
    CapsLockIMEState.LastPressTime := currentTime

    action := DetermineAction(CapsLockIMEState.PressCount, timeSinceLastPress, false, CapsLockIMEConfig)
    Log("DownHandler: PressCount=" CapsLockIMEState.PressCount " Delta=" timeSinceLastPress "ms Action=" action, "DEBUG")

    ; 二度押し判定 (即時実行)
    if (action = "Escape") {
        CapsLockIMEState.Reset()
        CapsLockIMEState.IsPressed := true
        SendEscape()
        return
    }

    ; 長押し判定タイマー設定 (ワンショット: 負の値)
    CapsLockIMEState.CancelHoldTimer()
    CapsLockIMEState._StartOneShotTimer("HoldTimer", HoldTimerCallback, CapsLockIMEConfig.HoldThreshold, "HoldTimer")
}

/**
 * CapsLock 離上ハンドラ
 */
CapsLockUpHandler(*) {
    CapsLockIMEState.IsPressed := false

    if !CapsLockIMEState.IsEnabled
        return

    ; 長押し未確定で離したら長押しタイマーをキャンセル
    CapsLockIMEState.CancelHoldTimer()

    if (CapsLockIMEState.IsHeld) {
        if (CapsLockIMEState.HoldTimerFired) {
            Log("HoldTimer already fired, Up handler cleanup only")
        }
        Log("Hold released")
        CapsLockIMEState.Reset()
        return
    }

    ; 単押し候補 (PressCount == 1): DoubleTapTimeout の残余時間待機後に単押し確定
    if (CapsLockIMEState.PressCount == 1) {
        elapsed := Max(0, CapsLockIMEAdapter.GetTickCountFn.Call() - CapsLockIMEState.LastPressTime)
        waitMs := CalcTapWaitMs(elapsed, CapsLockIMEConfig)
        if (waitMs <= 0) {
            Log("CapsLockUpHandler: elapsed=" elapsed "ms waitMs=" waitMs "ms path=ImmediateConfirm", "DEBUG")
            ConfirmSingleTap("UpImmediate")
            return
        }
        Log("CapsLockUpHandler: elapsed=" elapsed "ms waitMs=" waitMs "ms path=TimerWait", "DEBUG")
        CapsLockIMEState.CancelTapTimer()
        CapsLockIMEState._StartOneShotTimer("TapTimer", TapTimerCallback, waitMs, "TapTimer")
        if (CapsLockIMEState.TapTimer) {
            CapsLockIMEState.StartTapFlushHook()
        }
    }
}

/**
 * 単押し確定処理 (先リセット方式)
 * 外部 I/O 実行前に状態をリセットし、送信中の割り込みによる誤爆・状態破壊を防ぐ
 * @param {String} reason - 確定経路識別子 ("UpImmediate" | "TapTimer" | "OtherKeyFlush" 等)
 */
ConfirmSingleTap(reason) {
    Log("ConfirmSingleTap (" reason ") -> Reset state then IME toggle", "DEBUG")
    CapsLockIMEState.Reset()
    SendIMEToggle()
}

/**
 * タイマーコールバック: 長押し判定
 */
HoldTimerCallback() {
    ; レース対策: 離上済み / キャンセル済み / 発火済みなら無害化
    if (!CapsLockIMEState.IsPressed || !CapsLockIMEState.HoldTimer || CapsLockIMEState.HoldTimerFired) {
        Log("HoldTimerCallback ignored (already cancelled or fired)", "DEBUG")
        return
    }

    CapsLockIMEState.HoldTimer := 0
    CapsLockIMEState.CancelTapTimer()
    CapsLockIMEState.HoldTimerFired := true
    CapsLockIMEState.IsHeld := true
    Log("Hold detected (>=" CapsLockIMEConfig.HoldThreshold "ms) -> Native CapsLock toggle")
    ToggleNativeCapsLock()
}

/**
 * タイマーコールバック: 単押し確定
 */
TapTimerCallback() {
    ; レース対策: 無効状態 / キャンセル済み / 次の押下中なら状態破壊を防ぐため無害化
    if (!CapsLockIMEState.IsEnabled || !CapsLockIMEState.TapTimer || CapsLockIMEState.IsPressed) {
        Log("TapTimerCallback ignored (disabled, cancelled, or key currently pressed)", "DEBUG")
        return
    }
    elapsed := Max(0, CapsLockIMEAdapter.GetTickCountFn.Call() - CapsLockIMEState.LastPressTime)
    action := DetermineAction(CapsLockIMEState.PressCount, elapsed, CapsLockIMEState.IsHeld, CapsLockIMEConfig)
    if (action = "Toggle") {
        ConfirmSingleTap("TapTimer")
        return
    }
    CapsLockIMEState.Reset()
}

/**
 * 純粋関数: 他キーフラッシュ監視対象外の仮想キーコードか判定
 * CapsLock (0x14) および修飾キー単体 (Shift/Ctrl/Alt/Win) は対象外とする
 * @param {Integer} vk - 仮想キーコード
 * @returns {Boolean} 除外対象なら true、通常キーなら false
 */
IsIgnoredFlushVk(vk) {
    if !(vk is Integer)
        return false
    return (vk >= 0xA0 && vk <= 0xA5) || (vk >= 0x10 && vk <= 0x12) || vk = 0x14 || vk = 0x5B || vk = 0x5C
}

/**
 * 他キー押下フックコールバック: 単押し待機中の非破壊即時フラッシュ
 * 多重ガード通過時のみ単押しを確定し、旧フックや修飾キー押下・不正入力を遮断する
 * @param {Object} ih - 通知元の InputHook インスタンス
 * @param {Integer} vk - 押下キーの仮想キーコード
 * @param {Integer} sc - 押下キーのスキャンコード
 */
OnOtherKeyDown(ih, vk, sc) {
    if (!CapsLockIMEState.IsEnabled) {
        result := "Ignored:Disabled"
    } else if (!CapsLockIMEState.TapTimer) {
        result := "Ignored:TapTimerInactive"
    } else if (CapsLockIMEState.IsPressed) {
        result := "Ignored:KeyPressed"
    } else if (CapsLockIMEState.IsHeld || CapsLockIMEState.PressCount != 1) {
        result := "Ignored:InvalidState"
    } else if (!CapsLockIMEState.TapFlushHook || !IsObject(ih) || ih != CapsLockIMEState.TapFlushHook) {
        result := "Ignored:HookMismatch"
    } else if (!(vk is Integer) || vk <= 0 || IsIgnoredFlushVk(vk)) {
        result := "Ignored:IgnoredVk"
    } else {
        result := "Flushed"
    }

    vkText := (vk is Integer) ? Format("0x{:02X}", vk) : (IsObject(vk) ? "<object>" : String(vk))
    scText := (sc is Integer) ? Format("0x{:02X}", sc) : (IsObject(sc) ? "<object>" : String(sc))
    Log("OnOtherKeyDown: vk=" vkText " sc=" scText " result=" result, "DEBUG")

    if (result = "Flushed") {
        ConfirmSingleTap("OtherKeyFlush")
    }
}

/**
 * 初期化処理
 */
Init() {
    Log("=== CapsLockIME Starting ===")
    Log("AHK Version: " A_AhkVersion)
    Log("OS: " A_OSVersion)
    keyDelayApplied := ApplyFastKeyDelay()

    ; IME 検出
    DetectIME()

    ; ホットキー登録 ($ プレフィックスで自己送信の再帰を防止、部分失敗時はロールバック)
    downRegistered := false
    try {
        CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock", CapsLockDownHandler, "On")
        downRegistered := true
        CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock Up", CapsLockUpHandler, "On")
        Log("Hotkeys registered: $CapsLock, $CapsLock Up")
    } catch as err {
        if (downRegistered) {
            try {
                CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock", CapsLockDownHandler, "Off")
            } catch as rollbackErr {
                Log("Hotkey rollback failed: " rollbackErr.Message, "WARN")
            }
        }
        Log("Hotkey registration failed: " err.Message, "ERROR")
        throw
    }

    ; 終了処理登録 (AHK v2 では関数オブジェクトを渡す)
    CapsLockIMEAdapter.OnExitFn.Call(Cleanup)

    ; 初期状態同期
    CapsLockIMEState.UpdateCapsLockState()
    CapsLockIMEState.IsEnabled := true

    Log("Config: DoubleTapTimeout=" CapsLockIMEConfig.DoubleTapTimeout "ms HoldThreshold=" CapsLockIMEConfig.HoldThreshold "ms SendKeyDelay=" CapsLockIMEConfig.SendKeyDelay " SendKeyDuration=" CapsLockIMEConfig.SendKeyDuration " KeyDelayApplied=" (keyDelayApplied ? "true" : "false"))
    Log("=== CapsLockIME Initialized ===")
}

/**
 * 終了処理
 */
Cleanup(*) {
    Log("=== CapsLockIME Shutting down ===")

    CapsLockIMEState.IsEnabled := false

    try {
        CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock", CapsLockDownHandler, "Off")
    } catch as err {
        Log("Failed to disable $CapsLock hotkey during cleanup: " err.Message, "WARN")
    }
    try {
        CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock Up", CapsLockUpHandler, "Off")
    } catch as err {
        Log("Failed to disable $CapsLock Up hotkey during cleanup: " err.Message, "WARN")
    }

    CapsLockIMEState.Reset()

    Log("=== CapsLockIME Stopped ===")
}

/**
 * エントリーポイント
 */
Main() {
    Init()
}

; 直接実行またはコンパイル済み .exe 実行時のみ起動 (テストからの #Include 時は自動起動しない)
if (A_IsCompiled || A_ScriptFullPath = A_LineFile) {
    Main()
}
