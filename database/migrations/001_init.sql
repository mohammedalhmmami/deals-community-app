-- ============================================================
-- مجتمع التخفيضات والعروض الذكي — Migration 001
-- PostgreSQL 16 + PostGIS
-- ينشئ كل الجداول الـ 15 + الفهارس المكانية + CHECKs + triggers
-- التشغيل: psql "$DATABASE_URL" -f database/migrations/001_init.sql
-- ============================================================
BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS postgis;

-- ---------- ENUMs ----------
DO $$ BEGIN CREATE TYPE user_role AS ENUM ('shopper','merchant','admin'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE verification_status AS ENUM ('pending','verified','rejected'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE deal_type AS ENUM ('in_store','online','both'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE deal_status AS ENUM ('draft','pending_review','active','paused','expired','rejected'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE vote_type AS ENUM ('valid','expired_or_fake'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE coupon_action AS ENUM ('copied','redeemed'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE alert_type AS ENUM ('keyword','store','category'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE report_target AS ENUM ('deal','comment','store'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE report_reason AS ENUM ('expired','fake_discount','spam','inappropriate','wrong_location'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE report_status AS ENUM ('open','resolved','dismissed'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE package_type AS ENUM ('featured_pin','geo_push_boost','category_push','monthly_pro'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE payment_source AS ENUM ('apple_iap','google_iap','web_portal','admin_grant'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE promotion_status AS ENUM ('active','expired','cancelled'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- ---------- 1. users ----------
CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name VARCHAR(200) NOT NULL,
  email VARCHAR(320) UNIQUE,
  phone VARCHAR(20) UNIQUE,
  apple_id VARCHAR(255) UNIQUE,
  google_id VARCHAR(255) UNIQUE,
  password_hash VARCHAR(255),
  role user_role NOT NULL DEFAULT 'shopper',
  avatar_url TEXT,
  preferred_city_id UUID,
  preferred_district_id UUID,
  interests JSONB NOT NULL DEFAULT '[]'::jsonb,
  points_balance INT NOT NULL DEFAULT 0 CHECK (points_balance >= 0),
  referral_code VARCHAR(20) UNIQUE,
  referred_by UUID REFERENCES users(id) ON DELETE SET NULL,
  is_verified BOOLEAN NOT NULL DEFAULT FALSE,
  is_banned BOOLEAN NOT NULL DEFAULT FALSE,
  blocked_user_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
  deleted_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (email IS NOT NULL OR phone IS NOT NULL OR apple_id IS NOT NULL OR google_id IS NOT NULL),
  CHECK (referred_by IS NULL OR referred_by <> id)
);
CREATE INDEX IF NOT EXISTS idx_users_referral_code ON users(referral_code);
CREATE INDEX IF NOT EXISTS idx_users_role ON users(role);
CREATE INDEX IF NOT EXISTS idx_users_deleted_at ON users(deleted_at) WHERE deleted_at IS NULL;

-- ---------- 2. user_notification_settings ----------
CREATE TABLE IF NOT EXISTS user_notification_settings (
  user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  geo_alerts_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  geo_radius_meters INT NOT NULL DEFAULT 1000 CHECK (geo_radius_meters BETWEEN 100 AND 50000),
  max_daily_geo_pushes INT NOT NULL DEFAULT 3 CHECK (max_daily_geo_pushes BETWEEN 0 AND 10),
  quiet_hours_start TIME NOT NULL DEFAULT '23:00',
  quiet_hours_end TIME NOT NULL DEFAULT '08:00',
  enabled_category_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
  fcm_tokens JSONB NOT NULL DEFAULT '[]'::jsonb,
  last_geo_push_at TIMESTAMPTZ,
  daily_geo_push_count INT NOT NULL DEFAULT 0 CHECK (daily_geo_push_count >= 0),
  daily_geo_push_date DATE,
  last_geo_push_store_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- 3. cities & districts ----------
CREATE TABLE IF NOT EXISTS cities (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name_ar VARCHAR(100) NOT NULL,
  name_en VARCHAR(100) NOT NULL,
  center_point GEOGRAPHY(Point, 4326) NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_cities_center_gist ON cities USING GIST (center_point);
CREATE INDEX IF NOT EXISTS idx_cities_active ON cities(is_active);

CREATE TABLE IF NOT EXISTS districts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  city_id UUID NOT NULL REFERENCES cities(id) ON DELETE CASCADE,
  name_ar VARCHAR(100) NOT NULL,
  name_en VARCHAR(100) NOT NULL,
  center_point GEOGRAPHY(Point, 4326) NOT NULL,
  boundary GEOGRAPHY(Polygon, 4326),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_districts_city ON districts(city_id);
CREATE INDEX IF NOT EXISTS idx_districts_center_gist ON districts USING GIST (center_point);
CREATE INDEX IF NOT EXISTS idx_districts_boundary_gist ON districts USING GIST (boundary);

-- FKs from users to cities/districts (deferred to avoid ordering issues)
DO $$ BEGIN
  ALTER TABLE users ADD CONSTRAINT fk_users_city FOREIGN KEY (preferred_city_id) REFERENCES cities(id) ON DELETE SET NULL;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  ALTER TABLE users ADD CONSTRAINT fk_users_district FOREIGN KEY (preferred_district_id) REFERENCES districts(id) ON DELETE SET NULL;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- ---------- 4. categories ----------
CREATE TABLE IF NOT EXISTS categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name_ar VARCHAR(100) NOT NULL,
  name_en VARCHAR(100) NOT NULL,
  icon_name VARCHAR(100) NOT NULL DEFAULT 'tag',
  color_hex VARCHAR(7) NOT NULL DEFAULT '#E11D48' CHECK (color_hex ~ '^#[0-9A-Fa-f]{6}$'),
  sort_order INT NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_categories_sort ON categories(sort_order);

-- ---------- 5. stores ----------
CREATE TABLE IF NOT EXISTS stores (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name_ar VARCHAR(200) NOT NULL,
  name_en VARCHAR(200),
  slug VARCHAR(220) UNIQUE NOT NULL,
  logo_url TEXT,
  cover_url TEXT,
  bio_ar TEXT,
  category_id UUID REFERENCES categories(id) ON DELETE SET NULL,
  website_url TEXT,
  instagram_handle VARCHAR(100),
  tiktok_handle VARCHAR(100),
  snapchat_handle VARCHAR(100),
  whatsapp_number VARCHAR(20),
  verification_status verification_status NOT NULL DEFAULT 'pending',
  badges JSONB NOT NULL DEFAULT '[]'::jsonb,
  credibility_score NUMERIC(3,2) NOT NULL DEFAULT 5.00 CHECK (credibility_score BETWEEN 0 AND 5),
  total_deals_count INT NOT NULL DEFAULT 0 CHECK (total_deals_count >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_stores_owner ON stores(owner_user_id);
CREATE INDEX IF NOT EXISTS idx_stores_category ON stores(category_id);
CREATE INDEX IF NOT EXISTS idx_stores_verification ON stores(verification_status);
CREATE INDEX IF NOT EXISTS idx_stores_slug ON stores(slug);

-- ---------- 6. store_branches ----------
CREATE TABLE IF NOT EXISTS store_branches (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  branch_name_ar VARCHAR(200) NOT NULL,
  city_id UUID REFERENCES cities(id) ON DELETE SET NULL,
  district_id UUID REFERENCES districts(id) ON DELETE SET NULL,
  street_name_ar VARCHAR(300),
  formatted_address TEXT,
  location GEOGRAPHY(Point, 4326) NOT NULL,
  working_hours JSONB NOT NULL DEFAULT '{}'::jsonb,
  phone VARCHAR(20),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_branches_store ON store_branches(store_id);
CREATE INDEX IF NOT EXISTS idx_branches_city ON store_branches(city_id);
CREATE INDEX IF NOT EXISTS idx_branches_district ON store_branches(district_id);
CREATE INDEX IF NOT EXISTS idx_branches_location_gist ON store_branches USING GIST (location);

-- ---------- 7. deals ----------
CREATE TABLE IF NOT EXISTS deals (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  created_by_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  category_id UUID REFERENCES categories(id) ON DELETE SET NULL,
  title_ar VARCHAR(300) NOT NULL,
  description_ar TEXT NOT NULL DEFAULT '',
  terms_ar TEXT NOT NULL DEFAULT '',
  images JSONB NOT NULL DEFAULT '[]'::jsonb,
  deal_type deal_type NOT NULL DEFAULT 'in_store',
  original_price NUMERIC(10,2) CHECK (original_price IS NULL OR original_price > 0),
  discounted_price NUMERIC(10,2) CHECK (discounted_price IS NULL OR discounted_price > 0),
  discount_percentage INT NOT NULL DEFAULT 0 CHECK (discount_percentage BETWEEN 0 AND 100),
  promo_code VARCHAR(50),
  qr_barcode_value VARCHAR(200),
  external_url TEXT,
  applies_to_all_branches BOOLEAN NOT NULL DEFAULT TRUE,
  tags JSONB NOT NULL DEFAULT '[]'::jsonb,
  status deal_status NOT NULL DEFAULT 'draft',
  is_featured BOOLEAN NOT NULL DEFAULT FALSE,
  featured_until TIMESTAMPTZ,
  geo_push_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  geo_push_radius_meters INT NOT NULL DEFAULT 1000 CHECK (geo_push_radius_meters BETWEEN 100 AND 50000),
  geo_push_until TIMESTAMPTZ,
  starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ NOT NULL,
  views_count INT NOT NULL DEFAULT 0 CHECK (views_count >= 0),
  code_copies_count INT NOT NULL DEFAULT 0 CHECK (code_copies_count >= 0),
  map_clicks_count INT NOT NULL DEFAULT 0 CHECK (map_clicks_count >= 0),
  external_clicks_count INT NOT NULL DEFAULT 0 CHECK (external_clicks_count >= 0),
  valid_votes_count INT NOT NULL DEFAULT 0 CHECK (valid_votes_count >= 0),
  expired_votes_count INT NOT NULL DEFAULT 0 CHECK (expired_votes_count >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (discounted_price IS NULL OR original_price IS NULL OR discounted_price < original_price),
  CHECK (expires_at > starts_at),
  CHECK (discounted_price IS NULL OR original_price IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS idx_deals_store ON deals(store_id);
CREATE INDEX IF NOT EXISTS idx_deals_category ON deals(category_id);
CREATE INDEX IF NOT EXISTS idx_deals_status ON deals(status);
CREATE INDEX IF NOT EXISTS idx_deals_status_expires ON deals(status, expires_at);
CREATE INDEX IF NOT EXISTS idx_deals_featured ON deals(is_featured, featured_until) WHERE is_featured = TRUE;
CREATE INDEX IF NOT EXISTS idx_deals_geo_push ON deals(geo_push_enabled, geo_push_until) WHERE geo_push_enabled = TRUE;
CREATE INDEX IF NOT EXISTS idx_deals_created ON deals(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_deals_discount ON deals(discount_percentage DESC);
CREATE INDEX IF NOT EXISTS idx_deals_search_trgm ON deals USING GIN (to_tsvector('arabic', title_ar || ' ' || description_ar));

-- ---------- 8. deal_branches ----------
CREATE TABLE IF NOT EXISTS deal_branches (
  deal_id UUID NOT NULL REFERENCES deals(id) ON DELETE CASCADE,
  branch_id UUID NOT NULL REFERENCES store_branches(id) ON DELETE CASCADE,
  PRIMARY KEY (deal_id, branch_id)
);
CREATE INDEX IF NOT EXISTS idx_deal_branches_branch ON deal_branches(branch_id);

-- ---------- 9. deal_votes ----------
CREATE TABLE IF NOT EXISTS deal_votes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  deal_id UUID NOT NULL REFERENCES deals(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  vote_type vote_type NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (deal_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_votes_deal ON deal_votes(deal_id);
CREATE INDEX IF NOT EXISTS idx_votes_user ON deal_votes(user_id);

-- ---------- 10. deal_comments ----------
CREATE TABLE IF NOT EXISTS deal_comments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  deal_id UUID NOT NULL REFERENCES deals(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  content TEXT NOT NULL CHECK (char_length(content) BETWEEN 1 AND 2000),
  is_hidden BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_comments_deal ON deal_comments(deal_id, created_at DESC);

-- ---------- 11. saved_deals & user_coupon_history ----------
CREATE TABLE IF NOT EXISTS saved_deals (
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  deal_id UUID NOT NULL REFERENCES deals(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, deal_id)
);
CREATE INDEX IF NOT EXISTS idx_saved_deal ON saved_deals(deal_id);

CREATE TABLE IF NOT EXISTS user_coupon_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  deal_id UUID NOT NULL REFERENCES deals(id) ON DELETE CASCADE,
  action_type coupon_action NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_coupon_user ON user_coupon_history(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_coupon_deal ON user_coupon_history(deal_id);

-- ---------- 12. smart_alerts ----------
CREATE TABLE IF NOT EXISTS smart_alerts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  alert_type alert_type NOT NULL,
  keyword VARCHAR(200),
  target_id UUID,
  min_discount_percentage INT CHECK (min_discount_percentage IS NULL OR (min_discount_percentage BETWEEN 0 AND 100)),
  city_id UUID REFERENCES cities(id) ON DELETE SET NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (alert_type <> 'keyword' OR keyword IS NOT NULL),
  CHECK (alert_type = 'keyword' OR target_id IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS idx_alerts_user ON smart_alerts(user_id);
CREATE INDEX IF NOT EXISTS idx_alerts_active ON smart_alerts(is_active);

-- ---------- 13. store_followers ----------
CREATE TABLE IF NOT EXISTS store_followers (
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  store_id UUID NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, store_id)
);
CREATE INDEX IF NOT EXISTS idx_followers_store ON store_followers(store_id);

-- ---------- 14. reports ----------
CREATE TABLE IF NOT EXISTS reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  target_type report_target NOT NULL,
  target_id UUID NOT NULL,
  reason report_reason NOT NULL,
  notes TEXT,
  status report_status NOT NULL DEFAULT 'open',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  resolved_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_reports_status ON reports(status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_reports_target ON reports(target_type, target_id);

-- ---------- 15. promotion_packages, merchant_promotions, affiliate_marketers ----------
CREATE TABLE IF NOT EXISTS promotion_packages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name_ar VARCHAR(200) NOT NULL,
  type package_type NOT NULL,
  duration_hours INT NOT NULL CHECK (duration_hours > 0),
  price_sar NUMERIC(10,2) NOT NULL CHECK (price_sar >= 0),
  apple_product_id VARCHAR(200),
  google_product_id VARCHAR(200),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS merchant_promotions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  deal_id UUID REFERENCES deals(id) ON DELETE CASCADE,
  package_id UUID NOT NULL REFERENCES promotion_packages(id) ON DELETE RESTRICT,
  payment_source payment_source NOT NULL,
  transaction_ref VARCHAR(300),
  starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ends_at TIMESTAMPTZ NOT NULL,
  status promotion_status NOT NULL DEFAULT 'active',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (ends_at > starts_at)
);
CREATE INDEX IF NOT EXISTS idx_promos_store ON merchant_promotions(store_id);
CREATE INDEX IF NOT EXISTS idx_promos_deal ON merchant_promotions(deal_id);
CREATE INDEX IF NOT EXISTS idx_promos_active ON merchant_promotions(status, ends_at);

CREATE TABLE IF NOT EXISTS affiliate_marketers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  referral_code VARCHAR(20) UNIQUE NOT NULL,
  commission_rate NUMERIC(5,4) NOT NULL DEFAULT 0.1000 CHECK (commission_rate BETWEEN 0 AND 1),
  total_stores_referred INT NOT NULL DEFAULT 0 CHECK (total_stores_referred >= 0),
  total_earnings_sar NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (total_earnings_sar >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------- Geo-push dedupe log (7-day store-level dedupe) ----------
CREATE TABLE IF NOT EXISTS geo_push_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  store_id UUID NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  deal_id UUID REFERENCES deals(id) ON DELETE CASCADE,
  pushed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_geo_push_log_user_store ON geo_push_log(user_id, store_id, pushed_at DESC);

-- ---------- updated_at trigger ----------
CREATE OR REPLACE FUNCTION set_updated_at() RETURNS TRIGGER AS $$
BEGIN NEW.updated_at = NOW(); RETURN NEW; END;
$$ LANGUAGE plpgsql;
DROP TRIGGER IF EXISTS trg_users_updated ON users;
CREATE TRIGGER trg_users_updated BEFORE UPDATE ON users FOR EACH ROW EXECUTE FUNCTION set_updated_at();
DROP TRIGGER IF EXISTS trg_stores_updated ON stores;
CREATE TRIGGER trg_stores_updated BEFORE UPDATE ON stores FOR EACH ROW EXECUTE FUNCTION set_updated_at();
DROP TRIGGER IF EXISTS trg_branches_updated ON store_branches;
CREATE TRIGGER trg_branches_updated BEFORE UPDATE ON store_branches FOR EACH ROW EXECUTE FUNCTION set_updated_at();
DROP TRIGGER IF EXISTS trg_deals_updated ON deals;
CREATE TRIGGER trg_deals_updated BEFORE UPDATE ON deals FOR EACH ROW EXECUTE FUNCTION set_updated_at();
DROP TRIGGER IF EXISTS trg_comments_updated ON deal_comments;
CREATE TRIGGER trg_comments_updated BEFORE UPDATE ON deal_comments FOR EACH ROW EXECUTE FUNCTION set_updated_at();
DROP TRIGGER IF EXISTS trg_notif_updated ON user_notification_settings;
CREATE TRIGGER trg_notif_updated BEFORE UPDATE ON user_notification_settings FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ---------- Vote counters trigger (keeps deals.valid/expired_votes_count in sync) ----------
CREATE OR REPLACE FUNCTION sync_deal_vote_counts() RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.vote_type = 'valid' THEN UPDATE deals SET valid_votes_count = valid_votes_count + 1 WHERE id = NEW.deal_id;
    ELSE UPDATE deals SET expired_votes_count = expired_votes_count + 1 WHERE id = NEW.deal_id; END IF;
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    IF OLD.vote_type <> NEW.vote_type THEN
      IF NEW.vote_type = 'valid' THEN
        UPDATE deals SET valid_votes_count = valid_votes_count + 1, expired_votes_count = GREATEST(expired_votes_count - 1, 0) WHERE id = NEW.deal_id;
      ELSE
        UPDATE deals SET expired_votes_count = expired_votes_count + 1, valid_votes_count = GREATEST(valid_votes_count - 1, 0) WHERE id = NEW.deal_id;
      END IF;
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.vote_type = 'valid' THEN UPDATE deals SET valid_votes_count = GREATEST(valid_votes_count - 1, 0) WHERE id = OLD.deal_id;
    ELSE UPDATE deals SET expired_votes_count = GREATEST(expired_votes_count - 1, 0) WHERE id = OLD.deal_id; END IF;
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql;
DROP TRIGGER IF EXISTS trg_sync_vote_counts ON deal_votes;
CREATE TRIGGER trg_sync_vote_counts AFTER INSERT OR UPDATE OR DELETE ON deal_votes
  FOR EACH ROW EXECUTE FUNCTION sync_deal_vote_counts();

-- ---------- Store total_deals_count trigger ----------
CREATE OR REPLACE FUNCTION sync_store_deal_count() RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN UPDATE stores SET total_deals_count = total_deals_count + 1 WHERE id = NEW.store_id; RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN UPDATE stores SET total_deals_count = GREATEST(total_deals_count - 1, 0) WHERE id = OLD.store_id; RETURN OLD;
  END IF; RETURN NULL;
END;
$$ LANGUAGE plpgsql;
DROP TRIGGER IF EXISTS trg_sync_store_deal_count ON deals;
CREATE TRIGGER trg_sync_store_deal_count AFTER INSERT OR DELETE ON deals
  FOR EACH ROW EXECUTE FUNCTION sync_store_deal_count();

COMMIT;
