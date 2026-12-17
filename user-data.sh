#!/bin/bash
# First-boot setup for shreevexa.pp.ua (runs once as root, log below)
exec > /var/log/shreevexa-setup.log 2>&1
set -x
export DEBIAN_FRONTEND=noninteractive
D=shreevexa.pp.ua
until curl -sfm5 -o /dev/null http://ports.ubuntu.com/; do sleep 5; done
if [ ! -f /swapfile ]; then
fallocate -l 2G /swapfile; chmod 600 /swapfile; mkswap /swapfile; swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi
cat > /etc/ssh/sshd_config.d/00-shreevexa.conf <<'X'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
X11Forwarding no
MaxAuthTries 4
X
sshd -t && systemctl restart ssh
for p in 80 443; do iptables -I INPUT -p tcp --dport $p -m conntrack --ctstate NEW -j ACCEPT; done
netfilter-persistent save
A="apt-get -y -o DPkg::Lock::Timeout=600 -o Dpkg::Options::=--force-confold"
$A update
$A install nginx certbot python3-certbot-nginx fail2ban unattended-upgrades git rsync
mkdir -p /var/www/shreevexa
echo 'PCFkb2N0eXBlIGh0bWw+CjxodG1sIGxhbmc9ImVuIj4KPGhlYWQ+CjxtZXRhIGNoYXJzZXQ9InV0Zi04Ij4KPG1ldGEgbmFtZT0idmlld3BvcnQiIGNvbnRlbnQ9IndpZHRoPWRldmljZS13aWR0aCwgaW5pdGlhbC1zY2FsZT0xIj4KPHRpdGxlPlNocmVldmV4YSBUZWNobm9sb2dpZXMgfCBDb21pbmcgc29vbjwvdGl0bGU+CjxtZXRhIG5hbWU9ImRlc2NyaXB0aW9uIiBjb250ZW50PSJTaHJlZXZleGEgVGVjaG5vbG9naWVzLiBFbmdpbmVlcmluZyB0aGUgRnV0dXJlLiBPdXIgbmV3IHdlYnNpdGUgaXMgY29taW5nIHNvb24uIj4KPG1ldGEgbmFtZT0idGhlbWUtY29sb3IiIGNvbnRlbnQ9IiMwQTBGMUMiPgo8bGluayByZWw9InByZWNvbm5lY3QiIGhyZWY9Imh0dHBzOi8vZm9udHMuZ29vZ2xlYXBpcy5jb20iPgo8bGluayByZWw9InByZWNvbm5lY3QiIGhyZWY9Imh0dHBzOi8vZm9udHMuZ3N0YXRpYy5jb20iIGNyb3Nzb3JpZ2luPgo8bGluayByZWw9InN0eWxlc2hlZXQiIGhyZWY9Imh0dHBzOi8vZm9udHMuZ29vZ2xlYXBpcy5jb20vY3NzMj9mYW1pbHk9UG9wcGluczp3Z2h0QDUwMDs2MDAmZmFtaWx5PVJhbGV3YXk6d2dodEA1MDAmZGlzcGxheT1zd2FwIj4KPHN0eWxlPgoqe2JveC1zaXppbmc6Ym9yZGVyLWJveDttYXJnaW46MH0KYm9keXttaW4taGVpZ2h0OjEwMHZoO21pbi1oZWlnaHQ6MTAwc3ZoO2Rpc3BsYXk6ZmxleDtmbGV4LWRpcmVjdGlvbjpjb2x1bW47anVzdGlmeS1jb250ZW50OnNwYWNlLWJldHdlZW47cGFkZGluZzpjbGFtcCgyNHB4LDV2dyw2NHB4KTtiYWNrZ3JvdW5kOiMwQTBGMUM7Y29sb3I6I0YyRjRGNztmb250OjUwMCAxOHB4LzEuNiBSYWxld2F5LHN5c3RlbS11aSxzYW5zLXNlcmlmfQoubmFtZXtmb250OjYwMCAyMHB4LzEuMyBQb3BwaW5zLHN5c3RlbS11aSxzYW5zLXNlcmlmfQpoMXtmb250OjYwMCBjbGFtcCg1MnB4LDEydncsMTY4cHgpLzEgUG9wcGlucyxzeXN0ZW0tdWksc2Fucy1zZXJpZjtsZXR0ZXItc3BhY2luZzotLjAzZW19Ci5saW5le2hlaWdodDo0cHg7bWFyZ2luOmNsYW1wKDI0cHgsNHZ3LDQ4cHgpIDA7YmFja2dyb3VuZDpsaW5lYXItZ3JhZGllbnQoOTBkZWcsIzBENkVGRCwjMDBDMkNCKTt0cmFuc2Zvcm0tb3JpZ2luOmxlZnQ7YW5pbWF0aW9uOmRyYXcgMS40cyBjdWJpYy1iZXppZXIoLjIsLjcsLjIsMSkgYm90aH0KLmxlYWR7bWF4LXdpZHRoOjM0ZW07Zm9udC1zaXplOmNsYW1wKDE4cHgsMnZ3LDIycHgpO2NvbG9yOiNDOUQwREJ9CmF7Y29sb3I6I0YyRjRGNzt0ZXh0LWRlY29yYXRpb24tY29sb3I6IzAwQzJDQjt0ZXh0LXVuZGVybGluZS1vZmZzZXQ6NXB4fQphOmZvY3VzLXZpc2libGV7b3V0bGluZToycHggc29saWQgIzAwQzJDQjtvdXRsaW5lLW9mZnNldDo0cHh9CkBrZXlmcmFtZXMgZHJhd3tmcm9te3RyYW5zZm9ybTpzY2FsZVgoMCl9fQpAbWVkaWEgKHByZWZlcnMtcmVkdWNlZC1tb3Rpb246cmVkdWNlKXsubGluZXthbmltYXRpb246bm9uZX19Cjwvc3R5bGU+CjwvaGVhZD4KPGJvZHk+CjxoZWFkZXIgY2xhc3M9Im5hbWUiPlNocmVldmV4YSBUZWNobm9sb2dpZXM8L2hlYWRlcj4KPG1haW4+CjxoMT5Db21pbmcgc29vbjwvaDE+CjxkaXYgY2xhc3M9ImxpbmUiPjwvZGl2Pgo8cCBjbGFzcz0ibGVhZCI+RW5naW5lZXJpbmcgdGhlIEZ1dHVyZS4gT3VyIG5ldyB3ZWJzaXRlIGlzIG9uIGl0cyB3YXkuPC9wPgo8L21haW4+Cjxmb290ZXI+PGEgaHJlZj0ibWFpbHRvOmluZm9Ac2hyZWV2ZXhhLmNvbSI+aW5mb0BzaHJlZXZleGEuY29tPC9hPjwvZm9vdGVyPgo8L2JvZHk+CjwvaHRtbD4K' | base64 -d > /var/www/shreevexa/index.html
chmod 755 /var/www/shreevexa; chmod 644 /var/www/shreevexa/index.html
cat > /etc/nginx/conf.d/shreevexa.conf <<'X'
server_tokens off;
limit_req_zone $binary_remote_addr zone=perip:10m rate=20r/s;
gzip_vary on;
gzip_types text/css application/javascript application/json image/svg+xml;
X
cat > /etc/nginx/sites-available/shreevexa <<'X'
server {
    listen 80 default_server;
    server_name shreevexa.pp.ua www.shreevexa.pp.ua;
    root /var/www/shreevexa;
    index index.html;
    limit_req zone=perip burst=60 nodelay;
    add_header X-Content-Type-Options nosniff always;
    add_header X-Frame-Options SAMEORIGIN always;
    add_header Referrer-Policy strict-origin-when-cross-origin always;
    add_header Permissions-Policy "camera=(), microphone=(), geolocation=()" always;
    location / { try_files $uri $uri/ =404; }
    location ~ /\.(?!well-known) { deny all; }
}
X
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/shreevexa /etc/nginx/sites-enabled/shreevexa
nginx -t && systemctl enable nginx && systemctl restart nginx
printf '[sshd]\nenabled = true\nmaxretry = 5\nbantime = 1h\n' > /etc/fail2ban/jail.d/shreevexa.conf
systemctl enable fail2ban; systemctl restart fail2ban
printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' > /etc/apt/apt.conf.d/20auto-upgrades
cat > /usr/local/sbin/shreevexa-cert <<'X'
#!/bin/bash
# Gets the HTTPS certificate once DNS points here; certbot.timer renews it.
[ -d /etc/letsencrypt/live/shreevexa.pp.ua ] && exit 0
for h in shreevexa.pp.ua www.shreevexa.pp.ua; do
getent ahostsv4 $h | grep -q '^130.210.119.187 ' || exit 0
done
certbot --nginx -n --agree-tos --register-unsafely-without-email --redirect -d shreevexa.pp.ua -d www.shreevexa.pp.ua || exit 1
sed -i 's/listen 443 ssl;/listen 443 ssl http2;/' /etc/nginx/sites-available/shreevexa
nginx -t && systemctl reload nginx
X
chmod 755 /usr/local/sbin/shreevexa-cert
echo '*/20 * * * * root /usr/local/sbin/shreevexa-cert >> /var/log/shreevexa-cert.log 2>&1' > /etc/cron.d/shreevexa-cert
/usr/local/sbin/shreevexa-cert
$A upgrade
echo SETUP_DONE
