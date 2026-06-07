# セッション引き継ぎログ

最終更新: 2026-05-30

---

## プロジェクト概要

**Track Record** — 陸上競技（100m/200m/400m）のタイムを記録・分析するFlutterアプリ。

- **Web**: Vercel でデプロイ（GitHub mainブランチに push すると自動デプロイ）
- **Android**: ローカルで `flutter build apk --release` でビルド
- **Backend**: Supabase（PostgreSQL + Auth）
- **ローカルストレージ**: Hive（hive_flutter）
- **ルーティング**: go_router
- **フォント**: google_fonts（NotoSansJP + システムmonospace）

---

## アーキテクチャ

### 動作モード
- **ローカルモード**: Hive のみ。アカウント不要。ブラウザキャッシュ消去でデータ消失リスクあり。
- **Supabaseモード**: クラウド保存。メール/パスワード認証。

モードは `AppStorage.mode`（'local' / 'supabase' / null）で管理。

### 主要ファイル構成
```
lib/
├── main.dart                  # 起動・Supabase初期化（常時実行）
├── app.dart                   # go_router定義・初期ルーティング
├── core/
│   ├── local_storage.dart     # Hive CRUD・モード管理・グラフ設定
│   ├── supabase_client.dart   # Supabase インスタンス
│   ├── theme.dart             # ダークテーマ定義
│   └── wind_correction.dart   # 無風換算ロジック
├── models/
│   ├── time_record.dart       # 記録モデル（formattedTime・windLabel等）
│   └── profile.dart           # Supabaseプロフィールモデル
├── screens/
│   ├── welcome/               # モード選択画面
│   ├── auth/                  # ログイン・新規登録
│   ├── home/                  # ホーム（自己ベスト・年別ベスト・最近の記録）
│   ├── record/                # 記録一覧・記録追加/編集フォーム
│   ├── import/                # JAAFデータ取り込み
│   └── profile/               # プロフィール・統計・設定
└── widgets/
    └── time_chart.dart        # タイム推移グラフ（fl_chart）
```

---

## 今セッションで行った変更

### フェーズ1：バグ修正3件（前セッション）
1. `_loadRecords` に catch ブロック追加（通信エラー時のSnackBar）
2. `currentUser!.id` の force-unwrap を全画面で null チェックに変更
3. Supabase 初期化を `main.dart` に一本化（`welcome_screen` から削除）

### フェーズ2：オフラインファースト実装（途中まで→巻き戻し）
- `AppStorage` に sb_cache / sb_pending の Hive Box を追加
- `SyncService` を新設（pending同期・キャッシュ更新）
- 各画面をキャッシュ即表示→バックグラウンド同期に変更
- **→ 動作が不安定になったため `315d345` 時点に巻き戻し**
- `sync_service.dart` は削除済み（analyzeエラーが残っていたため）

### フェーズ3：公開前バグ修正（現在のmain）

#### クラッシュ系（全修正済み）
- `currentUser!` の force-unwrap → `home_screen` / `record_list_screen` / `profile_screen` / `import_screen` / `record_form_screen` すべてで null チェック＋`/auth`リダイレクトに変更
- `record_form_screen._loadRecord()` の `.single()` に try-catch 追加

#### データバグ（全修正済み）
- Supabaseモードで記録編集時に大会名（`meet_name`）が読み込まれなかった → 修正
- Supabaseモードで記録編集時に `createdAt` が上書きされていた → 修正

#### インフラ（全修正済み）
- `AndroidManifest.xml` に `INTERNET` パーミッション追加（巻き戻しで消えていた）
- Supabase 二重初期化の解消（`main.dart` のみで初期化、`welcome_screen` から削除）
- `sync_service.dart`（未使用・analyzeエラー5件）を削除

---

## 現在のgit状態

```
main ブランチ = origin/main （同期済み）

最新コミット:
701db33 analyzeエラー修正・Android設定・初期化一本化
65934b5 残りのcurrentUser!修正・go_router import追加
9ab9082 バグ修正・公開前クリーンアップ
6e1be64 以前のバージョンに巻き戻し  ← 315d345 時点に戻したコミット
315d345 年別風速表示・除外バッジ削除・日付範囲バグ修正
```

