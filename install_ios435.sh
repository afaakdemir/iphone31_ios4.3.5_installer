#!/usr/bin/env bash
# ==============================================================================
# iPhone 4 GSM (iPhone3,1 / N90AP) - iOS 4.3.5 (8L1) on iOS 5.1.1 (9B206) Kernel
# Otomatik Kurulum, Yedekleme ve Yama Scripti (Legacy iOS Kit SSH Ramdisk ile)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="${WORK_DIR:-$SCRIPT_DIR/work}"
SSH_PORT="${SSH_PORT:-6414}"
SSH_PASS="${SSH_PASS:-alpine}"
XPWNTOOL="${XPWNTOOL:-}"
DMG_TOOL="${DMG_TOOL:-}"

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

log()  { printf "\033[1;34m[*]\033[0m %s\n" "$*"; }
ok()   { printf "\033[1;32m[+]\033[0m %s\n" "$*"; }
warn() { printf "\033[1;33m[!]\033[0m %s\n" "$*"; }
err()  { printf "\033[1;31m[x]\033[0m %s\n" "$*" >&2; exit 1; }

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
  err "xpwntool bulunamadi! Legacy iOS Kit kuruluysa XPWNTOOL=/yol/xpwntool olarak belirtin."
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
  err "dmg araci bulunamadi! Legacy iOS Kit kuruluysa DMG_TOOL=/yol/dmg olarak belirtin."
}

require_deps() {
  command -v python3 >/dev/null 2>&1 || err "python3 gerekli!"
  command -v sshpass >/dev/null 2>&1 || err "sshpass gerekli! (macOS: brew install hudochenkov/sshpass/sshpass)"
  command -v ssh >/dev/null 2>&1     || err "ssh gerekli!"
}

rssh() {
  sshpass -p "$SSH_PASS" ssh "${SSH_OPTS[@]}" root@127.0.0.1 "$@"
}

check_ramdisk() {
  local require_os="${1:-yes}"
  log "SSH Ramdisk baglantisi kontrol ediliyor (127.0.0.1:$SSH_PORT)..."
  rssh 'echo CONNECTED' | grep -q CONNECTED || err "SSH Ramdisk'e baglanilamadi! Legacy iOS Kit ile SSH Ramdisk acip (port $SSH_PORT) tekrar deneyin."
  log "Disk bolumleri (/mnt1 ve /mnt2) mount ediliyor..."
  rssh '
    mkdir -p /mnt1 /mnt2
    mount_hfs /dev/disk0s1s1 /mnt1 2>/dev/null || true
    mount_hfs /dev/disk0s1s2 /mnt2 2>/dev/null || true
    mount
  ' | grep -q " /mnt1 " || err "/mnt1 mount edilemedi!"
  rssh 'mount' | grep -q " /mnt2 " || err "/mnt2 mount edilemedi!"
  if [[ "$require_os" == "yes" ]]; then
    rssh 'ls /mnt1/System/Library/CoreServices/SystemVersion.plist >/dev/null' || err "/mnt1 uzerinde gecerli iOS bulunamadi!"
  fi
  ok "SSH Ramdisk bagli ve /mnt1 + /mnt2 hazir."
}

