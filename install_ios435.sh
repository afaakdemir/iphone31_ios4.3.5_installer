#!/usr/bin/env bash
# ==============================================================================
# iPhone 4 GSM (iPhone3,1 / N90AP) - iOS 4.3.5 (8L1) on iOS 5.1.1 (9B206) Kernel
# Automated Installer, Backup & Patcher (via Legacy iOS Kit SSH Ramdisk)
# Otomatik Kurulum, Yedekleme ve Yama Scripti (Legacy iOS Kit SSH Ramdisk ile)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="${WORK_DIR:-$SCRIPT_DIR/work}"
SSH_PORT="${SSH_PORT:-6414}"
SSH_PASS="${SSH_PASS:-alpine}"
XPWNTOOL="${XPWNTOOL:-}"
DMG_TOOL="${DMG_TOOL:-}"

# Language configuration: UI_LANG=en|tr (auto-detected from system LANG for CLI)
UI_LANG_EXPLICIT=0
if [[ -n "${UI_LANG:-}" ]]; then
  UI_LANG_EXPLICIT=1
else
  case "${LC_ALL:-${LANG:-en}}" in
    tr*|TR*) UI_LANG="tr" ;;
    *)       UI_LANG="en" ;;
  esac
fi

# Parse optional leading --lang / -l flag
while [[ $# -gt 0 ]]; do
  case "$1" in
    --lang|-l)
      [[ $# -ge 2 ]] || { echo "Error: --lang requires 'en' or 'tr'" >&2; exit 1; }
      UI_LANG="$2"
      UI_LANG_EXPLICIT=1
      shift 2
      ;;
    --lang=*)
      UI_LANG="${1#--lang=}"
      UI_LANG_EXPLICIT=1
      shift
      ;;
    *)
      break
      ;;
  esac
done

case "$UI_LANG" in
  tr|TR) UI_LANG="tr" ;;
  en|EN) UI_LANG="en" ;;
  *)
    echo "Unsupported language: '$UI_LANG' (use 'en' or 'tr')" >&2
    exit 1
    ;;
esac

# iOS 4.3.5 (8L1) iPhone3,1 Root Filesystem DMG & public decryption key
IOS435_ROOTFS_DMG="038-2288-002.dmg"
IOS435_ROOTFS_KEY="e5e061077217c4937e14d9c4ae1eeb8d69827aa4838168033dd5f1806ab485306a8aa3cf"

SSH_OPTS=(
  -p "$SSH_PORT"
  -o StrictHostKeyChecking=no
  -o UserKnownHostsFile=/dev/null
  -o HostKeyAlgorithms=+ssh-rsa
  -o KexAlgorithms=+diffie-hellman-group1-sha1,diffie-hellman-group14-sha1
  -o ConnectTimeout=8
)

# Bilingual message helpers (Bash 3.2+ compatible)
msg() {
  if [[ "$UI_LANG" == "tr" ]]; then
    printf '%s' "$1"
  else
    printf '%s' "$2"
  fi
}

log()  { printf "\033[1;34m[*]\033[0m %s\n" "$(msg "$1" "$2")"; }
ok()   { printf "\033[1;32m[+]\033[0m %s\n" "$(msg "$1" "$2")"; }
warn() { printf "\033[1;33m[!]\033[0m %s\n" "$(msg "$1" "$2")"; }
err()  { printf "\033[1;31m[x]\033[0m %s\n" "$(msg "$1" "$2")" >&2; exit 1; }

find_xpwntool() {
  if [[ -n "$XPWNTOOL" && -x "$XPWNTOOL" ]]; then
    echo "$XPWNTOOL"
    return
  fi
  if command -v xpwntool >/dev/null 2>&1; then
    command -v xpwntool
    return
  fi
  local candidates=(
    "$HOME/3gs_re/Legacy-iOS-Kit/bin/macos/xpwntool"
    "$HOME/Legacy-iOS-Kit/bin/macos/xpwntool"
    "$HOME/Legacy-iOS-Kit/bin/linux/x86_64/xpwntool"
    "$SCRIPT_DIR/../Legacy-iOS-Kit/bin/macos/xpwntool"
  )
  for c in "${candidates[@]}"; do
    if [[ -x "$c" ]]; then
      echo "$c"
      return
    fi
  done
  err \
    "xpwntool bulunamadi! Legacy iOS Kit kuruluysa XPWNTOOL=/yol/xpwntool olarak belirtin." \
    "xpwntool not found! If Legacy iOS Kit is installed, set XPWNTOOL=/path/to/xpwntool."
}

