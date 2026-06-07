# Track Record アプリ作者向けガイド

このドキュメントは、Track Record を今後自分で保守・公開・改善していくための内部向けメモです。

プログラミング経験はあるけれど、今回 AI を使って一気に作ったため「どこが何をしているか」「公開前に何を確認すべきか」が見えにくい、という前提で書いています。コードの細部よりも、まずアプリ全体の動きと、作者として押さえておくべき判断ポイントを重視しています。

## 1. アプリの概要

Track Record は、陸上短距離の記録を保存・確認・分析する Flutter アプリです。

主な機能は次の通りです。

- 100m / 200m / 400m の記録を追加・編集・削除する
- ホーム画面で自己ベスト、年別ベスト、最近の記録を見る
- 種目別の一覧画面で記録推移をグラフ表示する
- 風速を入力し、100m / 200m について無風換算タイムを表示する
- JAAF の記録データを貼り付けて一括取り込みする
- ローカル保存モードと Supabase 保存モードを選べる

コード上の中心は `TimeRecord` というモデルです。1 件の記録は、種目、タイム、風速、レーン、大会名、場所、メモ、記録日などを持ちます。

## 2. 技術構成

このアプリは Flutter 製です。UI、画面遷移、ローカル保存、Supabase 連携がすべて Flutter/Dart のコード内にあります。

主な依存ライブラリは以下です。

- `go_router`: 画面遷移とリダイレクト制御
- `supabase_flutter`: ログイン、ユーザー管理、クラウド DB 連携
- `hive_flutter`: ローカル保存
- `fl_chart`: タイム推移グラフ
- `intl`: 日付フォーマット
- `google_fonts`: 日本語フォント
- `flutter_dotenv`: `.env` から Supabase 設定を読む

重要なファイルは以下です。

| ファイル | 役割 |
| --- | --- |
| `lib/main.dart` | アプリ起動時の初期化 |
| `lib/app.dart` | ルーティング、ログイン状態による画面振り分け、下部ナビ |
| `lib/core/local_storage.dart` | Hive を使ったローカル保存 |
| `lib/core/supabase_client.dart` | Supabase client を短く呼ぶための getter |
| `lib/models/time_record.dart` | 記録データのモデル |
| `lib/core/wind_correction.dart` | 無風換算タイム計算 |
| `lib/screens/welcome/welcome_screen.dart` | 保存モード選択 |
| `lib/screens/auth/auth_screen.dart` | ログイン・新規登録 |
| `lib/screens/home/home_screen.dart` | ホーム画面 |
| `lib/screens/record/record_list_screen.dart` | 記録一覧とグラフ |
| `lib/screens/record/record_form_screen.dart` | 記録追加・編集 |
| `lib/screens/profile/profile_screen.dart` | プロフィール、統計、全削除、インポート導線 |
| `lib/screens/import/import_screen.dart` | JAAF データ取り込み |
| `lib/widgets/time_chart.dart` | グラフ表示 |
| `supabase_schema.sql` | Supabase 側に作るテーブルと RLS ポリシー |

## 3. 起動時の流れ

アプリは `lib/main.dart` から始まります。

起動時には次の順で処理されます。

1. Flutter の初期化
2. Hive の初期化
3. `.env` の読み込み
4. Supabase の初期化
5. `TrackRecordApp` を起動

現在のコードでは Supabase は常に初期化されます。つまり、ローカルモードだけを使う場合でも `.env` が存在し、`SUPABASE_URL` と `SUPABASE_ANON_KEY` が読める必要があります。

これは設計としてシンプルですが、完全なローカル専用利用も許したい場合は注意が必要です。将来的には「Supabase モードを選んだときだけ初期化する」「`.env` がなくてもローカルモードは起動できる」ようにすると、ローカル利用者に優しくなります。

## 4. 画面遷移の全体像

画面遷移は `lib/app.dart` の `GoRouter` で管理されています。

主なルートは以下です。