---

## 残っている課題（対応不要or後回し）

| 項目 | 優先度 | 備考 |
|---|---|---|
| リリース用 signing 設定 | Play Store公開時 | 現在 debug signing のまま |
| `.env` のビルド成果物への同梱 | 低 | anon key は公開前提。RLS設定が適切なら実害なし |
| テストがプレースホルダー | 低 | `widget_test.dart` は `expect(true, isTrue)` のみ |
| `flutter analyze` の info 16件 | 低 | error は 0。info は curly_braces 等スタイル系 |
| Android フォント間隔 | 見送り | web と Android でシステムフォントの描画が微妙に違う。許容範囲と判断 |

---

## 環境・デプロイ

- **Flutter**: 3.x系
- **Dart**: ^3.10.1
- **Supabase**: supabase_flutter ^2.8.4
- **Vercel**: GitHub main push で自動デプロイ
- **APK**: `flutter build apk --release` → `build\app\outputs\flutter-apk\app-release.apk`
- **Web**: `flutter build web --no-pub` → `build\web`

### 主要パッケージ
```yaml
supabase_flutter: ^2.8.4
fl_chart: ^0.70.2
go_router: ^14.8.1
intl: ^0.20.2
google_fonts: ^6.2.1
flutter_dotenv: ^5.2.1
hive_flutter: ^1.1.0
```

---

## Supabase テーブル構成（概要）

### `time_records`
| カラム | 型 | 備考 |
|---|---|---|
| id | uuid | PK |
| user_id | uuid | FK → auth.users |
| event | text | '100m' / '200m' / '400m' |
| time_seconds | float8 | タイム（秒） |
| wind_speed | float8 | nullable |
| lane | int4 | nullable（200mのみ） |
| meet_name | text | nullable |
| location | text | nullable |
| notes | text | nullable |
| recorded_at | date | 記録日 |
| created_at | timestamptz | 登録日時 |

### `profiles`
| カラム | 型 | 備考 |
|---|---|---|
| id | uuid | PK = auth.users.id |
| display_name | text | 表示名 |

---

---

## セッション 2026-06-07

### 作業内容：CSV インポート / エクスポート機能の実装

#### 追加パッケージ

| パッケージ | バージョン | 用途 |
|---|---|---|
| file_picker | ^8.1.2 | CSVファイル選択（Web・Android共通） |
| share_plus | ^10.1.2 | エクスポートファイルのシェア（Android） |
| path_provider | ^2.1.5 | 一時ファイル保存先の取得 |

#### 新規ファイル

| ファイル | 概要 |
|---|---|
| `lib/core/csv_service.dart` | CSV エクスポート文字列生成・CSV テキスト解析・カラム自動検出・行→TimeRecord 変換 |
| `lib/core/file_export.dart` | 条件付きエクスポートの export ディレクティブ（プラットフォーム切り替え） |
| `lib/core/file_export_web.dart` | Web: `dart:html` でブラウザダウンロード（BOM付きUTF-8） |
| `lib/core/file_export_io.dart` | Android: `path_provider` + `share_plus` でシェアシート |
| `lib/core/file_export_stub.dart` | コンパイル用スタブ |
| `lib/screens/csv_import/csv_import_screen.dart` | CSV インポート画面（3ステップUI） |

#### 変更ファイル

- `lib/app.dart` : `/csv-import` ルートを追加
- `lib/screens/record/record_list_screen.dart` : AppBar に ⋮ メニュー追加（この種目エクスポート・全種目エクスポート・CSVインポートへのリンク）
- `lib/screens/profile/profile_screen.dart` : アクションリストに「CSVをインポート」「全記録をCSVでエクスポート」エントリを追加
- `android/app/src/main/AndroidManifest.xml` : `GET_CONTENT` / `OPEN_DOCUMENT` intent query を追加

#### CSV インポート画面の仕様（3ステップ）

