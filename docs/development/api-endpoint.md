# API エンドポイント

アプリが使う API (`application/api`) の一覧です。ルーティングの正は `application/api/main.go`、
リクエスト・レスポンスの形は `application/api/handler/request`・`handler/response` にあります。

## 環境

| 環境 | API | リソース (S3 + CloudFront) |
|---|---|---|
| Development | https://api.charalarm-development.swiswiswift.com | https://resource.charalarm-development.swiswiswift.com |
| Staging | https://api.charalarm-staging.swiswiswift.com | https://resource.charalarm-staging.swiswiswift.com |
| Production | https://api3.charalarm.com | https://resource2.charalarm.com |

## 認証

`🔒` のついたエンドポイントは Basic 認証です。`userID:authToken` (アプリが作った UUID) を Base64 にして送ります。

```sh
API=https://api.charalarm-development.swiswiswift.com
USER_ID=20f0c1cd-9c2a-411a-878c-9bd0bb15dc35
AUTH_TOKEN=038a5e28-15ce-46b4-8f46-4934202faa85
AUTH="Authorization: Basic $(echo -n $USER_ID:$AUTH_TOKEN | base64)"
```

### App Check

アプリは Firebase App Check (中身は App Attest) のトークンを `X-Firebase-AppCheck` ヘッダに付けます。
サーバは Firebase の公開鍵で確かめ、結果をログ (`app check` の `result`) に出します。

- `CHARALARM_APP_CHECK_MODE` が `monitor` なら記録するだけ、`enforce` なら `/chat`・`/tts`・`/weather` で正しいトークンの無いリクエストを 401 で弾く
- `/user/signup` は 4.x のアプリ (トークンを送らない) も呼ぶので、`enforce` でも記録するだけ
- Firebase の公開鍵を取れないなど、サーバ側の問題で確かめられないときは弾かずに通す (`app check unavailable` のログ)

環境ごとの設定 (Terraform の `app_check_mode`):

| 環境 | モード | メモ |
|---|---|---|
| Development | `enforce` | 2026-12-04 から。それまでの記録で、実機からの `/chat`・`/tts`・`/weather` はすべて `ok` だった |
| Staging | `off` | `ios/Config/Staging/GoogleService-Info.plist` の Bundle ID がアプリ (`com.charalarm.staging`) と合っていないので、直してから `monitor` にする |
| Production | `enforce` | 5.0.0 のリリースの Apply から (Vertex AI を使い始めるので最初から弾く)。4.x のアプリは対象の API を呼ばない。リリース前に Firebase (`characteralarm-prd`) で App Attest を登録し、TestFlight で 401 にならないことを確かめる |

記録の見方 (CloudWatch Logs Insights、ロググループ `/aws/lambda/charalarm-api`):

```
filter msg like /app check/
| stats count(*) as n by path, result, reason
```

#### Simulator で使う

Simulator は App Attest を使えないので、デバッグ用の仕組み (`AppCheckDebugProvider`) でトークンを出す。
`enforce` の環境では、登録していない Simulator からの `/chat`・`/tts`・`/weather` は 401 になる (アラームの電話なら録音ボイスに切り替わる)。

1. Simulator でアプリを起動すると、Xcode のコンソールに次のように出る
   `[AppCheckCore][I-GAC004001] App Check debug token: 'XXXXXXXX-XXXX-...'.`
2. Firebase のコンソールで、その環境のプロジェクト → App Check → アプリ → 「デバッグトークンを管理」に登録する
3. アプリを起動し直す

デバッグトークンは秘密の値なので、リポジトリやログ・チャットに残さない。
Simulator を消したりアプリを入れ直したりすると新しいトークンになるので、もう一度登録する。
同じトークンを使い続けたいときは、手元の Xcode のスキームの環境変数 `FIRAAppCheckDebugToken` に登録済みのトークンを入れる (スキームの変更はコミットしない)。

成功・失敗だけを返すエンドポイントは `{"message": "..."}` を返します。認証に失敗すると 401 です。

