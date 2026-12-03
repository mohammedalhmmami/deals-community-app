# دليل النشر على VPS — مجتمع التخفيضات والعروض الذكي

> هذا الدليل ينشر المنظومة كاملة (PostgreSQL + PostGIS، Redis، Backend API، لوحة الإدارة)
> على خادم VPS واحد بأمر واحد عبر Docker Compose. اقرأه كاملاً قبل البدء،
> ولا تتجاوز أي خطوة تحمل علامة ⚠️.

---

## 1. المتطلبات

| المتطلب | الحد الأدنى | ملاحظات |
|---|---|---|
| نظام التشغيل | Ubuntu 22.04 LTS أو 24.04 LTS (64-bit) | يعمل أيضاً على Debian 12 |
| المعالج | 2 vCPU | 4 vCPU موصى به عند تجاوز 10 آلاف مستخدم نشط |
| الذاكرة | 4 GB RAM | 2 GB تعمل للتطوير فقط — غير كافية للإنتاج |
| القرص | 40 GB SSD | تنمو قاعدة البيانات والوسائط مع الاستخدام |
| الشبكة | IP عام + نطاق (مثال: `api.deals.example.com` و`admin.deals.example.com`) | النطاق إلزامي لـ SSL |
| Docker | Engine 24+ وCompose v2 | يُثبَّت في الخطوة 2 |
| المنافذ المفتوحة | `22` (SSH)، `80`، `443` | لا تفتح `5432` و`6379` و`3000` للإنترنت إطلاقاً |

### 1.1 حسابات وخدمات خارجية (جهّزها قبل النشر)

1. **مزود رسائل SMS للـ OTP** — أي مزود سعودي (مثل Unifonic أو Twilio): احصل على `OTP_API_KEY`
   وضَعْه في `.env`. في وضع `OTP_PROVIDER=console` تُطبع الرموز في سجل الـ Backend
   (للتطوير فقط — لا تستخدمه في الإنتاج).
2. **تخزين وسائط S3-compatible** — Cloudflare R2 (موصى به: بلا رسوم egress) أو MinIO ذاتي
   أو AWS S3. جهّز `S3_ENDPOINT` و`S3_BUCKET` و`S3_ACCESS_KEY` و`S3_SECRET_KEY`.
3. **Firebase Cloud Messaging** — مشروع Firebase مع `FCM_SERVER_KEY` لإشعارات الجوال.
4. **حساب مدير أول** — يُنشأ بعد النشر من سكربت البذور (الخطوة 5).

---

## 2. تجهيز الخادم

```bash
# 1) تحديث النظام
sudo apt update && sudo apt upgrade -y

# 2) تثبيت Docker Engine + Compose v2 (الطريقة الرسمية)
sudo apt install -y ca-certificates curl gnupg
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt update && sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 3) تحقق
docker --version && docker compose version

# 4) جدار حماية: اسمح بـ SSH وHTTP/HTTPS فقط
sudo ufw allow 22/tcp && sudo ufw allow 80/tcp && sudo ufw allow 443/tcp
sudo ufw --force enable
sudo ufw status
```

---

## 3. جلب الكود وإعداد البيئة

```bash
# 1) استنساخ المشروع
git clone https://github.com/<org>/deals-community-app.git /opt/deals-community-app
cd /opt/deals-community-app

# 2) نسخ متغيرات البيئة وتعبئتها
cp .env.example .env
nano .env
```

### 3.1 قيم `.env` الإلزامية ⚠️

| المتغير | كيف تولّده / تحصل عليه |
|---|---|
| `POSTGRES_PASSWORD` | كلمة مرور عشوائية قوية: `openssl rand -base64 24` |
| `JWT_SECRET` | سر عشوائي ≥ 32 حرفاً: `openssl rand -hex 32` |
| `OTP_API_KEY` | من مزود الـ SMS |
| `S3_*` | من مزود التخزين |
| `FCM_SERVER_KEY` | من وحدة تحكم Firebase |
| `ENABLE_REVIEW_DEMO_DEALS` | اتركها `false` — فعّلها `true` فقط أثناء مراجعة App Store |

> ⚠️ لا تُشغّل الإنتاج أبداً بالقيم الافتراضية `CHANGE_ME_*` الموجودة في `.env.example`.
> من يصل إلى `JWT_SECRET` يستطيع تزوير أي جلسة مدير.

---

## 4. التشغيل الأول

```bash
cd /opt/deals-community-app

# بناء الصور وتشغيل كل الخدمات في الخلفية
docker compose up -d --build

# متابعة الحالة حتى تصبح كل الخدمات healthy (قد تستغرق 1–2 دقيقة أول مرة)
docker compose ps
docker compose logs -f backend   # Ctrl+C للخروج من المتابعة

# تحقق سريع من الصحة
curl -s http://localhost:3000/health
curl -s http://localhost:3000/api/v1/cities | head -c 400
curl -s -o /dev/null -w "admin: %{http_code}\n" http://localhost:3001/
```

