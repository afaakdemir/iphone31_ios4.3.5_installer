# iPhone 4 GSM (`iPhone3,1` / `N90AP`) — iOS 4.3.5 (8L1) on iOS 5.1.1 (9B206/9B208) Kernel

Bu araç seti, **2011 PPN NAND'lı (iOS 5 ile çıkan) dahil tüm iPhone 4 GSM (`iPhone3,1`)** cihazlarında Legacy iOS Kit (`powdersn0w` / iOS 7.1.2 `iBoot` exploit) ile **iOS 5.1.1 (`9B206`/`9B208`) kernel** üzerinde **iOS 4.3.5 (`8L1`)** çalıştırmak için gerekli **tüm adımları ve yamaları** (`asr` rootfs kurulumu, `/mnt2` sıfırlama, `dyld_511`, Ekran/SGX, Kamera/JPEG & `IOSurfaceSendRight`, IOKit, Commpage, Wi-Fi tarama & bağlanma, kalıcı `keybagd` / Keychain, Jailbreak sonrası `/etc/fstab` ve disk alanı stashing) otomatik olarak uygular.

> Telif hakkı olan hiçbir Apple dosyası içermez — tüm yamalar cihazdaki orijinal iOS 5.1.1 ve iOS 4.3.5 dosyalarından **SHA-256 doğrulamalı** olarak anlık üretilir.

---