find_dmg_tool() {
  if [[ -n "$DMG_TOOL" && -x "$DMG_TOOL" ]]; then
    echo "$DMG_TOOL"
    return
  fi
  if command -v dmg >/dev/null 2>&1; then
    command -v dmg
    return
  fi
  local candidates=(
    "$HOME/3gs_re/Legacy-iOS-Kit/bin/macos/dmg"
    "$HOME/Legacy-iOS-Kit/bin/macos/dmg"
    "$HOME/Legacy-iOS-Kit/bin/linux/x86_64/dmg"
    "$SCRIPT_DIR/../Legacy-iOS-Kit/bin/macos/dmg"
  )
  for c in "${candidates[@]}"; do
    if [[ -x "$c" ]]; then
      echo "$c"
      return
    fi
  done
  err \
    "dmg araci bulunamadi! Legacy iOS Kit kuruluysa DMG_TOOL=/yol/dmg olarak belirtin." \
    "dmg tool not found! If Legacy iOS Kit is installed, set DMG_TOOL=/path/to/dmg."
}

require_deps() {
  command -v python3 >/dev/null 2>&1 || err "python3 gerekli!" "python3 is required!"
  command -v sshpass >/dev/null 2>&1 || err \
    "sshpass gerekli! (macOS: brew install hudochenkov/sshpass/sshpass)" \
    "sshpass is required! (macOS: brew install hudochenkov/sshpass/sshpass)"
  command -v ssh >/dev/null 2>&1 || err "ssh gerekli!" "ssh is required!"
}

rssh() {
  sshpass -p "$SSH_PASS" ssh "${SSH_OPTS[@]}" root@127.0.0.1 "$@"
}

check_ramdisk() {
  local require_os="${1:-yes}"
  log \
    "SSH Ramdisk baglantisi kontrol ediliyor (127.0.0.1:$SSH_PORT)..." \
    "Checking SSH Ramdisk connection (127.0.0.1:$SSH_PORT)..."
  rssh 'echo CONNECTED' | grep -q CONNECTED || err \
    "SSH Ramdisk'e baglanilamadi! Legacy iOS Kit ile SSH Ramdisk acip (port $SSH_PORT) tekrar deneyin." \
    "Could not connect to SSH Ramdisk! Boot SSH Ramdisk via Legacy iOS Kit (port $SSH_PORT) and try again."
  log \
    "Disk bolumleri (/mnt1 ve /mnt2) mount ediliyor..." \
    "Mounting disk partitions (/mnt1 and /mnt2)..."
  rssh '
    mkdir -p /mnt1 /mnt2
    mount_hfs /dev/disk0s1s1 /mnt1 2>/dev/null || true
    mount_hfs /dev/disk0s1s2 /mnt2 2>/dev/null || true
    mount
  ' | grep -q " /mnt1 " || err "/mnt1 mount edilemedi!" "Failed to mount /mnt1!"
  rssh 'mount' | grep -q " /mnt2 " || err "/mnt2 mount edilemedi!" "Failed to mount /mnt2!"
  if [[ "$require_os" == "yes" ]]; then
    rssh 'ls /mnt1/System/Library/CoreServices/SystemVersion.plist >/dev/null' || err \
      "/mnt1 uzerinde gecerli iOS bulunamadi!" \
      "No valid iOS installation found on /mnt1!"
  fi
  ok \
    "SSH Ramdisk bagli ve /mnt1 + /mnt2 hazir." \
    "SSH Ramdisk connected and /mnt1 + /mnt2 ready."
}

cmd_backup_511() {
  require_deps
  check_ramdisk no
  mkdir -p "$WORK_DIR/backup_511"

  log \
    "Cihazdaki iOS surumu dogrulaniyor..." \
    "Verifying iOS version on device..."
  rssh 'grep -A1 ProductVersion /mnt1/System/Library/CoreServices/SystemVersion.plist' || true

  log \
    "iOS 5.1.1 kernelcache yedekleniyor..." \
    "Backing up iOS 5.1.1 kernelcache..."
  rssh 'cat /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache' > "$WORK_DIR/backup_511/kernelcache.511"
  [[ -s "$WORK_DIR/backup_511/kernelcache.511" ]] || err "kernelcache alinamadi!" "Failed to pull kernelcache!"

  log \
    "iOS 5.1.1 /usr/lib/dyld yedekleniyor..." \
    "Backing up iOS 5.1.1 /usr/lib/dyld..."
  rssh 'cat /mnt1/usr/lib/dyld' > "$WORK_DIR/backup_511/dyld.511"
  [[ -s "$WORK_DIR/backup_511/dyld.511" ]] || err "/usr/lib/dyld alinamadi!" "Failed to pull /usr/lib/dyld!"

  log \
    "iOS 5.1.1 Wi-Fi firmware (4329b1) yedekleniyor..." \
    "Backing up iOS 5.1.1 Wi-Fi firmware (4329b1)..."
  rssh 'tar -C /mnt1/usr/share/firmware -cf - wifi/4329b1' > "$WORK_DIR/backup_511/wifi_4329b1.tar"
  [[ -s "$WORK_DIR/backup_511/wifi_4329b1.tar" ]] || err "Wi-Fi firmware alinamadi!" "Failed to pull Wi-Fi firmware!"

  log \
    "iOS 5.1.1 /etc/fstab yedekleniyor..." \
    "Backing up iOS 5.1.1 /etc/fstab..."
  rssh 'cat /mnt1/etc/fstab' > "$WORK_DIR/backup_511/fstab.511"

  log \
    "Lockdown aktivasyon kayitlari yedekleniyor (opsiyonel)..." \
    "Backing up Lockdown activation records (optional)..."
  rssh 'tar -C /mnt2/root/Library -cf - Lockdown 2>/dev/null || true' > "$WORK_DIR/backup_511/lockdown.tar"

  ok \
    "Adim 1 tamamlandi! Yedekler: $WORK_DIR/backup_511" \
    "Step 1 complete! Backups saved to: $WORK_DIR/backup_511"
  echo ""
  if [[ "$UI_LANG" == "tr" ]]; then
    echo "Siradaki adim:"
    echo "  Tek komutla iOS 4.3.5 IPSW'yi cihaza yazip tum yamalari yukleyin:"
    echo "    $0 flash-435 /yol/iPhone3,1_4.3.5_8L1_Restore.ipsw"
    echo "  (Veya rootfs'yi kendiniz kurduysaniz: $0 install-435)"
  else
    echo "Next step:"
    echo "  Flash iOS 4.3.5 IPSW and apply all patches in a single command:"
    echo "    $0 flash-435 /path/to/iPhone3,1_4.3.5_8L1_Restore.ipsw"
    echo "  (Or if rootfs is already installed: $0 install-435)"
  fi
}

