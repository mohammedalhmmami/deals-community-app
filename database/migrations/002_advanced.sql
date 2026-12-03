-- ============================================================
-- مجتمع التخفيضات والعروض الذكي — Migration 002 (المزايا المتقدمة)
-- PostgreSQL 16 + PostGIS
-- سجل أسعار + تنبيهات انخفاض سعر + مجموعات + نقاط ومكافآت
-- + تقييم متاجر بالنجوم + إحصاءات يومية للعروض
-- التشغيل: psql "$DATABASE_URL" -f database/migrations/002_advanced.sql
-- (بعد 001_init.sql — كل الجداول IF NOT EXISTS وآمنة لإعادة التشغيل)
-- ============================================================
BEGIN;

-- ---------- 1. سجل أسعار العروض ----------
-- صف لكل سعر مسجّل: يُكتب عند إنشاء العرض، وعند كل تغيير للسعر،
-- ويلتقطه عامل اللقطات الدوري (priceDropWorker) كل 6 ساعات.
CREATE TABLE IF NOT EXISTS price_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  deal_id UUID NOT NULL REFERENCES deals(id) ON DELETE CASCADE,
  discounted_price NUMERIC(10,2),
  original_price NUMERIC(10,2),
  discount_percentage INT CHECK (discount_percentage IS NULL OR (discount_percentage BETWEEN 0 AND 100)),
  source VARCHAR(20) NOT NULL DEFAULT 'deal_update'
    CHECK (source IN ('deal_create', 'deal_update', 'snapshot')),
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_price_history_deal ON price_history(deal_id, recorded_at DESC);
CREATE INDEX IF NOT EXISTS idx_price_history_recorded ON price_history(recorded_at DESC);

