#!/usr/bin/env python3
"""
iPhone 4 GSM (iPhone3,1 / N90AP) - iOS 4.3.5 (8L1) on iOS 5.1.1 (9B206) Kernel Patcher

Generates verified patched binaries from official stock Apple files (no copyrighted binaries included):
  1. iOS 5.1.1 (9B206) kernelcache -> SGX/Display + IOKit + Commpage + Wi-Fi SCAN_REQ_MULTIPLE + Camera/JPEG + IOSurfaceSendRight + cprotect (F_GET/SETPROTECTIONCLASS)
  2. iOS 4.3.5 (8L1) wifiFirmwareLoader -> AppleBCMWLANBusInterfaceSdio + SHA-1 CodeDirectory rehash
  3. iOS 4.3.5 (8L1) WiFiManager -> scan result parser + IOC_CURRENT_NETWORK (0xc9 -> 0x67) + SHA-1 rehash
  4. iOS 4.3.5 (8L1) keybagd -> persistent /var/keybags/systembag.kb + SHA-1 rehash
  5. iOS 4.3.5 (8L1) mDNSResponder -> skip _sandbox_init deadlock on 5.1.1 Sandbox.kext + SHA-1 rehash
"""

import argparse
import base64
import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib

# Public iOS 5.1.1 (9B206) iPhone3,1 N90AP kernelcache IMG3 AES keys
KC511_IV = "fc3a2c73bcc6dcacb5cc4bcd23a287f2"
KC511_KEY = "3f826da918ecf174481a0a75ee9229e7eb3f0fdf892fc8f894b024e972698ad8"

# Expected SHA-256 checksums
SHA_KC_RAW = "c77c1d81fff6141e193043465001283df378add1161b8376575ede1736c146dc"
SHA_KC_OUT = "f0a2741672298b4bd620d6c9dd0c7fc461765d970ff2d482629e5ca0ff2d7348"

SHA_WFL_IN = "9ac5c389f5fdf58c3fb153c4dba03991ae1d87e29a8b3b99a420d8830f2e9d28"
SHA_WFL_OUT = "5caba680934f7c276734481f1debc72576c9523a13d32a36d37afba1b93bef60"

SHA_WM_IN = "687676aa43046eaf02cc45e79b878cdd8d613aea9a70092696aeeb7669893f0b"
SHA_WM_OUT = "a65c722a8f8c48829342b1cf60c4b719e6119acc9e6a826af955202f61204f21"

SHA_KB_OUT = "7117ae7a4389c20658beb33c8a17fd00b777fa43e6f4a69c92bc4a482f21522c"

SHA_MDNS_IN = "b0b0faaae5186d0bbe86df865bd353ad1cc97647e2ae0c09de45aa5dcae0aa80"
SHA_MDNS_OUT = "b6b357698b95158584450486cfb86da0dfe384114db025cb9f2156cc71feaaf6"

# Compressed kernel patch table (202 hunks: Commpage + IOKit + SGX/Display + Wi-Fi + Camera/JPEG + IOSurfaceSendRight + cprotect)
KERNEL_PATCH_ZLIB_B64 = (
    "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"
)

# iOS 4.3.5 wifiFirmwareLoader patches (AppleBCMWLAN -> AppleBCMWLANBusInterfaceSdio)
WFL_HUNKS = [
    (0x001660, "b608", "3605"),
    (
        0x001AD8,
        "506c656173652066696c652061207264617220616761696e737420507572706c652057694669",
        "4170706c6542434d574c414e427573496e746572666163655364696f00000000000000000000",
    ),
]

# iOS 4.3.5 WiFiManager patches (scan result struct compat + IOC_CURRENT_NETWORK 0xc9 -> 0x67)
WM_HUNKS = [
    (0x02439C, "c0f22d82", "00bf00bf"),
    (0x02483A, "04460028c1d0", "00240028c1e7"),
    (0x0274E9, "4404f5a674", "4303f5a073"),
    (
        0x0274F4,
        "0df5024326605aac03f5a473a4f5a0748c22002130461a60",
        "de6067221a608c229a600aac0021304600bf00bf00bf00bf",
    ),
]