cmd_flash_435() {
  local ipsw="${1:-}"
  if [[ -z "$ipsw" ]]; then
    err \
      "Kullanim: $0 flash-435 /yol/iPhone3,1_4.3.5_8L1_Restore.ipsw" \
      "Usage: $0 flash-435 /path/to/iPhone3,1_4.3.5_8L1_Restore.ipsw"
  fi
  if [[ ! -f "$ipsw" ]]; then
    err \
      "IPSW dosyasi bulunamadi: $ipsw" \
      "IPSW file not found: $ipsw"
  fi

  require_deps
  command -v unzip >/dev/null 2>&1 || err "unzip gerekli!" "unzip is required!"
  local dmg_bin
  dmg_bin="$(find_dmg_tool)"

  log \
    "SSH Ramdisk baglantisi kontrol ediliyor (127.0.0.1:$SSH_PORT)..." \
    "Checking SSH Ramdisk connection (127.0.0.1:$SSH_PORT)..."
  rssh 'echo CONNECTED' | grep -q CONNECTED || err \
    "SSH Ramdisk'e baglanilamadi! Legacy iOS Kit ile SSH Ramdisk acip (port $SSH_PORT) tekrar deneyin." \
    "Could not connect to SSH Ramdisk! Boot SSH Ramdisk via Legacy iOS Kit (port $SSH_PORT) and try again."

  if rssh 'mount' | grep -q " /mnt1 "; then
    if rssh 'command -v umount >/dev/null 2>&1 && (umount /mnt1 2>/dev/null || umount -f /mnt1 2>/dev/null)'; then
      log "/mnt1 basariyla unmount edildi." "/mnt1 unmounted successfully."
    else
      err \
        "/mnt1 zaten mount edilmis ve bu SSH Ramdisk'te 'umount' komutu yok! Lutfen cihazda yeni bir SSH Ramdisk oturumu acip (mount.sh calistirmadan) tekrar deneyin." \
        "/mnt1 is already mounted and this SSH Ramdisk has no 'umount' command! Please boot a fresh SSH Ramdisk session (without running mount.sh) and try again."
    fi
  fi

  [[ -s "$WORK_DIR/backup_511/kernelcache.511" ]] || err \
    "$WORK_DIR/backup_511/kernelcache.511 yok! Once '$0 backup-511' calistirin." \
    "$WORK_DIR/backup_511/kernelcache.511 missing! Run '$0 backup-511' first."
  [[ -s "$WORK_DIR/backup_511/wifi_4329b1.tar" ]] || err \
    "$WORK_DIR/backup_511/wifi_4329b1.tar yok! Once '$0 backup-511' calistirin." \
    "$WORK_DIR/backup_511/wifi_4329b1.tar missing! Run '$0 backup-511' first."
  [[ -s "$WORK_DIR/backup_511/dyld.511" ]] || err \
    "$WORK_DIR/backup_511/dyld.511 yok! Once '$0 backup-511' calistirin." \
    "$WORK_DIR/backup_511/dyld.511 missing! Run '$0 backup-511' first."

  mkdir -p "$WORK_DIR/rootfs_435"
  local enc_dmg="$WORK_DIR/rootfs_435/$IOS435_ROOTFS_DMG"
  local dec_dmg="$WORK_DIR/rootfs_435/rootfs_435_decrypted.dmg"
  local asr_dmg="$WORK_DIR/rootfs_435/rootfs_435_asr.dmg"

  if [[ ! -s "$dec_dmg" ]]; then
    log \
      "IPSW icinden $IOS435_ROOTFS_DMG cikariliyor..." \
      "Extracting $IOS435_ROOTFS_DMG from IPSW..."
    unzip -o -j "$ipsw" "$IOS435_ROOTFS_DMG" -d "$WORK_DIR/rootfs_435" || err \
      "$IOS435_ROOTFS_DMG bulunamadi! Dogru iPhone3,1_4.3.5_8L1_Restore.ipsw dosyasini verdiginizden emin olun." \
      "$IOS435_ROOTFS_DMG not found! Make sure you provided the official iPhone3,1_4.3.5_8L1_Restore.ipsw."

    log \
      "iOS 4.3.5 rootfs DMG sifresi cozuluyor..." \
      "Decrypting iOS 4.3.5 rootfs DMG..."
    "$dmg_bin" extract "$enc_dmg" "$dec_dmg" -k "$IOS435_ROOTFS_KEY" || err \
      "DMG sifre cozme basarisiz!" \
      "Failed to decrypt rootfs DMG!"
    rm -f "$enc_dmg"
  else
    log \
      "Daha once cozulmus rootfs kullaniliyor: $dec_dmg" \
      "Using previously decrypted rootfs: $dec_dmg"
  fi

  if [[ ! -s "$asr_dmg" ]]; then
    if [[ "$(uname -s)" != "Darwin" ]]; then
      err \
        "asr-uyumlu UDZO imaji olusturmak icin macOS (hdiutil + asr) gerekli! Hazir $asr_dmg dosyasini verin." \
        "macOS (hdiutil + asr) is required to build an asr-compatible UDZO image! Or place a prebuilt $asr_dmg there."
    fi
    log \
      "iOS 4.3.5 rootfs asr-uyumlu UDZO imaja donusturulup taraniyor (~30 sn)..." \
      "Converting iOS 4.3.5 rootfs to asr-compatible UDZO image & scanning (~30s)..."
    rm -f "$asr_dmg"
    hdiutil convert "$dec_dmg" -format UDZO -o "$asr_dmg" >/dev/null || err \
      "hdiutil convert basarisiz!" \
      "hdiutil convert failed!"
    asr imagescan --source "$asr_dmg" >/dev/null || err \
      "asr imagescan basarisiz!" \
      "asr imagescan failed!"
  else
    log \
      "Daha once hazirlanmis asr imaji kullaniliyor: $asr_dmg" \
      "Using previously built asr image: $asr_dmg"
  fi

  log \
    "asr imaji cihazdaki /mnt2 uzerine kopyalaniyor (~2 dk)..." \
    "Copying asr image to device /mnt2 (~2 min)..."
  rssh '
    mkdir -p /mnt2
    mount_hfs /dev/disk0s1s2 /mnt2 2>/dev/null || true
    cat > /mnt2/rootfs435_asr.dmg
  ' < "$asr_dmg"

  log \
    "Apple /usr/sbin/asr ile iOS 4.3.5 rootfs /dev/disk0s1s1 uzerine restore ediliyor (~1.5 dk)..." \
    "Restoring iOS 4.3.5 rootfs onto /dev/disk0s1s1 with Apple /usr/sbin/asr (~1.5 min)..."
  rssh '
    /usr/sbin/asr restore --source /mnt2/rootfs435_asr.dmg --target /dev/disk0s1s1 --erase --noprompt --noverify
    rm -f /mnt2/rootfs435_asr.dmg
    fsck_hfs -fy /dev/rdisk0s1s1
    mkdir -p /mnt1
    mount_hfs /dev/disk0s1s1 /mnt1
  '

  log \
    "/mnt2 (/private/var) iOS 4.3.5 icin sifirlaniyor (Lockdown korunuyor) ve Dictionaries/Wallpaper stash yapiliyor..." \
    "Resetting /mnt2 (/private/var) for iOS 4.3.5 (preserving Lockdown) and stashing Dictionaries/Wallpaper..."
  rssh '
    mkdir -p /tmp/save_ld
    if [ -d /mnt2/root/Library/Lockdown ]; then
      tar -C /mnt2/root/Library -cpf - Lockdown | tar -C /tmp/save_ld -xpf -
    fi
    for f in /mnt2/* /mnt2/.[!.]* /mnt2/..?*; do
      base="${f##*/}"
      case "$base" in
        .|..|.fseventsd) continue ;;
      esac
      rm -rf "$f" 2>/dev/null || true
    done
    tar -C /mnt1/private/var -cpf - . | tar -C /mnt2 -xpf -
    if [ -d /tmp/save_ld/Lockdown ]; then
      mkdir -p /mnt2/root/Library
      rm -rf /mnt2/root/Library/Lockdown
      tar -C /tmp/save_ld -cpf - Lockdown | tar -C /mnt2/root/Library -xpf -
    fi
    rm -rf /tmp/save_ld
    mkdir -p /mnt2/stash
    for d in Dictionaries Wallpaper; do
      if [ -d "/mnt1/Library/$d" ] && [ ! -L "/mnt1/Library/$d" ]; then
        rm -rf "/mnt2/stash/$d"
        mv "/mnt1/Library/$d" "/mnt2/stash/$d"
        ln -s "/private/var/stash/$d" "/mnt1/Library/$d"
      fi
    done
    df -h /mnt1
  '

  ok \
    "iOS 4.3.5 rootfs (asr + fsck_hfs temiz) ve /mnt2 basariyla hazirlandi!" \
    "iOS 4.3.5 rootfs (asr + fsck_hfs clean) and /mnt2 prepared successfully!"

  log \
    "Simdi tum kernel, dyld_511, ekran/SGX, Wi-Fi, kamera ve fstab yamalari uygulaniyor..." \
    "Now applying all kernel, dyld_511, display/SGX, Wi-Fi, camera, and fstab patches..."
  cmd_install_435
}

