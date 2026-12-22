#!/usr/bin/env python3
"""从 .env 生成 Flutter 构建注入用的 dart-defines JSON（v3）。

- 默认读取顺序同旧 server/app/core/config.py：server/.env → 仓库根 .env；
  命令行 --env-file <path> 可显式指定文件（CI 用）。
- 已存在的进程环境变量优先，不被文件覆盖（同旧 _load_dotenv）。
- 输出默认写到仓库根 dart_defines.local.json（已被 .gitignore 忽略）。
- 只打印「键名 + 是否为空 / 长度」，绝不打印任何值。
- 缺必填密钥不报错退出：照样生成（空值），构建时 App 会走 mock / 演示数据。

用法：
  python scripts/make_dart_defines.py
  python scripts/make_dart_defines.py --env-file "$RUNNER_TEMP/ci.env" --out "$RUNNER_TEMP/dart_defines.json"
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUTPUT = REPO_ROOT / "dart_defines.local.json"

# 6 个必填的极氪网关密钥（键名必须与 AppConfig 的 String.fromEnvironment 一致）
REQUIRED_KEYS: tuple[str, ...] = (
    "ZEEKR_HMAC_ACCESS_KEY",
    "ZEEKR_HMAC_SECRET_KEY",
    "ZEEKR_PASSWORD_PUBLIC_KEY",
    "ZEEKR_PROD_SECRET",
    "ZEEKR_VIN_KEY",
    "ZEEKR_VIN_IV",
)

# 可选键及缺省值（缺省值与旧 config.py / .env.example 一致）
KEY_DEFAULTS: dict[str, str] = {
    "ZEEKR_VEHICLE_TOKEN": "",
    "ZEEKR_TSP_PLATFORM": "5",
    "ZEEKR_CA_SECRET": "",
    "TENCENT_MAP_KEY": "",
    "DEEPSEEK_API_KEY": "",
    "DEEPSEEK_BASE_URL": "https://api.deepseek.com",
    "DEEPSEEK_VISION_MODEL": "deepseek-v4-flash-vision-exp",
    "ZEEKR_HAOHAN_HOST": "https://gateway-prod.haohanpower.tech",
    "ZEEKR_HAOHAN_CHANNEL_ID": "1",
    "ALLOW_COMMANDS": "false",
    "CHARGE_ESTIMATE_PRICE": "0",
}

ALL_KEYS: tuple[str, ...] = REQUIRED_KEYS + tuple(KEY_DEFAULTS)


def find_env_file(explicit: str | None) -> Path | None:
    """返回要读取的 env 文件；--env-file 显式指定时不再回落默认路径。"""
    if explicit:
        path = Path(explicit).expanduser()
        return path if path.is_file() else None
    for candidate in (REPO_ROOT / "server" / ".env", REPO_ROOT / ".env"):
        if candidate.is_file():
            return candidate
    return None


def parse_env_text(text: str) -> dict[str, str]:
    """解析 .env 文本；规则同旧 config.py::_load_dotenv（首个同名键生效）。"""
    values: dict[str, str] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        key = key.strip()
        if not key:
            continue
        # 只把「空白 + #」视为行内注释，避免误伤值里的 #
        value = re.sub(r"\s+#.*$", "", value).strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        values.setdefault(key, value)
    return values


def read_env_file(path: Path) -> dict[str, str]:
    """读取 utf-8（含 BOM）或 gbk 的 env 文件（同旧行为）。"""
    last_error: Exception | None = None
    for encoding in ("utf-8-sig", "gbk"):
        try:
            return parse_env_text(path.read_text(encoding=encoding))
        except (OSError, UnicodeDecodeError) as exc:
            last_error = exc
            continue
    raise RuntimeError(f"无法读取 env 文件 {path}: {last_error}")


def build_defines(file_values: dict[str, str]) -> dict[str, str]:
    """合入进程环境变量（优先）并套用缺省值；返回 JSON 可写入的字符串字典。"""
    defines: dict[str, str] = {}
    for key in ALL_KEYS:
        default = KEY_DEFAULTS.get(key, "")
        if key in os.environ:
            raw = os.environ[key].strip()
        else:
            raw = file_values.get(key, "").strip()
        defines[key] = raw if raw else default
    return defines


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="生成 Flutter v3 构建注入用的 dart-defines JSON",
    )
    parser.add_argument(
        "--env-file",
        default=None,
        help="显式指定 env 文件（覆盖默认 server/.env → 仓库根 .env 查找）",
    )
    parser.add_argument(
        "--out",
        default=str(DEFAULT_OUTPUT),
        help=f"输出 JSON 路径（默认 {DEFAULT_OUTPUT}）",
    )
    args = parser.parse_args(argv)

    env_file = find_env_file(args.env_file)
    if env_file is None:
        target = args.env_file or f"{REPO_ROOT / 'server' / '.env'} / {REPO_ROOT / '.env'}"
        print(f"[make_dart_defines] ERROR: env file not found: {target}", file=sys.stderr)
        return 2

    try:
        file_values = read_env_file(env_file)
    except RuntimeError as exc:
        print(f"[make_dart_defines] ERROR: {exc}", file=sys.stderr)
        return 2

    defines = build_defines(file_values)

    out_path = Path(args.out).expanduser()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(
        json.dumps(defines, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print(f"[make_dart_defines] env file: {env_file}")
    for key in ALL_KEYS:
        value = defines[key]
        status = f"set (len={len(value)})" if value else "empty"
        print(f"[make_dart_defines] {key}: {status}")

    missing = [key for key in REQUIRED_KEYS if not defines[key]]
    if missing:
        # 只列缺失的键名（不含任何值）；缺必填项时 App 走 mock，不是脚本错误
        print(
            "[make_dart_defines] WARNING: missing required keys (will build as mock): "
            + ", ".join(missing),
            file=sys.stderr,
        )
    print(f"[make_dart_defines] wrote: {out_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