**نقاط الوصول بعد التشغيل:**

| الخدمة | داخلياً | عبر النطاق (بعد الخطوة 6) |
|---|---|---|
| Backend API | `http://localhost:3000` | `https://api.deals.example.com` |
| لوحة الإدارة | `http://localhost:3001` | `https://admin.deals.example.com` |

### 4.1 بذر البيانات الأولية

```bash
# ينشئ المدن والأحياء والتصنيفات السعودية + حساب المدير التجريبي
docker compose exec backend npm run db:seed

# حساب المدير الأول (غيّر كلمة المرور فور أول دخول من لوحة الإدارة):
#   الهاتف: 0500000001 — يُرسل رمز OTP حسب مزود الرسائل المُعدّ
```

> إن كان مزود الـ SMS غير معدّ بعد، ضع `OTP_PROVIDER=console` مؤقتاً واقرأ الرمز من:
> `docker compose logs backend | grep -i otp` — ثم أعد الضبط لمزود حقيقي قبل فتح المنصة للمستخدمين.

---

## 5. التحديثات (Deploy) اللاحقة

```bash
cd /opt/deals-community-app
git pull
docker compose up -d --build
docker compose exec backend npm run db:migrate   # إن وُجدت ترحيلات جديدة
docker compose ps                                # تأكد أن الكل healthy
docker image prune -f                            # تنظيف الصور القديمة (اختياري)
```

**قاعدة ذهبية:** لا تنفّذ `docker compose down -v` إطلاقاً — الخيار `-v` يحذف
مجلدات قاعدة البيانات نهائياً. التحديث الآمن هو `up -d --build` فقط.

---

## 6. النطاقات وشهادات SSL (Nginx + Let's Encrypt)

ثبّت Nginx كوكيل عكسي أمام الخدمتين، وأصدر شهادات مجانية:

```bash
sudo apt install -y nginx certbot python3-certbot-nginx
```

أضف سجلّي DNS من نوع `A` يشيران إلى IP الخادم:

- `api.deals.example.com` → IP الخادم
- `admin.deals.example.com` → IP الخادم

ثم أنشئ ملف `/etc/nginx/sites-available/deals`:

```nginx
# Backend API
server {
    listen 80;
    server_name api.deals.example.com;
    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        client_max_body_size 20m;
    }
}

# Admin dashboard
server {
    listen 80;
    server_name admin.deals.example.com;
    location / {
        proxy_pass http://127.0.0.1:3001;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        client_max_body_size 20m;
    }
}
```

```bash
sudo ln -s /etc/nginx/sites-available/deals /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx

# إصدار الشهادات (تتجدد تلقائياً عبر cron المثبّت مع certbot)
sudo certbot --nginx -d api.deals.example.com -d admin.deals.example.com
sudo certbot renew --dry-run   # تحقق من التجديد التلقائي
```

> بعد تفعيل HTTPS حدّث `ADMIN_API_URL` في `.env` إلى `https://api.deals.example.com/api/v1`
> وأعد بناء خدمة `admin` فقط: `docker compose up -d --build admin`.

---

## 7. النسخ الاحتياطي والاستعادة

### 7.1 نسخ احتياطي يومي تلقائي (أضفه إلى cron)

```bash
# أنشئ سكربت النسخ
sudo tee /usr/local/bin/deals-backup.sh > /dev/null <<'EOF'
#!/bin/bash
set -euo pipefail
BACKUP_DIR=/var/backups/deals
mkdir -p "$BACKUP_DIR"
DATE=$(date +%F_%H%M)
cd /opt/deals-community-app
# 1) قاعدة البيانات (PostGIS كاملة)
docker compose exec -T postgres pg_dump -U "${POSTGRES_USER:-deals}" -d "${POSTGRES_DB:-deals}" \
  | gzip > "$BACKUP_DIR/db-$DATE.sql.gz"
# 2) ملفات الوسائط المرفوعة
docker run --rm -v deals-backend-uploads:/data -v "$BACKUP_DIR:/backup" alpine \
  tar czf "/backup/uploads-$DATE.tar.gz" -C /data .
# 3) احتفظ بآخر 14 نسخة فقط
find "$BACKUP_DIR" -type f -mtime +14 -delete
EOF
sudo chmod +x /usr/local/bin/deals-backup.sh

# جدولة يومية 03:00
(crontab -l 2>/dev/null; echo "0 3 * * * /usr/local/bin/deals-backup.sh >> /var/log/deals-backup.log 2>&1") | crontab -
```

### 7.2 نسخ احتياطي يدوي فوري

```bash
docker compose exec -T postgres pg_dump -U deals -d deals | gzip > db-backup-$(date +%F).sql.gz
```

### 7.3 الاستعادة (على خادم نظيف بعد تشغيل الخدمات)

