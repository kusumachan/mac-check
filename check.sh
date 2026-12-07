#!/bin/bash
# check.sh
# Read-only initial inspection for a used MacBook.
# Compatible with macOS Bash 3.2; no third-party dependencies.

set -u

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

section() {
  printf "\n${CYAN}${BOLD}=== %s ===${RESET}\n" "$1"
}

ok()   { printf "${GREEN}[OK]${RESET} %s\n" "$1"; }
warn() { printf "${YELLOW}[CHECK]${RESET} %s\n" "$1"; }
bad()  { printf "${RED}[ALERT]${RESET} %s\n" "$1"; }
item() { printf "  %-24s %s\n" "$1" "$2"; }

get_value() {
  # Extract the first matching "Key: Value" line from system_profiler output.
  /usr/bin/awk -F': ' -v key="$1" '$1 ~ key {print substr($0, index($0, ": ") + 2); exit}'
}

section "IDENTITAS & HARDWARE"
HW="$(/usr/sbin/system_profiler SPHardwareDataType 2>/dev/null)"
MODEL="$(printf '%s\n' "$HW" | get_value 'Model Name')"
IDENTIFIER="$(printf '%s\n' "$HW" | get_value 'Model Identifier')"
CHIP="$(printf '%s\n' "$HW" | get_value 'Chip')"
PROCESSOR="$(printf '%s\n' "$HW" | get_value 'Processor Name')"
MEMORY="$(printf '%s\n' "$HW" | get_value 'Memory')"
SERIAL="$(printf '%s\n' "$HW" | get_value 'Serial Number')"
OS="$(/usr/bin/sw_vers -productVersion 2>/dev/null)"
BUILD="$(/usr/bin/sw_vers -buildVersion 2>/dev/null)"

item "Model" "${MODEL:-Tidak terbaca}"
item "Model Identifier" "${IDENTIFIER:-Tidak terbaca}"
item "Chip" "${CHIP:-${PROCESSOR:-Tidak terbaca}}"
item "Memory" "${MEMORY:-Tidak terbaca}"
item "macOS" "${OS:-Tidak terbaca} (build ${BUILD:-?})"
item "Serial Number" "${SERIAL:-Tidak terbaca}"

if [ -n "${MEMORY:-}" ]; then
  case "$MEMORY" in
    *16*GB*|*24*GB*|*32*GB*|*36*GB*|*48*GB*|*64*GB*|*96*GB*|*128*GB*)
      ok "RAM terdeteksi: $MEMORY"
      ;;
    *)
      warn "Pastikan kapasitas RAM sesuai iklan. Terbaca: $MEMORY"
      ;;
  esac
fi

section "BATERAI"
POWER="$(/usr/sbin/system_profiler SPPowerDataType 2>/dev/null)"
CYCLE="$(printf '%s\n' "$POWER" | get_value 'Cycle Count')"
CONDITION="$(printf '%s\n' "$POWER" | get_value 'Condition')"
CAPACITY="$(printf '%s\n' "$POWER" | get_value 'Maximum Capacity')"
CHARGING="$(printf '%s\n' "$POWER" | get_value 'Charging')"
FULL="$(printf '%s\n' "$POWER" | get_value 'Full Charge Capacity')"
DESIGN="$(printf '%s\n' "$POWER" | get_value 'Design Capacity')"

item "Cycle Count" "${CYCLE:-Tidak tersedia}"
item "Condition" "${CONDITION:-Tidak tersedia}"
item "Maximum Capacity" "${CAPACITY:-Tidak tersedia}"
item "Charging" "${CHARGING:-Tidak tersedia}"
item "Full Charge Capacity" "${FULL:-Tidak tersedia}"
item "Design Capacity" "${DESIGN:-Tidak tersedia}"

if [ -n "${CONDITION:-}" ]; then
  case "$CONDITION" in
    Normal) ok "Battery Condition: Normal" ;;
    *) warn "Status baterai perlu diperiksa: $CONDITION" ;;
  esac
fi

