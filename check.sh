#!/bin/bash
# =============================================================================
#  check.sh  —  Pemeriksaan kondisi MacBook bekas sebelum membeli
#
#  Cara pakai (di Terminal Mac yang akan dibeli):
#     sudo bash check.sh        <- disarankan, semua pemeriksaan berjalan
#     bash check.sh             <- tanpa sudo, beberapa cek dilewati
#     sudo bash check.sh --tanpa-tes   <- lewati tes interaktif
#
#  Script ini HANYA MEMBACA informasi sistem, tidak mengubah pengaturan apa pun.
#  File yang dibuat: 1 laporan .txt di folder home, 1 halaman tes di /tmp.
# =============================================================================

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Script ini hanya bisa dijalankan di macOS."
  exit 1
fi

INTERACTIVE=1
for a in "$@"; do
  case "$a" in
    --tanpa-tes|--no-interactive) INTERACTIVE=0 ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
  esac
done
[ -t 0 ] || INTERACTIVE=0

# ---------- Warna ----------
if [ -t 1 ]; then
  G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; C=$'\033[36m'; B=$'\033[1m'; D=$'\033[2m'; N=$'\033[0m'
else
  G=; Y=; R=; C=; B=; D=; N=
fi

# ---------- Persiapan ----------
IS_ROOT=0; [ "$(id -u)" -eq 0 ] && IS_ROOT=1
REAL_USER="${SUDO_USER:-$(id -un)}"
REAL_HOME=$(dscl . -read "/Users/$REAL_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
[ -n "$REAL_HOME" ] || REAL_HOME="$HOME"
STAMP=$(date +%Y%m%d-%H%M%S)
REPORT="$REAL_HOME/laporan-cek-mac-$STAMP.txt"
if ! : > "$REPORT" 2>/dev/null; then
  REPORT="/tmp/laporan-cek-mac-$STAMP.txt"; : > "$REPORT"
fi

PROBLEMS=(); WARNINGS=()

log()     { printf "%s\n" "$1" >> "$REPORT"; }
section() { printf "\n${B}${C}━━ %s ━━${N}\n" "$1"; log ""; log "== $1 =="; }
info()    { printf "  %-30s %s\n" "$1" "$2"; log "$(printf "  %-30s %s" "$1" "$2")"; }
ok()      { printf "  ${G}✔${N} %s\n" "$1"; log "  [OK]        $1"; }
warn()    { printf "  ${Y}!${N} %s\n" "$1"; log "  [PERHATIAN] $1"; WARNINGS+=("$1"); }
bad()     { printf "  ${R}✘ %s${N}\n" "$1"; log "  [MASALAH]   $1"; PROBLEMS+=("$1"); }
note()    { printf "    ${D}%s${N}\n" "$1"; log "    $1"; }

# Jalankan perintah GUI sebagai user asli (bukan root) bila memakai sudo
asuser() {
  if [ $IS_ROOT -eq 1 ] && [ -n "$SUDO_USER" ]; then sudo -u "$SUDO_USER" "$@"; else "$@"; fi
}

# Ambil nilai dari output JSON system_profiler (string atau angka)
jkey() {
  printf "%s\n" "$1" | sed -n \
    -e "s/^[[:space:]]*\"$2\"[[:space:]]*:[[:space:]]*\"\(.*\)\",\{0,1\}[[:space:]]*\$/\1/p" \
    -e "s/^[[:space:]]*\"$2\"[[:space:]]*:[[:space:]]*\([-0-9.]*\),\{0,1\}[[:space:]]*\$/\1/p" | head -1
}
# Ambil nilai dari output ioreg:  "Key" = value
ioval() { printf "%s\n" "$1" | sed -n "s/^[[:space:]|]*\"$2\" = \(.*\)\$/\1/p" | head -1; }
is_num() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

ask() {
  local ans
  printf "\n  ${B}%s${N} [y/n] " "$1"
  read -r ans </dev/tty
  case "$ans" in y|Y|ya|Ya|YA|yes|Yes) return 0 ;; *) return 1 ;; esac
}

# ---------- Header ----------
printf "${B}╔══════════════════════════════════════════════╗${N}\n"
printf "${B}║        CEK KONDISI MACBOOK BEKAS             ║${N}\n"
printf "${B}╚══════════════════════════════════════════════╝${N}\n"
log "LAPORAN CEK KONDISI MACBOOK BEKAS"
log "Tanggal: $(date '+%d-%m-%Y %H:%M')"
if [ $IS_ROOT -eq 0 ]; then
  printf "  ${Y}Catatan:${N} dijalankan tanpa sudo. Cek MDM/Apple Business Manager, profil,\n"
  printf "  dan firmware password dilewati. Untuk hasil lengkap:  ${B}sudo bash %s${N}\n" "$0"
  log "Catatan: dijalankan tanpa sudo, beberapa pemeriksaan dilewati."
fi

APPLE_SILICON=0
[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = "1" ] && APPLE_SILICON=1

