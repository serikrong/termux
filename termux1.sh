clear
echo "======================================"
echo "(1) เตรียมระบบและอัปเดต Termux"
echo "======================================"
echo ""

PACKAGES=(php php-gd mariadb zip unzip curl imagemagick termux-api)

pkg update -y && \
pkg upgrade -y && \
STEP=2 && \
for pkg in "${PACKAGES[@]}"; do
    clear
    echo "========================================="
    echo "($STEP) ติดตั้งแพ็กเกจ: $pkg"
    echo "========================================="
    if dpkg -s "$pkg" >/dev/null 2>&1; then
        echo "[SKIP] $pkg : มีอยู่แล้ว"
    else
        echo "[INSTALL] $pkg : กำลังติดตั้ง..."
        pkg install -y "$pkg" || echo "[FAIL] $pkg : ติดตั้งไม่สำเร็จ"
    fi
    STEP=$((STEP + 1))
done && \
termux-setup-storage <<EOF
y
EOF
sleep 3 && \
WEB="/storage/emulated/0/@php" && \
TMP="$HOME/tmp" && \
MYSQLDATA="$PREFIX/var/lib/mysql" && \
mkdir -p "$WEB" "$TMP" && \
chmod 700 "$TMP" && \
if [ ! -d "$MYSQLDATA/mysql" ]; then \
    mariadb-install-db \
    --user="$(whoami)" \
    --auth-root-authentication-method=normal \
    --datadir="$MYSQLDATA" \
    >/dev/null 2>&1
fi && \
cat > "$HOME/start.sh" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash

clear

# =========================================================
# หมายเหตุ: ปิดส่วนอัปเดตสคริปต์อัตโนมัติจาก GitHub (update1.sh)
# =========================================================
# (
#     NO="1"
#     FILE="update$NO.sh"
# 
#     curl -fsSL \
#     "https://raw.githubusercontent.com/serikrong/termux/main/$FILE" \
#     -o "$HOME/$FILE" && \
# 
#     if grep -q $'\r' "$HOME/$FILE"; then
#         sed -i 's/\r$//' "$HOME/$FILE"
#     fi && \
# 
#     bash "$HOME/$FILE"
# )
# =========================================================

WEB="/storage/emulated/0/@php"
TMP="$HOME/tmp"
MYSQLDATA="$PREFIX/var/lib/mysql"
URL="http://localhost:8080/index1.php"

# ดึง IP Server (LAN IPv4)
SERVER_IP="$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") {print $(i+1); exit}}')"
if [ -z "$SERVER_IP" ]; then
    SERVER_IP="$(ifconfig 2>/dev/null | awk '/inet / && $2 !~ /^127\./ {print $2; exit}')"
fi
if [ -z "$SERVER_IP" ]; then
    SERVER_IP="$(ip -4 addr show 2>/dev/null | awk '/inet / && $2 !~ /^127\./ {split($2,a,"/"); print a[1]; exit}')"
fi
: "${SERVER_IP:=127.0.0.1}"

# ลบ termux2.sh - termux20.sh (เก็บ termux1.sh ไว้)
for i in $(seq 2 20); do
    rm -f "$HOME/termux${i}.sh"
done

mkdir -p "$TMP"
chmod 700 "$TMP"

if ! pgrep -x mariadbd >/dev/null 2>&1 && ! pgrep -x mysqld >/dev/null 2>&1; then
    mariadbd-safe \
    --datadir="$MYSQLDATA" \
    >/dev/null 2>&1 &

    for i in $(seq 1 30); do
        if mariadb-admin ping >/dev/null 2>&1; then
            break
        fi
        sleep 1
    done
fi

clean_ver() {
    echo "$1" | sed -E 's/^[0-9]+://; s/[-~].*$//; s/^[[:space:]]+//; s/[[:space:]]+$//'
}