-- ---------- 2. تنبيهات انخفاض السعر ----------
-- تنبيه واحد مفعّل لكل مستخدم+عرض؛ يُطلق عند تحقق أي شرط:
-- السعر الجديد <= target_price، أو نسبة الانخفاض >= min_drop_percent.
CREATE TABLE IF NOT EXISTS price_drop_alerts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  deal_id UUID NOT NULL REFERENCES deals(id) ON DELETE CASCADE,
  target_price NUMERIC(10,2) CHECK (target_price IS NULL OR target_price > 0),
  min_drop_percent INT CHECK (min_drop_percent IS NULL OR (min_drop_percent BETWEEN 1 AND 99)),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  last_notified_at TIMESTAMPTZ,
  last_notified_price NUMERIC(10,2),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, deal_id),
  CHECK (target_price IS NOT NULL OR min_drop_percent IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS idx_price_drop_deal ON price_drop_alerts(deal_id) WHERE is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_price_drop_user ON price_drop_alerts(user_id);

-- ---------- 3. المجموعات (قوائم المستخدم) ----------
CREATE TABLE IF NOT EXISTS collections (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name_ar VARCHAR(200) NOT NULL CHECK (char_length(name_ar) BETWEEN 1 AND 200),
  description TEXT,
  is_public BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_collections_user ON collections(user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS collection_deals (
  collection_id UUID NOT NULL REFERENCES collections(id) ON DELETE CASCADE,
  deal_id UUID NOT NULL REFERENCES deals(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (collection_id, deal_id)
);
CREATE INDEX IF NOT EXISTS idx_collection_deals_deal ON collection_deals(deal_id);

-- ---------- 4. سجل النقاط والمكافآت ----------
-- dedupe_key يمنع النقاط المكررة والسبام على مستوى قاعدة البيانات:
-- 'vote:<deal_id>' تصويت صحيح أول +5 · 'save:<deal_id>' حفظ أول +2
-- 'share:<deal_id>' مشاركة أولى +3 · 'review:<store_id>' تقييم أول +10
-- 'price_drop:<deal_id>' تنبيه انخفاض سعر فعّال +2 (مرة واحدة لكل عرض)
-- UNIQUE(user_id, dedupe_key) + ON CONFLICT DO NOTHING يجعل المنح ذرياً.
CREATE TABLE IF NOT EXISTS points_ledger (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  deal_id UUID REFERENCES deals(id) ON DELETE SET NULL,
  store_id UUID REFERENCES stores(id) ON DELETE SET NULL,
  action_type VARCHAR(20) NOT NULL
    CHECK (action_type IN ('vote_valid', 'save', 'share', 'review', 'price_drop')),
  points INT NOT NULL CHECK (points > 0),
  dedupe_key VARCHAR(120) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, dedupe_key)
);
CREATE INDEX IF NOT EXISTS idx_points_user ON points_ledger(user_id, created_at DESC);

-- ---------- 5. تقييم المتاجر بالنجوم (مع صور) ----------
-- تقييم واحد لكل مستخدم+متجر (upsert للتعديل)؛ متوسط التقييمات
-- يعيد حساب credibility_score تلقائياً عبر الـ trigger أدناه.
CREATE TABLE IF NOT EXISTS store_reviews (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  rating INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
  content TEXT CHECK (content IS NULL OR char_length(content) <= 2000),
  photos JSONB NOT NULL DEFAULT '[]'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (store_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_reviews_store ON store_reviews(store_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_reviews_user ON store_reviews(user_id);

-- ---------- 6. إحصاءات يومية للعروض (لمنحنى التاجر) ----------
-- لقطة يومية واحدة لكل عرض من العدادات التراكمية؛ المنحنى = الفرق
-- اليومي بين اللقطات، فلا يُبنى من أي تقدير.
CREATE TABLE IF NOT EXISTS deal_daily_stats (
  deal_id UUID NOT NULL REFERENCES deals(id) ON DELETE CASCADE,
  stat_date DATE NOT NULL DEFAULT CURRENT_DATE,
  views_count INT NOT NULL DEFAULT 0 CHECK (views_count >= 0),
  code_copies_count INT NOT NULL DEFAULT 0 CHECK (code_copies_count >= 0),
  map_clicks_count INT NOT NULL DEFAULT 0 CHECK (map_clicks_count >= 0),
  external_clicks_count INT NOT NULL DEFAULT 0 CHECK (external_clicks_count >= 0),
  PRIMARY KEY (deal_id, stat_date)
);
CREATE INDEX IF NOT EXISTS idx_daily_stats_date ON deal_daily_stats(stat_date);

-- ---------- Triggers ----------
-- updated_at للمجموعات والتقييمات وتنبيهات السعر (الدالة من 001).
DROP TRIGGER IF EXISTS trg_collections_updated ON collections;
CREATE TRIGGER trg_collections_updated BEFORE UPDATE ON collections FOR EACH ROW EXECUTE FUNCTION set_updated_at();
DROP TRIGGER IF EXISTS trg_reviews_updated ON store_reviews;
CREATE TRIGGER trg_reviews_updated BEFORE UPDATE ON store_reviews FOR EACH ROW EXECUTE FUNCTION set_updated_at();
DROP TRIGGER IF EXISTS trg_price_drop_updated ON price_drop_alerts;
CREATE TRIGGER trg_price_drop_updated BEFORE UPDATE ON price_drop_alerts FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- إعادة حساب مصداقية المتجر = متوسط تقييماته (مقرب لخانتين، 0-5).
-- إن لم تبقَ تقييمات يعود إلى 5.00 (القيمة الافتراضية للمتجر الجديد).
CREATE OR REPLACE FUNCTION sync_store_credibility() RETURNS TRIGGER AS $$
BEGIN
  UPDATE stores SET credibility_score = (
    SELECT COALESCE(ROUND(AVG(rating)::numeric, 2), 5.00)
    FROM store_reviews
    WHERE store_id = COALESCE(NEW.store_id, OLD.store_id)
  ) WHERE id = COALESCE(NEW.store_id, OLD.store_id);
  RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql;
DROP TRIGGER IF EXISTS trg_sync_store_credibility ON store_reviews;
CREATE TRIGGER trg_sync_store_credibility AFTER INSERT OR UPDATE OR DELETE ON store_reviews
  FOR EACH ROW EXECUTE FUNCTION sync_store_credibility();

COMMIT;
