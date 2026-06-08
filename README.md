# スプリント記録

陸上短距離（100m / 200m / 400m）のタイムを記録・管理・分析する Web / Android アプリ。

**Web 版：https://sprint-record.vercel.app/**

---

## 機能

- **タイム記録** — 種目・日付・風速・レーン・大会名などを記録
- **グラフ表示** — タイム推移グラフ・近似線・自己ベストのハイライト
- **無風換算** — 風速補正によるタイムを自動計算（100m / 200m）
- **自己ベスト管理** — 風速 2.0m/s 以下のみを対象に自動判定
- **年別ベスト** — 年ごとの自己ベスト一覧
- **CSV インポート / エクスポート** — 他アプリからのデータ移行や Excel 管理に対応
- **JAAF データ取り込み** — 日本陸連マイページからコピーして一括インポート
- **クラウド / ローカル対応** — アカウント登録なしでもすぐ使える

---

## 技術スタック

| | |
|---|---|
| フレームワーク | Flutter (Web / Android) |
| バックエンド | Supabase (PostgreSQL + Auth) |
| ローカルストレージ | Hive |
| ルーティング | go_router |
| グラフ | fl_chart |
| デプロイ | Vercel (Web) |

---

## 開発環境のセットアップ

```bash
# 依存パッケージのインストール
flutter pub get

# .env ファイルを作成（Supabase の URL と anon key を設定）
cp .env.example .env

# Web で起動
flutter run -d chrome

# Android で起動
flutter run -d android
```

### .env

```
SUPABASE_URL=your_supabase_url
SUPABASE_ANON_KEY=your_supabase_anon_key
```

---

## Supabase セットアップ

`supabase_schema.sql` を Supabase の SQL Editor で実行してください。