| パス | 画面 | 役割 |
| --- | --- | --- |
| `/welcome` | WelcomeScreen | ローカル保存か Supabase 保存かを選ぶ |
| `/auth` | AuthScreen | Supabase のログイン・新規登録 |
| `/home` | HomeScreen | 自己ベスト、年別ベスト、最近の記録 |
| `/records` | RecordListScreen | 種目別の記録一覧とグラフ |
| `/profile` | ProfileScreen | プロフィール、統計、全削除、インポート |
| `/import` | ImportScreen | JAAF データ取り込み |
| `/record/new` | RecordFormScreen | 新規記録追加 |
| `/record/edit/:id` | RecordFormScreen | 既存記録編集 |

`/home`、`/records`、`/profile` は `ShellRoute` の中にあり、下部ナビゲーション付きで表示されます。

`/import`、`/record/new`、`/record/edit/:id` は root navigator 側に出るため、下部ナビとは別の詳細画面として開きます。

### リダイレクトの考え方

`app.dart` の `redirect` では、保存モードとログイン状態を見て移動先を決めています。

- まだ保存モードを選んでいない場合は `/welcome` に戻す
- ローカルモードの場合は認証不要なので `/home` に送る
- Supabase モードの場合は、未ログインなら `/auth`、ログイン済みなら `/home` に送る

この仕組みのおかげで、未ログインのまま `/records` に直接アクセスしても認証画面へ戻されます。

## 5. 保存モード

このアプリには 2 種類の保存モードがあります。

### ローカルモード

ローカルモードでは、データは端末またはブラウザ内の Hive storage に保存されます。

使っている中心ファイルは `lib/core/local_storage.dart` です。

保存されるものは大きく 2 種類です。

- `records`: 記録データ
- `settings`: モード、表示名、グラフ設定など

ローカルモードのメリットは、ログイン不要ですぐ使えることです。

一方で、Web で使う場合はブラウザのデータ削除、キャッシュ削除、別ブラウザ利用などでデータが消えたり見えなくなったりします。公開時にはユーザーにこの性質を伝える必要があります。

### Supabase モード

Supabase モードでは、記録データを Supabase の `time_records` テーブルに保存します。

ユーザー情報は Supabase Auth が管理し、アプリ側ではログイン中のユーザー ID を `user_id` として各記録に紐付けます。

Supabase モードのメリットは、複数端末で同じデータを使えることです。

一方で、ネットワーク接続、Supabase プロジェクトの設定、RLS ポリシー、認証メール設定などが必要になります。

## 6. データモデル

記録データは `lib/models/time_record.dart` の `TimeRecord` クラスで表されます。

主なフィールドは以下です。

| フィールド | 型 | 意味 |
| --- | --- | --- |
| `id` | `String` | 記録 ID |
| `userId` | `String` | 所有ユーザー ID |
| `event` | `String` | `100m` / `200m` / `400m` |
| `timeSeconds` | `double` | 秒単位のタイム |
| `windSpeed` | `double?` | 風速。未入力なら null |
| `lane` | `int?` | レーン。主に 200m の無風換算で使用 |
| `meetName` | `String?` | 大会名 |
| `location` | `String?` | 場所 |
| `notes` | `String?` | メモ |
| `recordedAt` | `DateTime` | 記録日 |
| `createdAt` | `DateTime` | 作成日時 |
| `userDisplayName` | `String?` | 表示名 |

`TimeRecord.fromJson` は、Supabase から返ってきた Map と、ローカル保存から復元した Map の両方を受け取る役割を持っています。

このアプリではタイムは「文字列」ではなく「秒数の double」として保存します。表示時に `formattedTime` で `10.85` や `1:05.23` の形に変換します。

この設計は良いです。比較、ソート、グラフ化、自己ベスト判定が簡単になります。

## 7. Supabase のテーブル構成

`supabase_schema.sql` には、Supabase 側に作るテーブル定義が書かれています。

主なテーブルは 2 つです。

### `profiles`

ユーザーの表示名などを保存します。

主なカラム:

- `id`: Supabase Auth の user id
- `username`: ユーザー名
- `display_name`: 表示名
- `created_at`: 作成日時

### `time_records`

陸上記録を保存します。

主なカラム:

- `id`
- `user_id`
- `event`
- `time_seconds`
- `wind_speed`
- `lane`
- `meet_name`
- `location`
- `notes`
- `recorded_at`
- `created_at`

### RLS について

Supabase では RLS、つまり Row Level Security が非常に重要です。

このアプリでは、各ユーザーが自分の記録だけを操作できるようにする必要があります。`time_records` では `auth.uid() = user_id` を条件にしたポリシーがあります。

