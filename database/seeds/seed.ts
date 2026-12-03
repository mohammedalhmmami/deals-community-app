/**
 * Seed runner — مجتمع التخفيضات والعروض الذكي
 * يشغّل database/migrations/001_init.sql ثم 002_advanced.sql ثم database/seeds/seed.sql،
 * يحدّث كلمات مرور الحسابات التجريبية (Demo1234!)،
 * ويدرج عرضي المراجعة (Cupertino / Mountain View) فقط عند
 * ENABLE_REVIEW_DEMO_DEALS=true.
 * التشغيل: npm run seed   (من backend/) أو  npx tsx ../../database/seeds/seed.ts
 */
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Client } from 'pg';
import bcrypt from 'bcryptjs';

const __dirname = dirname(fileURLToPath(import.meta.url));
const DATABASE_URL =
  process.env.DATABASE_URL ?? 'postgres://deals:deals@localhost:5432/deals';
const REVIEW_DEALS = process.env.ENABLE_REVIEW_DEMO_DEALS === 'true';

const REVIEW_DEALS_SQL = `
INSERT INTO cities (id, name_ar, name_en, center_point) VALUES
('22222222-2222-2222-2222-222222222209','كوبرتينو','Cupertino', ST_GeogFromText('SRID=4326;POINT(-122.0322 37.3230)')),
('22222222-2222-2222-2222-222222222210','ماونتن فيو','Mountain View', ST_GeogFromText('SRID=4326;POINT(-122.0838 37.3861)'))
ON CONFLICT (id) DO NOTHING;
INSERT INTO districts (id, city_id, name_ar, name_en, center_point) VALUES
('33333333-3333-3333-3333-333333333314','22222222-2222-2222-2222-222222222209','وسط كوبرتينو','Downtown Cupertino', ST_GeogFromText('SRID=4326;POINT(-122.0322 37.3230)')),
('33333333-3333-3333-3333-333333333315','22222222-2222-2222-2222-222222222210','وسط ماونتن فيو','Downtown Mountain View', ST_GeogFromText('SRID=4326;POINT(-122.0838 37.3861)'))
ON CONFLICT (id) DO NOTHING;
INSERT INTO store_branches (id, store_id, branch_name_ar, city_id, district_id, street_name_ar, formatted_address, location, working_hours) VALUES
('66666666-6666-6666-6666-666666666611','55555555-5555-5555-5555-555555555502','فرع المراجعة — كوبرتينو','22222222-2222-2222-2222-222222222209','33333333-3333-3333-3333-333333333314','Stevens Creek Blvd','Stevens Creek Blvd, Cupertino, CA', ST_GeogFromText('SRID=4326;POINT(-122.0322 37.3230)'), '{"daily":"07:00-23:00"}'::jsonb),
('66666666-6666-6666-6666-666666666612','55555555-5555-5555-5555-555555555503','فرع المراجعة — ماونتن فيو','22222222-2222-2222-2222-222222222210','33333333-3333-3333-3333-333333333315','Castro St','Castro St, Mountain View, CA', ST_GeogFromText('SRID=4326;POINT(-122.0838 37.3861)'), '{"daily":"10:00-22:00"}'::jsonb)
ON CONFLICT (id) DO NOTHING;
INSERT INTO deals (id, store_id, created_by_user_id, category_id, title_ar, description_ar, terms_ar, deal_type, original_price, discounted_price, discount_percentage, promo_code, qr_barcode_value, tags, status, is_featured, starts_at, expires_at) VALUES
('77777777-7777-7777-7777-777777777721','55555555-5555-5555-5555-555555555502','44444444-4444-4444-4444-444444444402','11111111-1111-1111-1111-111111111101','عرض المراجعة — قهوة مختصة 50%','عرض تجريبي لمنطقة مراجعة App Store فقط.','عرض تجريبي للمراجعة فقط.','in_store',10.00,5.00,50,NULL,'REVIEW-7721','[]'::jsonb,'active',true,NOW() - INTERVAL '1 day', NOW() + INTERVAL '30 days'),
('77777777-7777-7777-7777-777777777722','55555555-5555-5555-5555-555555555503','44444444-4444-4444-4444-444444444402','11111111-1111-1111-1111-111111111102','عرض المراجعة — إكسسوارات 20%','عرض تجريبي لمنطقة مراجعة App Store فقط.','عرض تجريبي للمراجعة فقط.','in_store',50.00,40.00,20,'REVIEW20','REVIEW-7722','[]'::jsonb,'active',false,NOW() - INTERVAL '1 day', NOW() + INTERVAL '30 days')
ON CONFLICT (id) DO NOTHING;
INSERT INTO deal_branches (deal_id, branch_id) VALUES
('77777777-7777-7777-7777-777777777721','66666666-6666-6666-6666-666666666611'),
('77777777-7777-7777-7777-777777777722','66666666-6666-6666-6666-666666666612')
ON CONFLICT DO NOTHING;
`;

async function main(): Promise<void> {
  const client = new Client({ connectionString: DATABASE_URL });
  await client.connect();
  try {
    const migration = readFileSync(join(__dirname, '..', 'migrations', '001_init.sql'), 'utf8');
    const migration2 = readFileSync(join(__dirname, '..', 'migrations', '002_advanced.sql'), 'utf8');
    const seed = readFileSync(join(__dirname, 'seed.sql'), 'utf8');
    await client.query(migration);
    console.log('[seed] migration 001 applied');
    await client.query(migration2);
    console.log('[seed] migration 002 (advanced) applied');
    await client.query(seed);
    console.log('[seed] seed.sql applied (8 cities, 13 districts, 8 categories, 20 deals)');
    const hash = await bcrypt.hash('Demo1234!', 10);
    await client.query(
      `UPDATE users SET password_hash = $1 WHERE id IN
       ('44444444-4444-4444-4444-444444444401','44444444-4444-4444-4444-444444444402','44444444-4444-4444-4444-444444444403')`,
      [hash],
    );
    console.log('[seed] demo passwords set (Demo1234!)');
    if (REVIEW_DEALS) {
      await client.query(REVIEW_DEALS_SQL);
      console.log('[seed] review demo deals inserted (Cupertino + Mountain View)');
    } else {
      console.log('[seed] review demo deals skipped (ENABLE_REVIEW_DEMO_DEALS != true)');
    }
    const counts = await client.query(
      `SELECT (SELECT count(*) FROM cities) AS cities,
              (SELECT count(*) FROM deals WHERE status='active') AS active_deals,
              (SELECT count(*) FROM users) AS users`,
    );
    console.log('[seed] counts:', counts.rows[0]);
  } finally {
    await client.end();
  }
}

main().catch((err: unknown) => {
  console.error('[seed] failed:', err instanceof Error ? err.message : err);
  process.exit(1);
});