cmd_backup_511() {
  require_deps
  check_ramdisk no
  mkdir -p "$WORK_DIR/backup_511"

  log "Cihazdaki iOS surumu dogrulaniyor..."
  rssh 'grep -A1 ProductVersion /mnt1/System/Library/CoreServices/SystemVersion.plist' || true

  log "iOS 5.1.1 kernelcache yedekleniyor..."
  rssh 'cat /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache' > "$WORK_DIR/backup_511/kernelcache.511"
  [[ -s "$WORK_DIR/backup_511/kernelcache.511" ]] || err "kernelcache alinamadi!"

  log "iOS 5.1.1 /usr/lib/dyld yedekleniyor..."
  rssh 'cat /mnt1/usr/lib/dyld' > "$WORK_DIR/backup_511/dyld.511"
  [[ -s "$WORK_DIR/backup_511/dyld.511" ]] || err "/usr/lib/dyld alinamadi!"

  log "iOS 5.1.1 Wi-Fi firmware (4329b1) yedekleniyor..."
  rssh 'tar -C /mnt1/usr/share/firmware -cf - wifi/4329b1' > "$WORK_DIR/backup_511/wifi_4329b1.tar"
  [[ -s "$WORK_DIR/backup_511/wifi_4329b1.tar" ]] || err "Wi-Fi firmware alinamadi!"

  log "iOS 5.1.1 /etc/fstab yedekleniyor..."
  rssh 'cat /mnt1/etc/fstab' > "$WORK_DIR/backup_511/fstab.511"

  log "Lockdown aktivasyon kayitlari yedekleniyor (opsiyonel)..."
  rssh 'tar -C /mnt2/root/Library -cf - Lockdown 2>/dev/null || true' > "$WORK_DIR/backup_511/lockdown.tar"

  ok "Adim 1 tamamlandi! Yedekler: $WORK_DIR/backup_511"
  echo ""
  echo "Siradaki adim:"
  echo "  Tek komutla iOS 4.3.5 IPSW'yi cihaza yazip tum yamalari yukleyin:"
  echo "    $0 flash-435 /yol/iPhone3,1_4.3.5_8L1_Restore.ipsw"
  echo "  (Veya rootfs'yi kendiniz kurduysaniz: $0 install-435)"
}

cmd_flash_435() {
  local ipsw="${1:-}"
  if [[ -z "$ipsw" ]]; then
    err "Kullanim: $0 flash-435 /yol/iPhone3,1_4.3.5_8L1_Restore.ipsw"
  fi
  if [[ ! -f "$ipsw" ]]; then
    err "IPSW dosyasi bulunamadi: $ipsw"
  fi

  require_deps
  command -v unzip >/dev/null 2>&1 || err "unzip gerekli!"
  local dmg_bin
  dmg_bin="$(find_dmg_tool)"

  log "SSH Ramdisk baglantisi kontrol ediliyor (127.0.0.1:$SSH_PORT)..."
  rssh 'echo CONNECTED' | grep -q CONNECTED || err "SSH Ramdisk'e baglanilamadi! Legacy iOS Kit ile SSH Ramdisk acip (port $SSH_PORT) tekrar deneyin."

  if rssh 'mount' | grep -q " /mnt1 "; then
    if rssh 'command -v umount >/dev/null 2>&1 && (umount /mnt1 2>/dev/null || umount -f /mnt1 2>/dev/null)'; then
      log "/mnt1 basariyla unmount edildi."
    else
      err "/mnt1 zaten mount edilmis ve bu SSH Ramdisk'te 'umount' komutu yok! Lutfen cihazda yeni bir SSH Ramdisk oturumu acip (mount.sh calistirmadan) tekrar deneyin."
    fi
  fi

  [[ -s "$WORK_DIR/backup_511/kernelcache.511" ]] || err "$WORK_DIR/backup_511/kernelcache.511 yok! Once '$0 backup-511' calistirin."
  [[ -s "$WORK_DIR/backup_511/wifi_4329b1.tar" ]]  || err "$WORK_DIR/backup_511/wifi_4329b1.tar yok! Once '$0 backup-511' calistirin."
  [[ -s "$WORK_DIR/backup_511/dyld.511" ]]        || err "$WORK_DIR/backup_511/dyld.511 yok! Once '$0 backup-511' calistirin."

  mkdir -p "$WORK_DIR/rootfs_435"
  local enc_dmg="$WORK_DIR/rootfs_435/$IOS435_ROOTFS_DMG"
  local dec_dmg="$WORK_DIR/rootfs_435/rootfs_435_decrypted.dmg"
  local asr_dmg="$WORK_DIR/rootfs_435/rootfs_435_asr.dmg"

  if [[ ! -s "$dec_dmg" ]]; then
    log "IPSW icinden $IOS435_ROOTFS_DMG cikariliyor..."
    unzip -o -j "$ipsw" "$IOS435_ROOTFS_DMG" -d "$WORK_DIR/rootfs_435" \
      || err "$IOS435_ROOTFS_DMG bulunamadi! Dogru iPhone3,1_4.3.5_8L1_Restore.ipsw dosyasini verdiginizden emin olun."

    log "iOS 4.3.5 rootfs DMG sifresi cozuluyor..."
    "$dmg_bin" extract "$enc_dmg" "$dec_dmg" -k "$IOS435_ROOTFS_KEY" \
      || err "DMG sifre cozme basarisiz!"
    rm -f "$enc_dmg"
  else
    log "Daha once cozulmus rootfs kullaniliyor: $dec_dmg"
  fi

  if [[ ! -s "$asr_dmg" ]]; then
    if [[ "$(uname -s)" != "Darwin" ]]; then
      err "asr-uyumlu UDZO imaji olusturmak icin macOS (hdiutil + asr) gerekli! Hazir $asr_dmg dosyasini verin."
    fi
    log "iOS 4.3.5 rootfs asr-uyumlu UDZO imaja donusturulup taraniyor (~30 sn)..."
    rm -f "$asr_dmg"
    hdiutil convert "$dec_dmg" -format UDZO -o "$asr_dmg" >/dev/null \
      || err "hdiutil convert basarisiz!"
    asr imagescan --source "$asr_dmg" >/dev/null \
      || err "asr imagescan basarisiz!"
  else
    log "Daha once hazirlanmis asr imaji kullaniliyor: $asr_dmg"
  fi

  log "asr imaji cihazdaki /mnt2 uzerine kopyalaniyor (~2 dk)..."
  rssh '
    mkdir -p /mnt2
    mount_hfs /dev/disk0s1s2 /mnt2 2>/dev/null || true
    cat > /mnt2/rootfs435_asr.dmg
  ' < "$asr_dmg"

  log "Apple /usr/sbin/asr ile iOS 4.3.5 rootfs /dev/disk0s1s1 uzerine restore ediliyor (~1.5 dk)..."
  rssh '
    /usr/sbin/asr restore --source /mnt2/rootfs435_asr.dmg --target /dev/disk0s1s1 --erase --noprompt --noverify
    rm -f /mnt2/rootfs435_asr.dmg
    fsck_hfs -fy /dev/rdisk0s1s1
    mkdir -p /mnt1
    mount_hfs /dev/disk0s1s1 /mnt1
  '

  log "/mnt2 (/private/var) iOS 4.3.5 icin sifirlaniyor (Lockdown korunuyor) ve Dictionaries/Wallpaper stash yapiliyor..."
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

  ok "iOS 4.3.5 rootfs (asr + fsck_hfs temiz) ve /mnt2 basariyla hazirlandi!"

  log "Simdi tum kernel, dyld_511, ekran/SGX, Wi-Fi, kamera ve fstab yamalari uygulaniyor..."
  cmd_install_435
}

