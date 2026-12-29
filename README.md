# iPhone 4 GSM (`iPhone3,1` / `N90AP`) — iOS 4.3.5 (`8L1`) on iOS 5.1.1 (`9B206`/`9B208`) Kernel

**[English](#english) | [Türkçe](#türkçe)**

---

<a id="english"></a>
## English

This toolset automates **all steps and patches** required to run **iOS 4.3.5 (`8L1`)** on top of a patched **iOS 5.1.1 (`9B206`/`9B208`) kernel** on **any iPhone 4 GSM (`iPhone3,1`), including 2011 PPN NAND units that shipped with iOS 5**, using Legacy iOS Kit (`powdersn0w` / iOS 7.1.2 `iBoot` exploit).

**What works:** Display / PowerVR SGX (including lock/unlock), Camera (photo capture & Camera Roll save), iPod / Settings / Folders / App Switcher, Wallpapers, Cellular/SIM, Wi-Fi (scanning, connecting, persistent Keychain/password across reboots, DNS/Safari/Cydia), Jailbreak, Cydia, OpenSSH.

> No copyrighted Apple binaries are included — all patched binaries are generated locally from stock iOS 5.1.1 and iOS 4.3.5 files with **SHA-256 verification**.

### Requirements
- **Device:** iPhone 4 GSM (`iPhone3,1` / `N90AP`, including 2011 PPN NAND models)
- **Computer:** macOS (`flash-435` uses `hdiutil` + `asr` to build an `asr`-compatible UDZO image; Linux can still use `install-435` or a prebuilt `rootfs_435_asr.dmg`)
- **Tools:**
  - [Legacy iOS Kit](https://github.com/LukeZGD/Legacy-iOS-Kit) (for `xpwntool`, `dmg`, and `SSH Ramdisk`)
  - `python3` (standard library only, no extra packages)
  - `sshpass` (macOS: `brew install hudochenkov/sshpass/sshpass`)
- **IPSW Files:**
  - iOS 5.1.1 (`9B206` or `9B208`) — `iPhone3,1_5.1.1_9B208_Restore.ipsw`
  - iOS 4.3.5 (`8L1`) — `iPhone3,1_4.3.5_8L1_Restore.ipsw`

### Installation Steps

Make the scripts executable:
```bash
chmod +x install_ios435.sh patch_files.py
```

Run without arguments to open the **interactive menu** (supports both **English** and **Turkish**; you can also pass `--lang en` / `--lang tr` or set `UI_LANG=en|tr`):
```bash
./install_ios435.sh
```
*(Or run the CLI subcommands directly as shown below.)*

#### Step 1: Install iOS 5.1.1 & Backup (`backup-511`)
1. Restore the device to **iOS 5.1.1 (`9B206`/`9B208`)** using Legacy iOS Kit (`powdersn0w`).
2. Boot **SSH Ramdisk** via Legacy iOS Kit (default port: `6414`).
3. Run:
   ```bash
   ./install_ios435.sh --lang en backup-511
   ```
   This backs up `kernelcache`, `/usr/lib/dyld` (`dyld.511`), `wifi/4329b1` firmware, `/etc/fstab`, and `Lockdown` records into `work/backup_511/`.

#### Step 2: Flash iOS 4.3.5 & Apply All Patches (`flash-435`)
Boot a **fresh** SSH Ramdisk session (reboot into SSH Ramdisk after `backup-511` and **do not run `mount.sh`** — `/mnt1` must be unmounted for `asr`), then run:
```bash
./install_ios435.sh --lang en flash-435 /path/to/iPhone3,1_4.3.5_8L1_Restore.ipsw
```
*(If iOS 4.3.5 rootfs is already installed on the device, run `./install_ios435.sh --lang en install-435` instead.)*

This automatically performs:
- Decrypts `038-2288-002.dmg` (iOS 4.3.5 rootfs) from the IPSW, converts it to an `asr`-compatible UDZO image, restores it onto `/dev/disk0s1s1` via Apple `/usr/sbin/asr`, and verifies with `fsck_hfs`.
- Resets `/mnt2` (`/private/var`) to the iOS 4.3.5 skeleton while preserving `Lockdown` activation records.
- Installs iOS 5.1.1 `/usr/lib/dyld` (`dyld.511`) to prevent iOS 4.3.5 `dyld` `_vm_allocate`/OOM crashes.
- Decrypts iOS 5.1.1 `kernelcache`, applies **202 kernel patches** (Commpage, IOKit, PowerVR SGX/Display, Camera `AppleJPEGDriverUserClient` 44B↔88B + `IOSurfaceSendRight` `0x4bc`, Wi-Fi `APPLE80211_IOC_SCAN_REQ_MULTIPLE`, Content Protection `cprotect` `cp_getclass`/`cp_setclass`), verifies SHA-256, and repacks with `xpwntool`.
- Patches iOS 4.3.5 `wifiFirmwareLoader` (`AppleBCMWLAN` → `AppleBCMWLANBusInterfaceSdio`) and `WiFiManager` (scan struct compatibility + `APPLE80211_IOC_CURRENT_NETWORK` `0xc9` → `0x67`) with SHA-1 CodeDirectory rehash.
- Patches iOS 4.3.5 `keybagd` so it persistently saves `/var/keybags/systembag.kb` via `KBSaveKeyBag` on first boot (fixes Keychain & Wi-Fi password persistence across reboots).
- Patches iOS 4.3.5 `mDNSResponder` to skip `_sandbox_init` deadlock on iOS 5.1.1 `Sandbox.kext` (fixes DNS, Safari, Cydia, and App Switcher freezes) with SHA-1 rehash.
- Copies iOS 5.1.1 `4329b1` Wi-Fi firmware to `/usr/share/firmware/wifi/4329b1/`.
- Writes `/etc/fstab` for 5.1.1 GPT partitions (`/dev/disk0s1s1`, `/dev/disk0s1s2`).
- Stashes `Dictionaries` and `Wallpaper` to `/private/var/stash/` to keep rootfs (`/`) free space healthy.
- Backs up and resets `keychain-2.db` / old 5.1.1 keybag & caches for clean 4.3.5 boot.

#### Step 3: Post-Jailbreak Fix (`post-jb`)
1. In Legacy iOS Kit, choose **SSH Ramdisk** → **Jailbreak Device**.
2. Because Legacy iOS Kit detects iOS 4.3.5, it overwrites `/etc/fstab` with legacy iOS 4 partition names (`/dev/disk0s1`, `/dev/disk0s2s1`), which causes a Recovery Mode loop.
3. Boot **SSH Ramdisk** again and run:
   ```bash
   ./install_ios435.sh --lang en post-jb
   ```
   This restores `/etc/fstab`, verifies the `/Library/Wallpaper` symlink after Cydia stashing, sets `auto-boot=true`, and reboots into a fully working jailbroken iOS 4.3.5.

### Manual / Offline Patching (`patch_files.py` only)
To patch binaries locally without SSH:
```bash
python3 patch_files.py \
  --xpwntool /path/to/xpwntool \
  --kernel-in kernelcache.511 \
  --kernel-out kernelcache.patched \
  --wfl-in wifiFirmwareLoader_435 \
  --wfl-out wifiFirmwareLoader_patched \
  --wm-in WiFiManager_435 \
  --wm-out WiFiManager_patched \
  --keybagd-in keybagd_435 \
  --keybagd-out keybagd_patched \
  --mdns-in mDNSResponder_435 \
  --mdns-out mDNSResponder_patched
```

---

<a id="türkçe"></a>
## Türkçe

Bu araç seti, **2011 PPN NAND'lı (iOS 5 ile çıkan) dahil tüm iPhone 4 GSM (`iPhone3,1`)** cihazlarında Legacy iOS Kit (`powdersn0w` / iOS 7.1.2 `iBoot` exploit) ile **iOS 5.1.1 (`9B206`/`9B208`) kernel** üzerinde **iOS 4.3.5 (`8L1`)** çalıştırmak için gerekli **tüm adımları ve yamaları** (`asr` rootfs kurulumu, `/mnt2` sıfırlama, `dyld_511`, Ekran/SGX, Kamera/JPEG & `IOSurfaceSendRight`, `cprotect`, `mDNSResponder`, IOKit, Commpage, Wi-Fi tarama & bağlanma, kalıcı `keybagd` / Keychain, Jailbreak sonrası `/etc/fstab` ve disk alanı stashing) otomatik olarak uygular.

**Çalışan özellikler:** Ekran / PowerVR SGX (kilit-aç dahil), Kamera (fotoğraf çekme ve galeriye kaydetme), iPod / Ayarlar / Klasörler / App Switcher, Duvar Kağıtları, SIM/Şebeke, Wi-Fi (tarama, bağlanma, yeniden başlatmada şifre hatırlama / Keychain, DNS/Safari/Cydia), Jailbreak, Cydia, OpenSSH.

> Telif hakkı olan hiçbir Apple dosyası içermez — tüm yamalar cihazdaki orijinal iOS 5.1.1 ve iOS 4.3.5 dosyalarından **SHA-256 doğrulamalı** olarak anlık üretilir.

### Gereksinimler
- **Cihaz:** iPhone 4 GSM (`iPhone3,1` / `N90AP`, 2011 PPN NAND dahil)
- **Bilgisayar:** macOS (`flash-435` içinde `asr`-uyumlu UDZO imaj üretimi için `hdiutil` + `asr` kullanılır; Linux'ta `install-435` veya hazır `rootfs_435_asr.dmg` ile kullanılabilir)
- **Araçlar:**
  - [Legacy iOS Kit](https://github.com/LukeZGD/Legacy-iOS-Kit) (`xpwntool`, `dmg` ve `SSH Ramdisk` için)
  - `python3` (ek paket gerekmez)
  - `sshpass` (macOS: `brew install hudochenkov/sshpass/sshpass`)
- **IPSW Dosyaları:**
  - iOS 5.1.1 (`9B206` veya `9B208`) — `iPhone3,1_5.1.1_9B208_Restore.ipsw`
  - iOS 4.3.5 (`8L1`) — `iPhone3,1_4.3.5_8L1_Restore.ipsw`

### Kurulum Adımları

Önce scriptleri çalıştırılabilir yapın:
```bash
chmod +x install_ios435.sh patch_files.py
```

Scripti **argümansız** çalıştırdığınızda (veya Terminal'e sürükleyip bıraktığınızda) **Türkçe / İngilizce** dil seçimiyle etkileşimli menü açılır (CLI kullanımında `--lang tr` / `--lang en` veya `UI_LANG=tr|en` de kullanılabilir):
```bash
./install_ios435.sh
```
*(İsterseniz aşağıdaki komutları doğrudan da kullanabilirsiniz.)*

#### Adım 1: iOS 5.1.1 Kurulumu ve Yedekleme (`backup-511`)
1. Legacy iOS Kit ile cihazı **iOS 5.1.1 (`9B206`/`9B208`)** sürümüne `powdersn0w` kullanarak kurun.
2. Legacy iOS Kit üzerinden **SSH Ramdisk** başlatın (varsayılan port: `6414`).
3. Çalıştırın:
   ```bash
   ./install_ios435.sh --lang tr backup-511
   ```
   Bu adım `kernelcache`, `/usr/lib/dyld` (`dyld.511`), `wifi/4329b1` firmware, `/etc/fstab` ve `Lockdown` yedeklerini `work/backup_511/` içine alır.

#### Adım 2: iOS 4.3.5 Kurulumu ve Tüm Yamalar (`flash-435`)
**Yeni** bir SSH Ramdisk oturumu açın (`backup-511` sonrası ramdiski yeniden başlatın ve **`mount.sh` çalıştırmayın** — `asr` işlemi için `/mnt1` bağlı olmamalıdır) ve çalıştırın:
```bash
./install_ios435.sh --lang tr flash-435 /yol/iPhone3,1_4.3.5_8L1_Restore.ipsw
```
*(Eğer iOS 4.3.5 rootfs'yi zaten kendiniz kurduysanız bunun yerine `./install_ios435.sh --lang tr install-435` çalıştırabilirsiniz.)*

Bu adım otomatik olarak şunları yapar:
- IPSW içindeki `038-2288-002.dmg` (iOS 4.3.5 rootfs) dosyasının şifresini çözer, `asr`-uyumlu UDZO imaja çevirir, `/mnt2` üzerinden Apple `/usr/sbin/asr` ile `/dev/disk0s1s1` üzerine restore eder ve `fsck_hfs` ile doğrular.
- `/mnt2` (`/private/var`) bölümünü `Lockdown` aktivasyon kayıtlarını koruyarak iOS 4.3.5 iskeletiyle sıfırlar.
- iOS 5.1.1 `/usr/lib/dyld` (`dyld.511`) dosyasını `/mnt1/usr/lib/dyld` üzerine yükler (4.3.5 `dyld` `_vm_allocate`/OOM çökmesini önler).
- iOS 5.1.1 `kernelcache`'i açar, **202 yamayı** (Commpage, IOKit, PowerVR SGX/Ekran, Kamera `AppleJPEGDriverUserClient` 44B↔88B + `IOSurfaceSendRight` `0x4bc`, Wi-Fi `APPLE80211_IOC_SCAN_REQ_MULTIPLE`, Content Protection `cprotect` `cp_getclass`/`cp_setclass`) uygular, SHA-256 doğrular ve `xpwntool` ile tekrar paketler.
- iOS 4.3.5 `wifiFirmwareLoader` (`AppleBCMWLAN` → `AppleBCMWLANBusInterfaceSdio`) ve `WiFiManager` (scan struct uyumu + `APPLE80211_IOC_CURRENT_NETWORK` `0xc9` → `0x67`) dosyalarını yamalar ve SHA-1 CodeDirectory imzalarını yeniler.
- iOS 4.3.5 `keybagd` dosyasını yamalar: ilk açılışta sistem keybag'ini oluşturup `KBSaveKeyBag` ile `/var/keybags/systembag.kb` olarak kalıcı kaydeder (yeniden başlatmalarda Wi-Fi şifrelerinin ve Keychain'in silinmesini/okunamamasını önler).
- iOS 4.3.5 `mDNSResponder` dosyasını yamalar: iOS 5.1.1 `Sandbox.kext` kilitlenmesine yol açan `_sandbox_init` çağrısını atlar (DNS, Safari, Cydia ve App Switcher donmalarını giderir) ve SHA-1 imzasını yeniler.
- iOS 5.1.1 `4329b1` Wi-Fi firmware dosyalarını `/usr/share/firmware/wifi/4329b1/` altına kopyalar.
- `/etc/fstab` dosyasını 5.1.1 GPT bölüm isimlerine (`/dev/disk0s1s1` ve `/dev/disk0s1s2`) ayarlar.
- `/` (rootfs) dolmasın diye `Dictionaries` ve `Wallpaper` klasörlerini `/private/var/stash/` altına taşır.
- Temiz 4.3.5 açılışı için `keychain-2.db` ve eski 5.1.1 keybag/cache dosyalarını yedekleyip sıfırlar.

#### Adım 3: Jailbreak (Cydia + OpenSSH) Sonrası Düzeltme (`post-jb`)
1. Legacy iOS Kit → **SSH Ramdisk** → **Jailbreak Device** seçeneğiyle jailbreak yapın.
2. Legacy iOS Kit, iOS 4.3.5 algıladığı için `/etc/fstab`'ı eski iOS 4 bölüm isimleriyle (`/dev/disk0s1`, `/dev/disk0s2s1`) değiştirir — bu cihazı Recovery Mode'a sokar.
3. Tekrar **SSH Ramdisk**'e girip çalıştırın:
   ```bash
   ./install_ios435.sh --lang tr post-jb
   ```
   `/etc/fstab` düzeltilir, Cydia stashing sonrası `/Library/Wallpaper` symlink kontrol edilir, `auto-boot=true` ayarlanır ve cihaz **Jailbreak + Cydia + OpenSSH + Ekran + Kamera + Wi-Fi** tam çalışır şekilde açılır.

### Manuel / Çevrimdışı Yama (Sadece `patch_files.py`)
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
  --keybagd-out keybagd_patched \
  --mdns-in mDNSResponder_435 \
  --mdns-out mDNSResponder_patched
```
