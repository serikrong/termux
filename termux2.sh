clear
echo "======================================"
echo "(0) Termux: update / upgrade"
echo "======================================"
echo ""

PACKAGES=(php php-gd mariadb zip unzip curl imagemagick termux-api)
PHP2_ZIP_URL="https://raw.githubusercontent.com/serikrong/termux/main/%40php2.zip"

export DEBIAN_FRONTEND=noninteractive

pkg update -y && \
pkg upgrade -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"

pkg_label() {
    case "$1" in
        php)         echo "PHP" ;;
        php-gd)      echo "PHP-GD" ;;
        mariadb)     echo "MariaDB" ;;
        zip)         echo "Zip" ;;
        unzip)       echo "Unzip" ;;
        curl)        echo "CURL" ;;
        imagemagick) echo "ImageMagick" ;;
        termux-api)  echo "Termux-API" ;;
        *)           echo "$1" ;;
    esac
}

clean_ver() {
    echo "$1" | sed -E 's/^[0-9]+://; s/[-~].*$//; s/^[[:space:]]+//; s/[[:space:]]+$//'
}

get_pkg_meta() {
    local pkg="$1"
    local info ver size

    info="$(pkg show "$pkg" 2>/dev/null || apt-cache show "$pkg" 2>/dev/null)"
    ver="$(echo "$info" | awk '/^Version:/ {print $2; exit}')"
    size="$(echo "$info" | awk '/^Installed-Size:/ {print $2 " KB"; exit}')"
    [ -z "$size" ] && size="$(echo "$info" | awk '/^Size:/ {print $2 " B"; exit}')"

    [ -z "$ver" ] && ver="$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null)"
    ver="$(clean_ver "$ver")"
    [ -z "$ver" ] && ver="ไม่ทราบ"
    [ -z "$size" ] && size="ไม่ทราบ"

    printf '%s|%s\n' "$ver" "$size"
}

get_installed_ver() {
    local pkg="$1" v=""
    case "$pkg" in
        php)         v="$(php -r 'echo PHP_VERSION;' 2>/dev/null)" ;;
        php-gd)      v="$(php -r 'echo phpversion("gd");' 2>/dev/null)" ;;
        mariadb)     v="$(mariadb --version 2>/dev/null | sed -nE 's/.*Distrib[[:space:]]+([^,[:space:]]+).*/\1/p; s/.*Ver[[:space:]]+[^[:space:]]+[[:space:]]+Distrib[[:space:]]+([^,[:space:]]+).*/\1/p' | head -n1)" ;;
        zip)         v="$(dpkg-query -W -f='${Version}' zip 2>/dev/null)"
                     [ -z "$v" ] && v="$(zip -v 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n1)" ;;
        unzip)       v="$(dpkg-query -W -f='${Version}' unzip 2>/dev/null)"
                     [ -z "$v" ] && v="$(unzip -v 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n1)" ;;
        curl)        v="$(curl --version 2>/dev/null | awk 'NR==1 {print $2}')" ;;
        imagemagick) v="$(magick -version 2>/dev/null | sed -n '1s/.*ImageMagick \([^ ]*\).*/\1/p')" ;;
        termux-api)  v="$(dpkg-query -W -f='${Version}' termux-api 2>/dev/null)" ;;
    esac
    [ -z "$v" ] && v="$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null)"
    v="$(clean_ver "$v")"
    echo "${v:-ไม่ทราบ}"
}

install_pkg() {
    local idx="$1"
    local pkg="$2"
    local label meta ver size cmd

    label="$(pkg_label "$pkg")"
    meta="$(get_pkg_meta "$pkg")"
    ver="${meta%%|*}"
    size="${meta#*|}"
    cmd="DEBIAN_FRONTEND=noninteractive apt-get install -y -o Dpkg::Options::=\"--force-confdef\" -o Dpkg::Options::=\"--force-confold\" $pkg"

    clear
    echo "======================================"
    echo "($idx) $label"
    echo "ติดตั้ง : pkg install -y $pkg"
    echo "Version: $ver"
    echo "Size   : $size"
    echo "======================================"

    if dpkg -s "$pkg" >/dev/null 2>&1; then
        echo "[SKIP] $pkg : มีอยู่แล้ว"
    else
        yes "" | eval "$cmd" || pkg install -y "$pkg" || echo "[FAIL] $pkg : ติดตั้งไม่สำเร็จ"
    fi
}

setup_banner() {
    local title="$1"
    local detail="$2"
    local target="$3"
    clear
    echo "======================================"
    echo "$title"
    echo "ตั้งค่า : $detail"
    echo "เป้าหมาย: $target"
    echo "======================================"
}

# --- งาน 1: ติดตั้งโปรแกรม ---
IDX=1
for pkg in "${PACKAGES[@]}"; do
    install_pkg "$IDX" "$pkg"
    IDX=$((IDX + 1))
done

WEB="/storage/emulated/0/@php"
TMP="$HOME/tmp"
MYSQLDATA="$PREFIX/var/lib/mysql"