公開前には必ず Supabase Dashboard で以下を確認してください。

- `time_records` の RLS が有効か
- `profiles` の RLS が有効か
- 他人の `time_records` を読めないか
- 他人の `time_records` を更新・削除できないか
- anon key だけで想定外のテーブル操作ができないか

フロントエンドのコードはユーザーに見える前提です。Supabase の anon key も、Web アプリやモバイルアプリでは実質公開情報です。したがって「キーを隠す」よりも「RLS で守る」ことが本質です。

## 8. 主要画面の動き

### WelcomeScreen

保存モードを選ぶ画面です。

- ローカルを選ぶと `AppStorage.setMode('local')` して `/home` へ移動
- Supabase を選ぶと `AppStorage.setMode('supabase')` して `/auth` へ移動

保存モードは Hive の settings box に保存されます。

### AuthScreen

Supabase のログイン・新規登録画面です。

ログイン時:

- `supabase.auth.signInWithPassword` を呼ぶ

新規登録時:

- `supabase.auth.signUp` を呼ぶ
- 成功したら `profiles` にユーザー情報を insert する

Supabase のメール認証設定によっては、signUp 直後に session がない場合があります。その場合、登録後すぐ `/home` に行けない設計にする必要が出るかもしれません。

### HomeScreen

ホーム画面では以下を表示します。

- 自己ベスト
- 年別自己ベスト
- 最近の記録 5 件

ローカルモードなら `AppStorage.getRecords()` から読み込みます。

Supabase モードなら `time_records` からログインユーザーの記録を取得します。

自己ベスト判定では、風速 `+2.0m/s` を超える追い風参考記録を除外しています。

### RecordListScreen

種目別の記録一覧とグラフ画面です。

画面上部に 100m / 200m / 400m の切り替えがあります。

主な機能:

- 種目ごとの記録一覧
- 自己ベスト表示
- タイム推移グラフ
- グラフから特定記録を除外
- 実測タイムと無風換算タイムの切り替え
- グラフ期間の保存

グラフ設定は `AppStorage.getChartSettings` / `patchChartSettings` で Hive に保存されます。

### RecordFormScreen

記録追加・編集画面です。

新規追加時は `/record/new`、編集時は `/record/edit/:id` から開きます。

入力項目:

- 種目
- タイム
- 日付
- 風速
- 200m のレーン
- 大会名
- 場所
- メモ

タイム入力は `10.85` のような秒形式と、`1:05.23` のような分:秒形式に対応しています。

保存時は、ローカルモードなら Hive、Supabase モードなら `time_records` に insert/update します。

### ProfileScreen

プロフィールと設定系の画面です。

主な機能:

- 表示名
- 記録数の統計
- JAAF データ取り込み画面への導線
- 全記録削除
- ローカルモード時の表示名変更
- ログアウトまたはモード選択へ戻る

全削除は強い操作なので、今後はより明確な確認 UI を入れても良いです。

### ImportScreen

JAAF の記録データを貼り付けて解析し、まとめて保存する画面です。

流れ:

1. ユーザーが JAAF からコピーしたテキストを貼る
2. `_parseJaaf` が行ごとに解析する
3. 種目、日付、タイム、風速、レーン、大会名を取り出す
4. 既存データと重複するものを除外する
5. プレビューを表示する
6. ユーザーが取り込みを実行する

重複判定は、現在は `event + recorded_at + time_seconds` の組み合わせです。

この仕様だと、同じ日に同じ種目で同じタイムを 2 回出した場合は重複扱いになります。現実的にはまれですが、厳密にしたいなら大会名や風速もキーに含めるとよいです。

## 9. グラフと無風換算

グラフは `lib/widgets/time_chart.dart` の `TimeChart` が担当しています。

記録一覧から渡された `TimeRecord` のリストを日付順に並べ、`fl_chart` の `LineChart` で表示します。

無風換算は `lib/core/wind_correction.dart` で計算しています。

対応種目:

- 100m
- 200m

400m は風速補正対象外として `null` を返します。

200m はレーンを考慮して計算しています。レーン未指定の場合は 4 レーン扱いです。