## 一覧

| メソッド | パス | 認証 | 内容 |
|---|---|---|---|
| GET | /healthcheck | | ヘルスチェック |
| GET | /maintenance | | メンテナンス中か |
| GET | /require | | アプリの必要な最低バージョン |
| POST | /user/signup | | ユーザー登録 |
| POST | /user/withdraw | 🔒 | 退会 |
| GET | /user/info | 🔒 | ユーザーの情報 |
| GET | /alarm/list | 🔒 | アラームの一覧 |
| POST | /alarm/add | 🔒 | アラームを足す |
| POST | /alarm/edit | 🔒 | アラームを変える |
| POST | /alarm/delete | 🔒 | アラームを消す |
| GET | /chara/list | | キャラの一覧 |
| GET | /chara/id/:charaID | | キャラ 1 人 |
| GET | /chara/presets | | 「自分のキャラ」の土台になるキャラ（プリセット） |
| GET | /chara/voices | | 「自分のキャラ」で選べる声の一覧 |
| POST | /push-token/ios/push/add | 🔒 | 通常のプッシュのトークンを登録 |
| POST | /push-token/ios/voip-push/add | 🔒 | VoIP プッシュのトークンを登録 |
| GET | /news/list | | お知らせの一覧 |
| POST | /chat | 🔒 | キャラとの会話 |
| POST | /tts | 🔒 | キャラの声で読み上げ |
| POST | /weather | 🔒 | 地域の今日の天気 (トップに出す) |
| GET | /usage | 🔒 | 今日のおしゃべりの残り (#376) |
| POST | /usage/ad-reward | 🔒 | 広告を見たのでおしゃべりを増やす (development だけ) |
| GET | /webhook/admob-reward | 署名 | AdMob のリワード広告の知らせ (SSV) |
| POST | /contact | 🔒 | 問い合わせ・会話の返事の報告 (運営の Slack に届ける) |
| POST | /webhook/revenuecat | (秘密のヘッダ) | RevenueCat からの課金の通知 |

---

## GET: /healthcheck

```sh
curl $API/healthcheck
```

```json
{ "message": "Healthy!" }
```

## GET: /maintenance

```json
{ "maintenance": false }
```

## GET: /require

```json
{ "iosVersion": "5.0.0" }
```

アプリはこれより古ければアップデートを促します。

---

## POST: /user/signup

`userID`・`authToken` はアプリが作った UUID で、アプリの Keychain に持ちます。登録済みでも成功を返します。

```sh
curl -X POST $API/user/signup -H 'Content-Type: application/json' \
  -d "{\"userID\":\"$USER_ID\",\"authToken\":\"$AUTH_TOKEN\",\"platform\":\"iOS\"}"
```

## POST: /user/withdraw 🔒

プッシュの SNS エンドポイント、そのエンドポイント宛てのアラーム、ユーザーを消します。

```sh
curl -X POST $API/user/withdraw -H "$AUTH"
```

## GET: /user/info 🔒

```sh
curl $API/user/info -H "$AUTH"
```

```json
{
  "userID": "20f0c1cd-9c2a-411a-878c-9bd0bb15dc35",
  "authToken": "03**********************************",
  "platform": "iOS",
  "premiumPlan": false,
  "iOSPlatformInfo": {
    "pushToken": "",
    "pushTokenSNSEndpoint": "",
    "voIPPushToken": "",
    "voIPPushTokenSNSEndpoint": ""
  }
}
```

---

## アラーム

アラームの形です。`hour`・`minute`・曜日は端末の時刻 (現地) で送り、`timeDifference` に UTC からの時差 (時間) を入れます。
サーバは UTC に直して保存し、返すときに現地に戻します ([DynamoDB](dynamodb.md#alarm-table))。

```json
{
  "alarmID": "45cd0ab2-941c-4015-9a0f-d49b2b3fb4a7",
  "userID": "20f0c1cd-9c2a-411a-878c-9bd0bb15dc35",
  "type": "IOS_VOIP_PUSH_NOTIFICATION",
  "enable": true,
  "name": "平日",
  "hour": 7,
  "minute": 30,
  "timeDifference": 9,
  "charaID": "com.charalarm.yui",
  "charaName": "井上結衣",
  "voiceFileName": "",
  "sunday": false,
  "monday": true,
  "tuesday": true,
  "wednesday": true,
  "thursday": true,
  "friday": true,
  "saturday": false,
  "call": { "timeLimit": 60, "schedule": true, "weather": true, "news": false }
}
```

- `type`: `IOS_VOIP_PUSH_NOTIFICATION` (電話) か `IOS_PUSH_NOTIFICATION` (通知)
- `call`: 電話 (AI 会話) の設定。省略するとアプリ共通の設定を使う。`timeLimit` は 30 / 60 / 90 / 120 / 180 秒のどれかで、それ以外は 400

### GET: /alarm/list 🔒

アラームの配列を返します。

### POST: /alarm/add 🔒 ・ POST: /alarm/edit 🔒

```sh
curl -X POST $API/alarm/add -H "$AUTH" -H 'Content-Type: application/json' \
  -d '{"alarm": { ...上のアラーム... }}'
```

### POST: /alarm/delete 🔒

```sh
curl -X POST $API/alarm/delete -H "$AUTH" -H 'Content-Type: application/json' \
  -d '{"alarmID":"45cd0ab2-941c-4015-9a0f-d49b2b3fb4a7"}'
```

---

## GET: /chara/list ・ GET: /chara/id/:charaID

`enable` のキャラを返します (一覧は配列、`/chara/id` は 1 人)。ファイルはリソースの URL で返します。

```json
{
  "charaID": "com.charalarm.yui",
  "enable": true,
  "name": "井上結衣",
  "createdAt": "2023-06-03",
  "updatedAt": "2023-06-14",
  "description": "...",
  "profiles": [{ "title": "声優", "name": "...", "url": "https://..." }],
  "resources": [{ "fileURL": "https://resource.../com.charalarm.yui/thumbnail.png" }],
  "expressions": {
    "normal": { "imageFileURLs": ["https://..."], "voiceFileURLs": ["https://..."] }
  },
  "calls": [{ "message": "...", "voiceFileName": "...", "voiceFileURL": "https://..." }],
  "appearance": { "type": "vrm", "modelFileURL": "https://.../yui.vrm" },
  "appearances": [{ "type": "illustration" }, { "type": "vrm", "modelFileURL": "https://..." }],
  "tapLines": [
    { "language": "ja", "text": "...", "voiceFileURL": "https://...", "when": { "dates": [], "hours": [5, 11], "weekdays": [] } }
  ],
  "conversation": {
    "voiceProvider": "gemini",
    "voicevoxStyleID": 0,
    "languages": ["ja", "en"],
    "openingPrompt": "...",
    "endingPrompt": "...",
    "noInputEndingPrompt": "..."
  }
}
```

- `/chara/list` には、`preset` のキャラ（「自分のキャラ」の土台）は出さない。プリセットは `GET /chara/presets` で同じ形で返す
- `conversation` は会話できるキャラだけ。`voiceProvider` が `voicevox` なら端末で、`gemini` なら `/tts` で声を作る
- `tapLines` はトップでキャラをタップしたときのセリフ。`when` の空の項目は条件にしない

---

## POST: /push-token/ios/push/add 🔒 ・ POST: /push-token/ios/voip-push/add 🔒

トークンを SNS のエンドポイントにして user-table に保存します。

```json
{ "pushToken": "78e1c441fece443abaa519b697b297e1" }
```

## GET: /news/list

アプリの「お知らせ」 (news-table)。話題のニュース (X) はここではなく、リソースの `trend-news/ja.json`・`trend-news/en.json` です。

```json
[{ "newsId": "...", "title": "...", "body": "...", "registeredAt": "2026-11-01T00:00:00Z" }]
```

---

## POST: /chat 🔒

キャラとの会話。人格プロンプトはサーバで付けます。履歴・記憶は端末が持ち、毎回送ります (サーバには保存しない)。

```json
{
  "charaID": "com.charalarm.yui",
  "language": "ja",
  "capabilities": ["calendar.read"],
  "todayEvents": "[{\"title\":\"...\",\"start\":\"09:00\",\"end\":\"10:00\",\"allDay\":false}]",
  "weatherRegion": "13",
  "memory": "...",
  "context": { "now": "2026-11-06T07:30:00+09:00", "timeZone": "Asia/Tokyo" },
  "messages": [
    { "role": "user", "content": "おはよう" }
  ]
}
```

- `language`: 会話の言語。キャラが話せなければキャラの言語になる
- `myChara`: 自分のキャラの場合だけ `{ "name": "好きな名前", "personality": "性格・口調" }` を送れる。有効な会話対応のプリセットに限り、土台の人格を置き換える。名前は空白以外で50文字以内、性格は1,000文字以内（空なら親しみやすい口調）。保存・ログ出力はしない
- `capabilities`: 端末で使える道具 (許可があるものだけ)
- `todayEvents`・`weatherRegion`: 電話の最初のひとことで、設定がオンのときだけ送る。`weatherRegion` は都道府県コード (`01`〜`47`)。天気は WeatherKit から取る
- `messages[].role`: `system` / `user` / `assistant` / `tool`。道具を使ったときは `toolCalls`・`toolCallID` を入れる

```json
{ "type": "message", "message": "おはよう！今日は晴れだって。" }
```

`type` が `toolCall` のときは `calls` に道具の呼び出しが入ります。端末で実行し、結果を `role: tool` で足して呼び直します (`signature` はそのまま返す)。
1 日の回数を超えると 429 です。

## POST: /tts 🔒

キャラの声で読み上げた WAV を返します。声はキャラの設定からサーバが決めます。1 日の文字数を超えると 429 です。

```json
{ "charaID": "com.charalarm.yui", "text": "おはよう！" }
```

自分のキャラは `voiceID` を指定できる。有効な会話対応のプリセットで、`GET /chara/voices` にあるIDだけを受け付ける。見た目の声や話し方は引き継がない。省略時は従来どおりキャラの既定の声を使う。通常キャラに指定すると400。

```json
{ "charaID": "com.charalarm.preset.hinata", "text": "おはよう！", "voiceID": "Kore" }
```

声の一覧は `[{ "id": "Zephyr", "name": "Zephyr", "description": "明るい声 / Bright" }, ...]` の形で返す。試聴にも認証と利用上限が適用される。

## POST: /weather 🔒

地域の今日の天気 (WeatherKit)。アプリのトップに出します。地域は URL に入れるとアクセスログに残るので、ボディで送ります。
サーバは地域ごとに 1 時間キャッシュします。WeatherKit の設定がない環境では 503 です。

```json
{ "region": "13" }
```

```json
{ "region": "13", "conditionCode": "PartlyCloudy", "temperatureMax": 18.2, "temperatureMin": 9.4, "precipitationChance": 0.1 }
```

アプリは `conditionCode` で天気の絵を決めます。画面に出すときは Apple Weather の表記とデータ提供元のページへのリンクを添えます (WeatherKit の利用条件)。

## POST: /contact 🔒

問い合わせと、会話の不適切な返事の報告 (#378) を受けて、運営の Slack に Web API (`chat.postMessage`) で届けます。
Slack の Bot トークンはサーバだけが持ちます (環境変数 `CHARALARM_SLACK_BOT_TOKEN`、SSM)。送り先は `CHARALARM_SLACK_CONTACT_CHANNEL_ID`。どちらかが無ければ 503。
Slack アプリは 1 つ (charalarm-contact) で、権限 (Bot Token Scopes) は `chat:write` だけ。トークンは各環境の SSM (`/charalarm/{dev,staging,production}/slack-bot-token`) に同じ値を置きます。

| 環境 | チャンネル | メッセージの頭 |
|---|---|---|
| development | #contact-charalarm-dev-stg | `[dev]` |
| staging | #contact-charalarm-dev-stg (development と共有) | `[stg]` |
| production | #contact-charalarm (プライベート) | なし |

アプリは送り先のチャンネルに招待しておきます (`/invite @charalarm-contact`)。
App Check は記録だけ。本文・メールアドレス・返事の文はログに出しません。

```json
{
  "kind": "contact",
  "email": "a@example.com",
  "message": "アラームが鳴りません",
  "appVersion": "5.0.0"
}
```

報告のときは `kind` を `report` にし、`charaID` と `reason` (必須)、`reply` (ユーザーが見て送るキャラの返事の文) を入れます。
アプリは通話画面と「今日の予定」の旗のボタンから、いちばん新しいキャラの返事を見せてから送ります。`reason` は `inappropriate` (不適切・不快)・`harmful` (危険・有害)・`incorrect` (まちがった情報)・`other`。`message` はユーザーのひとこと (任意)。

| 項目 | 上限 |
|---|---|
| `message` | 1,000 字 (問い合わせでは必須) |
| `email` | 254 字 |
| `reply` | 600 字 |
| `charaID`・`reason`・`appVersion` | 100 字 |

Slack に送る文は 3,000 字に収めます。ユーザーが書いた部分は `&` `<` `>` を置き換え、`<!channel>` などのメンションや偽のリンクにならないようにしています。リンクの展開もしません。

## GET: /usage 🔒

今日のおしゃべりの残り (#376)。電話の回数で返す。数えていない環境なら `limited: false`。

```json
{"limited": true, "remainingCalls": 2, "dailyCalls": 3, "adRewardsRemaining": 3, "adRewardCalls": 1}
```

## POST: /usage/ad-reward 🔒

広告を見たので、おしゃべりを `adRewardCalls` 回ぶん増やす（1 日 3 回まで）。返すのは `/usage` と同じ形。
**development だけ**（テスト広告では AdMob の知らせが届かないので）。ほかの環境は 403 で、AdMob の知らせで増える。

## GET: /webhook/admob-reward

AdMob のリワード広告の知らせ (SSV のコールバック)。Google の公開鍵で署名を確かめ、`custom_data` が `conversation` の広告だけ、`user_id` の人のおしゃべりを増やす。
同じ `transaction_id` は一度だけ数える。パラメータなし (AdMob の画面で URL を保存するときの確かめ) は 200、署名が合わなければ 400。

## POST: /webhook/revenuecat

RevenueCat からの通知。`Authorization` ヘッダが SSM に置いた秘密の値と合うときだけ受け付け、user-table の `premiumPlan` を更新します。

## 本番のニュース配信を復旧するとき

1. Plan Terraform の production / production-news を確認します。PR に出る限定 plan は、専用のニュース Lambda、イベントルール、旧 URL の証明書と DNS を含みます。`batch-function2` や既存 API の更新が表示されていないことを確認します。
2. `resource.charalarm.com` を他の配信が使っていないか CloudFront の ListDomainConflicts で確認します。この API には、旧 URL をカバーする証明書が関連付いた配信が必要です。旧 URL が DNS に無い場合でも、CloudFront 上に別名が残っていることがあります。
3. 本番を反映するときは、Apply Terraform の production / production-news を選びます。初回のニュース生成は Terraform の処理とは別に、認証設定が反映されたあと `charalarm-trend-news` を `{"job":"trendNews"}` で呼びます。
4. `resource2.charalarm.com` と旧 URL の両方で `trend-news/ja.json` と `trend-news/en.json` の生成日時・件数を確認します。4.x の互換性確認では、本番の `/chara/list` が返すキャラの `thumbnail.png` および `self-introduction.caf` を旧 URL で取得します。