cmd_install_435() {
  require_deps
  local xpwntool_bin
  xpwntool_bin="$(find_xpwntool)"
  check_ramdisk no

  [[ -s "$WORK_DIR/backup_511/kernelcache.511" ]] || err "$WORK_DIR/backup_511/kernelcache.511 yok! Once '$0 backup-511' calistirin."
  [[ -s "$WORK_DIR/backup_511/wifi_4329b1.tar" ]]  || err "$WORK_DIR/backup_511/wifi_4329b1.tar yok! Once '$0 backup-511' calistirin."
  [[ -s "$WORK_DIR/backup_511/dyld.511" ]]        || err "$WORK_DIR/backup_511/dyld.511 yok! Once '$0 backup-511' calistirin."

  mkdir -p "$WORK_DIR/patched"

  log "iOS 4.3.5 stok wifiFirmwareLoader, WiFiManager, keybagd ve mDNSResponder cihazdan cekiliyor..."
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

  log "Kernel (SGX/Ekran + IOKit + Commpage + Wi-Fi + Kamera + cprotect), Wi-Fi binaryleri, keybagd ve mDNSResponder yamalanip SHA-256 dogrulaniyor..."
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

  log "Yamali kernelcache cihaza yukleniyor..."
  rssh '
    [ -f /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache.435.bak ] || cp -p /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache.435.bak 2>/dev/null || true
    cat > /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache
    chmod 644 /mnt1/System/Library/Caches/com.apple.kernelcaches/kernelcache
  ' < "$WORK_DIR/patched/kernelcache.patched"

  log "Yamali wifiFirmwareLoader yukleniyor..."
  rssh '
    [ -f /mnt1/usr/libexec/wifiFirmwareLoader.bak ] || cp -p /mnt1/usr/libexec/wifiFirmwareLoader /mnt1/usr/libexec/wifiFirmwareLoader.bak
    cat > /mnt1/usr/libexec/wifiFirmwareLoader
    chmod 755 /mnt1/usr/libexec/wifiFirmwareLoader
  ' < "$WORK_DIR/patched/wifiFirmwareLoader"

  log "Yamali WiFiManager yukleniyor..."
  rssh '
    [ -f /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager.bak ] || cp -p /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager.bak
    cat > /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager
    chmod 755 /mnt1/System/Library/SystemConfiguration/WiFiManager.bundle/WiFiManager
  ' < "$WORK_DIR/patched/WiFiManager"

  log "Yamali keybagd yukleniyor (kalici /var/keybags/systembag.kb icin)..."
  rssh '
    [ -f /mnt1/usr/libexec/keybagd.bak ] || cp -p /mnt1/usr/libexec/keybagd /mnt1/usr/libexec/keybagd.bak
    cat > /mnt1/usr/libexec/keybagd
    chmod 755 /mnt1/usr/libexec/keybagd
  ' < "$WORK_DIR/patched/keybagd"

  log "Yamali mDNSResponder yukleniyor (DNS / App Switcher donma duzeltmesi)..."
  rssh '
    [ -f /mnt1/usr/sbin/mDNSResponder.bak ] || cp -p /mnt1/usr/sbin/mDNSResponder /mnt1/usr/sbin/mDNSResponder.bak
    cat > /mnt1/usr/sbin/mDNSResponder
    chmod 755 /mnt1/usr/sbin/mDNSResponder
  ' < "$WORK_DIR/patched/mDNSResponder"

  log "iOS 5.1.1 /usr/lib/dyld yukleniyor (4.3.5 dyld _vm_allocate/OOM hatasini onlemek icin)..."
  rssh '
    [ -f /mnt1/usr/lib/dyld.435.bak ] || cp -p /mnt1/usr/lib/dyld /mnt1/usr/lib/dyld.435.bak
    cat > /mnt1/usr/lib/dyld
    chmod 755 /mnt1/usr/lib/dyld
  ' < "$WORK_DIR/backup_511/dyld.511"

  log "iOS 5.1.1 Wi-Fi firmware (4329b1) kopyalaniyor..."
  rssh 'mkdir -p /mnt1/usr/share/firmware && tar -C /mnt1/usr/share/firmware -xf -' < "$WORK_DIR/backup_511/wifi_4329b1.tar"

  log "5.1.1 GPT bolumlerine uygun /etc/fstab yaziliyor..."
  rssh 'printf "/dev/disk0s1s1 / hfs rw 0 1\n/dev/disk0s1s2 /private/var hfs rw 0 2\n" > /mnt1/etc/fstab'

  log "Rootfs (/) alan acma (Dictionaries + Wallpaper -> /private/var/stash) yapiliyor..."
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

  log "Keychain ve 5.1.1 keybag/cache temizleniyor (Wi-Fi ve 4.3.5 acilis uyumu icin)..."
  rssh '
    if [ -f /mnt2/Keychains/keychain-2.db ]; then
      mv /mnt2/Keychains/keychain-2.db /mnt2/Keychains/keychain-2.db.bak
    fi
    if [ -f /mnt2/keybags/systembag.kb ] && [ ! -f /mnt2/keybags/systembag.kb.511.bak ]; then
      mv /mnt2/keybags/systembag.kb /mnt2/keybags/systembag.kb.511.bak
    fi
    rm -f /mnt2/mobile/Library/Caches/com.apple.LaunchServices-*.csstore /mnt2/mobile/Library/Caches/com.apple.mobile.installation.plist 2>/dev/null || true
  '

  log "NVRAM ayarlari kontrol ediliyor (auto-boot=true)..."
  rssh 'nvram auto-boot=true; sync 2>/dev/null || true'

  ok "Adim 2 tamamlandi! Cihaz artik ekran + Wi-Fi tam calisir sekilde iOS 4.3.5 acilabilir."
  echo ""
  echo "Jailbreak yapmak isterseniz:"
  echo "  1) Legacy iOS Kit -> SSH Ramdisk -> Jailbreak Device secin."
  echo "  2) Jailbreak sonrasi Recovery Mode dongusunu onlemek icin tekrar SSH Ramdisk'e girip:"
  echo "     $0 post-jb"
  echo "     calistirin!"
}