if [ -n "${CAPACITY:-}" ]; then
  CAP_NUM="$(printf '%s' "$CAPACITY" | /usr/bin/tr -cd '0-9')"
  if [ -n "$CAP_NUM" ]; then
    if [ "$CAP_NUM" -ge 85 ]; then
      ok "Maximum Capacity ${CAP_NUM}% (target inspeksi >=85%)"
    elif [ "$CAP_NUM" -ge 80 ]; then
      warn "Maximum Capacity ${CAP_NUM}%: pertimbangkan biaya penggantian baterai"
    else
      bad "Maximum Capacity ${CAP_NUM}%: baterai sudah cukup aus"
    fi
  fi
fi

section "STORAGE"
DISK="$(/usr/sbin/diskutil info disk0 2>/dev/null)"
DISK_NAME="$(printf '%s\n' "$DISK" | get_value 'Device / Media Name')"
DISK_SIZE="$(printf '%s\n' "$DISK" | get_value 'Disk Size')"
DISK_TYPE="$(printf '%s\n' "$DISK" | get_value 'Solid State')"
item "Device / Media Name" "${DISK_NAME:-Tidak tersedia}"
item "Disk Size" "${DISK_SIZE:-Tidak tersedia}"
item "Solid State" "${DISK_TYPE:-Tidak tersedia}"
printf "\n"
df -h / | /usr/bin/awk 'NR==1 {print "  " $0} NR==2 {print "  " $0}'

section "STATUS MDM / ENROLLMENT"
MDM="$(/usr/bin/profiles status -type enrollment 2>&1)"
printf '%s\n' "$MDM" | /usr/bin/sed 's/^/  /'
if printf '%s\n' "$MDM" | /usr/bin/grep -Eqi 'MDM enrollment: No|Enrolled via DEP: No'; then
  warn "Output menunjukkan status enrollment tertentu = No. Ini bukan jaminan bebas MDM."
else
  warn "Baca output enrollment di atas. Status dapat berbeda menurut versi macOS."
fi
warn "Konfirmasi akhir: erase Mac, sambungkan internet, lalu pastikan Setup Assistant tidak menampilkan Remote Management."

section "DISPLAY & GRAPHICS"
DISPLAY_INFO="$(/usr/sbin/system_profiler SPDisplaysDataType 2>/dev/null)"
printf '%s\n' "$DISPLAY_INFO" | /usr/bin/awk '
  /Chipset Model:|Resolution:|Retina:|Display Type:|Online:|Main Display:/ {
    print "  " $0
  }'
warn "Dead pixel, white spot, flicker, dan bekas keyboard harus diperiksa secara visual."

section "APPLE DIAGNOSTICS & CATATAN"
item "Apple Diagnostics" "Matikan Mac > tahan tombol power > saat Startup Options tekan Command-D"
item "Serial verification" "Cocokkan serial di macOS, bodi, dan bukti pembelian bila tersedia."
item "Activation Lock" "Penjual harus sign out Apple Account dan mematikan Find My."
item "Remote Management" "Harus lolos aktivasi online setelah erase; jangan hanya mengandalkan output profiles."
item "Hardware test" "Tes keyboard, trackpad, speaker, mic, webcam, Wi-Fi, Bluetooth, port, dan charger."

section "RINGKASAN"
printf "  Laporan ini adalah pemeriksaan awal, bukan sertifikat kondisi perangkat.\n"
printf "  Jangan transfer sebelum identitas, fungsi hardware, Activation Lock,\n"
printf "  dan aktivasi online setelah reset berhasil diverifikasi.\n\n"

if [ -t 1 ]; then
  printf "Simpan laporan ke file? [y/N] "
  read -r SAVE
  case "$SAVE" in
    y|Y)
      OUT="$HOME/Desktop/macbook-check-$(date +%Y%m%d-%H%M%S).txt"
      # Re-run into a file is intentionally avoided; capture the current terminal
      # output with script(1) instead if a full transcript is required.
      printf "Untuk menyimpan seluruh output, jalankan:\n  ./macbook-check.sh | tee ~/Desktop/macbook-check.txt\n"
      ;;
  esac
fi