# iOS 4.3.5 mDNSResponder patch (skip _sandbox_init @ 0x21ea which deadlocks on iOS 5.1.1 Sandbox.kext)
MDNS_HUNKS = [
    (0x0011EA, "56f0bcee", "002000bf"),
]


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def apply_hunks(data: bytearray, hunks, name: str) -> None:
    for off, old_hex, new_hex in hunks:
        old = bytes.fromhex(old_hex)
        new = bytes.fromhex(new_hex)
        assert len(old) == len(new), f"{name}: length mismatch at {off:#x}"
        actual = bytes(data[off : off + len(old)])
        if actual != old:
            raise ValueError(
                f"{name}: unexpected bytes at {off:#x} (got {actual[:16].hex()}, expected {old[:16].hex()})"
            )
        data[off : off + len(new)] = new


def rehash_codedirectory_sha1(data: bytearray) -> int:
    cs_off = data.find(struct.pack(">I", 0xFADE0CC0))
    if cs_off == -1:
        raise ValueError("Mach-O SuperBlob (0xfade0cc0) not found")
    _, _, cs_count = struct.unpack_from(">III", data, cs_off)
    cd_off = None
    for i in range(cs_count):
        btype, boff = struct.unpack_from(">II", data, cs_off + 12 + i * 8)
        if btype == 0:
            cd_off = cs_off + boff
            break
    if cd_off is None:
        raise ValueError("CodeDirectory slot 0 not found")
    (
        cd_magic,
        _cd_len,
        _cd_ver,
        _cd_flags,
        hash_off,
        _ident_off,
        _n_special,
        n_code,
        code_limit,
        hash_size,
        hash_type,
        _spare1,
        page_size_log2,
    ) = struct.unpack_from(">IIIIIIIIIbbbb", data, cd_off)
    if cd_magic != 0xFADE0C02 or hash_size != 20 or hash_type != 1:
        raise ValueError("Unexpected CodeDirectory format (expected SHA-1)")
    page_size = 1 << page_size_log2
    for p in range(n_code):
        start = p * page_size
        end = min(start + page_size, code_limit)
        h = hashlib.sha1(data[start:end]).digest()
        h_pos = cd_off + hash_off + p * hash_size
        data[h_pos : h_pos + hash_size] = h
    return n_code


def patch_kernel(in_path: str, out_path: str, xpwntool: str | None = None) -> None:
    raw_input = open(in_path, "rb").read()
    is_img3 = raw_input[:4] == b"3gmI"
    if is_img3:
        if not xpwntool:
            xpwntool = shutil.which("xpwntool")
        if not xpwntool or not os.path.exists(xpwntool):
            raise RuntimeError("IMG3 kernelcache detected; please specify --xpwntool /path/to/xpwntool")
        with tempfile.TemporaryDirectory() as td:
            dec_path = os.path.join(td, "kc_raw.bin")
            pat_path = os.path.join(td, "kc_patched.bin")
            subprocess.run(
                [xpwntool, in_path, dec_path, "-iv", KC511_IV, "-k", KC511_KEY],
                check=True,
            )
            patch_kernel(dec_path, pat_path, xpwntool=None)
            subprocess.run(
                [xpwntool, pat_path, out_path, "-t", in_path, "-iv", KC511_IV, "-k", KC511_KEY],
                check=True,
            )
        print(f"[OK] Packed IMG3 kernelcache -> {out_path}")
        return

    if sha256_bytes(raw_input) != SHA_KC_RAW:
        raise ValueError(
            f"Input raw kernelcache SHA-256 mismatch! Expected iOS 5.1.1 (9B206) iPhone3,1 kernel ({SHA_KC_RAW})"
        )
    data = bytearray(raw_input)
    hunks = json.loads(zlib.decompress(base64.b64decode(KERNEL_PATCH_ZLIB_B64)).decode())
    apply_hunks(data, hunks, "kernelcache")
    out_sha = sha256_bytes(data)
    if out_sha != SHA_KC_OUT:
        raise RuntimeError(f"Patched kernel SHA-256 mismatch: {out_sha} != {SHA_KC_OUT}")
    with open(out_path, "wb") as f:
        f.write(data)
    print(f"[OK] Patched raw kernelcache ({len(hunks)} hunks, SHA-256 verified) -> {out_path}")