1. **ファイル選択** : ファイルピッカー（.csv/.txt）またはテキスト貼り付け
2. **カラムマッピング** : 各CSV列をフィールドに割り当てるドロップダウン UI
   - アプリエクスポートCSVは自動検出・自動割り当て
   - 必須列（種目・タイム秒・記録日）が未割り当てだと「解析する」ボタンが無効化
   - 先頭行ヘッダー切り替えスイッチあり
3. **プレビュー** : 新規 / 重複 / エラーの件数チップ＋行リスト
   - 各行にチェックボックス（重複はデフォルト未選択）
   - チェックを外した行はスキップ

#### CSV フォーマット（エクスポート）

```csv
id,event,time_seconds,wind_speed,lane,meet_name,location,notes,recorded_at,created_at
```

- Windows Excel 対応のため BOM 付き UTF-8
- タイムは秒数（`10.54`）。インポート時は `1:00.12` 形式も受け付ける

#### 現在の状態

- `flutter analyze` : エラー 0、info 17件（既存 info と同件数水準）
- ローカルテスト未実施（次ステップ）

#### 残課題

- Play Store 公開時の release signing 設定

---

## セッション 2026-06-07（追加修正）

### CSV インポート改善

- **日付パース強化**: `2025/6/17` など月・日が1桁のケースを修正（`DateTime.parse` はゼロ埋め必須のため手動パースを追加）
- **`event` 正規化**: `100M` など大文字でも受け付けるよう `.toLowerCase()` 追加
- **`lane` 小数対応**: Excel 出力の `4.0` → `int` に変換するよう修正
- **日時文字列対応**: `2025-6-7 10:30:00` など時刻付き文字列の日付部分を正しく抽出
- **エラー理由表示**: プレビュー画面のエラー行に「なぜ失敗したか」を表示（種目無効・タイム形式エラー・日付形式エラー等）
- **Google Drive 対応**: `FileType.custom` → `FileType.any` に変更し Android でクラウドストレージのCSVを選択可能に

### CSV エクスポート改善

- **`id`・`created_at` 列を削除**: ユーザーに不要な内部カラムを除去
- **Web エクスポート**: `file_picker.saveFile` は Web 未実装のため `dart:html` ダウンロード方式に戻す
- **Android ビルド警告抑制**: `build.gradle.kts` に `-Xlint:-options` を追加しプラグイン起因の Java 8 警告を抑制

### UI 修正

- **CSV インポート画面**: カラム設定・プレビューの下部ボタンを `SafeArea` で囲みナビゲーションバーとの重なりを解消
- **ホーム画面**: スクロール最下部で FAB と記録が被る問題を修正（`SizedBox(height: 80)` 追加）

---

---

## セッション 2026-06-07（大規模改修・公開準備）

### アプリ名変更
- **Track Record → スプリント記録**
- UI表示（ウェルカム・ログイン・ホームAppBar）・Androidアプリ名（AndroidManifest）を変更
- サブタイトルも「陸上短距離タイム管理」「陸上短距離タイムを記録・分析する」に統一

### UI・UX改善

#### 設定画面（旧プロフィール画面）
- AppBar・タブラベルを「プロフィール」→「設定」に変更
- タブアイコンを `settings_outlined/settings`（歯車）に変更
- 並び順統一：CSVをインポート → CSVをエクスポート → JAAFデータをインポート → クラウド移行 → ログアウト → 記録を全削除 → アカウントを削除

#### 記録一覧画面
- 400m選択時に無風換算トグルを非表示（400mに風速は適用しないため）
- 右上のプラスボタン削除（FABと重複）
- ソート切り替えボタン追加（新しい順 / 古い順）

#### ホーム画面
- 記録が0件のとき専用の空状態UIを表示（中央にアイコン＋テキスト）
- 空状態の中央ボタン削除（FABのみに統一）

#### 記録フォーム
- 保存ボタンを `SafeArea(top: false)` で囲みAndroidナビゲーションバーとの重なりを解消

#### JAAFインポート画面
- スキップ件数表示の `Row` → `Wrap` でオーバーフロー解消
- 「解析する」押下時にキーボードを自動dismiss
- CSV インポートと同様のチェックボックス行選択UIを追加
- AppBar タイトルを「JAAFデータをインポート」に変更

