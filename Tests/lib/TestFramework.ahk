#Requires AutoHotKey v2.0
#NoEnv
#Warn All

; =============================================================================
; TestFramework.ahk - テストフレームワーク基盤
; =============================================================================

/**
 * テストケース基底クラス
 */
class TestCase {
    static SetupDone := false
    static TeardownDone := false

    /**
     * テスト前処理（オーバーライド可）
     */
    SetUp() {
    }

    /**
     * テスト後処理（オーバーライド可）
     */
    TearDown() {
    }

    /**
     * テスト実行テンプレートメソッド
     */
    RunTest(testMethod) {
        this.SetUp()
        try {
            this[testMethod]()
            Assert.Pass()
        } catch as err {
            Assert.Fail(err.Message)
        } finally {
            this.TearDown()
        }
    }
}

/**
 * テストスイートクラス
 */
class TestSuite {
    static Name := ""
    static Tests := []

    /**
     * スイート初期化（オーバーライド可）
     */
    static SuiteSetUp() {
    }

    /**
     * スイート終了処理（オーバーライド可）
     */
    static SuiteTearDown() {
    }

    /**
     * スイート内の全テストを実行
     */
    static Run() {
        this.SuiteSetUp()
        for testName in this.Tests {
            try {
                instance := this.New()
                instance.RunTest(testName)
            } catch as err {
                Assert.Fail("Test " testName " crashed: " err.Message)
            }
        }
        this.SuiteTearDown()
    }
}

/**
 * パラメータライズドテスト用ヘルパー
 */
class ParameterizedTest {
    /**
     * データセットでテストを繰り返し実行
     * @param {Function} testFunc - テスト関数
     * @param {Array} dataSets - [ [args...], [args...], ... ]
     */
    static Run(testFunc, dataSets) {
        for i, dataSet in dataSets {
            try {
                testFunc.Call(dataSet*)
                Assert.Pass()
            } catch as err {
                Assert.Fail("Dataset #" i ": " err.Message)
            }
        }
    }
}

/**
 * テストフィクスチャ管理
 */
class TestFixture {
    static Data := Map()

    /**
     * フィクスチャ登録
     */
    static Set(key, value) {
        this.Data[key] := value
    }

    /**
     * フィクスチャ取得
     */
    static Get(key) {
        return this.Data.Has(key) ? this.Data[key] : ""
    }

    /**
     * フィクスチャクリア
     */
    static Clear() {
        this.Data.Clear()
    }
}

/**
 * 非同期テスト対応（将来拡張用）
 */
class AsyncTest {
    static Await(task, timeout := 5000) {
        start := A_TickCount
        while !task.IsDone() {
            if (A_TickCount - start > timeout) {
                throw "Async test timeout"
            }
            Sleep(10)
        }
        return task.Result()
    }
}