#!/usr/bin/env python3
"""
iPhone 4 GSM (iPhone3,1 / N90AP) - iOS 4.3.5 (8L1) on iOS 5.1.1 (9B206) Kernel Patcher

Generates verified patched binaries from official stock Apple files (no copyrighted binaries included):
  1. iOS 5.1.1 (9B206) kernelcache -> SGX/Display + IOKit + Commpage + Wi-Fi SCAN_REQ_MULTIPLE
  2. iOS 4.3.5 (8L1) wifiFirmwareLoader -> AppleBCMWLANBusInterfaceSdio + SHA-1 CodeDirectory rehash
  3. iOS 4.3.5 (8L1) WiFiManager -> scan result parser + IOC_CURRENT_NETWORK (0xc9 -> 0x67) + SHA-1 rehash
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
SHA_KC_OUT = "813a959b0c4a7f7c73b70d0f1fc9d6743811718e3b90a69567fe43de705889b7"

SHA_WFL_IN = "9ac5c389f5fdf58c3fb153c4dba03991ae1d87e29a8b3b99a420d8830f2e9d28"
SHA_WFL_OUT = "5caba680934f7c276734481f1debc72576c9523a13d32a36d37afba1b93bef60"

SHA_WM_IN = "687676aa43046eaf02cc45e79b878cdd8d613aea9a70092696aeeb7669893f0b"
SHA_WM_OUT = "a65c722a8f8c48829342b1cf60c4b719e6119acc9e6a826af955202f61204f21"

SHA_KB_OUT = "7117ae7a4389c20658beb33c8a17fd00b777fa43e6f4a69c92bc4a482f21522c"

# Compressed kernel patch table (134 hunks, 2561 bytes: Commpage + IOKit + SGX/Display + Wi-Fi)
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
                [xpwntool, in_path, dec_path, "-iv", KC511_IV, "-k", KC511_KEY, "-decrypt"],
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

    if not did_any:
        ap.print_help()
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