## Gereksinimler
- **Cihaz:** iPhone 4 GSM (`iPhone3,1` / `N90AP`, 2011 PPN NAND dahil)
- **Bilgisayar:** macOS (`flash-435` içinde `asr`-uyumlu UDZO imaj üretimi için `hdiutil` + `asr` kullanılır; Linux'ta `install-435` veya hazır `rootfs_435_asr.dmg` ile kullanılabilir)
- **Araçlar:**
  - [Legacy iOS Kit](https://github.com/LukeZGD/Legacy-iOS-Kit) (`xpwntool`, `dmg` ve `SSH Ramdisk` için)
  - `python3` (ek paket gerekmez)
  - `sshpass` (macOS: `brew install hudochenkov/sshpass/sshpass`)
- **IPSW Dosyaları:**
  - iOS 5.1.1 (`9B206` veya `9B208`) — `iPhone3,1_5.1.1_9B208_Restore.ipsw`
  - iOS 4.3.5 (`8L1`) — `iPhone3,1_4.3.5_8L1_Restore.ipsw`

---

## Kurulum Adımları

Önce scripti çalıştırılabilir yapın:
```bash
chmod +x install_ios435.sh patch_files.py
```

Scripti **argümansız** çalıştırdığınızda (veya Terminal'e sürükleyip bıraktığınızda) etkileşimli menü açılır:
```bash
./install_ios435.sh
```
*(İsterseniz aşağıdaki komutları doğrudan da kullanabilirsiniz.)*

### Adım 1: iOS 5.1.1 Kurulumu ve Yedekleme (`backup-511`)
1. Legacy iOS Kit ile cihazı **iOS 5.1.1 (`9B206`)** sürümüne `powdersn0w` kullanarak kurun.
2. Legacy iOS Kit üzerinden **SSH Ramdisk** başlatın (varsayılan port: `6414`).
3. Çalıştırın:
   ```bash
   ./install_ios435.sh backup-511
   ```
   Bu adım `kernelcache`, `/usr/lib/dyld` (`dyld.511`), `wifi/4329b1` firmware, `/etc/fstab` ve `Lockdown` yedeklerini `work/backup_511/` içine alır.

### Adım 2: iOS 4.3.5 Kurulumu ve Tüm Yamalar (`flash-435`)
**Yeni** bir SSH Ramdisk oturumu açın (`backup-511` sonrası ramdiski yeniden başlatın ve **`mount.sh` çalıştırmayın** — `asr` işlemi için `/mnt1` bağlı olmamalıdır) ve çalıştırın:
```bash
./install_ios435.sh flash-435 /yol/iPhone3,1_4.3.5_8L1_Restore.ipsw
```
*(Eğer iOS 4.3.5 rootfs'yi zaten kendiniz kurduysanız bunun yerine `./install_ios435.sh install-435` çalıştırabilirsiniz.)*

Bu adım otomatik olarak şunları yapar:
   - IPSW içindeki `038-2288-002.dmg` (iOS 4.3.5 rootfs) dosyasının şifresini çözer, `asr`-uyumlu UDZO imaja çevirir, `/mnt2` üzerinden Apple `/usr/sbin/asr` ile 1.1 GB'lık `/dev/disk0s1s1` üzerine restore eder ve `fsck_hfs` ile doğrular.
   - `/mnt2` (`/private/var`) bölümünü `Lockdown` aktivasyon kayıtlarını koruyarak iOS 4.3.5 iskeletiyle sıfırlar.
   - iOS 5.1.1 `/usr/lib/dyld` (`dyld.511`) dosyasını `/mnt1/usr/lib/dyld` üzerine yükler (4.3.5 `dyld` `_vm_allocate`/OOM çökmesini önler).
   - iOS 5.1.1 `kernelcache`'i açar, **200 yamayı** (Commpage, IOKit, PowerVR SGX/Ekran, Kamera `AppleJPEGDriverUserClient` 44B↔88B + `IOSurfaceSendRight` `0x4bc`, Wi-Fi `APPLE80211_IOC_SCAN_REQ_MULTIPLE`) uygular, SHA-256 doğrular ve `xpwntool` ile tekrar paketler.
   - iOS 4.3.5 `wifiFirmwareLoader` (`AppleBCMWLAN` -> `AppleBCMWLANBusInterfaceSdio`) ve `WiFiManager` (scan struct uyumu + `APPLE80211_IOC_CURRENT_NETWORK` `0xc9` -> `0x67`) dosyalarını yamalar ve SHA-1 CodeDirectory imzalarını yeniler.
   - iOS 4.3.5 `keybagd` dosyasını yamalar: ilk açılışta sistem keybag'ini oluşturup `KBSaveKeyBag` ile `/var/keybags/systembag.kb` olarak kalıcı kaydeder (yeniden başlatmalarda Wi-Fi şifrelerinin ve Keychain'in silinmesini/okunamamasını önler).
   - iOS 5.1.1 `4329b1` Wi-Fi firmware dosyalarını `/usr/share/firmware/wifi/4329b1/` altına kopyalar.
   - `/etc/fstab` dosyasını 5.1.1 GPT bölüm isimlerine (`/dev/disk0s1s1` ve `/dev/disk0s1s2`) ayarlar.
   - `/` (rootfs) dolmasın diye `Dictionaries` ve `Wallpaper` klasörlerini `/private/var/stash/` altına taşır (1.1 GB'lık `/` üzerinde ~420 MB boş alan kalır).
   - Wi-Fi şifre kaydı için `keychain-2.db` dosyasını sıfırlar (`.bak` yedeği alır).

### Adım 3: Jailbreak (Cydia + OpenSSH) Sonrası Düzeltme (`post-jb`)
1. Legacy iOS Kit -> **SSH Ramdisk** -> **Jailbreak Device** seçeneğiyle jailbreak yapın.
2. Legacy iOS Kit, iOS 4.3.5 algıladığı için `/etc/fstab`'ı eski iOS 4 bölüm isimleriyle (`/dev/disk0s1`, `/dev/disk0s2s1`) değiştirir — bu cihazı Recovery Mode'a sokar.
3. Tekrar **SSH Ramdisk**'e girip çalıştırın:
   ```bash
   ./install_ios435.sh post-jb
   ```
   `/etc/fstab` düzeltilir, `auto-boot=true` ayarlanır ve cihaz **Jailbreak + Cydia + OpenSSH + Ekran + Kamera + Wi-Fi** tam çalışır şekilde açılır!

---

## Manuel / Çevrimdışı Yama (Sadece `patch_files.py`)
Dosyaları SSH olmadan yerel olarak yamalamak isterseniz:
```bash
python3 patch_files.py \
  --xpwntool /yol/xpwntool \
  --kernel-in kernelcache.511 \
  --kernel-out kernelcache.patched \
  --wfl-in wifiFirmwareLoader_435 \
  --wfl-out wifiFirmwareLoader_patched \
  --wm-in WiFiManager_435 \
  --wm-out WiFiManager_patched \
  --keybagd-in keybagd_435 \
  --keybagd-out keybagd_patched
```