cmd_post_jb() {
  require_deps
  check_ramdisk no

  log "Legacy iOS Kit Jailbreak sonrasi bozulan /etc/fstab ve Wallpaper symlink duzeltiliyor..."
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
  ok "/etc/fstab duzeltildi ve auto-boot=true ayarlandi!"
  log "Cihaz yeniden baslatiliyor..."
  rssh 'reboot_bak 2>/dev/null || reboot' || true
  ok "Bitti! Cihaz Jailbreak + Cydia + OpenSSH + Ekran + Wi-Fi aktif olarak acilacak."
}

usage() {
  cat <<EOF
Kullanim:
  $0 backup-511                 (Adim 1: iOS 5.1.1 SSH Ramdisk modundayken kernel & Wi-Fi firmware yedekle)
  $0 flash-435 <4.3.5.ipsw>     (Adim 2: iOS 4.3.5 IPSW'den rootfs'yi cihaza yaz + tum yamalari uygula)
  $0 install-435                (Opsiyonel: 4.3.5 rootfs zaten kuruluysa sadece yamalari uygula)
  $0 post-jb                    (Adim 3: Legacy iOS Kit Jailbreak sonrasi /etc/fstab duzelt ve yeniden baslat)

Ortam degiskenleri (opsiyonel):
  SSH_PORT=6414    (Legacy iOS Kit varsayilan SSH Ramdisk portu: 6414)
  XPWNTOOL=/yol    (xpwntool binary yolu)
  DMG_TOOL=/yol    (Legacy iOS Kit dmg binary yolu)
  WORK_DIR=./work  (Yedek ve yamali dosyalarin tutulacagi klasor)
EOF
}