```bash
# أوقف الـ Backend فقط حتى لا يكتب أثناء الاستعادة
docker compose stop backend admin

# استعد قاعدة البيانات
gunzip -c db-backup-YYYY-MM-DD.sql.gz \
  | docker compose exec -T postgres psql -U deals -d deals

# استعد الوسائط
docker run --rm -v deals-backend-uploads:/data -v /var/backups/deals:/backup alpine \
  tar xzf /backup/uploads-YYYY-MM-DD_HHMM.tar.gz -C /data

docker compose start backend admin
docker compose ps
```

> ⚠️ اختبر الاستعادة على خادم تجريبي مرة واحدة على الأقل قبل أن تحتاجها فعلاً.
> نسخة احتياطية لم تُختبَر استعادتها = لا نسخة احتياطية.

### 7.4 نسخة خارج الخادم

انسخ `/var/backups/deals` دورياً إلى تخزين خارجي (S3 / R2 / خادم آخر) عبر `rclone` أو `rsync`:
فقدان الخادم مع نسخه المحلية = فقدان كل شيء.

---

## 8. المراقبة والسجلات

```bash
# حالة الخدمات
docker compose ps

# سجلات حية لخدمة واحدة
docker compose logs -f --tail=200 backend
docker compose logs -f --tail=200 admin

# استخدام الموارد
docker stats --no-stream

# مساحة الأقراص والمجلدات
docker system df
df -h /var/lib/docker
```

**مؤشرات تستدعي التدخل الفوري:**

- حاوية `backend` تعيد التشغيل باستمرار (`Restarting`) — اقرأ سجلها قبل أي إجراء.
- زمن استجابة `/api/v1/deals/nearby` فوق 200ms — راجع فهارس PostGIS (`GIST`) وحجم ذاكرة Postgres.
- امتلاء القرص فوق 80% — نظّف الصور القديمة ووسّع القرص قبل أن تتوقف قاعدة البيانات عن الكتابة.

---

## 9. الأمان التشغيلي (قائمة تحقق قبل فتح المنصة)

- [ ] `POSTGRES_PASSWORD` و`JWT_SECRET` عشوائيان وقويان، وليسا القيمتين الافتراضيتين.
- [ ] المنافذ `5432` و`6379` و`3000` غير مكشوفة للإنترنت (تحقق: `sudo ufw status` + فحص خارجي).
- [ ] HTTPS مفعّل على النطاقين، وشهادة Let's Encrypt تتجدد تلقائياً.
- [ ] `OTP_PROVIDER` مزود SMS حقيقي (وليس `console`).
- [ ] النسخ الاحتياطي اليومي مجدول، وجُرّبت الاستعادة مرة واحدة.
- [ ] حساب المدير الأول محمي، ورمز OTP الأولي غُيّر/أُلغي بعد الإعداد.
- [ ] تحديثات أمان النظام مجدولة (`unattended-upgrades` مفعّلة):
  ```bash
  sudo apt install -y unattended-upgrades
  sudo dpkg-reconfigure -plow unattended-upgrades
  ```
- [ ] سجلات التدقيق في لوحة الإدارة تُراجَع أسبوعياً (قرارات التوثيق والرفض).

---

## 10. استكشاف الأخطاء

| العرض | السبب المحتمل | الحل |
|---|---|---|
| `backend` يبقى `unhealthy` | قاعدة البيانات لم تجهز بعد / خطأ في `DATABASE_URL` | `docker compose logs backend` ثم `docker compose logs postgres`؛ تأكد من `.env` |
| لوحة الإدارة تعرض «تعذّر الاتصال بالخادم» | `NEXT_PUBLIC_API_URL` يشير لعنوان خاطئ | في Docker: `ADMIN_API_URL=http://backend:3000/api/v1` ثم `up -d --build admin` |
| خطأ `401` عند دخول اللوحة | التوكن منتهٍ أو الحساب ليس `admin` | سجّل الخروج والدخول مجدداً؛ تأكد أن دور الحساب `admin` في قاعدة البيانات |
| العروض القريبة لا تظهر | إحداثيات الفروع مفقودة أو فهرس `GIST` غير منشأ | تحقق من الترحيلات: `docker compose exec backend npm run db:migrate` |
| نفاد مساحة القرص | سجلات Docker أو صور قديمة | `docker system prune -a --volumes` — ⚠️ لا تستخدم `--volumes` إلا بعد نسخة احتياطية |
| شهادة SSL لا تتجدد | منفذ 80 مغلق أو Nginx متوقف | `sudo ufw allow 80/tcp && sudo systemctl status nginx` |

---

## 11. إيقاف المنظومة وإزالتها

```bash
# إيقاف مؤقت (تبقى البيانات)
docker compose stop

# إيقاف وحذف الحاويات والشبكة — تبقى المجلدات (البيانات)
docker compose down

# ⚠️ حذف نهائي شامل للبيانات — فقط بعد نسخة احتياطية مؤكدة
docker compose down -v
```
