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
        require(topCharaButton, "ホーム", timeout: 60).tap()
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
        require(topCharaButton, "ホーム", timeout: 60).tap()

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
        require(app.staticTexts["ダウンロードできませんでした"], "失敗の表示", timeout: 10)
        snap("download-failed")
        require(app.buttons["キャラ選びに戻る"], "キャラ選びに戻る").tap()
        XCTAssertTrue(app.staticTexts["ダウンロードできませんでした"].waitForNonExistence(timeout: 5))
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