get_pkg_version() {
    local pkg="$1"
    local v=""

    case "$pkg" in
        termux)
            v="$(pkg show termux-tools 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            [ -z "$v" ] && v="$(pkg list-installed termux-tools 2>/dev/null | awk -F/ 'NR==2 {print $2}' | awk '{print $1}')"
            [ -z "$v" ] && v="$(apt-cache policy termux-tools 2>/dev/null | awk '/Installed:/ {print $2; exit}')"
            [ -z "$v" ] && v="$(dpkg -l termux-tools 2>/dev/null | awk '/^ii/ {print $3; exit}')"
            ;;
        php)
            v="$(php -r 'echo PHP_VERSION;' 2>/dev/null)"
            [ -z "$v" ] && v="$(php -v 2>/dev/null | awk 'NR==1 {print $2}')"
            [ -z "$v" ] && v="$(pkg show php 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            ;;
        mariadb)
            v="$(mariadb --version 2>/dev/null | sed -n 's/.*Distrib \([^, ]*\).*/\1/p')"
            [ -z "$v" ] && v="$(mysqld --version 2>/dev/null | sed -n 's/.*Ver \([0-9.]*\).*/\1/p')"
            [ -z "$v" ] && v="$(pkg show mariadb 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            ;;
        zip)
            v="$(zip -v 2>/dev/null | sed -n '1s/.*Zip \([^ ]*\).*/\1/p')"
            [ -z "$v" ] && v="$(pkg show zip 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            ;;
        unzip)
            v="$(unzip -v 2>/dev/null | sed -n '1s/.*UnZip \([^ ]*\).*/\1/p')"
            [ -z "$v" ] && v="$(pkg show unzip 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            ;;
        php-gd)
            v="$(php -r 'echo phpversion("gd");' 2>/dev/null)"
            [ -z "$v" ] && v="$(pkg show php-gd 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            [ -z "$v" ] && v="$(apt-cache policy php-gd 2>/dev/null | awk '/Installed:/ {print $2; exit}')"
            [ -z "$v" ] && v="$(dpkg -l php-gd 2>/dev/null | awk '/^ii/ {print $3; exit}')"
            ;;
        curl)
            v="$(curl --version 2>/dev/null | awk 'NR==1 {print $2}')"
            [ -z "$v" ] && v="$(pkg show curl 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            ;;
        imagemagick)
            v="$(convert -version 2>/dev/null | sed -n '1s/.*ImageMagick \([^ ]*\).*/\1/p')"
            [ -z "$v" ] && v="$(magick -version 2>/dev/null | sed -n '1s/.*ImageMagick \([^ ]*\).*/\1/p')"
            [ -z "$v" ] && v="$(pkg show imagemagick 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            [ -z "$v" ] && v="$(apt-cache policy imagemagick 2>/dev/null | awk '/Installed:/ {print $2; exit}')"
            [ -z "$v" ] && v="$(dpkg -l imagemagick 2>/dev/null | awk '/^ii/ {print $3; exit}')"
            ;;
        termux-api)
            v="$(pkg show termux-api 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            [ -z "$v" ] && v="$(pkg list-installed termux-api 2>/dev/null | awk -F/ 'NR==2 {print $2}' | awk '{print $1}')"
            [ -z "$v" ] && v="$(apt-cache policy termux-api 2>/dev/null | awk '/Installed:/ {print $2; exit}')"
            [ -z "$v" ] && v="$(dpkg -l termux-api 2>/dev/null | awk '/^ii/ {print $3; exit}')"
            ;;
        *)
            v="$(pkg show "$pkg" 2>/dev/null | awk '/^Version:/ {print $2; exit}')"
            [ -z "$v" ] && v="$(apt-cache policy "$pkg" 2>/dev/null | awk '/Installed:/ {print $2; exit}')"
            ;;
    esac

    [ "$v" = "(none)" ] && v=""
    v="$(clean_ver "$v")"
    echo "${v:-N/A}"
}

print_item() {
    local idx="$1"
    local label="$2"
    local ver="$3"
    printf "(%d) %-15s : %s\n" "$idx" "$label" "$ver"
}

clear

echo "======================================"
echo "Web Server 2026"
echo "======================================"

IDX=1
print_item "$IDX" "Termux"  "$(get_pkg_version termux)";  IDX=$((IDX + 1))
print_item "$IDX" "PHP"     "$(get_pkg_version php)";     IDX=$((IDX + 1))
print_item "$IDX" "MariaDB" "$(get_pkg_version mariadb)"; IDX=$((IDX + 1))
print_item "$IDX" "Zip"     "$(get_pkg_version zip)";     IDX=$((IDX + 1))
print_item "$IDX" "Unzip"   "$(get_pkg_version unzip)";   IDX=$((IDX + 1))

for pkg in php-gd curl imagemagick termux-api; do
    if dpkg -s "$pkg" >/dev/null 2>&1; then
        case "$pkg" in
            php-gd)      LABEL="PHP-GD" ;;
            curl)        LABEL="CURL" ;;
            imagemagick) LABEL="ImageMagick" ;;
            termux-api)  LABEL="Termux-API" ;;
            *)           LABEL="$pkg" ;;
        esac
        print_item "$IDX" "$LABEL" "$(get_pkg_version "$pkg")"
        IDX=$((IDX + 1))
    fi
done

echo "======================================"
echo "IP Server : $SERVER_IP"
echo "LocalHost : $URL"
echo "LAN URL   : http://$SERVER_IP:8080/index1.php"
echo "======================================"
echo "by mr.Seri | Line: mrSeri"
echo "======================================"

cd "$WEB" || exit 1

php \
-d opcache.enable=0 \
-d opcache.enable_cli=0 \
-d sys_temp_dir="$TMP" \
-d upload_tmp_dir="$TMP" \
-d file_uploads=On \
-d upload_max_filesize=20M \
-d post_max_size=24M \
-S 0.0.0.0:8080 \
>/dev/null 2>&1 &

PHP_PID=$!

for i in $(seq 1 10); do
    if curl -s "$URL" >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

termux-open-url "$URL" >/dev/null 2>&1

wait "$PHP_PID"
EOF
chmod +x "$HOME/start.sh" && \
if ! mariadb-admin -uroot -p112611 ping >/dev/null 2>&1; then \
    mariadbd-safe \
    --datadir="$MYSQLDATA" \
    >/dev/null 2>&1 &

    for i in $(seq 1 30); do
        if mariadb-admin ping >/dev/null 2>&1; then
            break
        fi
        sleep 1
    done

    mariadb -uroot <<'SQL'
ALTER USER 'root'@'localhost' IDENTIFIED BY '112611';
FLUSH PRIVILEGES;
SQL
fi && \
if ! grep -qxF 'bash ~/start.sh' "$HOME/.bashrc" 2>/dev/null; then
    echo 'bash ~/start.sh' >> "$HOME/.bashrc"
fi

clear
echo "======================================"
echo "(10) สรุปผลการติดตั้งทั้งหมด"
echo "======================================"

for pkg in "${PACKAGES[@]}"; do
    if dpkg -s "$pkg" >/dev/null 2>&1; then
        printf "%-15s : OK\n" "$pkg"
    else
        printf "%-15s : FAIL\n" "$pkg"
    fi
done
echo "Storage         : OK"
echo "Start.sh        : OK"
echo "Server          : OK"
echo ""
echo "OK FINISH."
echo "by Mr.Seri | Line: mrSeri | Tel.095-682-0142"

bash ~/start.sh