# =============================================================================
section "1. Identitas Perangkat"
# =============================================================================
SP_HW=$(system_profiler -json SPHardwareDataType 2>/dev/null)
MODEL_NAME=$(jkey "$SP_HW" machine_name)
MODEL_ID=$(sysctl -n hw.model 2>/dev/null)
MODEL_NO=$(jkey "$SP_HW" model_number)
CHIP=$(sysctl -n machdep.cpu.brand_string 2>/dev/null)
[ -n "$CHIP" ] || CHIP=$(jkey "$SP_HW" chip_type)
NCPU=$(sysctl -n hw.ncpu 2>/dev/null); is_num "$NCPU" || NCPU=4
MEM_GB=$(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824 ))
SERIAL=$(ioreg -c IOPlatformExpertDevice -d 2 | awk -F'"' '/IOPlatformSerialNumber/{print $4; exit}')
UPT=$(uptime | sed 's/^.*up //; s/, *[0-9]* user.*//')

info "Model" "${MODEL_NAME:-?} ($MODEL_ID)"
[ -n "$MODEL_NO" ] && info "Nomor model" "$MODEL_NO"
info "Prosesor / chip" "$CHIP  ($NCPU core)"
[ $APPLE_SILICON -eq 1 ] && info "Arsitektur" "Apple Silicon" || info "Arsitektur" "Intel"
info "RAM" "${MEM_GB} GB"
info "Nomor seri" "${SERIAL:-tidak terbaca}"
info "macOS" "$(sw_vers -productVersion) (build $(sw_vers -buildVersion))"
info "Nyala sejak" "$UPT"
note "Cocokkan nomor seri ini dengan tulisan di bodi bawah & dus, lalu cek di checkcoverage.apple.com"
note "Pastikan spesifikasi (chip, RAM, SSD) sesuai dengan yang diiklankan penjual."

# =============================================================================
section "2. Kepemilikan & Keamanan (PALING PENTING)"
# =============================================================================
ACT=$(jkey "$SP_HW" activation_lock_status)
case "$ACT" in
  *disabled*|*Disabled*) ok "Activation Lock: NONAKTIF" ;;
  *enabled*|*Enabled*)   bad "Activation Lock AKTIF — Mac terkunci ke Apple ID penjual. Minta penjual matikan Find My & sign out Apple ID." ;;
  *) warn "Status Activation Lock tidak terbaca (Mac Intel tanpa chip T2?). Pastikan Find My Mac dimatikan penjual." ;;
esac

if nvram fmm-mobileme-token-FMM >/dev/null 2>&1; then
  warn "Find My Mac masih AKTIF — harus dimatikan penjual sebelum transaksi."
else
  ok "Find My Mac: tidak aktif"
fi

ICLOUD=$(defaults read "$REAL_HOME/Library/Preferences/MobileMeAccounts" Accounts 2>/dev/null \
         | awk -F'= ' '/AccountID/{gsub(/[";]/,"",$2); print $2; exit}')
if [ -n "$ICLOUD" ]; then
  warn "Apple ID penjual masih login ($ICLOUD) — minta sign out sebelum serah terima."
else
  ok "Tidak ada Apple ID yang login di akun ini"
fi

USERS=$(dscl . list /Users UniqueID 2>/dev/null | awk '$2>=501 && $1 !~ /^_/{print $1}' | paste -sd' ' -)
info "Akun pengguna di Mac ini" "${USERS:-?}"

# --- MDM / perangkat milik perusahaan ---
ENR=$(profiles status -type enrollment 2>/dev/null)
DEP=$(printf "%s\n" "$ENR" | awk -F': ' '/Enrolled via DEP/{print $2}')
MDM=$(printf "%s\n" "$ENR" | awk -F': ' '/MDM enrollment/{print $2}')
case "$DEP$MDM" in
  "") warn "Status MDM tidak terbaca." ;;
  *Yes*) bad "Mac terdaftar di MDM (DEP: $DEP, MDM: $MDM) — kemungkinan milik perusahaan/sekolah. Hindari!" ;;
  *) ok "Tidak terdaftar MDM (DEP: $DEP, MDM: $MDM)" ;;
esac