# --- งาน 2: ตั้งค่า ---
ST_STORAGE="FAIL"
setup_banner "(S1) Storage & โฟลเดอร์" "termux-setup-storage + mkdir + chmod 700" "$WEB , $TMP"
termux-setup-storage
sleep 5
if mkdir -p "$WEB" "$TMP" && chmod 700 "$TMP"; then
    ST_STORAGE="OK"
fi

ST_MARIADB="FAIL"
setup_banner "(S2) MariaDB Data" "mariadb-install-db (ไม่ตั้งรหัส root)" "$MYSQLDATA"
if [ ! -d "$MYSQLDATA/mysql" ]; then
    if mariadb-install-db \
        --user="$(whoami)" \
        --auth-root-authentication-method=normal \
        --datadir="$MYSQLDATA" \
        >/dev/null 2>&1; then
        ST_MARIADB="OK"
    fi
else
    ST_MARIADB="OK"
fi

ST_STARTSH="FAIL"
setup_banner "(S3) สคริปต์เริ่มระบบ" "เขียน start.sh (port 8080, upload 20M)" "$HOME/start.sh"
cat > "$HOME/start.sh" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash

clear

WEB="/storage/emulated/0/@php"
TMP="$HOME/tmp"
MYSQLDATA="$PREFIX/var/lib/mysql"
PORT="8080"
URL="http://localhost:${PORT}/index1.php"

SERVER_IP="$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") {print $(i+1); exit}}')"
if [ -z "$SERVER_IP" ]; then
    SERVER_IP="$(ip -4 addr show 2>/dev/null | awk '/inet / && $2 !~ /^127\./ {split($2,a,"/"); print a[1]; exit}')"
fi
: "${SERVER_IP:=127.0.0.1}"

mkdir -p "$WEB" "$TMP"
chmod 700 "$TMP"

if ! pgrep -x mariadbd >/dev/null 2>&1 && ! pgrep -x mysqld >/dev/null 2>&1; then
    mariadbd-safe --datadir="$MYSQLDATA" >/dev/null 2>&1 &
    for i in $(seq 1 30); do
        mariadb-admin ping >/dev/null 2>&1 && break
        sleep 1
    done
fi

clean_ver() {
    echo "$1" | sed -E 's/^[0-9]+://; s/[-~].*$//; s/^[[:space:]]+//; s/[[:space:]]+$//'
}

get_pkg_version() {
    local pkg="$1" v=""
    case "$pkg" in
        termux)      v="$(dpkg-query -W -f='${Version}' termux-tools 2>/dev/null)" ;;
        php)         v="$(php -r 'echo PHP_VERSION;' 2>/dev/null)" ;;
        php-gd)      v="$(php -r 'echo phpversion("gd");' 2>/dev/null)" ;;
        mariadb)     v="$(mariadb --version 2>/dev/null | sed -nE 's/.*Distrib[[:space:]]+([^,[:space:]]+).*/\1/p; s/.*Ver[[:space:]]+[^[:space:]]+[[:space:]]+Distrib[[:space:]]+([^,[:space:]]+).*/\1/p' | head -n1)" ;;
        zip)         v="$(dpkg-query -W -f='${Version}' zip 2>/dev/null)"
                     [ -z "$v" ] && v="$(zip -v 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n1)" ;;
        unzip)       v="$(dpkg-query -W -f='${Version}' unzip 2>/dev/null)"
                     [ -z "$v" ] && v="$(unzip -v 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n1)" ;;
        curl)        v="$(curl --version 2>/dev/null | awk 'NR==1 {print $2}')" ;;
        imagemagick) v="$(magick -version 2>/dev/null | sed -n '1s/.*ImageMagick \([^ ]*\).*/\1/p')" ;;
        termux-api)  v="$(dpkg-query -W -f='${Version}' termux-api 2>/dev/null)" ;;
    esac
    if [ -z "$v" ] && [ "$pkg" != "termux" ]; then
        v="$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null)"
    fi
    v="$(clean_ver "$v")"
    echo "${v:-N/A}"
}

print_item() {
    printf "(%d) %-15s : %s\n" "$1" "$2" "$3"
}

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
        esac
        print_item "$IDX" "$LABEL" "$(get_pkg_version "$pkg")"
        IDX=$((IDX + 1))
    fi
done
echo "======================================"
echo "IP Server : $SERVER_IP"
echo "LocalHost : $URL"
echo "LAN URL   : http://${SERVER_IP}:${PORT}/index1.php"
echo "======================================"
echo "by mr.Seri | Line: mrSeri"
echo "======================================"

cd "$WEB" || exit 1

PHP_PID=""
cleanup() {
    [ -n "$PHP_PID" ] && kill "$PHP_PID" 2>/dev/null
}
trap cleanup EXIT INT TERM

php \
    -d opcache.enable=0 \
    -d opcache.enable_cli=0 \
    -d sys_temp_dir="$TMP" \
    -d upload_tmp_dir="$TMP" \
    -d file_uploads=On \
    -d upload_max_filesize=20M \
    -d post_max_size=24M \
    -S "0.0.0.0:${PORT}" \
    >/dev/null 2>&1 &
PHP_PID=$!