作者として大事なのは、この計算式の根拠です。公開時に「無風換算」を機能として前面に出すなら、どの式・どの前提・どの精度なのかを README やアプリ内ヘルプに書ける状態にしておくと安心です。

## 10. ローカル保存の仕組み

ローカル保存には Hive を使っています。

`AppStorage.init()` で Hive を初期化し、以下の box を開きます。

- `records`
- `settings`

`records` box には、記録 ID を key、JSON 文字列を value として保存しています。

つまり、保存の流れは以下です。

1. `TimeRecord` を Map に変換
2. `jsonEncode` で文字列化
3. Hive に保存

読み込み時は逆です。

1. Hive から JSON 文字列を読む
2. `jsonDecode` で Map に戻す
3. `TimeRecord.fromJson` でモデルに戻す

この方式はシンプルで扱いやすいです。ただしスキーマ変更には注意が必要です。

たとえば今後 `weather` や `competitionRound` のような新しいフィールドを追加する場合、古い保存データにはそのキーが存在しません。そのため `fromJson` では optional field を安全に扱う必要があります。

## 11. Supabase 保存の仕組み

Supabase モードでは、各画面が直接 Supabase にアクセスしています。

例:

- `HomeScreen`: `time_records` を select
- `RecordListScreen`: 種目別に `time_records` を select
- `RecordFormScreen`: insert / update / delete
- `ProfileScreen`: profile と記録数を取得
- `ImportScreen`: 一括 insert

現状は repository 層や service 層を挟まず、画面から直接 DB 操作しています。

小規模アプリではこれでも動きます。ただし今後機能が増えるなら、次のような層を作ると保守しやすくなります。

- `RecordRepository`
- `ProfileRepository`
- `AuthService`

こうすると、ローカル保存と Supabase 保存の分岐を画面から隠せます。

## 12. エラー処理の考え方

このアプリでは、通信失敗や保存失敗時に `SnackBar` で通知する実装が多いです。

これはモバイルアプリとして自然です。

ただし公開前には以下を確認してください。

- ローディング中にボタンを連打できないか
- 通信失敗時に画面が固まらないか
- Supabase session が切れたときに `/auth` へ戻れるか
- 入力値が不正なときに保存されないか
- 削除失敗時に UI だけ消えたように見えないか

特に Supabase はネットワーク前提なので、機内モード、低速回線、セッション期限切れを試す価値があります。

## 13. 現在の注意点

ここは公開前に作者として把握しておくべき点です。

### `flutter analyze` は info が残っている

前回確認時点では、error は消えていますが info は残っています。

代表例:

- `unnecessary_underscores`
- `curly_braces_in_flow_control_structures`
- `non_constant_identifier_names`

アプリが即壊れるものではありませんが、CI で警告ゼロを要求するなら解消が必要です。

### Android release signing が debug のまま

`android/app/build.gradle.kts` の release build が debug signing を使っています。

ストア公開するなら、これは必ず正式な release signing に変更してください。

### `.env` を assets に含めている

`pubspec.yaml` で `.env` を assets に含めています。

Supabase anon key は公開される前提で扱うものですが、`.env` に余計な秘密情報を入れてはいけません。

入れてよいもの:

- Supabase URL
- Supabase anon key

入れてはいけないもの:

- Supabase service role key
- 管理者用 API key
- 秘密のパスワード
- 個人用 token

### Supabase の数値型は `num` として扱うのが安全

`TimeRecord.fromJson` では `time_seconds` や `wind_speed` を `num` として受けて `toDouble()` しています。これは良いです。

一方、編集画面の一部では Supabase から返る値を `as double` している箇所があります。

Supabase から `int` や `num` として返る可能性を考えると、`(data['time_seconds'] as num).toDouble()` のようにした方が安全です。

### テストはまだ実質的ではない

`test/widget_test.dart` は placeholder です。

つまり、テストが通っても「アプリの主要機能が壊れていない」とは言えません。

最低限ほしいテスト:

- タイム文字列の parse
- `TimeRecord.fromJson`
- JAAF 取り込み parser
- 風速補正
- ローカル保存の save/get/delete

UI テストより先に、純粋なロジックの unit test から増やすのがおすすめです。

## 14. 公開前チェックリスト

### 共通