if [ $IS_ROOT -eq 1 ]; then
  printf "    ${D}Mengecek Apple Business Manager ke server Apple (perlu internet)...${N}\r"
  ABM=$(profiles show -type enrollment 2>&1)
  printf "%70s\r" ""
  if printf "%s" "$ABM" | grep -qE 'OrganizationName|ConfigurationURL'; then
    ORG=$(printf "%s\n" "$ABM" | awk -F'= ' '/OrganizationName/{gsub(/[";]/,"",$2); print $2; exit}')
    bad "Mac ini TERDAFTAR di Apple Business Manager milik: ${ORG:-organisasi}. Setelah reset akan muncul 'Remote Management'. Jangan dibeli!"
  elif printf "%s" "$ABM" | grep -qiE 'not DEP enabled|\(null\)'; then
    ok "Tidak terdaftar di Apple Business/School Manager"
  else
    warn "Cek Apple Business Manager gagal (tidak ada internet?). Sambungkan Wi-Fi lalu jalankan ulang."
  fi

  PROF=$(profiles list 2>/dev/null)
  if [ -z "$PROF" ] || printf "%s" "$PROF" | grep -qi 'no configuration profiles'; then
    ok "Tidak ada profil konfigurasi terpasang"
  else
    warn "Ada profil konfigurasi terpasang — cek di Pengaturan Sistem > Privasi & Keamanan > Profil."
  fi

  if [ $APPLE_SILICON -eq 0 ] && command -v firmwarepasswd >/dev/null 2>&1; then
    FW=$(firmwarepasswd -check 2>/dev/null)
    case "$FW" in
      *"Enabled: Yes"*) bad "Firmware password AKTIF — tanpa password ini Anda tidak bisa reinstall macOS. Minta penjual menghapusnya." ;;
      *"Enabled: No"*)  ok "Firmware password: tidak aktif" ;;
    esac
  fi
fi

if grep -qiE 'deviceenrollment\.apple\.com|mdmenrollment\.apple\.com|iprofiles\.apple\.com|acmdm\.apple\.com|albert\.apple\.com' /etc/hosts 2>/dev/null; then
  bad "/etc/hosts memblokir server Apple — tanda kuat 'MDM/activation bypass'. Mac bisa terkunci lagi setelah update/reset."
else
  ok "Tidak ada tanda bypass MDM di /etc/hosts"
fi

if csrutil status 2>/dev/null | grep -q 'enabled\.'; then
  ok "System Integrity Protection (SIP): aktif"
else
  warn "SIP dimatikan — tidak normal untuk pemakaian biasa; bisa tanda sistem pernah dioprek/bypass."
fi
info "FileVault" "$(fdesetup status 2>/dev/null | head -1)"

# =============================================================================
section "3. Baterai"
# =============================================================================
BATT=$(ioreg -rn AppleSmartBattery 2>/dev/null)
if [ -z "$BATT" ]; then
  info "Baterai" "Tidak terdeteksi"
  case "$MODEL_NAME" in *Book*) bad "Ini MacBook tetapi baterai tidak terdeteksi!" ;; esac
else
  SP_PW=$(system_profiler -json SPPowerDataType 2>/dev/null)
  CYCLE=$(ioval "$BATT" CycleCount)
  DESIGN_CYC=$(ioval "$BATT" DesignCycleCount9C)
  DESIGN=$(ioval "$BATT" DesignCapacity)
  RAWMAX=$(ioval "$BATT" AppleRawMaxCapacity)
  MAXC=$(ioval "$BATT" MaxCapacity)
  NOMINAL=$(ioval "$BATT" NominalChargeCapacity)
  PF=$(ioval "$BATT" PermanentFailureStatus)
  TEMP=$(ioval "$BATT" Temperature)
  EXT=$(ioval "$BATT" ExternalConnected)
  CHG=$(ioval "$BATT" IsCharging)
  WATTS=$(printf "%s\n" "$BATT" | grep -o '"Watts"=[0-9]*' | head -1 | cut -d= -f2)
  PCT=$(pmset -g batt 2>/dev/null | grep -Eo '[0-9]+%' | head -1)
  APPLE_MAX=$(jkey "$SP_PW" sppower_battery_health_maximum_capacity); APPLE_MAX=${APPLE_MAX%\%}
  COND=$(jkey "$SP_PW" sppower_battery_health)

  FULL=""
  if is_num "$RAWMAX" && [ "$RAWMAX" -gt 0 ]; then FULL=$RAWMAX
  elif is_num "$MAXC" && [ "$MAXC" -gt 200 ]; then FULL=$MAXC
  elif is_num "$NOMINAL"; then FULL=$NOMINAL; fi
  HEALTH=""
  if is_num "$FULL" && is_num "$DESIGN" && [ "$DESIGN" -gt 0 ]; then HEALTH=$(( FULL * 100 / DESIGN )); fi

  [ -n "$PCT" ] && info "Isi baterai saat ini" "$PCT"
  [ -n "$COND" ] && info "Kondisi (menurut macOS)" "$COND"
  is_num "$APPLE_MAX" && info "Kapasitas maksimum (Apple)" "${APPLE_MAX}%"
  [ -n "$HEALTH" ] && info "Kapasitas penuh / desain" "$FULL mAh / $DESIGN mAh (≈${HEALTH}%)"

  LIMIT=1000; is_num "$DESIGN_CYC" && [ "$DESIGN_CYC" -gt 0 ] && LIMIT=$DESIGN_CYC
  if is_num "$CYCLE"; then
    info "Jumlah siklus (cycle count)" "$CYCLE dari batas desain $LIMIT"
    if   [ "$CYCLE" -ge "$LIMIT" ];            then bad  "Cycle count $CYCLE sudah melewati batas desain ($LIMIT) — baterai perlu diganti."
    elif [ "$CYCLE" -ge $((LIMIT * 8 / 10)) ]; then warn "Cycle count $CYCLE mendekati batas $LIMIT — baterai mungkin segera perlu diganti."
    elif [ "$CYCLE" -lt 5 ];                   then warn "Cycle count sangat rendah ($CYCLE) — baterai baru diganti? Tanyakan apakah di servis resmi."
    else ok "Cycle count $CYCLE masih wajar"; fi
  fi

  EVAL=""; is_num "$APPLE_MAX" && EVAL=$APPLE_MAX; [ -z "$EVAL" ] && EVAL=$HEALTH
  if is_num "$EVAL"; then
    if   [ "$EVAL" -ge 80 ]; then ok   "Kapasitas baterai ${EVAL}% — sehat"
    elif [ "$EVAL" -ge 70 ]; then warn "Kapasitas baterai ${EVAL}% — sudah menurun (Apple menganggap normal bila ≥80%)."
    else                          bad  "Kapasitas baterai ${EVAL}% — sudah lemah, perhitungkan biaya ganti baterai."; fi
  fi

  case "$COND" in *[Ss]ervice*|*[Rr]eplace*|*[Pp]oor*|*[Cc]heck*) bad "macOS melaporkan kondisi baterai: $COND" ;; esac
  if is_num "$PF" && [ "$PF" -gt 0 ]; then bad "Baterai melaporkan kerusakan permanen (PermanentFailureStatus=$PF)."; fi

  if is_num "$TEMP" && [ "$TEMP" -gt 1000 ]; then
    TC=$(awk "BEGIN{printf \"%.1f\", $TEMP/100}")
    info "Suhu baterai" "${TC} °C"
    [ "$TEMP" -gt 4500 ] && warn "Suhu baterai tinggi (${TC} °C) saat pemeriksaan."
  fi

  if [ "$EXT" = "Yes" ]; then
    [ "$CHG" = "Yes" ] && S="sedang mengisi" || S="tidak mengisi (bisa karena sudah penuh/Optimized Charging)"
    info "Charger" "terhubung${WATTS:+ ${WATTS} W}, $S"
  else
    info "Charger" "tidak terhubung"
    note "Colokkan charger lalu jalankan ulang script untuk memastikan pengisian berjalan."
  fi
