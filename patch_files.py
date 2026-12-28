#!/usr/bin/env python3
"""
iPhone 4 GSM (iPhone3,1 / N90AP) - iOS 4.3.5 (8L1) on iOS 5.1.1 (9B206) Kernel Patcher

Generates verified patched binaries from official stock Apple files (no copyrighted binaries included):
  1. iOS 5.1.1 (9B206) kernelcache -> SGX/Display + IOKit + Commpage + Wi-Fi SCAN_REQ_MULTIPLE + Camera/JPEG + IOSurfaceSendRight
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
SHA_KC_OUT = "f5000fa3bdec4334bdaac7525364ba42e7b71783b90df2b0a70a52a1a7774fd5"

SHA_WFL_IN = "9ac5c389f5fdf58c3fb153c4dba03991ae1d87e29a8b3b99a420d8830f2e9d28"
SHA_WFL_OUT = "5caba680934f7c276734481f1debc72576c9523a13d32a36d37afba1b93bef60"

SHA_WM_IN = "687676aa43046eaf02cc45e79b878cdd8d613aea9a70092696aeeb7669893f0b"
SHA_WM_OUT = "a65c722a8f8c48829342b1cf60c4b719e6119acc9e6a826af955202f61204f21"

SHA_KB_OUT = "7117ae7a4389c20658beb33c8a17fd00b777fa43e6f4a69c92bc4a482f21522c"

# Compressed kernel patch table (200 hunks, 2303 bytes: Commpage + IOKit + SGX/Display + Wi-Fi + Camera/JPEG + IOSurfaceSendRight)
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