cmd_install_435() {
  require_deps
  local xpwntool_bin
  xpwntool_bin="$(find_xpwntool)"
  check_ramdisk no

  [[ -s "$WORK_DIR/backup_511/kernelcache.511" ]] || err \
    "$WORK_DIR/backup_511/kernelcache.511 yok! Once '$0 backup-511' calistirin." \
    "$WORK_DIR/backup_511/kernelcache.511 missing! Run '$0 backup-511' first."
  [[ -s "$WORK_DIR/backup_511/wifi_4329b1.tar" ]] || err \
    "$WORK_DIR/backup_511/wifi_4329b1.tar yok! Once '$0 backup-511' calistirin." \
    "$WORK_DIR/backup_511/wifi_4329b1.tar missing! Run '$0 backup-511' first."
  [[ -s "$WORK_DIR/backup_511/dyld.511" ]] || err \
    "$WORK_DIR/backup_511/dyld.511 yok! Once '$0 backup-511' calistirin." \
    "$WORK_DIR/backup_511/dyld.511 missing! Run '$0 backup-511' first."

  mkdir -p "$WORK_DIR/patched"

  log \
    "iOS 4.3.5 stok wifiFirmwareLoader, WiFiManager, keybagd ve mDNSResponder cihazdan cekiliyor..." \
    "Pulling stock iOS 4.3.5 wifiFirmwareLoader, WiFiManager, keybagd, and mDNSResponder from device..."
  rssh '
    [ -f /mnt1/usr/libexec/wifiFirmwareLoader.bak ] && cat /mnt1/usr/libexec/wifiFirmwareLoader.bak || cat /mnt1/usr/libexec/wifiFirmwareLoader
  ' > "$WORK_DIR/wifiFirmwareLoader_435"

  rssh '
    [ -f /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager.bak ] && cat /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager.bak || cat /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager
  ' > "$WORK_DIR/WiFiManager_435"

  rssh '
    [ -f /mnt1/usr/libexec/keybagd.bak ] && cat /mnt1/usr/libexec/keybagd.bak || cat /mnt1/usr/libexec/keybagd
  ' > "$WORK_DIR/keybagd_435"

  rssh '
    [ -f /mnt1/usr/sbin/mDNSResponder.bak ] && cat /mnt1/usr/sbin/mDNSResponder.bak || cat /mnt1/usr/sbin/mDNSResponder
  ' > "$WORK_DIR/mDNSResponder_435"

  log \
    "Kernel (SGX/Ekran + IOKit + Commpage + Wi-Fi + Kamera + cprotect), Wi-Fi binaryleri, keybagd ve mDNSResponder yamalanip SHA-256 dogrulaniyor..." \
    "Patching kernel (SGX/Display + IOKit + Commpage + Wi-Fi + Camera + cprotect), Wi-Fi binaries, keybagd, and mDNSResponder with SHA-256 verification..."
  python3 "$SCRIPT_DIR/patch_files.py" \
    --xpwntool "$xpwntool_bin" \
    --kernel-in "$WORK_DIR/backup_511/kernelcache.511" \
    --kernel-out "$WORK_DIR/patched/kernelcache.patched" \
    --wfl-in "$WORK_DIR/wifiFirmwareLoader_435" \
    --wfl-out "$WORK_DIR/patched/wifiFirmwareLoader" \
    --wm-in "$WORK_DIR/WiFiManager_435" \
    --wm-out "$WORK_DIR/patched/WiFiManager" \
    --keybagd-in "$WORK_DIR/keybagd_435" \
    --keybagd-out "$WORK_DIR/patched/keybagd" \
    --mdns-in "$WORK_DIR/mDNSResponder_435" \
    --mdns-out "$WORK_DIR/patched/mDNSResponder"

  log \
    "Yamali kernelcache cihaza yukleniyor..." \
    "Uploading patched kernelcache to device..."
  rssh '
    [ -f /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache.435.bak ] || cp -p /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache.435.bak 2>/dev/null || true
    cat > /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache
    chmod 644 /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache
  ' < "$WORK_DIR/patched/kernelcache.patched"

  log \
    "Yamali wifiFirmwareLoader yukleniyor..." \
    "Uploading patched wifiFirmwareLoader..."
  rssh '
    [ -f /mnt1/usr/libexec/wifiFirmwareLoader.bak ] || cp -p /mnt1/usr/libexec/wifiFirmwareLoader /mnt1/usr/libexec/wifiFirmwareLoader.bak
    cat > /mnt1/usr/libexec/wifiFirmwareLoader
    chmod 755 /mnt1/usr/libexec/wifiFirmwareLoader
  ' < "$WORK_DIR/patched/wifiFirmwareLoader"

  log \
    "Yamali WiFiManager yukleniyor..." \
    "Uploading patched WiFiManager..."
  rssh '
    [ -f /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager.bak ] || cp -p /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager.bak
    cat > /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager
    chmod 755 /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager
  ' < "$WORK_DIR/patched/WiFiManager"

  log \
    "Yamali keybagd yukleniyor (kalici /var/keybags/systembag.kb icin)..." \
    "Uploading patched keybagd (for persistent /var/keybags/systembag.kb)..."
  rssh '
    [ -f /mnt1/usr/libexec/keybagd.bak ] || cp -p /mnt1/usr/libexec/keybagd /mnt1/usr/libexec/keybagd.bak
    cat > /mnt1/usr/libexec/keybagd
    chmod 755 /mnt1/usr/libexec/keybagd
  ' < "$WORK_DIR/patched/keybagd"

  log \
    "Yamali mDNSResponder yukleniyor (DNS / App Switcher donma duzeltmesi)..." \
    "Uploading patched mDNSResponder (DNS / App Switcher freeze fix)..."
  rssh '
    [ -f /mnt1/usr/sbin/mDNSResponder.bak ] || cp -p /mnt1/usr/sbin/mDNSResponder /mnt1/usr/sbin/mDNSResponder.bak
    cat > /mnt1/usr/sbin/mDNSResponder
    chmod 755 /mnt1/usr/sbin/mDNSResponder
  ' < "$WORK_DIR/patched/mDNSResponder"

  log \
    "iOS 5.1.1 /usr/lib/dyld yukleniyor (4.3.5 dyld _vm_allocate/OOM hatasini onlemek icin)..." \
    "Uploading iOS 5.1.1 /usr/lib/dyld (prevents 4.3.5 dyld _vm_allocate/OOM crash)..."
  rssh '
    [ -f /mnt1/usr/lib/dyld.435.bak ] || cp -p /mnt1/usr/lib/dyld /mnt1/usr/lib/dyld.435.bak
    cat > /mnt1/usr/lib/dyld
    chmod 755 /mnt1/usr/lib/dyld
  ' < "$WORK_DIR/backup_511/dyld.511"

  log \
    "iOS 5.1.1 Wi-Fi firmware (4329b1) kopyalaniyor..." \
    "Copying iOS 5.1.1 Wi-Fi firmware (4329b1)..."
  rssh 'mkdir -p /mnt1/usr/share/firmware && tar -C /mnt1/usr/share/firmware -xf -' < "$WORK_DIR/backup_511/wifi_4329b1.tar"

  log \
    "5.1.1 GPT bolumlerine uygun /etc/fstab yaziliyor..." \
    "Writing /etc/fstab for 5.1.1 GPT partitions..."
  rssh 'printf "/dev/disk0s1s1 / hfs rw 0 1\n/dev/disk0s1s2 /private/var hfs rw 0 2\n" > /mnt1/etc/fstab'

  log \
    "Rootfs (/) alan acma (Dictionaries + Wallpaper -> /private/var/stash) yapiliyor..." \
    "Freeing rootfs (/) space (stashing Dictionaries + Wallpaper -> /private/var/stash)..."
  rssh '
    mkdir -p /mnt2/stash
    for d in Dictionaries Wallpaper; do
      if [ -d "/mnt1/Library/$d" ] && [ ! -L "/mnt1/Library/$d" ]; then
        rm -rf "/mnt2/stash/$d"
        mv "/mnt1/Library/$d" "/mnt2/stash/$d"
        ln -s "/private/var/stash/$d" "/mnt1/Library/$d"
      fi
    done
    df -h /mnt1
  '

  log \
    "Keychain ve 5.1.1 keybag/cache temizleniyor (Wi-Fi ve 4.3.5 acilis uyumu icin)..." \
    "Cleaning 5.1.1 Keychain, keybag, and caches (for Wi-Fi & 4.3.5 boot compatibility)..."
  rssh '
    if [ -f /mnt2/Keychains/keychain-2.db ]; then
      mv /mnt2/Keychains/keychain-2.db /mnt2/Keychains/keychain-2.db.bak
    fi
    if [ -f /mnt2/keybags/systembag.kb ] && [ ! -f /mnt2/keybags/systembag.kb.511.bak ]; then
      mv /mnt2/keybags/systembag.kb /mnt2/keybags/systembag.kb.511.bak
    fi
    rm -f /mnt2/mobile/Library/Caches/com.apple.LaunchServices-*.csstore /mnt2/mobile/Library/Caches/com.apple.mobile.installation.plist 2>/dev/null || true
  '

  log \
    "NVRAM ayarlari kontrol ediliyor (auto-boot=true)..." \
    "Checking NVRAM settings (auto-boot=true)..."
  rssh 'nvram auto-boot=true; sync 2>/dev/null || true'

  ok \
    "Adim 2 tamamlandi! Cihaz artik ekran + Wi-Fi tam calisir sekilde iOS 4.3.5 acilabilir." \
    "Step 2 complete! Device can now boot into iOS 4.3.5 with full Display + Wi-Fi + Camera support."
  echo ""
  if [[ "$UI_LANG" == "tr" ]]; then
    echo "Jailbreak yapmak isterseniz:"
    echo "  1) Legacy iOS Kit -> SSH Ramdisk -> Jailbreak Device secin."
    echo "  2) Jailbreak sonrasi Recovery Mode dongusunu onlemek icin tekrar SSH Ramdisk'e girip:"
    echo "     $0 post-jb"
    echo "     calistirin!"
  else
    echo "If you want to jailbreak:"
    echo "  1) In Legacy iOS Kit, choose: SSH Ramdisk -> Jailbreak Device."
    echo "  2) To prevent a Recovery Mode loop after jailbreaking, boot SSH Ramdisk again and run:"
    echo "     $0 post-jb"
  fi
}