fi

# =============================================================================
section "4. Penyimpanan (SSD)"
# =============================================================================
DI=$(diskutil info disk0 2>/dev/null)
dval() { printf "%s\n" "$DI" | awk -F': *' -v k="$1" '{key=$1; gsub(/^[ \t]+/,"",key)} key==k{sub(/^[^:]*: */,""); print; exit}'; }
SSD_NAME=$(dval "Device / Media Name")
SSD_SIZE=$(dval "Disk Size" | sed 's/ (.*//')
SMART=$(dval "SMART Status")
DATA_VOL=/System/Volumes/Data; [ -d "$DATA_VOL" ] || DATA_VOL=/
FREE=$(df -H "$DATA_VOL" 2>/dev/null | awk 'NR==2{print $4}')

info "Model SSD" "${SSD_NAME:-?}"
info "Kapasitas" "${SSD_SIZE:-?}"
info "Ruang kosong" "${FREE:-?}"
case "$SMART" in
  Verified) ok "SMART Status: Verified" ;;
  *ail*)    bad "SMART Status: $SMART — SSD bermasalah! (SSD Mac modern disolder ke logic board, biaya perbaikan mahal)" ;;
  "")       warn "SMART Status tidak terbaca" ;;
  *)        info "SMART Status" "$SMART" ;;
esac

SMARTCTL=$(command -v smartctl 2>/dev/null)
if [ -z "$SMARTCTL" ]; then
  for p in /opt/homebrew/bin/smartctl /usr/local/bin/smartctl; do [ -x "$p" ] && SMARTCTL=$p && break; done
fi
if [ -n "$SMARTCTL" ]; then
  SM=$("$SMARTCTL" -a disk0 2>/dev/null)
  smv() { printf "%s\n" "$SM" | awk -F': *' -v k="$1" '$1==k{print $2; exit}'; }
  USED=$(smv "Percentage Used" | tr -d '% ')
  WRITTEN=$(smv "Data Units Written" | sed 's/.*\[\(.*\)\].*/\1/')
  HOURS=$(smv "Power On Hours" | tr -d ', ')
  MERR=$(smv "Media and Data Integrity Errors" | tr -d ', ')
  [ -n "$WRITTEN" ] && info "Total data ditulis (TBW)" "$WRITTEN"
  [ -n "$HOURS" ]   && info "Jam pemakaian SSD" "$HOURS jam"
  if is_num "$USED"; then
    info "Tingkat keausan SSD" "${USED}%"
    if   [ "$USED" -ge 80 ]; then bad  "SSD sudah aus ${USED}% — risiko rusak tinggi."
    elif [ "$USED" -ge 50 ]; then warn "SSD sudah aus ${USED}%."
    else ok "Keausan SSD ${USED}% — baik"; fi
  fi
  if is_num "$MERR" && [ "$MERR" -gt 0 ]; then bad "SSD mencatat $MERR error integritas data."; fi
