import XCTest

/// ホームのキャラ選びとダウンロード
extension ScreenTourTests {
    /// ホームのキャラ選び。見比べて閉じるだけなら変わらず、決めるとホームのキャラと見た目が変わる
    func testHomeCharacterSelection() {
        app.launch()
        let tutorialStart = app.buttons["tutorial-start"]
        let topCharaButton = app.buttons["キャラ"].firstMatch
        XCTAssertTrue(waitForAny([tutorialStart, topCharaButton], timeout: 30), "チュートリアルもホームも出ませんでした")
        if tutorialStart.exists {
            tourTutorial()
        }
        waitForHome(timeout: 60)
        topCharaButton.tap()
        chooseHomeCharacter("com.charalarm.yui", appearance: "vrm")

        // 今のキャラと同じ見た目では決められない。見比べて閉じるだけなら変わらない
        let yui = require(app.buttons["chara-card-com.charalarm.yui"], "結衣のカード")
        XCTAssertTrue(yui.isSelected)
        snap("home-chara-list")
        yui.tap()
        let confirm = require(app.buttons["chara-select-confirm"], "結衣のシート")
        XCTAssertEqual(confirm.label, "ホームに表示中")
        XCTAssertFalse(confirm.isEnabled)
        require(app.staticTexts["さいもん"], "担当の人")
        sleep(1)
        snap("home-chara-yui-vrm")
        app.buttons["chara-appearance-live2d"].tap()
        XCTAssertEqual(confirm.label, "この見た目にする")
        sleep(1)
        snap("home-chara-yui-live2d")
        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        XCTAssertTrue(yui.label.contains("ホームに表示中・3D"), yui.label)

        app.buttons["chara-card-jp.zunko.zundamon"].tap()
        require(confirm, "ずんだもんのシート")
        XCTAssertFalse(app.buttons["chara-appearance-illustration"].exists)
        sleep(1)
        snap("home-chara-zundamon")
        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))

        chooseHomeCharacter("com.charalarm.yui", appearance: "live2d")
        XCTAssertTrue(yui.label.contains("ホームに表示中・Live2D"), yui.label)
        snap("home-chara-list-live2d")
        app.buttons["閉じる"].firstMatch.tap()
        require(topCharaButton, "ホーム（戻った）")
        sleep(6)
        snap("home-top-live2d")
    }

    /// ダウンロードの途中でやめる・失敗してやり直す。どちらも、終わるまでホームのキャラは変わらない
    func testCharacterDownloadCancelAndRetry() {
        app.launchArguments.append("--ui-test-download-failure")
        app.launch()
        let tutorialStart = app.buttons["tutorial-start"]
        let topCharaButton = app.buttons["キャラ"].firstMatch
        XCTAssertTrue(waitForAny([tutorialStart, topCharaButton], timeout: 30), "チュートリアルもホームも出ませんでした")
        if tutorialStart.exists {
            tourTutorial()
        }
        waitForHome(timeout: 60)
        topCharaButton.tap()

        // 今のキャラではないほうを選ぶ
        let shiori = require(app.buttons["chara-card-com.charalarm.shiori"], "しおりのカード", timeout: 30)
        let target = shiori.isSelected ? app.buttons["chara-card-com.charalarm.yui"] : shiori
        let confirm = app.buttons["chara-select-confirm"]

        target.tap()
        require(confirm, "シート").tap()
        require(app.staticTexts["ダウンロード中"], "ダウンロード中")
        snap("download-in-progress")
        app.buttons["やめる"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["ダウンロード中"].waitForNonExistence(timeout: 5))
        sleep(4)
        XCTAssertFalse(target.isSelected, "やめたのにキャラが変わりました")

        target.tap()
        require(confirm, "シート（2回目）").tap()
        let downloadError = require(app.staticTexts["エラーが出ました"], "失敗の表示", timeout: 10)
        snap("download-failed")
        require(app.buttons["キャラ選びに戻る"], "キャラ選びに戻る").tap()
        XCTAssertTrue(downloadError.waitForNonExistence(timeout: 5))
        XCTAssertFalse(target.isSelected, "失敗したのにキャラが変わりました")

        target.tap()
        require(confirm, "シート（3回目）").tap()
        require(app.buttons["もう一度"], "やり直すボタン", timeout: 10).tap()
        finishDownload()
        sleep(5)
        snap("download-home")
        topCharaButton.tap()
        require(target, "選んだキャラのカード", timeout: 30)
        XCTAssertTrue(target.isSelected)
    }

    /// 起動したとき、ホームのキャラのモデルが端末になければ、ダウンロードの画面を出し、終わってからホームに移る。
    /// 失敗したら、やり直すか、あとにしてホームに進める
    func testLaunchDownload() {
        app.launch()
        let tutorialStart = app.buttons["tutorial-start"]
        let topCharaButton = app.buttons["キャラ"].firstMatch
        XCTAssertTrue(waitForAny([tutorialStart, topCharaButton], timeout: 30), "チュートリアルもホームも出ませんでした")
        if tutorialStart.exists {
            tourTutorial()
        }
        waitForHome()
        topCharaButton.tap()
        // 3D は同梱しているので、ダウンロードが要る Live2D にする
        chooseHomeCharacter("com.charalarm.yui", appearance: "live2d")

        // 端末にそろっていれば、ダウンロードの画面は出ない。ホームはキャラが出てから見える
        app.terminate()
        app.launch()
        waitForHome()
        snap("launch-home-ready")
        XCTAssertFalse(app.staticTexts["ダウンロード中"].exists)

        app.terminate()
        app.launchArguments += ["--ui-test-clear-models", "--ui-test-download-failure"]
        app.launch()
        require(app.staticTexts["ダウンロード中"], "起動時のダウンロード", timeout: 30)
        XCTAssertFalse(topCharaButton.exists, "ダウンロード中にホームが出ています")
        snap("launch-download")
        require(app.staticTexts["エラーが出ました"], "失敗の表示", timeout: 15)
        require(app.buttons["あとにする"], "あとにするボタン")
        snap("launch-download-failed")
        app.buttons["もう一度"].firstMatch.tap()
        let next = require(app.buttons["download-next"], "ダウンロード後の次へ", timeout: 90)
        XCTAssertTrue(app.staticTexts["完了"].exists)
        sleep(1)
        snap("launch-download-complete")
        next.tap()
        waitForHome()
        snap("launch-home-after-download")

        // ダウンロード中にあとにしても、待たずにホームを使える
        app.terminate()
        app.launch()
        require(app.staticTexts["ダウンロード中"], "起動時のダウンロード（2回目）", timeout: 30)
        app.buttons["あとにする"].firstMatch.tap()
        require(app.buttons["アラーム"], "ホーム（あとにした）", timeout: 3)
        XCTAssertFalse(app.descendants(matching: .any)["home-preparing"].exists, "あとにしたのにホームが隠れています")
        snap("launch-download-skipped")
        app.buttons["アラーム"].firstMatch.tap()
        require(app.navigationBars["アラーム"], "アラーム一覧")
    }

    /// チュートリアルの最後に、選んだ見た目のダウンロードの画面を出し、「次へ」でホームに移る（まだ登録していない端末で試す）
    func testTutorialDownload() throws {
        app.launch()
        let tutorialStart = app.buttons["tutorial-start"].firstMatch
        XCTAssertTrue(waitForAny([tutorialStart, app.buttons["キャラ"].firstMatch], timeout: 60), "チュートリアルもホームも出ませんでした")
        guard tutorialStart.exists else {
            throw XCTSkip("まだ登録していない端末で試す")
        }
        tourTutorial(appearance: "live2d")
        waitForHome(timeout: 60)
        snap("tutorial-home")
    }

    /// 無料の人には、ホームに「プレミアムプランについて」を出し、通話中は別の声で話していることを知らせる
    func testPremiumBanner() throws {
        app.launch()
        let tutorialStart = app.buttons["tutorial-start"].firstMatch
        let callButton = app.buttons["電話"].firstMatch
        XCTAssertTrue(waitForAny([tutorialStart, callButton], timeout: 60), "チュートリアルもホームも出ませんでした")
        if tutorialStart.exists {
            tourTutorial()
        }
        waitForHome()

        // ホームのバナー → プレミアムの画面で、声を聞きくらべる
        let banner = require(app.buttons["premium-banner"], "ホームのバナー")
        snap("premium-banner-home")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        sleep(1)
        snap("premium-banner-home-line")
        banner.tap()
        let planTitle = app.navigationBars["プレミアムプラン"].firstMatch
        require(planTitle, "プレミアムの画面")
        for voice in ["everyday", "character"] {
            let sample = require(app.buttons["voice-comparison-\(voice)"], "声の見本")
            sample.tap()
            expectation(for: NSPredicate(format: "value == '再生中'"), evaluatedWith: sample)
            waitForExpectations(timeout: 20)
            sleep(2)
            snap("voice-comparison-\(voice)")
        }
        // もう一度押すと止まる
        app.buttons["voice-comparison-character"].firstMatch.tap()
        XCTAssertNotEqual(app.buttons["voice-comparison-character"].firstMatch.value as? String, "再生中")
        planTitle.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(planTitle.waitForNonExistence(timeout: 5))

        // 通話中は、別の声で話していることだけを知らせる
        callButton.tap()
        // 前のテストで年齢の確認が消えていたら、先に答える
        let ageCheck = app.buttons["age-confirmation-check"].firstMatch
        if ageCheck.waitForExistence(timeout: 3) {
            ageCheck.tap()
            app.buttons["age-confirmation-start"].firstMatch.tap()
        }
        require(app.buttons["通話を終了"], "会話の画面", timeout: 20)
        require(app.descendants(matching: .any)["conversation-other-voice"], "別の声の知らせ", timeout: 20)
        XCTAssertFalse(app.buttons["premium-banner"].isHittable)
        // キャラが出るまで
        sleep(8)
        snap("premium-call-other-voice")
        app.buttons["通話を終了"].firstMatch.tap()

        // 電話ではないニュースの読み上げでは、知らせを出さない
        app.terminate()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        // 今日はもう広告を見たことにして、広告の案内を挟まずに始める
        app.launchArguments += ["--ui-test-trend-news", "-REWARDED_UNLOCKED_DAY_trendNews", formatter.string(from: Date())]
        app.launch()
        require(app.buttons["通話を終了"], "ニュースの読み上げ", timeout: 40)
        XCTAssertFalse(app.descendants(matching: .any)["conversation-other-voice"].waitForExistence(timeout: 8))
        snap("premium-news")
    }

    /// 声の見本は、結衣が電話で実際に話す言語に合わせる。選んだ会話の言語と違うときは、何語の見本かを出す
    func testVoiceComparisonLanguage() {
        // 結衣が日本語だけなら、英語を選んでも電話は日本語
        checkVoiceSample(language: "ja", yuiLanguages: "ja", note: nil)
        checkVoiceSample(language: "en", yuiLanguages: "ja", note: "見本は日本語です。")
        // 英語も話せれば、選んだ言語のまま
        checkVoiceSample(language: "ja", yuiLanguages: "ja,en", note: nil)
        checkVoiceSample(language: "en", yuiLanguages: "ja,en", note: nil)
        // 対応をやめた言語を選んでいた人は、端末の言語（このテストでは日本語）になる
        checkVoiceSample(language: "de", yuiLanguages: "ja,en", note: nil)
    }

    private func checkVoiceSample(language: String, yuiLanguages: String, note: String?) {
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP", "--ui-test-settings", "-CONVERSATION_LANGUAGE", language,
                               "--ui-test-yui-languages=\(yuiLanguages)"]
        app.launch()
        require(app.buttons["config-premium-plan"], "設定", timeout: 30).tap()
        let sample = require(app.buttons["voice-comparison-everyday"], "声の見本")
        sample.tap()
        expectation(for: NSPredicate(format: "value == '再生中'"), evaluatedWith: sample)
        waitForExpectations(timeout: 20)
        // 流れ始めたときには、見本の言語は決まっている
        let label = app.staticTexts["voice-comparison-sample-language"].firstMatch
        XCTAssertEqual(label.exists ? label.label : nil, note, "\(language) \(yuiLanguages)")
        snap("voice-comparison-language-\(language)-\(yuiLanguages)")
        app.terminate()
    }

    /// ホームは、キャラが出るまでロゴか「完了」の画面で隠れている（後ろのボタンも、テストからは押せるように見える）。
    /// 手前の画面が消えるまで待つ
    func waitForHome(timeout: TimeInterval = 40) {
        let downloadNext = app.buttons["download-next"].firstMatch
        XCTAssertTrue(waitForAny([app.buttons["キャラ"].firstMatch], timeout: timeout), "ホームに移れませんでした")
        // 前のテストでモデルが消えていたら、先にダウンロードの画面が出る
        if app.staticTexts["download-status"].exists, downloadNext.waitForExistence(timeout: 20) {
            downloadNext.tap()
        }
        for cover in ["home-preparing", "download-status"] {
            XCTAssertTrue(app.descendants(matching: .any)[cover].firstMatch.waitForNonExistence(timeout: 20), "ホームにキャラが出ませんでした")
        }
        // フェードが終わるまで
        sleep(1)
    }

    /// キャラと見た目を選び、ダウンロードが終わるまで待って一覧に戻る。すでに出ているなら閉じる
    private func chooseHomeCharacter(_ charaID: String, appearance: String) {
        require(app.buttons["chara-card-\(charaID)"], "キャラのカード", timeout: 30).tap()
        require(app.buttons["chara-appearance-\(appearance)"], "見た目の選択肢").tap()
        let confirm = app.buttons["chara-select-confirm"]
        guard confirm.isEnabled else {
            app.buttons["閉じる"].firstMatch.tap()
            XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
            return
        }
        confirm.tap()
        finishDownload()
        app.buttons["キャラ"].firstMatch.tap()
        require(app.buttons["chara-card-\(charaID)"], "キャラのカード（開き直した）", timeout: 30)
    }

    /// ダウンロードの完了を待って閉じる。一覧ごと閉じて、ホームに戻る
    private func finishDownload() {
        let complete = require(app.staticTexts["完了"], "ダウンロードの完了", timeout: 90)
        snap("download-complete")
        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(complete.waitForNonExistence(timeout: 5))
        let home = app.buttons["キャラ"].firstMatch
        expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: home)
        waitForExpectations(timeout: 10)
    }
}