cmd_post_jb() {
  require_deps
  check_ramdisk no

  log \
    "Legacy iOS Kit Jailbreak sonrasi bozulan /etc/fstab ve Wallpaper symlink duzeltiliyor..." \
    "Fixing /etc/fstab and Wallpaper symlink after Legacy iOS Kit Jailbreak..."
  rssh '
    printf "/dev/disk0s1s1 / hfs rw 0 1\n/dev/disk0s1s2 /private/var hfs rw 0 2\n" > /mnt1/etc/fstab
    cat /mnt1/etc/fstab
    if [ -d /mnt2/stash/Wallpaper/iPhone ]; then
      rm -f /mnt1/Library/Wallpaper
      ln -s /private/var/stash/Wallpaper /mnt1/Library/Wallpaper
    fi
    nvram auto-boot=true
    sync 2>/dev/null || true
  '
  ok \
    "/etc/fstab duzeltildi ve auto-boot=true ayarlandi!" \
    "/etc/fstab fixed and auto-boot=true set!"
  log \
    "Cihaz yeniden baslatiliyor..." \
    "Rebooting device..."
  rssh 'reboot_bak 2>/dev/null || reboot' || true
  ok \
    "Bitti! Cihaz Jailbreak + Cydia + OpenSSH + Ekran + Wi-Fi aktif olarak acilacak." \
    "Done! Device will boot with Jailbreak + Cydia + OpenSSH + Display + Wi-Fi working."
}