else
  note "Detail keausan SSD (TBW, % terpakai) butuh smartmontools: brew install smartmontools"
fi

# =============================================================================
section "5. Stabilitas Sistem"
# =============================================================================
PANICS=$(ls /Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports/Retired 2>/dev/null | grep -ci 'panic')
if [ "$PANICS" -eq 0 ]; then
  ok "Tidak ada catatan kernel panic (crash sistem)"
elif [ "$PANICS" -le 2 ]; then
  warn "Ada $PANICS catatan kernel panic — tanyakan ke penjual apakah pernah restart sendiri."
else
  bad "Ada $PANICS catatan kernel panic — Mac sering crash, bisa tanda masalah hardware."
fi
if [ "$PANICS" -gt 0 ]; then
  ls -t /Library/Logs/DiagnosticReports/*[Pp]anic* 2>/dev/null | head -3 | while read -r f; do
    note "$(stat -f '%Sm' -t '%d-%m-%Y' "$f")  $(basename "$f")"
  done
fi

printf "    ${D}Membaca log shutdown 14 hari terakhir (bisa 30-60 detik)...${N}\r"
CAUSES=$(log show --last 14d --style compact --predicate 'eventMessage CONTAINS "Previous shutdown cause"' 2>/dev/null \
         | grep -oE 'cause: -?[0-9]+' | awk '{print $2}')
printf "%75s\r" ""
TOTAL=$(printf "%s\n" "$CAUSES" | grep -c .)
if [ "$TOTAL" -eq 0 ]; then
  info "Riwayat shutdown (14 hari)" "tidak ada data (Mac baru di-reset?)"
else
  NEG=$(printf "%s\n" "$CAUSES" | grep -c '^-')
  HARD=$(printf "%s\n" "$CAUSES" | grep -cx '3')
  info "Riwayat shutdown (14 hari)" "$TOTAL kali, $HARD paksa (tombol power), $NEG tidak normal"
  if [ "$NEG" -gt 0 ]; then
    CODES=$(printf "%s\n" "$CAUSES" | grep '^-' | sort | uniq -c | awk '{printf "%s(%sx) ", $2, $1}')
    warn "Ada $NEG shutdown tidak normal (kode: $CODES) — bisa terkait baterai/suhu/hardware."
  elif [ "$HARD" -ge 3 ]; then
    warn "Mac $HARD kali dimatikan paksa — tanyakan apakah sering hang/freeze."
  else
    ok "Riwayat shutdown normal"
  fi
fi

# =============================================================================
section "6. Komponen Lain"
# =============================================================================
SP_DISP=$(system_profiler -json SPDisplaysDataType 2>/dev/null)
GPU=$(jkey "$SP_DISP" sppci_model)
RES=$(jkey "$SP_DISP" _spdisplays_resolution)
[ -n "$GPU" ] && info "GPU" "$GPU"
[ -n "$RES" ] && info "Resolusi layar" "$RES"

CAMS=$(system_profiler -json SPCameraDataType 2>/dev/null | sed -n 's/^[[:space:]]*"_name"[[:space:]]*:[[:space:]]*"\(.*\)".*/\1/p' | paste -sd'|' - | sed 's/|/, /g')
if [ -n "$CAMS" ]; then ok "Kamera terdeteksi ($CAMS)"; else warn "Kamera tidak terdeteksi"; fi

WIFI_DEV=$(networksetup -listallhardwareports 2>/dev/null | awk '/Hardware Port: (Wi-Fi|AirPort)/{getline; print $2; exit}')
if [ -n "$WIFI_DEV" ]; then ok "Wi-Fi terdeteksi ($WIFI_DEV)"; else warn "Wi-Fi tidak terdeteksi"; fi

if system_profiler -json SPBluetoothDataType 2>/dev/null | grep -qiE 'controller_address|controller_state|local_device_title'; then
  ok "Bluetooth terdeteksi"
else
  warn "Bluetooth tidak terdeteksi"
fi

AUD=$(system_profiler -json SPAudioDataType 2>/dev/null | sed -n 's/^[[:space:]]*"_name"[[:space:]]*:[[:space:]]*"\(.*\)".*/\1/p' \
      | grep -v '^coreaudio_device$' | paste -sd'|' - | sed 's/|/, /g')
info "Perangkat audio" "${AUD:-tidak terbaca}"

