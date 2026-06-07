-- ============================================================
-- Track Record App - Supabase Schema
-- Supabase Dashboard > SQL Editor で実行してください
-- ============================================================

-- 1. プロフィール（Supabase authと連携）
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID REFERENCES auth.users ON DELETE CASCADE PRIMARY KEY,
  username TEXT UNIQUE NOT NULL,
  display_name TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "ユーザーは自分のプロフィールを読み書きできる" ON public.profiles
  FOR ALL USING (auth.uid() = id);

CREATE POLICY "全員がプロフィールを閲覧できる" ON public.profiles
  FOR SELECT USING (true);


-- 2. タイム記録
CREATE TABLE IF NOT EXISTS public.time_records (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users ON DELETE CASCADE NOT NULL,
  event TEXT NOT NULL CHECK (event IN ('100m', '200m', '400m')),
  time_seconds DECIMAL(7,2) NOT NULL,
  wind_speed DECIMAL(4,1),
  lane INTEGER,
  meet_name TEXT,
  location TEXT,
  notes TEXT,
  recorded_at DATE NOT NULL DEFAULT CURRENT_DATE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.time_records ENABLE ROW LEVEL SECURITY;

CREATE POLICY "自分の記録を管理できる" ON public.time_records
  FOR ALL USING (auth.uid() = user_id);

CREATE INDEX idx_time_records_user_event ON public.time_records (user_id, event);
CREATE INDEX idx_time_records_recorded_at ON public.time_records (recorded_at DESC);


-- 3. 認証ユーザー削除RPC（クライアントから呼び出す）
-- Supabase Dashboard > SQL Editor で実行してください
CREATE OR REPLACE FUNCTION delete_user()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = auth
AS $$
BEGIN
  DELETE FROM auth.users WHERE id = auth.uid();
END;
$$;


-- 4. 新規ユーザー登録時にprofilesを自動作成するトリガー（任意）
-- CREATE OR REPLACE FUNCTION public.handle_new_user()
-- RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
-- BEGIN
--   INSERT INTO public.profiles (id, username, display_name)
--   VALUES (NEW.id, split_part(NEW.email, '@', 1), split_part(NEW.email, '@', 1));
--   RETURN NEW;
-- END;
-- $$;
--
-- CREATE TRIGGER on_auth_user_created
--   AFTER INSERT ON auth.users
--   FOR EACH ROW EXECUTE PROCEDURE public.handle_new_user();
