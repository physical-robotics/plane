# ops/: chạy Plane của Physical Robotics, build từ chính repo này

Plane Community Edition v1.5.1. Người dùng (~50) truy cập qua Cloudflare Tunnel + Cloudflare Access tại https://plane.physicalrobotics.dev
Mọi image của Plane được build từ checkout hiện tại của repo. Postgres/Valkey/RabbitMQ/MinIO dùng image gốc.

| File | Vai trò |
|---|---|
| ../deployments/cli/community/docker-compose.yml | compose deploy gốc có sẵn trong repo (không sửa) |
| docker-compose.company.yml | build từ source, tối ưu tốc độ, proxy chỉ mở trên 127.0.0.1 |
| web.Caddyfile, admin.Caddyfile | rate limit 6000/phút (cả công ty chung 1 IP), nén zstd, cache asset |
| plane.sh | lệnh duy nhất để gọi docker compose: build, up -d, ps, logs... |
| backup.sh / restore.sh | backup (pg_dump + uploads + plane.env) / restore vào stack TRỐNG |
| install-docker.sh, docker-daemon.json | cài Docker và xoay vòng log |

`~/penguin/plane.env` nằm NGOÀI repo (chmod 600). Không in nội dung, không commit, không đổi các secret:
SECRET_KEY, LIVE_SERVER_SECRET_KEY, POSTGRES_*, RABBITMQ_*, AWS_* (MinIO). Đổi secret là không đọc được dữ liệu cũ.

## Quy tắc cho agent
- KHÔNG BAO GIỜ chạy `ops/plane.sh down -v` với project `plane`: lệnh này xoá database thật.
- Không push hoặc đổi branch mặc định trên GitHub khi người dùng chưa đồng ý.
- Không cài service cloudflared bằng token: người dùng tự làm ở bước cắt chuyển.
- Thao tác cần sudo thì hỏi người dùng trước.

## Phần A: chuẩn bị máy mới (người dùng vẫn đang dùng máy cũ)
1. Kiểm tra: Ubuntu 24.04, `nproc` (8), `free -g` (16), `df -h ~ /var/lib/docker` phải là ổ cố định (không dùng ổ temp /mnt hoặc nvme ephemeral).
2. Git (repo ~/penguin/plane, origin = physical-robotics/plane):
   git remote add upstream https://github.com/makeplane/plane.git 2>/dev/null; git fetch upstream --tags
   git switch -c company/main v1.5.1      # ĐÚNG bản v1.5.1: build từ preview/main sẽ nâng cấp DB và không quay lại máy cũ được
   (copy thư mục ops/ từ kit vào gốc repo)
   git add ops && git commit -m "ops: build-from-source deploy, perf overlay, backup/restore"
   → hỏi người dùng trước khi `git push -u origin company/main`
3. Đặt env:  install -m 600 <kit>/plane.env ~/penguin/plane.env   (đã chỉnh sẵn cho 8 vCPU: GUNICORN_WORKERS=6, WORKER_REPLICAS=1)
4. Nếu chưa có Docker: ops/install-docker.sh (sudo), sau đó logout rồi login lại. Nếu RAM ≤ 16 GB, thêm 8 GB swap:
   sudo fallocate -l 8G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile && echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
5. Build (lần đầu 20-30 phút, phần lớn là pnpm tải thư viện; các lần sau tận dụng cache):  ops/plane.sh build
6. Chạy thử stack TRỐNG rồi xoá:
   PLANE_PROJECT=plane-smoke ops/plane.sh up -d ; sleep 60
   PLANE_PROJECT=plane-smoke ops/plane.sh ps -a        # migrator "Exited (0)", web/admin/space "healthy"
   curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/ /god-mode/ (phải 200)
   PLANE_PROJECT=plane-smoke ops/plane.sh down -v       # chỉ xoá project plane-smoke
7. sudo mkdir -p /srv/backups/plane && sudo chown $USER /srv/backups/plane
8. Cài gói cloudflared (CHƯA cài service):
   curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg | sudo tee /usr/share/keyrings/cloudflare-main.gpg >/dev/null
   echo 'deb [signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared any main' | sudo tee /etc/apt/sources.list.d/cloudflared.list
   sudo apt-get update && sudo apt-get install -y cloudflared
9. Báo người dùng: "Phần A xong".

## Phần B: cắt chuyển (ngoài giờ, khoảng 15 phút, phối hợp với máy cũ)
1. MÁY CŨ: ~/penguin/plane-deploy/src/export-old.sh  → tạo /srv/backups/plane/<giờ>/
2. Copy thư mục đó sang máy mới tại /srv/backups/plane-migration/<giờ>/ (NGOÀI /srv/backups/plane: backup.sh xoá thư mục cũ hơn 14 ngày ở đó)
3. MÁY MỚI: ops/restore.sh /srv/backups/plane-migration/<giờ>   (lỗi giữa chừng thì sửa nguyên nhân rồi chạy lại: DB vẫn trống)
   kiểm tra: ops/plane.sh ps -a ; curl 127.0.0.1:8080 (200) ; số workspace/user/project/issue khớp với máy cũ
4. NGƯỜI DÙNG: sudo cloudflared service install <TOKEN>  (token cũ, giữ nguyên domain/Access/Google OAuth)
5. MÁY CŨ, ngay sau đó: sudo systemctl disable --now cloudflared
6. Kiểm tra qua domain: đăng nhập Google, mở file đính kèm cũ, upload file mới, gửi email thử trong god-mode.
7. Cài backup:  crontab -e →  15 2 * * * $HOME/penguin/plane/ops/backup.sh >> $HOME/plane-backup.log 2>&1
   Tốt nhất có thêm bản off-site (Azure Blob/rclone).

## Phát triển về sau
- Làm trên branch tách từ company/main → merge → `ops/backup.sh` → `ops/plane.sh build && ops/plane.sh up -d`
- web.Caddyfile/admin.Caddyfile được mount vào container: sửa xong phải `ops/plane.sh up -d --force-recreate web admin`
- Image được gắn tag theo `git describe` (vd v1.5.1-4-gab12cd). Muốn quay lại: `PLANE_TAG=<tag cũ> ops/plane.sh up -d`
  (chỉ an toàn nếu bản mới không có migration DB; nếu có thì restore từ backup)
- Nâng cấp: `git fetch upstream --tags && git merge v1.x.y` (compose gốc tự cập nhật theo) → build → backup → up.
- Hạn chế sửa model/migration gốc; nếu cần thêm bảng thì tạo Django app riêng.
- Môi trường dev (pnpm dev, docker-compose-local.yml) dùng port khác, không bao giờ trỏ vào DB thật.
- AGPL-3.0: giữ source đã sửa sẵn cho người dùng nội bộ.