# =============================================================================
#  Tes interaktif
# =============================================================================
HTML=/tmp/cek-mac-tes.html
write_html() {
cat > "$HTML" <<'HTMLEOF'
<!DOCTYPE html><html lang="id"><head><meta charset="utf-8"><title>Tes Keyboard, Trackpad &amp; Layar</title>
<style>
body{font-family:-apple-system,sans-serif;background:#1d1d1f;color:#f5f5f7;margin:0;padding:24px;user-select:none}
h1{font-size:20px;margin:0 0 4px}p{color:#a1a1a6;margin:4px 0 14px;font-size:14px}
.kb{display:inline-block;background:#2c2c2e;padding:12px;border-radius:12px}
.row{display:flex;gap:6px;margin-bottom:6px}
.k{height:44px;min-width:44px;padding:0 6px;border-radius:6px;background:#3a3a3c;display:flex;align-items:center;justify-content:center;font-size:12px;box-sizing:border-box}
.k.on{background:#30d158;color:#000}.k.now{outline:2px solid #fff}
.w15{min-width:68px}.w175{min-width:80px}.w225{min-width:104px}.sp{min-width:250px}
#stat,#padstat{font-size:15px;margin:12px 0}
.btn{background:#0a84ff;color:#fff;border:0;border-radius:8px;padding:10px 16px;font-size:14px;margin-right:8px;cursor:pointer}
#pad{height:180px;border:2px dashed #636366;border-radius:12px;position:relative;overflow:hidden}
#pad canvas{position:absolute;left:0;top:0}
#screen{position:fixed;left:0;top:0;right:0;bottom:0;display:none;z-index:9;cursor:none}
</style></head><body>
<h1>1. Tes Keyboard</h1>
<p>Tekan setiap tombol satu per satu; tombol yang berfungsi berubah hijau. Untuk F1–F12 tahan <b>fn</b>. Jangan tekan Cmd+Q / Cmd+W. Perhatikan juga lampu latar keyboard.</p>
<div class="kb" id="kb"></div>
<div id="stat"></div>
<button class="btn" onclick="resetKb()">Ulangi tes keyboard</button>
<h1 style="margin-top:24px">2. Tes Layar (dead pixel)</h1>
<p>Layar penuh akan berganti warna hitam, putih, merah, hijau, biru, abu-abu. Klik atau tekan spasi untuk warna berikutnya. Cari titik yang warnanya beda, belang, atau cahaya bocor di tepi. Esc untuk keluar.</p>
<button class="btn" onclick="startScreen()">Mulai tes layar</button>
<h1 style="margin-top:24px">3. Tes Trackpad</h1>
<p>Gerakkan kursor dan klik di keempat sudut serta tengah trackpad, klik kanan (dua jari), scroll, dan seret (klik sambil geser).</p>
<div id="pad"></div>
<div id="padstat">Klik: 0 · Klik kanan: 0 · Scroll: belum</div>
<div id="screen"></div>
<script>
const L={Escape:"esc",Backquote:"`",Minus:"-",Equal:"=",Backspace:"delete",Tab:"tab",BracketLeft:"[",BracketRight:"]",Backslash:"\\",CapsLock:"caps lock",Semicolon:";",Quote:"'",Enter:"return",ShiftLeft:"shift",ShiftRight:"shift",Comma:",",Period:".",Slash:"/",ControlLeft:"control",AltLeft:"option",MetaLeft:"command",Space:"spasi",MetaRight:"command",AltRight:"option",ArrowLeft:"←",ArrowUp:"↑",ArrowDown:"↓",ArrowRight:"→"};
const W={Backspace:"w15",Tab:"w15",CapsLock:"w175",Enter:"w175",ShiftLeft:"w225",ShiftRight:"w225",Space:"sp",MetaLeft:"w15",MetaRight:"w15"};
const R=["Escape F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12",
"Backquote Digit1 Digit2 Digit3 Digit4 Digit5 Digit6 Digit7 Digit8 Digit9 Digit0 Minus Equal Backspace",
"Tab KeyQ KeyW KeyE KeyR KeyT KeyY KeyU KeyI KeyO KeyP BracketLeft BracketRight Backslash",
"CapsLock KeyA KeyS KeyD KeyF KeyG KeyH KeyJ KeyK KeyL Semicolon Quote Enter",
"ShiftLeft KeyZ KeyX KeyC KeyV KeyB KeyN KeyM Comma Period Slash ShiftRight",
"ControlLeft AltLeft MetaLeft Space MetaRight AltRight ArrowLeft ArrowUp ArrowDown ArrowRight"];
const kb=document.getElementById("kb"),els={};
R.forEach(r=>{const d=document.createElement("div");d.className="row";r.split(" ").forEach(c=>{const k=document.createElement("div");k.className="k "+(W[c]||"");k.textContent=L[c]||c.replace(/^Key|^Digit/,"");els[c]=k;d.appendChild(k)});kb.appendChild(d)});
const total=Object.keys(els).length;let done=new Set();
function upd(){document.getElementById("stat").textContent=done.size+" dari "+total+" tombol berfungsi"+(done.size===total?" — semua tombol OK ✅":"")}
function resetKb(){done=new Set();Object.values(els).forEach(k=>k.classList.remove("on"));upd()}
upd();
const colors=["#000","#fff","#f00","#0f0","#00f","#808080"];let ci=0,screenOn=false;const sc=document.getElementById("screen");
function fsEl(){return document.fullscreenElement||document.webkitFullscreenElement}
function startScreen(){screenOn=true;ci=0;sc.style.background=colors[0];sc.style.display="block";const e=document.documentElement;try{(e.requestFullscreen||e.webkitRequestFullscreen).call(e)}catch(x){}}
function stopScreen(){screenOn=false;sc.style.display="none";if(fsEl()){try{(document.exitFullscreen||document.webkitExitFullscreen).call(document)}catch(x){}}}
function nextColor(){ci++;if(ci>=colors.length){stopScreen();return}sc.style.background=colors[ci]}
sc.addEventListener("click",nextColor);
["fullscreenchange","webkitfullscreenchange"].forEach(ev=>document.addEventListener(ev,()=>{if(!fsEl()&&screenOn)stopScreen()}));
document.addEventListener("keydown",e=>{if(screenOn){if(e.code!=="Escape")nextColor();e.preventDefault();return}
 const k=els[e.code];if(k){k.classList.add("on","now");setTimeout(()=>k.classList.remove("now"),200);done.add(e.code);upd()}e.preventDefault()});
const pad=document.getElementById("pad"),cv=document.createElement("canvas");pad.appendChild(cv);
cv.width=pad.clientWidth;cv.height=pad.clientHeight;const cx=cv.getContext("2d");let last=null,cl=0,rc=0,sw=false;
function st(){document.getElementById("padstat").textContent="Klik: "+cl+" · Klik kanan: "+rc+" · Scroll: "+(sw?"terdeteksi ✅":"belum")}
pad.addEventListener("mousemove",e=>{const r=cv.getBoundingClientRect(),x=e.clientX-r.left,y=e.clientY-r.top;cx.strokeStyle=e.buttons?"#30d158":"#0a84ff";cx.lineWidth=e.buttons?4:2;if(last){cx.beginPath();cx.moveTo(last[0],last[1]);cx.lineTo(x,y);cx.stroke()}last=[x,y]});
pad.addEventListener("mouseleave",()=>last=null);
pad.addEventListener("click",()=>{cl++;st()});
pad.addEventListener("contextmenu",e=>{e.preventDefault();rc++;st()});
pad.addEventListener("wheel",e=>{e.preventDefault();sw=true;st()},{passive:false});
</script></body></html>
HTMLEOF
}

STRESS_PIDS=""
stress_test() {
  local secs=60 t i
  note "Menjalankan beban penuh di $NCPU core selama $secs detik. Kipas (jika ada) seharusnya terdengar."
  for i in $(seq 1 "$NCPU"); do yes > /dev/null & STRESS_PIDS="$STRESS_PIDS $!"; done
  trap 'kill $STRESS_PIDS 2>/dev/null; exit 130' INT TERM
  for ((t=secs; t>0; t--)); do printf "\r    Sisa %2d detik... " "$t"; sleep 1; done
  THERM=$(pmset -g therm 2>/dev/null)
  kill $STRESS_PIDS 2>/dev/null; wait $STRESS_PIDS 2>/dev/null
  STRESS_PIDS=""; trap - INT TERM
  printf "\r%30s\r" ""
  SPEED=$(printf "%s\n" "$THERM" | awk -F'= *' '/CPU_Speed_Limit/{print $2; exit}' | tr -d ' ')
  if is_num "$SPEED" && [ "$SPEED" -lt 100 ]; then
    warn "CPU di-throttle ke ${SPEED}% saat beban — pendinginan kurang baik (pasta termal kering/kipas kotor?)."
  fi
  if ask "Selama tes, Mac tetap lancar, tidak mati sendiri, dan kipas tidak berbunyi kasar?"; then
    ok "Tes beban CPU 60 detik: lolos"
  else
    bad "Tes beban CPU: ada masalah menurut penguji"
  fi
}

if [ $INTERACTIVE -eq 1 ]; then
  section "7. Tes Interaktif"
  if ask "Lanjut ke tes interaktif (speaker, kamera, keyboard, layar, trackpad, beban CPU)?"; then

    if ask "Tes speaker sekarang? (volume dinaikkan sementara)"; then
      VOL=$(asuser osascript -e 'output volume of (get volume settings)' 2>/dev/null)
      asuser osascript -e 'set volume without output muted' -e 'set volume output volume 60' 2>/dev/null
      for s in Glass Ping Hero; do asuser afplay "/System/Library/Sounds/$s.aiff" 2>/dev/null; done
      if say -v '?' 2>/dev/null | grep -q '^Damayanti'; then
        asuser say -v Damayanti "Tes speaker. Satu, dua, tiga." 2>/dev/null
      else
        asuser say "Speaker test. One, two, three." 2>/dev/null
      fi
      is_num "$VOL" && asuser osascript -e "set volume output volume $VOL" 2>/dev/null
      if ask "Suara terdengar jernih dari kedua sisi, tanpa kresek/pecah?"; then
        ok "Speaker: jernih"; else bad "Speaker: bermasalah menurut penguji"; fi
    fi

    if ask "Buka Photo Booth untuk tes kamera & mikrofon?"; then
      asuser open -a "Photo Booth" 2>/dev/null
      note "Lihat gambar kamera, lalu rekam video pendek sambil bicara dan putar ulang untuk tes mikrofon."
      if ask "Kamera jernih dan suara rekaman mikrofon terdengar?"; then
        ok "Kamera & mikrofon: berfungsi"; else bad "Kamera/mikrofon: bermasalah menurut penguji"; fi
    fi

    if ask "Buka halaman tes keyboard, layar (dead pixel), dan trackpad di browser?"; then
      write_html
      asuser open "$HTML"
      note "Ikuti petunjuk di halaman. Kembali ke Terminal ini setelah selesai."
      if ask "Semua tombol keyboard berfungsi (tidak macet/dobel)?"; then
        ok "Keyboard: semua tombol berfungsi"; else bad "Keyboard: ada tombol bermasalah"; fi
      if ask "Layar bersih tanpa dead pixel, belang, bercak, atau cahaya bocor berlebihan?"; then
        ok "Layar: baik"; else bad "Layar: ada cacat menurut penguji"; fi
      if ask "Trackpad responsif, klik terasa di seluruh area, scroll & klik kanan berfungsi?"; then
        ok "Trackpad: baik"; else bad "Trackpad: bermasalah menurut penguji"; fi
    fi

    if ask "Jalankan tes beban CPU 60 detik (cek panas, kipas, dan kestabilan)?"; then
      stress_test
    fi
  fi
fi

# =============================================================================
section "RINGKASAN"
# =============================================================================
NP=${#PROBLEMS[@]}; NW=${#WARNINGS[@]}
if [ "$NP" -gt 0 ]; then
  printf "  ${R}${B}Ada %d MASALAH serius${N} dan %d hal yang perlu diperhatikan.\n" "$NP" "$NW"
  log "  HASIL: $NP masalah serius, $NW hal perlu diperhatikan."
elif [ "$NW" -gt 0 ]; then
  printf "  ${Y}${B}Tidak ada masalah serius${N}, tetapi ada %d hal yang perlu dicek/ditanyakan.\n" "$NW"
  log "  HASIL: tidak ada masalah serius, $NW hal perlu diperhatikan."
else
  printf "  ${G}${B}Semua pemeriksaan otomatis lolos.${N} Tetap lakukan pengecekan fisik di bawah.\n"
  log "  HASIL: semua pemeriksaan otomatis lolos."
fi
if [ "$NP" -gt 0 ]; then
  printf "\n  ${R}Masalah:${N}\n"; log ""; log "  Masalah:"
  for m in "${PROBLEMS[@]}"; do printf "   ${R}✘${N} %s\n" "$m"; log "   - $m"; done
fi
if [ "$NW" -gt 0 ]; then
  printf "\n  ${Y}Perlu diperhatikan:${N}\n"; log ""; log "  Perlu diperhatikan:"
  for m in "${WARNINGS[@]}"; do printf "   ${Y}!${N} %s\n" "$m"; log "   - $m"; done
fi

section "CHECKLIST MANUAL (tidak bisa dicek oleh script)"
while IFS= read -r line; do
  printf "  ☐ %s\n" "$line"; log "  [ ] $line"
done <<'EOF'
Nomor seri di bodi bawah/dus sama dengan di atas; cek garansi & model di checkcoverage.apple.com
Jalankan Apple Diagnostics. Apple Silicon: matikan, tahan tombol power sampai "Options", lalu Cmd+D. Intel: nyalakan sambil tahan D
Pengaturan Sistem > Umum > Mengenai: lihat "Riwayat Komponen dan Servis" (jika ada) untuk komponen non-asli
Bodi: penyok, retak di sudut, engsel kendor, sekrup bawah rusak (tanda pernah dibongkar)
Baterai kembung: taruh di meja datar, bodi tidak goyang, trackpad tidak terangkat/keras diklik
Layar: lapisan mengelupas (staingate) di MacBook Pro/Air Retina lama; belang bawah layar saat dibuka lebar (flexgate, MBP 2016-2018)
Keyboard butterfly (MacBook Pro 2016-2019, Air 2018-2019, MacBook 12") rawan macet/dobel: tes lebih teliti
Colokkan charger ke SETIAP port USB-C/Thunderbolt/MagSafe dan pastikan mengisi; tes juga port lain (HDMI, SD, jack audio)
Wi-Fi: sambungkan ke hotspot HP. Bluetooth: pasangkan HP/earphone. Touch ID: daftarkan sidik jari
Pakai Mac 15-30 menit: perhatikan panas berlebih, bunyi kipas kasar, atau mati mendadak
Saat deal: penjual sign out Apple ID, matikan Find My, lalu "Hapus Konten dan Pengaturan" di depan Anda
Setelah reset, saat setup awal TIDAK boleh muncul layar "Remote Management"/"Manajemen Jarak Jauh"
Minta dus, charger asli, dan nota pembelian bila ada
EOF

[ $IS_ROOT -eq 1 ] && [ -n "$SUDO_USER" ] && chown "$SUDO_USER" "$REPORT" 2>/dev/null
printf "\n  Laporan tersimpan di: ${B}%s${N}\n\n" "$REPORT"