usage() {
  if [[ "$UI_LANG" == "tr" ]]; then
    cat <<EOF
Kullanim:
  $0 [--lang tr|en] backup-511              (Adim 1: iOS 5.1.1 SSH Ramdisk modundayken kernel & Wi-Fi firmware yedekle)
  $0 [--lang tr|en] flash-435 <4.3.5.ipsw>  (Adim 2: iOS 4.3.5 IPSW'den rootfs'yi cihaza yaz + tum yamalari uygula)
  $0 [--lang tr|en] install-435             (Opsiyonel: 4.3.5 rootfs zaten kuruluysa sadece yamalari uygula)
  $0 [--lang tr|en] post-jb                 (Adim 3: Legacy iOS Kit Jailbreak sonrasi /etc/fstab duzelt ve yeniden baslat)

Ortam degiskenleri (opsiyonel):
  UI_LANG=tr|en    (Arayuz dili: tr veya en)
  SSH_PORT=6414    (Legacy iOS Kit varsayilan SSH Ramdisk portu: 6414)
  XPWNTOOL=/yol    (xpwntool binary yolu)
  DMG_TOOL=/yol    (Legacy iOS Kit dmg binary yolu)
  WORK_DIR=./work  (Yedek ve yamali dosyalarin tutulacagi klasor)
EOF
  else
    cat <<EOF
Usage:
  $0 [--lang en|tr] backup-511              (Step 1: Backup iOS 5.1.1 kernel, dyld & Wi-Fi firmware via SSH Ramdisk)
  $0 [--lang en|tr] flash-435 <4.3.5.ipsw>  (Step 2: Flash iOS 4.3.5 rootfs from IPSW + apply all patches)
  $0 [--lang en|tr] install-435             (Optional: Apply patches only if 4.3.5 rootfs is already installed)
  $0 [--lang en|tr] post-jb                 (Step 3: Fix /etc/fstab & Wallpaper symlink after Jailbreak and reboot)

Environment variables (optional):
  UI_LANG=en|tr    (Interface language: en or tr)
  SSH_PORT=6414    (Legacy iOS Kit default SSH Ramdisk port: 6414)
  XPWNTOOL=/path   (Path to xpwntool binary)
  DMG_TOOL=/path   (Path to Legacy iOS Kit dmg binary)
  WORK_DIR=./work  (Directory for backups and patched files)
EOF
  fi
}

