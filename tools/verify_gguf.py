#!/usr/bin/env python3
"""Verify GGUF binary header, architecture, embedded chat template, size, and SHA-256.

Uses only the Python standard library so CI, packaging, and local dev machines
need no extra packages.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys
from typing import Any

# GGUF metadata value type IDs (https://github.com/ggml-org/ggml/blob/master/docs/gguf.md)
GGUF_TYPES = {
    0: "<B",  # UINT8
    1: "<b",  # INT8
    2: "<H",  # UINT16
    3: "<h",  # INT16
    4: "<I",  # UINT32
    5: "<i",  # INT32
    6: "<f",  # FLOAT32
    7: "<?",  # BOOL
    10: "<Q",  # UINT64
    11: "<q",  # INT64
    12: "<d",  # FLOAT64
}


def _read_exact(fh, n: int) -> bytes:
    data = fh.read(n)
    if len(data) != n:
        raise ValueError(f"Unexpected EOF while reading {n} bytes")
    return data


def _read_str(fh) -> str:
    (length,) = struct.unpack("<Q", _read_exact(fh, 8))
    if length > 10_000_000:
        raise ValueError(f"Unreasonable GGUF string length: {length}")
    return _read_exact(fh, length).decode("utf-8", errors="replace")


def _skip_value(fh, vtype: int, keep: bool = False) -> Any:
    if vtype == 8:  # STRING
        val = _read_str(fh)
        return val if keep else None
    if vtype == 9:  # ARRAY
        (elem_type,) = struct.unpack("<I", _read_exact(fh, 4))
        (count,) = struct.unpack("<Q", _read_exact(fh, 8))
        if elem_type in GGUF_TYPES:
            width = struct.calcsize(GGUF_TYPES[elem_type])
            if keep and count <= 64:
                raw = _read_exact(fh, count * width)
                return [item[0] for item in struct.iter_unpack(GGUF_TYPES[elem_type], raw)]
            fh.seek(count * width, 1)
            return None
        if elem_type == 8:
            items = []
            for _ in range(count):
                s = _read_str(fh)
                if keep and len(items) < 16:
                    items.append(s)
            return items if keep else None
        for _ in range(count):
            _skip_value(fh, elem_type, keep=False)
        return None
    fmt = GGUF_TYPES.get(vtype)
    if fmt is None:
        raise ValueError(f"Unknown GGUF metadata type: {vtype}")
    raw = _read_exact(fh, struct.calcsize(fmt))
    if keep:
        return struct.unpack(fmt, raw)[0]
    return None


WANTED_KEYS = {
    "general.architecture",
    "general.name",
    "general.basename",
    "general.size_label",
    "general.license",
    "general.file_type",
    "general.quantization_version",
    "tokenizer.chat_template",
    "tokenizer.ggml.model",
    "tokenizer.ggml.bos_token_id",
    "tokenizer.ggml.eos_token_id",
}


def inspect_gguf(path: Path, compute_sha256: bool = False) -> dict[str, Any]:
    size_bytes = path.stat().st_size
    meta: dict[str, Any] = {}
    with path.open("rb") as fh:
        magic = _read_exact(fh, 4)
        if magic != b"GGUF":
            raise ValueError(f"Invalid magic {magic!r}; expected b'GGUF'")
        version, tensor_count, kv_count = struct.unpack("<IQQ", _read_exact(fh, 20))
        if version not in (2, 3):
            raise ValueError(f"Unsupported GGUF version: {version}")
        for _ in range(kv_count):
            key = _read_str(fh)
            (vtype,) = struct.unpack("<I", _read_exact(fh, 4))
            keep = key in WANTED_KEYS or key.startswith("tokenizer.chat_template.")
            val = _skip_value(fh, vtype, keep=keep)
            if keep:
                meta[key] = val

    template = str(meta.get("tokenizer.chat_template", "") or "")
    info: dict[str, Any] = {
        "path": str(path),
        "size_bytes": size_bytes,
        "size_gb": round(size_bytes / 1_000_000_000, 3),
        "gguf_version": version,
        "tensor_count": tensor_count,
        "kv_count": kv_count,
        "architecture": meta.get("general.architecture", ""),
        "name": meta.get("general.name", ""),
        "license": meta.get("general.license", ""),
        "file_type": meta.get("general.file_type", None),
        "has_chat_template": bool(template.strip()),
        "chat_template_length": len(template),
        "chat_template_has_roles": all(tok in template for tok in ("system", "user", "assistant")),
        "chat_template_supports_thinking": "enable_thinking" in template or "<think>" in template,
        "chat_template_supports_tools": "tools" in template or "tool_call" in template,
    }
    if compute_sha256:
        digest = hashlib.sha256()
        with path.open("rb") as fh:
            for chunk in iter(lambda: fh.read(8 * 1024 * 1024), b""):
                digest.update(chunk)
        info["sha256"] = digest.hexdigest()
    return info


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("gguf_path", type=Path)
    parser.add_argument("--require-chat-template", action="store_true")
    parser.add_argument("--require-arch", default="")
    parser.add_argument("--sha256", action="store_true")
    parser.add_argument("--expect-sha256", default="")
    args = parser.parse_args()

    if not args.gguf_path.is_file():
        print(f"ERROR: file not found: {args.gguf_path}", file=sys.stderr)
        return 1

    info = inspect_gguf(args.gguf_path, compute_sha256=args.sha256 or bool(args.expect_sha256))
    print(json.dumps(info, indent=2))

    if args.require_chat_template and not (info["has_chat_template"] and info["chat_template_has_roles"]):
        print("ERROR: GGUF is missing a valid role-aware tokenizer.chat_template!", file=sys.stderr)
        return 2
    if args.require_arch and str(info["architecture"]).lower() != args.require_arch.lower():
        print(
            f"ERROR: expected architecture {args.require_arch!r}, got {info['architecture']!r}",
            file=sys.stderr,
        )
        return 3
    if args.expect_sha256 and info.get("sha256", "").lower() != args.expect_sha256.lower():
        print(
            f"ERROR: SHA-256 mismatch (expected {args.expect_sha256}, got {info.get('sha256')})",
            file=sys.stderr,
        )
        return 4
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
