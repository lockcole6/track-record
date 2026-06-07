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

## 新スレッドへの申し送り事項

1. **コードベースは安定している**。クラッシュ系バグは全部修正済み。
2. **オフラインファーストは未実装**。巻き戻し済み。実装するなら改めて設計から。
3. **Androidビルドは動作確認済み**（Supabase通信・ローカルモード両方）。
4. **Vercelへの自動デプロイは機能している**。main push で反映される。
5. `flutter analyze` はエラー0、info16件（スタイル系）。