select_language_prompt() {
  echo ""
  echo "=================================================================="
  echo "  Select Language / Dil Secin"
  echo "=================================================================="
  echo "  1) English"
  echo "  2) Turkce"
  echo "=================================================================="
  local lang_choice
  read -rp "Choice / Secim [1-2]: " lang_choice
  case "$lang_choice" in
    1|en|EN) UI_LANG="en" ;;
    2|tr|TR) UI_LANG="tr" ;;
    *)       ;;
  esac
}

interactive_menu() {
  if [[ "$UI_LANG_EXPLICIT" -eq 0 ]]; then
    select_language_prompt
  fi

  while true; do
    echo ""
    echo "=================================================================="
    if [[ "$UI_LANG" == "tr" ]]; then
      echo "  iPhone 4 GSM (iPhone3,1) - iOS 4.3.5 (8L1) Kurulum Araci"
      echo "  (iOS 5.1.1 Kernel + Ekran/SGX + Kamera + Wi-Fi + Jailbreak)"
      echo "=================================================================="
      echo "  1) Adim 1: iOS 5.1.1 Yedek Al (backup-511)"
      echo "  2) Adim 2: iOS 4.3.5 IPSW Yukle + Tum Yamalari Uygula (flash-435)"
      echo "  3) Opsiyonel: Sadece Yamalari Uygula (install-435)"
      echo "  4) Adim 3: Jailbreak Sonrasi fstab Duzelt & Yeniden Baslat (post-jb)"
      echo "  5) SSH Portunu Degistir (Su an: $SSH_PORT)"
      echo "  6) Dil Degistir / Change Language (Su an: Turkce -> English)"
      echo "  0) Cikis"
    else
      echo "  iPhone 4 GSM (iPhone3,1) - iOS 4.3.5 (8L1) Installer"
      echo "  (iOS 5.1.1 Kernel + Display/SGX + Camera + Wi-Fi + Jailbreak)"
      echo "=================================================================="
      echo "  1) Step 1: Backup iOS 5.1.1 Files (backup-511)"
      echo "  2) Step 2: Flash iOS 4.3.5 IPSW + Apply All Patches (flash-435)"
      echo "  3) Optional: Apply Patches Only (install-435)"
      echo "  4) Step 3: Post-Jailbreak fstab Fix & Reboot (post-jb)"
      echo "  5) Change SSH Port (Current: $SSH_PORT)"
      echo "  6) Change Language / Dil Degistir (Current: English -> Turkce)"
      echo "  0) Exit"
    fi
    echo "=================================================================="
    read -rp "$(msg "Seciminiz [0-6]: " "Your choice [0-6]: ")" choice
    case "$choice" in
      1)
        cmd_backup_511
        ;;
      2)
        echo ""
        if [[ "$UI_LANG" == "tr" ]]; then
          echo "iPhone3,1_4.3.5_8L1_Restore.ipsw dosyasini buraya surukleyip birakin (veya yolunu yazin):"
        else
          echo "Drag and drop iPhone3,1_4.3.5_8L1_Restore.ipsw here (or type its path):"
        fi
        read -rp "$(msg "IPSW yolu: " "IPSW path: ")" ipsw_in
        # Clean macOS Terminal drag-and-drop quotes, whitespace, and backslash escapes
        ipsw_in="$(printf '%s' "$ipsw_in" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
        if [[ ( "$ipsw_in" == \"*\" ) || ( "$ipsw_in" == \'*\' ) ]]; then
          ipsw_in="${ipsw_in:1:${#ipsw_in}-2}"
        else
          ipsw_in="$(printf '%s' "$ipsw_in" | sed -E 's/\\(.)/\1/g')"
        fi
        ipsw_in="${ipsw_in/#\~\//$HOME/}"
        cmd_flash_435 "$ipsw_in"
        ;;
      3)
        cmd_install_435
        ;;
      4)
        cmd_post_jb
        ;;
      5)
        read -rp "$(msg "Yeni SSH Ramdisk portu (varsayilan 6414): " "New SSH Ramdisk port (default 6414): ")" new_port
        if [[ -n "$new_port" ]]; then
          SSH_PORT="$new_port"
          SSH_OPTS[1]="$SSH_PORT"
          ok \
            "SSH portu $SSH_PORT olarak ayarlandi." \
            "SSH port set to $SSH_PORT."
        fi
        ;;
      6)
        if [[ "$UI_LANG" == "tr" ]]; then
          UI_LANG="en"
        else
          UI_LANG="tr"
        fi
        ;;
      0)
        echo "$(msg "Cikiliyor." "Exiting.")"
        exit 0
        ;;
      *)
        warn \
          "Gecersiz secim: $choice" \
          "Invalid choice: $choice"
        ;;
    esac
  done
}

case "${1:-}" in
  "")             interactive_menu ;;
  backup-511)     cmd_backup_511 ;;
  flash-435)      cmd_flash_435 "${2:-}" ;;
  install-435)    cmd_install_435 ;;
  post-jb)        cmd_post_jb ;;
  -h|--help|help) usage ;;
  *)              usage; exit 1 ;;
esac