interactive_menu() {
  while true; do
    echo ""
    echo "=================================================================="
    echo "  iPhone 4 GSM (iPhone3,1) - iOS 4.3.5 (8L1) Kurulum Araci"
    echo "  (iOS 5.1.1 Kernel + Ekran/SGX + Wi-Fi + Jailbreak Uyumu)"
    echo "=================================================================="
    echo "  1) Adim 1: iOS 5.1.1 Yedek Al (backup-511)"
    echo "  2) Adim 2: iOS 4.3.5 IPSW Yukle + Tum Yamalari Uygula (flash-435)"
    echo "  3) Opsiyonel: Sadece Yamalari Uygula (install-435)"
    echo "  4) Adim 3: Jailbreak Sonrasi fstab Duzelt & Yeniden Baslat (post-jb)"
    echo "  5) SSH Portunu Degistir (Su an: $SSH_PORT)"
    echo "  0) Cikis"
    echo "=================================================================="
    read -rp "Seciminiz [0-5]: " choice
    case "$choice" in
      1)
        cmd_backup_511
        ;;
      2)
        echo ""
        echo "iPhone3,1_4.3.5_8L1_Restore.ipsw dosyasini buraya surukleyip birakin (veya yolunu yazin):"
        read -rp "IPSW yolu: " ipsw_in
        # macOS Terminal surukle-birak tirnak, bosluk ve ters-egik-cizgi (\, \  vb.) kacislarini temizle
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
        read -rp "Yeni SSH Ramdisk portu (varsayilan 6414): " new_port
        if [[ -n "$new_port" ]]; then
          SSH_PORT="$new_port"
          SSH_OPTS[1]="$SSH_PORT"
          ok "SSH portu $SSH_PORT olarak ayarlandi."
        fi
        ;;
      0)
        echo "Cikiliyor."
        exit 0
        ;;
      *)
        warn "Gecersiz secim: $choice"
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
