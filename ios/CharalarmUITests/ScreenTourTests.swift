import XCTest

/// アプリの主な画面を順にたどって、画面写真を残す（デザインの見直し用）。
/// 結果の .xcresult から写真を取り出して見比べる。
/// 撮る前に、その画面にしかない要素で画面に移れたことを確かめる（移れなければそこで失敗にする）。
final class ScreenTourTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        // 移れなかった画面を違う名前で撮らないよう、最初の失敗で止める
        continueAfterFailure = false
        app.launchArguments += ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        // トラッキングや通知の許可のダイアログは許可する
        addUIInterruptionMonitor(withDescription: "System Dialog") { alert in
            for label in ["許可", "Allow", "OK", "アプリにトラッキングしないように要求", "Ask App Not to Track"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
    }

    func testAppIconSelection() {
        app.launchArguments.append("--ui-test-settings")
        app.launch()
        openAppIconSelection()
        selectAppIcon("yui")
        snap("app-icon-yui")
        selectAppIcon("shiori")
        snap("app-icon-shiori")
        selectAppIcon("clock-hug")
        snap("app-icon-clock-hug")

        // iOS が持つ選択を再起動後にも表示できることを確かめる。
        app.terminate()
        app.launch()
        openAppIconSelection()
        XCTAssertEqual(app.buttons["app-icon-clock-hug"].value as? String, "選択中")

        // デフォルトの井上結衣に戻せることを確かめる。
        selectAppIcon("yui")
        snap("app-icon-yui-default")
    }

    /// チュートリアルの電話。出る → 結衣さんのセリフ → マイクの説明 → 許可 → 聞き取り → 返事 → 次へ。
    /// Simulator では話せないので、聞き取れなかったときのセリフまで進む。
    func testTutorialCall() {
        app.launchArguments.append("--ui-test-tutorial-call")
        app.launch()
        require(app.staticTexts["井上結衣"], "チュートリアルの着信", timeout: 30)
        snap("tutorial-call-incoming")

        require(app.buttons["answer"], "出るボタン").tap()
        require(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'もしもし'")).element, "結衣さんのセリフ", timeout: 10)
        snap("tutorial-call-greeting")

        let allow = app.buttons["tutorial-use-microphone"]
        let next = app.buttons["tutorial-call-next"]
        XCTAssertTrue(waitForAny([allow, next], timeout: 65), "お試し通話の完了かマイクの案内が出ませんでした")
        if allow.exists {
            snap("tutorial-call-permission")
            allow.tap()
            // 音声認識とマイクの許可のダイアログ（2 つ）を SpringBoard で許可する
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            for _ in 0..<2 {
                for label in ["許可", "OK", "Allow"] {
                    let button = springboard.buttons[label]
                    if button.waitForExistence(timeout: 5) {
                        button.tap()
                        break
                    }
                }
            }
            if app.staticTexts["話しかけてみよう"].waitForExistence(timeout: 10) {
                snap("tutorial-call-listening")
            }
        }

        require(next, "話し終わったあとの次へ", timeout: 40)
        snap("tutorial-call-finished")
    }

    /// カレンダーを使う前に、予定を送ることの説明と同意の画面が出る（#254）。
    /// 「使わない」なら iOS の許可は聞かずにオフのまま。「同意」なら iOS の許可に進む
    /// 年齢の確認に答えていない今のユーザーは、はじめて電話するときに確認が出る。
    /// 「キャンセル」なら会話は始まらない。チェックするまで「お話しをはじめる」は押せない
    func testAgeConfirmationBeforeCall() throws {
        app.launchArguments.append("--ui-test-reset-age-confirmation")
        app.launch()

        let tutorialStart = app.buttons["tutorial-start"].firstMatch
        let callButton = app.buttons["電話"].firstMatch
        XCTAssertTrue(waitForAny([tutorialStart, callButton], timeout: 60), "チュートリアルもホームも出ませんでした")
        if tutorialStart.exists {
            throw XCTSkip("登録済みのユーザーで試す（先に testScreenTour でチュートリアルを終える）")
        }

        // キャンセルしたら会話は始まらない
        callButton.tap()
        require(app.buttons["age-confirmation-start"], "年齢の確認")
        snap("age-confirmation")
        XCTAssertFalse(app.buttons["age-confirmation-start"].isEnabled, "チェックの前に始められます")
        app.buttons["キャンセル"].firstMatch.tap()
        XCTAssertTrue(app.buttons["age-confirmation-start"].waitForNonExistence(timeout: 5), "確認が閉じませんでした")
        XCTAssertFalse(app.buttons["通話を終了"].waitForExistence(timeout: 3), "キャンセルしたのに会話が始まりました")

        // チェックしてはじめると会話の画面に進む
        callButton.tap()
        require(app.buttons["age-confirmation-check"], "年齢の確認（2回目）").tap()
        XCTAssertTrue(app.buttons["age-confirmation-start"].isEnabled, "チェックしても始められません")
        app.buttons["age-confirmation-start"].tap()
        require(app.buttons["通話を終了"], "会話の画面", timeout: 15).tap()

        // 一度答えたら、次からは聞かない
        require(callButton, "ホーム（会話のあと）", timeout: 15).tap()
        require(app.buttons["通話を終了"], "会話の画面（2回目）", timeout: 15)
        XCTAssertFalse(app.buttons["age-confirmation-start"].exists, "答えたのにもう一度聞かれました")
        app.buttons["通話を終了"].tap()
    }

    /// 話題のニュースから始める会話にも、年齢の確認が出る（読み上げのあとそのまま会話になるので）
    func testAgeConfirmationBeforeTrendNews() throws {
        app.launchArguments += ["--ui-test-reset-age-confirmation", "--ui-test-trend-news"]
        app.launch()

        let tutorialStart = app.buttons["tutorial-start"].firstMatch
        let ageConfirmation = app.buttons["age-confirmation-start"].firstMatch
        XCTAssertTrue(waitForAny([tutorialStart, ageConfirmation], timeout: 60), "チュートリアルも年齢の確認も出ませんでした")
        if tutorialStart.exists {
            throw XCTSkip("登録済みのユーザーで試す（先に testScreenTour でチュートリアルを終える）")
        }
        snap("age-confirmation-trend-news")
        // キャンセルしたら、読み上げ（会話）は始まらない
        app.buttons["キャンセル"].firstMatch.tap()
        XCTAssertTrue(ageConfirmation.waitForNonExistence(timeout: 5), "確認が閉じませんでした")
        XCTAssertFalse(app.buttons["通話を終了"].waitForExistence(timeout: 3), "キャンセルしたのにニュースの会話が始まりました")
    }

    func testCalendarConsent() {
        app.launchArguments.append("--ui-test-settings")
        app.launch()
        require(app.navigationBars["設定"], "設定", timeout: 30)
        require(app.buttons["config-calendar"], "設定のカレンダー").tap()
        require(app.navigationBars["カレンダー"], "カレンダーの設定")

        let toggle = app.switches["電話の最初に今日の予定を話す"].firstMatch
        require(toggle, "今日の予定を話すスイッチ")
        toggle.switches.firstMatch.tap()

        require(app.buttons["calendar-consent-decline"], "カレンダーの同意の画面")
        snap("calendar-consent")
        app.buttons["calendar-consent-decline"].tap()
        XCTAssertTrue(app.buttons["calendar-consent-decline"].waitForNonExistence(timeout: 5), "同意の画面が閉じませんでした")
        XCTAssertEqual(toggle.value as? String, "0", "使わないを選んだのにオンになりました")
    }

    /// iOS の許可は出していて、カレンダーを使う 2 つのスイッチを両方オンにしていた人が、片方から同意したら、
    /// もう片方も保存した値どおり（オン）に出し直す。オフに見えるのに予定を送らないように
    func testCalendarConsentResyncsBothToggles() {
        app.launchArguments += [
            "--ui-test-settings",
            "-USE_CALENDAR_IN_CONVERSATION", "YES",
            "-MENTION_SCHEDULE_ON_CALL", "YES"
        ]
        app.launch()
        require(app.navigationBars["設定"], "設定", timeout: 30)
        require(app.buttons["config-calendar"], "設定のカレンダー").tap()
        require(app.navigationBars["カレンダー"], "カレンダーの設定")

        let useCalendar = app.switches["会話で今日の予定を使う"].firstMatch
        let mentionSchedule = app.switches["電話の最初に今日の予定を話す"].firstMatch
        require(mentionSchedule, "今日の予定を話すスイッチ")
        // 同意する前は、保存した値がオンでもオフと出す
        XCTAssertEqual(useCalendar.value as? String, "0")
        XCTAssertEqual(mentionSchedule.value as? String, "0")

        mentionSchedule.switches.firstMatch.tap()
        require(app.buttons["calendar-consent-agree"], "カレンダーの同意の画面").tap()
        // iOS のカレンダーの許可のダイアログが出たら許可する（同意の画面が閉じたあとに出る。許可済みなら出ない）
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allowFullAccess = springboard.buttons.matching(NSPredicate(format: "label IN %@", ["フルアクセスを許可", "Allow Full Access"])).firstMatch
        if allowFullAccess.waitForExistence(timeout: 10) {
            allowFullAccess.tap()
        }

        // 同意したら、触っていないほうのスイッチも保存した値どおりオンに戻る
        let predicate = NSPredicate(format: "value == '1'")
        expectation(for: predicate, evaluatedWith: mentionSchedule)
        expectation(for: predicate, evaluatedWith: useCalendar)
        waitForExpectations(timeout: 10)
        snap("calendar-consent-resynced")
    }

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
        require(app.staticTexts["設定完了しました"], "ダウンロードの完了", timeout: 90)
        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["設定完了しました"].waitForNonExistence(timeout: 5))
    }

    private func openAppIconSelection() {
        require(app.navigationBars["設定"], "設定", timeout: 30)
        require(app.buttons["config-app-icon"], "設定のアプリアイコン").tap()
        require(app.navigationBars["アプリアイコン"], "アプリアイコン選択")
        require(app.buttons["app-icon-clock-hug"], "時計を抱える女の子のアイコン")
        require(app.buttons["app-icon-yui"], "結衣のアイコン")
        require(app.buttons["app-icon-shiori"], "しおりのアイコン")
        XCTAssertFalse(app.buttons["app-icon-logo"].exists, "Charalarmロゴが選択肢に残っています")
    }

    private func selectAppIcon(_ name: String) {
        let button = app.buttons["app-icon-\(name)"].firstMatch
        if button.value as? String != "選択中" {
            XCTAssertTrue(button.isEnabled)
            button.tap()
            // UIKit が表示するアイコン変更の通知を閉じる。
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let confirmation = springboard.alerts.buttons["OK"].firstMatch
            if confirmation.waitForExistence(timeout: 5) {
                confirmation.tap()
            }
        }
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "選択中"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed, "アイコンを \(name) に変更できませんでした")
    }

    func testScreenTour() {
        app.launch()

        // はじめてならチュートリアル、登録済みならホームが出る
        let tutorialStart = app.buttons["tutorial-start"].firstMatch
        let topCharaButton = app.buttons["キャラ"].firstMatch
        XCTAssertTrue(waitForAny([tutorialStart, topCharaButton], timeout: 30), "チュートリアルもホームも出ませんでした")

        if tutorialStart.exists {
            tourTutorial()
        }

        // ホーム（キャラのダウンロードを待つ）
        require(app.buttons["キャラ"], "ホーム", timeout: 60)
        sleep(5)
        snap("10-top")

        // キャラをタップすると、下にセリフが出る
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        sleep(3)
        snap("10b-top-tap-line")

        // キャラ一覧 → キャラの紹介
        app.buttons["キャラ"].firstMatch.tap()
        let yui = require(app.buttons["chara-card-com.charalarm.yui"], "キャラ一覧", timeout: 30)
        sleep(2)
        snap("11-chara-list")
        yui.tap()
        let confirm = require(app.buttons["chara-select-confirm"], "キャラのシート")
        sleep(3)
        snap("11b-chara-profile")
        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        app.buttons["閉じる"].firstMatch.tap()

        // アラーム一覧 → アラームの追加
        require(app.buttons["アラーム"], "ホーム").tap()
        require(app.navigationBars["アラーム"], "アラーム一覧")
        sleep(2)
        snap("12-alarm-list")
        require(app.buttons["アラーム追加"], "アラーム一覧の追加ボタン").tap()
        require(app.navigationBars["アラーム追加"], "アラームの追加")
        sleep(2)
        snap("12b-alarm-detail")
        close()
        require(app.navigationBars["アラーム"], "アラーム一覧（戻った）")
        close()

        // 設定 → プレミアムプラン
        require(app.buttons["設定"], "ホーム").tap()
        require(app.navigationBars["設定"], "設定")
        snap("13-config")
        require(app.buttons["config-background"], "設定の背景").tap()
        require(app.navigationBars["背景"], "背景選択")
        require(app.buttons["和室"], "和室の背景")
        snap("13a-background")
        require(app.buttons["オフィス"], "オフィスの背景").tap()
        // SwiftUI の .isSelected は XCUIElement.isSelected に出ないので、選んだ見た目は写真で見る
        sleep(1)
        snap("13b-background-office")
        app.buttons["和室"].firstMatch.tap()
        app.navigationBars["背景"].buttons.firstMatch.tap()
        require(app.navigationBars["設定"], "設定（背景から戻った）")
        require(app.buttons["config-premium-plan"], "設定のプレミアムプラン").tap()
        require(app.navigationBars["プレミアムプラン"], "プレミアムプラン")
        sleep(2)
        snap("13b-subscription")
        close()
        require(app.navigationBars["設定"], "設定（戻った）")
        app.swipeUp()
        require(app.buttons["リセット"], "設定の下のほう")
        snap("14-config-bottom")
        close()

        // 話題のニュース・お知らせ（1つの画面のタブ）
        // はじめてなら、読んでいないお知らせがあるのでお知らせのタブから開く
        require(app.buttons["ニュース"], "ホーム").tap()
        require(app.segmentedControls.buttons["話題"], "お知らせのタブ")
        sleep(2)
        snap("16-news")
        app.segmentedControls.buttons["話題"].firstMatch.tap()
        require(app.buttons["まとめて読んでもらう"], "話題のニュース")
        sleep(1)
        snap("15-trend-news")
        // スワイプでもお知らせに切り替わる
        app.buttons["まとめて読んでもらう"].firstMatch.swipeLeft()
        sleep(1)
        XCTAssertTrue(app.segmentedControls.buttons["お知らせ"].firstMatch.isSelected, "スワイプでお知らせに切り替わりませんでした")
        close()
        require(app.buttons["キャラ"], "ホーム（最後）")

        // 無料の人がニュースを読んでもらうときは、先にリワード広告を見るか聞く
        require(app.buttons["ニュース"], "ホーム（2回目）").tap()
        require(app.segmentedControls.buttons["話題"], "お知らせ（2回目）").tap()
        require(app.buttons["まとめて読んでもらう"], "話題のニュース（2回目）").tap()
        // チュートリアルを通らずに始まったとき（キーチェーンに前のアカウントが残っている）は、年齢の確認が先に出る
        let ageCheck = app.buttons["age-confirmation-check"].firstMatch
        if ageCheck.waitForExistence(timeout: 5) {
            snap("16b-age-confirmation")
            ageCheck.tap()
            app.buttons["age-confirmation-start"].firstMatch.tap()
        }
        require(app.alerts["広告を見て使いますか？"], "リワード広告の確認")
        snap("17-rewarded-prompt")
        app.alerts.buttons["キャンセル"].tap()
    }

    /// キャラクターを切り替えると、着信から完了画面まで相手が変わる。
    func testTutorialCharacterSelection() {
        app.launchArguments.append("--ui-test-tutorial")
        app.launch()

        let start = require(app.buttons["tutorial-start"], "チュートリアルの冒頭")
        snap("tutorial-welcome")
        start.tap()
        let shiori = require(app.buttons["chara-card-com.charalarm.shiori"], "しおりの選択肢", timeout: 30)
        require(app.staticTexts["誰からの電話がいい？"], "キャラ選択の見出し")
        snap("tutorial-characters")
        XCTAssertFalse(app.buttons["tutorial-confirm-character"].isEnabled)
        shiori.tap()
        require(app.buttons["chara-appearance-live2d"], "しおりの Live2D の選択肢")
        XCTAssertFalse(app.buttons["chara-appearance-illustration"].exists)
        app.buttons["chara-appearance-vrm"].tap()
        app.buttons["chara-select-confirm"].tap()
        require(app.buttons["tutorial-confirm-character"], "選んだキャラの確認").tap()

        let accept = require(app.buttons["tutorial-accept"], "プライバシーの確認")
        snap("tutorial-privacy")
        XCTAssertFalse(accept.isEnabled)
        app.buttons["age-confirmation-check"].tap()
        accept.tap()

        require(app.staticTexts["時守しおり"], "しおりからの着信")
        snap("tutorial-shiori-incoming")
        require(app.buttons["answer"], "しおりからの電話に出る").tap()
        let skipMicrophone = app.buttons["tutorial-skip-microphone"]
        let next = app.buttons["tutorial-call-next"]
        XCTAssertTrue(waitForAny([skipMicrophone, next], timeout: 45))
        if skipMicrophone.exists {
            skipMicrophone.tap()
        }
        require(app.staticTexts["お試し電話の案内"], "通話後のアプリの案内")
        snap("tutorial-shiori-call-guide")
        require(next, "お試し通話のあと").tap()

        require(app.staticTexts["朝の電話をセット"], "アラームの案内")
        require(text(containing: "起こしてほしい時間と曜日"), "アラームの説明")
        require(app.staticTexts["天気"], "天気の案内")
        require(app.staticTexts["今日の予定"], "カレンダーの案内")
        require(app.staticTexts["話題のニュース"], "ニュースの案内")
        snap("tutorial-alarm-guide")
        require(app.buttons["tutorial-guide-next"], "広告の設定へ").tap()
        require(app.staticTexts["広告の設定"], "トラッキングの案内")
        snap("tutorial-tracking")
        continueThroughTracking()

        require(app.staticTexts["準備できたよ！"], "完了画面の見出し")
        require(text(containing: "ホームでは、時守しおりが待っています。"), "しおりをホームに引き継ぐ案内")
        let allowNotifications = require(app.buttons["tutorial-allow-notifications"], "通知を受け取るボタン")
        XCTAssertEqual(allowNotifications.label, "お知らせを受け取ってはじめる")
        require(app.buttons["tutorial-skip-notifications"], "通知を後回し")
        snap("tutorial-notifications")
    }

    func testTutorialAppearanceComparison() {
        app.launchArguments.append("--ui-test-tutorial")
        app.launch()
        require(app.buttons["tutorial-start"], "チュートリアルの冒頭").tap()
        require(app.buttons["chara-card-com.charalarm.yui"], "結衣の選択肢", timeout: 30).tap()

        // 見た目を選ぶシートが重なって出る。決めずに閉じたら、キャラも選んだことにしない
        let illustration = require(app.buttons["chara-appearance-illustration"], "イラストの選択肢")
        XCTAssertTrue(illustration.isSelected)
        snap("tutorial-yui-appearance-illustration")
        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(illustration.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tutorial-confirm-character"].isEnabled)

        app.buttons["chara-card-com.charalarm.yui"].tap()
        let vrm = require(app.buttons["chara-appearance-vrm"], "3D の選択肢")
        vrm.tap()
        XCTAssertTrue(vrm.isSelected)
        sleep(1)
        snap("tutorial-yui-appearance-vrm")
        let live2D = app.buttons["chara-appearance-live2d"]
        live2D.tap()
        XCTAssertTrue(live2D.isSelected)
        XCTAssertFalse(vrm.isSelected)
        sleep(1)
        snap("tutorial-yui-appearance-live2d")
        app.buttons["chara-select-confirm"].tap()
        XCTAssertTrue(live2D.waitForNonExistence(timeout: 5))
        snap("tutorial-yui-live2d-selected")

        let startCall = require(app.buttons["tutorial-confirm-character"], "キャラ選択の確定")
        XCTAssertEqual(startCall.label, "このキャラと話す")
        startCall.tap()
        require(app.buttons["age-confirmation-check"], "年齢の確認").tap()
        require(app.buttons["tutorial-accept"], "お試し電話へ").tap()
        let caller = require(app.staticTexts["tutorial-caller"], "選んだ見た目でのお試し着信")
        XCTAssertEqual(caller.label, "井上結衣")
        XCTAssertEqual(caller.value as? String, "Live2D")
        sleep(1)
        snap("tutorial-yui-live2d-incoming")
    }

    /// ようこそ → キャラ選択 → プライバシー → 電話 → アラームと機能 → ATT → 通知。
    private func tourTutorial() {
        snap("01-tutorial-intro")
        app.buttons["tutorial-start"].tap()

        require(app.buttons["chara-card-com.charalarm.yui"], "キャラクター選択", timeout: 30).tap()
        snap("02-tutorial-character")
        // 結衣に見た目が二つ以上あるときは、見た目を選ぶシートが出る。今までどおり 3D で進める
        let vrmCard = app.buttons["chara-appearance-vrm"]
        if vrmCard.waitForExistence(timeout: 5) {
            vrmCard.tap()
            app.buttons["chara-select-confirm"].tap()
        }
        app.buttons["tutorial-confirm-character"].tap()

        let accept = require(app.buttons["tutorial-accept"], "プライバシーの確認")
        XCTAssertFalse(accept.isEnabled, "年齢のチェックの前に同意できます")
        app.buttons["age-confirmation-check"].tap()
        snap("03-tutorial-privacy")
        accept.tap()

        require(app.buttons["answer"], "お試し着信", timeout: 30)
        snap("04-tutorial-incoming")
        app.buttons["answer"].tap()

        let later = app.buttons["tutorial-skip-microphone"].firstMatch
        let next = app.buttons["tutorial-call-next"].firstMatch
        XCTAssertTrue(waitForAny([later, next], timeout: 40))
        if later.exists {
            snap("05-tutorial-permission")
            later.tap()
        }
        require(next, "お試し通話のあと", timeout: 40).tap()

        require(app.staticTexts["朝の電話をセット"], "アラームと機能の案内")
        snap("06-tutorial-alarm-guide")
        app.buttons["tutorial-guide-next"].tap()

        require(app.staticTexts["広告の設定"], "トラッキングの案内")
        snap("07-tutorial-tracking")
        continueThroughTracking()

        require(app.buttons["tutorial-allow-notifications"], "通知の案内")
        snap("08-tutorial-notifications")
        app.buttons["tutorial-allow-notifications"].tap()
        // 通知の許可のダイアログは、登録が終わってから出る（割り込み監視では拾えないことがある）。
        // 登録に時間がかかってもいいよう、ホームと同じだけ待ち、ダイアログが出たら SpringBoard で直接押す。
        // すでに通知を許可している端末ではダイアログは出ず、そのままホームになる
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allowButtons = ["許可", "Allow"].map { springboard.buttons[$0].firstMatch }
        let home = app.buttons["キャラ"].firstMatch
        XCTAssertTrue(waitForAny(allowButtons + [home], timeout: 60), "通知の許可もホームも出ませんでした")
        allowButtons.first { $0.exists }?.tap()
    }

    private func continueThroughTracking() {
        let next = require(app.buttons["tutorial-confirm-tracking"], "iOSのトラッキング設定へ")
        XCTAssertEqual(app.buttons.count, 1)
        next.tap()

        if !app.buttons["tutorial-allow-notifications"].waitForExistence(timeout: 3) {
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let deny = springboard.buttons.containing(NSPredicate(
                format: "label CONTAINS[c] %@ OR label CONTAINS %@", "Not to Track", "トラッキングしない"
            )).firstMatch
            if deny.waitForExistence(timeout: 5) {
                deny.tap()
            }
        }
    }

    /// その画面にしかない要素が出るのを待つ。出なければ失敗にして止める
    @discardableResult
    private func require(_ element: XCUIElement, _ screen: String, timeout: TimeInterval = 10) -> XCUIElement {
        let element = element.firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(screen) に移れませんでした")
        return element
    }

    private func waitForAny(_ elements: [XCUIElement], timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if elements.contains(where: \.exists) {
                return true
            }
            sleep(1)
        }
        return false
    }

    private func text(containing text: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// シートを閉じる（左上の閉じるボタン）
    private func close() {
        require(app.navigationBars.buttons["閉じる"], "閉じるボタン").tap()
        sleep(1)
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