#### グラフ（time_chart.dart）
- Y軸interval自動計算（範囲に応じて0.1〜5.0）・端ラベルスキップでY軸重なり解消
- X軸ラベルを `SideTitleFitInsideData` で端から内側にシフトし端衝突を解消
- 近似線タッチ時のオレンジハイライト抑制（`getTouchedSpotIndicator`）
- 近似線終端ツールチップ「予測 M/d\ntime」を追加
- ツールチップに風速（括弧書き）を表示、無風換算モード時は非表示
- 自己ベストドットをゴールド（#FFD700）・半径5に変更
- 自己ベストバナー・行ボーダー色もゴールドに統一
- 風速フィルタをホーム画面と統一（≤2.0）
- 無風換算モードでは自己ベストハイライトなし

### 新機能

#### ローカル→クラウド移行（`AuthScreen(migrate: true)`）
- 設定画面に「クラウドに移行」ボタン追加（ローカルモード時のみ表示）
- `/migrate` ルートで `AuthScreen(migrate: true)` を表示
- 新規登録後に既存のローカル記録をSupabaseにbulk insert
- 移行後は自動的にSupabaseモードに切り替え

#### アカウント削除
- 設定画面に「アカウントを削除」ボタン追加（Supabaseモード時のみ）
- `delete_user()` RPC → ON DELETE CASCADE で time_records・profiles を一括削除
- 削除順を RPC先行 に修正（記録/プロフィール消えてAuth残る半端状態を防止）

#### パスワード表示トグル
- ログイン・登録フォームのパスワード欄に目アイコンで表示/非表示切り替え

#### エクスポート改善
- 記録が0件の場合はエクスポートせずSnackBarを表示
- Web版エクスポート時に確認ダイアログを表示

#### CSVインポート
- モバイルブラウザでカメラ/フォト選択になる問題を修正（`FileType.any` → `FileType.custom(['csv','txt'])`）
- クォート内改行を含むCSVが壊れる問題を修正（行split前パース → 文字単位パース）

### 認証・セキュリティ
- 新規登録フォームに警告テキスト追加（確認メールなし・パスワードメモ必須・6文字以上）
- `signUp` 後に `session == null`（メール確認ON）のときエラーで止まるよう修正
- `supabase_schema.sql` に `delete_user()` 関数定義を追加（新環境セットアップ用）

### ウェルカム画面
- ローカルモードの説明文を「デバイスのみに保存。アプリ削除・データ消去でデータも消えます」に変更
- ランドスケープ時のオーバーフロー修正（`LayoutBuilder` + `SingleChildScrollView` + `ConstrainedBox` + `IntrinsicHeight`）

### CSV フォーマット変更
- エクスポート列順を変更: `event, time_seconds, recorded_at, wind_speed, lane, meet_name, location, notes`

### Play Store 公開準備
- リリース署名（keystore）設定完了（`android/key.properties` + `build.gradle.kts`）
- `key.properties` と `.jks` は `.gitignore` 済み（gitにパスワード上がらない）
- AABビルド確認済み（`flutter build appbundle --release`）
- プライバシーポリシー公開済み（GitHub Pages）
- Google Play Developer アカウント登録中（本人確認審査待ち）

---

## 現在のgit状態（2026-06-07時点）

```
最新コミット:
f97d737 バグ修正・UI改善
8ec4132 公開準備・機能改善
```

---

## 新スレッドへの申し送り事項

1. **コードベースは安定している**。クラッシュ系バグは全部修正済み。
2. **Play Store 審査待ち**。Google Play Developer アカウントの本人確認が通り次第、アプリ登録・AABアップロードを進める。
3. **アプリアイコンは未作成**。デフォルトのFlutterアイコンのまま。公開前に差し替えが必要。
4. **Supabase の `delete_user()` RPC は本番環境に適用済み**（schema.sql は参照用）。
5. **オフラインファーストは未実装**。巻き戻し済み。実装するなら改めて設計から。
6. `flutter analyze` はエラー0。
7. **Vercelへの自動デプロイは機能している**。main push で反映される。