sleep 2
termux-open-url "$URL" >/dev/null 2>&1 || am start -a android.intent.action.VIEW -d "$URL" >/dev/null 2>&1 || true

wait "$PHP_PID"
EOF
if chmod +x "$HOME/start.sh"; then
    ST_STARTSH="OK"
fi

ST_AUTORUN="FAIL"
setup_banner "(S4) รันอัตโนมัติ" "เพิ่ม bash ~/start.sh (กันซ้ำ)" "$HOME/.bashrc"
if ! grep -qxF 'bash ~/start.sh' "$HOME/.bashrc" 2>/dev/null; then
    echo 'bash ~/start.sh' >> "$HOME/.bashrc"
fi
if grep -qxF 'bash ~/start.sh' "$HOME/.bashrc" 2>/dev/null; then
    ST_AUTORUN="OK"
fi

# --- งาน 3: ดาวน์โหลดและขยาย @php2.zip ลงใน @php ---
ST_PHP2="FAIL"
PHP2_NOTE="ดาวน์โหลดหรือแตกไฟล์ไม่สำเร็จ"
ZIP_FILE="$TMP/@php2.zip"
EXTRACT_DIR="$TMP/extract_php2"

setup_banner "(S5) ขยาย @php2.zip" "curl + unzip + ย้ายออกจากสารบัญครอบ" "$WEB"
rm -rf "$EXTRACT_DIR" "$ZIP_FILE"
mkdir -p "$EXTRACT_DIR" "$WEB"

DL_OK=0
if command -v curl >/dev/null 2>&1 && curl -fsSL "$PHP2_ZIP_URL" -o "$ZIP_FILE"; then
    DL_OK=1
elif command -v wget >/dev/null 2>&1 && wget -qO "$ZIP_FILE" "$PHP2_ZIP_URL"; then
    DL_OK=1
fi

if [ "$DL_OK" -eq 1 ] && [ -s "$ZIP_FILE" ] && unzip -oq "$ZIP_FILE" -d "$EXTRACT_DIR"; then
    # นับรายการชั้นบนสุดในโฟลเดอร์ที่แตกออกมา (ไม่รวม __MACOSX)
    shopt -s dotglob nullglob
    TOP_ITEMS=()
    for item in "$EXTRACT_DIR"/*; do
        base="$(basename "$item")"
        [ "$base" = "__MACOSX" ] && continue
        TOP_ITEMS+=("$item")
    done

    SRC_DIR="$EXTRACT_DIR"
    PHP2_NOTE="แตกไฟล์ตรงลง $WEB"
    if [ "${#TOP_ITEMS[@]}" -eq 1 ] && [ -d "${TOP_ITEMS[0]}" ]; then
        SRC_DIR="${TOP_ITEMS[0]}"
        PHP2_NOTE="ดึงไฟล์ออกจากสารบัญ $(basename "$SRC_DIR") ลง $WEB"
    fi

    if cp -rf "$SRC_DIR"/. "$WEB/"; then
        ST_PHP2="OK"
    fi
    shopt -u dotglob nullglob
fi

rm -rf "$EXTRACT_DIR" "$ZIP_FILE"

clear
echo "======================================"
echo "(9) สรุปโปรแกรมติดตั้ง"
echo "======================================"
for pkg in "${PACKAGES[@]}"; do
    meta="$(get_pkg_meta "$pkg")"
    size="${meta#*|}"
    if dpkg -s "$pkg" >/dev/null 2>&1; then
        ver="$(get_installed_ver "$pkg")"
        printf "%-12s : OK (%s, %s)\n" "$pkg" "$ver" "$size"
    else
        printf "%-12s : FAIL (%s)\n" "$pkg" "$size"
    fi
done
echo "======================================"
echo "สรุปการตั้งค่า"
echo "======================================"
echo "Storage ($ST_STORAGE)"
echo "- termux-setup-storage"
echo "- สร้างโฟลเดอร์ $WEB และ $TMP (chmod 700)"
echo ""
echo "MariaDB Init ($ST_MARIADB)"
echo "- mariadb-install-db ที่ $MYSQLDATA (ไม่ตั้งรหัส root)"
echo ""
echo "Start.sh ($ST_STARTSH)"
echo "- เขียน $HOME/start.sh (port 8080, ปิด opcache, upload 20M, post 24M)"
echo "- เปิด mariadbd-safe อัตโนมัติหากยังไม่รัน"
echo ""
echo "Auto-Run ($ST_AUTORUN)"
echo "- เพิ่ม bash ~/start.sh ใน $HOME/.bashrc (กันซ้ำ)"
echo ""
echo "PHP2 Zip ($ST_PHP2)"
echo "- $PHP2_NOTE"
echo "======================================"
echo "OK FINISH."
echo "by Mr.Seri | Line: mrSeri | Tel.095-682-0142"
echo ""
if [ -r /dev/tty ]; then
    read -r -p "กด Enter เพื่อเริ่ม start.sh ... " _ < /dev/tty
else
    read -r -p "กด Enter เพื่อเริ่ม start.sh ... " _
fi

bash ~/start.sh