# サブスクリプション（RevenueCat）

iOS は RevenueCat SDK で購入・復元し、`premium` Entitlement の有効状態を表示に使う。
サーバーのプレミアム判定は RevenueCat の Webhook で更新する。
SDK の App User ID は Charalarm のユーザー UUID。App Store の既存購入者は `syncPurchases()` で引き継ぐ。

## 環境ごとの対応

| 環境 | Bundle ID | App Store 商品ID | Webhook URL |
|---|---|---|---|
| Development | `com.swiswiswift.sandbox.charalarm` | `charalarm.development.monthly.subscription` | `https://api.charalarm-development.swiswiswift.com/webhook/revenuecat` |
| Staging | `com.charalarm.staging` | `charalarm.staging.monthly.subscription` | `https://api.charalarm-staging.swiswiswift.com/webhook/revenuecat` |
| Production | `com.swiswiswift.CharacterAlarm` | `charalarm.production.monthly.subscription` | `https://api3.charalarm.com/webhook/revenuecat` |

RevenueCat の既存プロジェクトは「キャラーム -Charalarm-」（`399defe3`）。
同じプロジェクトに環境別の App を接続する場合も、SDK キー・商品・Webhook の送信先をそれぞれの App に合わせる。
Staging と App Store の sandbox は別の概念。TestFlight の購入は Production の Bundle ID でも sandbox になる。

## 接続する順序

1. RevenueCat の Apps で、対象環境の App Store App と Bundle ID を確認する。未登録なら追加する。
2. App Store Connect の In-App Purchase Key を接続し、認証情報の検証結果を確認する。
   秘密鍵はリポジトリに保存しない。App Store Connect API Key は商品をインポートするための別の認証情報。
3. 対象環境の商品を登録・インポートし、Entitlement `premium` に紐付ける。
   Offering を使う場合は対象環境の月額商品をパッケージへ紐付ける。
4. 各 App の Public SDK API Key（`appl_...`）を `ios/project.yml` の対象ターゲットの
   Debug / Release 両方の `REVENUECAT_API_KEY` に設定する。Development のキーを他環境へ流用しない。
5. 環境ごとに Webhook 用 Authorization の値を用意し、各 AWS アカウントの SSM SecureString に保存する。
   アプリ用 Public SDK Key を Webhook 認証に使わない。
6. SSM パラメータが存在することを確認してから、各環境の `module "api"` に
   `revenuecat_webhook_authorization_ssm_parameter_name` を指定し、Terraform の plan / apply を行う。
   共通モジュールには環境変数の設定と SSM 読み取り権限が実装済み。
   SSM に保存した Authorization の値そのものを Terraform のコードへ書かない。
7. Webhook 対応版の API が対象環境にデプロイされていることを確認する。
   Terraform の `image_uri` は `ignore_changes` の対象なので、apply だけでは API イメージは更新されない。
8. RevenueCat の Integrations で環境別 Webhook を設定する。
   URL は上の表、Authorization は SSM に保存した値と完全に同じ文字列を使う。
   例えば `Bearer ...` を使うなら、SSM と RevenueCat の両方に `Bearer ` を含める。
   App フィルターで送信元を該当環境の App に限定する。
   Production App の TestFlight 検証も行うため、sandbox / production イベントの扱いを確認する。
9. RevenueCat のテストイベントが 200 になることを確認する。その後、購入・復元と実際の購読イベントを検証する。

Webhook 認証が空なら API は 503、不一致なら 401 を返す。
テストイベントの 200 だけでは購入連携の完了にはならない。`TEST` イベントではプレミアム状態を変更しない。

2026-11-29 時点の状況:

- RevenueCat の App は Development（`Charalarm Develop`）・Staging（`Charalarm Staging`）・Production（`Charalarm Production`）の 3 つ。
  In-App Purchase Key はどれも同じ鍵（Z9ATHYAHB5）を使う。
- どの App も月額商品を Entitlement `premium` と Offering `default` のパッケージ `$rc_monthly` に紐付け済み。
- Public SDK Key は `ios/project.yml` に設定済み。
- Webhook 用の SSM パラメータは `/charalarm/{dev,staging,production}/revenuecat-webhook-authorization`。
  Terraform にも設定済み（Staging / Production は 5.0 リリースのときに Apply）。
- RevenueCat の Integrations の Webhook は未設定。

## 確認項目

- 対象環境のアプリから月額商品が表示される。
- sandbox 購入後、SDK の `premium` とサーバーの `premiumPlan` がともに有効になる。
- アプリ再起動・購入復元でも状態が維持される。
- 旧 StoreKit 版の購入者が RevenueCat へ移行できる。
- 更新・期限切れのイベントでサーバーの状態が変わる。
- 重複・古いイベントで新しい状態が巻き戻らない（`application/api/service/revenuecat_test.go`）。
- 各環境のイベントが別環境の Webhook に送られない。

購入操作の検証は App Store の sandbox / TestFlight で行う。

## App Store の表示

サブスクリプショングループの内部名は `charalarm-<environment>-subscription-group`、
月額商品の内部名は `charalarm-<environment>-monthly-subscription`。

| 項目 | 日本語 | 英語 |
|---|---|---|
| 商品表示名 | Charalarmプレミアム | Charalarm Premium |
| 商品説明 | Charalarmのプレミアムプランです。 | This is Charalarm's premium plan. |
| グループ表示名 | Charalarm プレミアム | Charalarm Premium |

## 公式資料

- [App Store の接続](https://www.revenuecat.com/docs/projects/connect-a-store)
- [In-App Purchase Key](https://www.revenuecat.com/docs/service-credentials/itunesconnect-app-specific-shared-secret/in-app-purchase-key-configuration)
- [Webhooks](https://www.revenuecat.com/docs/integrations/webhooks)