- `flutter analyze` を実行する
- `flutter test` を実行する
- 実機またはブラウザで一通り操作する
- 新規記録を追加できる
- 記録を編集できる
- 記録を削除できる
- 全削除できる
- 100m / 200m / 400m の表示が崩れない
- グラフが表示される
- 記録が 0 件の状態で落ちない
- 日本語が文字化けしていない

### ローカルモード

- 初回起動でローカルモードを選べる
- ローカル保存した記録が再起動後も残る
- 表示名を変更できる
- ブラウザデータ削除時にデータが消えることを理解している

### Supabase モード

- 新規登録できる
- ログインできる
- ログアウトできる
- 自分の記録だけ見える
- 他人の記録が見えない
- RLS が有効
- `.env` に service role key が入っていない
- Supabase のメール認証設定が想定通り

### Android

- `android.permission.INTERNET` がある
- `applicationId` が公開用の一意な ID になっている
- release signing が debug key ではない
- アプリアイコンとアプリ名が公開用になっている
- `versionCode` と `versionName` を更新できる

### Web

- `.env` の扱いを理解している
- Supabase anon key が公開されても RLS で守られている
- ブラウザのローカル保存が消える可能性を説明できる
- スマホ幅で UI が崩れない

## 15. 今後改善するなら

優先度順に考えるなら、以下がおすすめです。

1. Android release signing を正式設定にする
2. `.env` には公開してよい値だけ入れる運用を明文化する
3. `as double` を `as num` に寄せる
4. 文字化けしているコメントや表示文言を UTF-8 で整理する
5. JAAF parser をテスト可能な別ファイルへ切り出す
6. `RecordRepository` を作ってローカル/Supabase の分岐を集約する
7. unit test を追加する
8. Supabase の RLS を実際に別ユーザーで検証する
9. アプリ内に簡単なヘルプや注意書きを追加する
10. エクスポート機能を追加する

## 16. AI で作ったコードを保守するときの見方

AI で作ったコードは、一見動いていても、作者が意図を把握していない部分が残りがちです。

見る順番としては、細かい Widget より先に以下を押さえるのが大事です。

1. データはどこに保存されるか
2. どの画面がそのデータを作るか
3. どの画面がそのデータを読むか
4. 認証が必要な操作はどれか
5. ユーザーごとのデータ分離はどこで保証されるか
6. 失敗したときにどう戻るか

このアプリの場合、最重要ポイントは次の 3 つです。

- `TimeRecord` がデータの中心
- `AppStorage` と Supabase が保存先
- `GoRouter` がモードとログイン状態で画面を振り分ける

この 3 つを理解しておけば、かなり安心して改修できます。

## 17. よくある変更と触る場所

### 新しい種目を追加したい

触る可能性が高い場所:

- `supabase_schema.sql` の `event` CHECK
- `HomeScreen` の events
- `RecordListScreen` の event tabs
- `RecordFormScreen` の `_events`
- `ImportScreen` の parser
- `wind_correction.dart` の補正対応有無

### 記録に新しい項目を追加したい

触る可能性が高い場所:

- `TimeRecord`
- `AppStorage._toMap`
- `TimeRecord.fromJson`
- `supabase_schema.sql`
- `RecordFormScreen`
- `HomeScreen` / `RecordListScreen` の表示
- `ImportScreen` の取り込み処理

### 保存方式を整理したい

まず repository 層を作るのがおすすめです。

例:

- `abstract class RecordRepository`
- `LocalRecordRepository`
- `SupabaseRecordRepository`

画面側は repository だけを呼び、ローカルか Supabase かを意識しない形にすると、将来の変更が楽になります。

## 18. 最後に

今のコードは、小さな個人アプリとしてはかなり素直な構造です。

一方で、公開するなら「動く」だけでなく、次の点を作者が説明できる状態にしておく必要があります。

- データはどこに保存されるのか
- ユーザーごとの分離はどう守っているのか
- `.env` と Supabase key の扱いは安全か
- Android の署名や package name は公開用か
- ローカル保存データが消える条件は何か
- 無風換算の根拠は何か

このドキュメントを読みながら `lib/main.dart`、`lib/app.dart`、`lib/core/local_storage.dart`、`lib/models/time_record.dart`、`supabase_schema.sql` の順に追うと、アプリ全体の輪郭が掴みやすいはずです。