def patch_macho(in_path: str, out_path: str, hunks, expected_in: str, expected_out: str, name: str) -> None:
    raw = open(in_path, "rb").read()
    if sha256_bytes(raw) != expected_in:
        raise ValueError(f"{name} SHA-256 mismatch! Expected stock iOS 4.3.5 (8L1) binary ({expected_in})")
    data = bytearray(raw)
    apply_hunks(data, hunks, name)
    n_pages = rehash_codedirectory_sha1(data)
    out_sha = sha256_bytes(data)
    if out_sha != expected_out:
        raise RuntimeError(f"{name} output SHA-256 mismatch: {out_sha} != {expected_out}")
    with open(out_path, "wb") as f:
        f.write(data)
    print(f"[OK] Patched {name} ({len(hunks)} hunks, {n_pages} SHA-1 pages verified) -> {out_path}")


def patch_keybagd(in_path: str, out_path: str) -> None:
    raw = open(in_path, "rb").read()
    if len(raw) != 33152 or raw[0x171A:0x1722] != bytes.fromhex("01f01dfe054650b9") or raw[0x47C0:0x47CE] != b"/private/var/\x00":
        raise ValueError("keybagd format mismatch! Expected stock iOS 4.3.5 (8L1) /usr/libexec/keybagd")
    data = bytearray(raw)
    # 0x25d8 (fatality): bx lr + KBSaveKeyBag(0, 0, "/private/var/", NULL) helper at 0x25dc
    data[0x15D8:0x15F4] = bytes.fromhex("704702af00b500200021034a00237a4401f0d6fb00bd00bfd6310000")
    # 0x2722 (on KBLoadKeyBag failure): CreateKeyBag -> SetSystem -> KBSaveKeyBag(0) -> continue
    data[0x1722:0x1738] = bytes.fromhex("0020002128aa00f096fe289800f035fdfff753ff39e0")
    n_pages = rehash_codedirectory_sha1(data)
    out_sha = sha256_bytes(data)
    if out_sha != SHA_KB_OUT:
        raise RuntimeError(f"keybagd output SHA-256 mismatch: {out_sha} != {SHA_KB_OUT}")
    with open(out_path, "wb") as f:
        f.write(data)
    print(f"[OK] Patched keybagd (persistent systembag.kb, {n_pages} SHA-1 pages verified) -> {out_path}")


def main() -> int:
    ap = argparse.ArgumentParser(description="Patch iOS 5.1.1 kernel + iOS 4.3.5 Wi-Fi binaries for iPhone3,1")
    ap.add_argument("--kernel-in", help="Input iOS 5.1.1 kernelcache (IMG3 or decrypted Mach-O)")
    ap.add_argument("--kernel-out", help="Output patched kernelcache")
    ap.add_argument("--xpwntool", help="Path to xpwntool (required for IMG3 kernelcache)")
    ap.add_argument("--wfl-in", help="Input stock iOS 4.3.5 wifiFirmwareLoader")
    ap.add_argument("--wfl-out", help="Output patched wifiFirmwareLoader")
    ap.add_argument("--wm-in", help="Input stock iOS 4.3.5 WiFiManager")
    ap.add_argument("--wm-out", help="Output patched WiFiManager")
    ap.add_argument("--keybagd-in", help="Input stock iOS 4.3.5 keybagd")
    ap.add_argument("--keybagd-out", help="Output patched keybagd (saves persistent systembag.kb)")
    ap.add_argument("--mdns-in", help="Input stock iOS 4.3.5 mDNSResponder")
    ap.add_argument("--mdns-out", help="Output patched mDNSResponder (skips _sandbox_init deadlock)")
    args = ap.parse_args()

    did_any = False
    if args.kernel_in and args.kernel_out:
        patch_kernel(args.kernel_in, args.kernel_out, xpwntool=args.xpwntool)
        did_any = True
    if args.wfl_in and args.wfl_out:
        patch_macho(args.wfl_in, args.wfl_out, WFL_HUNKS, SHA_WFL_IN, SHA_WFL_OUT, "wifiFirmwareLoader")
        did_any = True
    if args.wm_in and args.wm_out:
        patch_macho(args.wm_in, args.wm_out, WM_HUNKS, SHA_WM_IN, SHA_WM_OUT, "WiFiManager")
        did_any = True
    if args.keybagd_in and args.keybagd_out:
        patch_keybagd(args.keybagd_in, args.keybagd_out)
        did_any = True
    if args.mdns_in and args.mdns_out:
        patch_macho(args.mdns_in, args.mdns_out, MDNS_HUNKS, SHA_MDNS_IN, SHA_MDNS_OUT, "mDNSResponder")
        did_any = True

    if not did_any:
        ap.print_help()
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
