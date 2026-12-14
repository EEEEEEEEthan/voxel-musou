#!/usr/bin/env python3
"""导出 Web 包并压到 Cloudflare Pages 单文件 25MiB 限制内。

用法:
  python3 scripts/export_web.py
  npx wrangler pages deploy .export/web --project-name voxel-musou
"""

from __future__ import annotations

import gzip
import importlib.util
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / ".export" / "web"
PRESET = "Web Cloudflare"
LIMIT = 25 * 1024 * 1024

HEADERS = """\
/*
  Cache-Control: public, max-age=3600
  Cross-Origin-Resource-Policy: same-origin

/*.wasm
  Content-Type: application/wasm
  Cache-Control: public, max-age=31536000, immutable, no-transform

/*.pck
  Content-Type: application/octet-stream
  Cache-Control: public, max-age=31536000, immutable, no-transform

/*.js
  Content-Type: application/javascript; charset=utf-8
  Cache-Control: public, max-age=31536000, immutable

/*.html
  Content-Type: text/html; charset=utf-8
  Cache-Control: public, max-age=60
"""

# Cloudflare 不会可靠地发 Content-Encoding；浏览器侧按 gzip 魔数解压。
GZIP_FETCH = r"""<script>
(() => {
  if (typeof DecompressionStream === "undefined") return;
  const nativeFetch = window.fetch.bind(window);
  function chain(first, reader) {
    return new ReadableStream({
      start(c) { if (first) c.enqueue(first); },
      async pull(c) {
        const { value, done } = await reader.read();
        if (done) { c.close(); return; }
        c.enqueue(value);
      },
      cancel(r) { return reader.cancel(r); },
    });
  }
  window.fetch = async (input, init) => {
    const response = await nativeFetch(input, init);
    const url = new URL(
      typeof input === "string" ? input : input instanceof Request ? input.url : String(input),
      location.href
    );
    if (!response.ok || !response.body || !/\.(wasm|pck)$/i.test(url.pathname)) {
      return response;
    }
    const reader = response.body.getReader();
    const first = await reader.read();
    if (first.done) return new Response(null, response);
    const chunk = first.value;
    const isGzip = chunk.length >= 2 && chunk[0] === 0x1f && chunk[1] === 0x8b;
    const body = chain(chunk, reader);
    if (!isGzip) return new Response(body, response);
    const headers = new Headers(response.headers);
    headers.delete("content-encoding");
    headers.delete("content-length");
    headers.set(
      "content-type",
      url.pathname.toLowerCase().endsWith(".wasm")
        ? "application/wasm"
        : "application/octet-stream"
    );
    return new Response(body.pipeThrough(new DecompressionStream("gzip")), {
      status: response.status,
      statusText: response.statusText,
      headers,
    });
  };
})();
</script>
"""


def load_engine_test():
    path = ROOT / ".engine_test.py"
    spec = importlib.util.spec_from_file_location("engine_test", path)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


def mi_b(n: int) -> str:
    return f"{n / (1024 * 1024):.2f} MiB"


def gzip_in_place(path: Path) -> None:
    raw = path.read_bytes()
    if len(raw) >= 2 and raw[0] == 0x1F and raw[1] == 0x8B:
        print(f"已是 gzip，跳过：{path.name} ({mi_b(len(raw))})")
        return
    compressed = gzip.compress(raw, compresslevel=9)
    path.write_bytes(compressed)
    print(f"gzip {path.name}: {mi_b(len(raw))} -> {mi_b(len(compressed))}")


def inject_gzip_loader(html_path: Path) -> None:
    text = html_path.read_text(encoding="utf-8")
    if "DecompressionStream" in text and "pipeThrough" in text:
        return
    needle = "</head>"
    if needle not in text:
        raise RuntimeError(f"{html_path} 缺少 </head>，无法注入 gzip 加载器")
    html_path.write_text(text.replace(needle, GZIP_FETCH + needle, 1), encoding="utf-8")
    print(f"已注入 gzip fetch 补丁：{html_path.name}")


def export_web(engine_module, executable: Path) -> None:
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    target = OUT / "index.html"
    log_path = ROOT / ".export" / "web_export.log"
    log_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        str(executable),
        "--headless",
        "--path",
        str(ROOT),
        "--export-release",
        PRESET,
        str(target),
    ]
    print("导出：", " ".join(cmd))
    with log_path.open("w", encoding="utf-8") as log_file:
        completed = subprocess.run(
            cmd,
            cwd=ROOT,
            stdout=log_file,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    log_text = log_path.read_text(encoding="utf-8")
    if (
        completed.returncode != 0
        or not target.is_file()
        or "SCRIPT ERROR:" in log_text
        or "Project export for preset" in log_text and "failed" in log_text
    ):
        print(log_text[-4000:], file=sys.stderr)
        raise SystemExit(f"Web 导出失败（退出码 {completed.returncode}），日志：{log_path}")
    print(f"导出完成：{OUT}")


def prepare_for_cloudflare() -> None:
    for path in sorted(OUT.iterdir()):
        if path.suffix.lower() in {".wasm", ".pck"}:
            gzip_in_place(path)
    html = OUT / "index.html"
    if not html.is_file():
        raise SystemExit("缺少 index.html")
    inject_gzip_loader(html)
    (OUT / "_headers").write_text(HEADERS, encoding="utf-8")
    print("已写 _headers")
    oversized = []
    for path in sorted(OUT.iterdir()):
        size = path.stat().st_size
        flag = " !" if size > LIMIT else ""
        print(f"  {path.name}: {mi_b(size)}{flag}")
        if size > LIMIT:
            oversized.append(path.name)
    if oversized:
        raise SystemExit(
            "以下文件仍超过 Cloudflare Pages 25MiB 限制：" + ", ".join(oversized)
        )


def main() -> int:
    engine_test = load_engine_test()
    engine = engine_test.load_engine_module()
    executable = engine_test.prepare_export_templates(engine)
    # 确保资源已导入
    subprocess.run(
        [str(executable), "--headless", "--path", str(ROOT), "--import", "--quit"],
        cwd=ROOT,
        check=False,
    )
    export_web(engine, executable)
    prepare_for_cloudflare()
    print()
    print("本地试跑：python3 -m http.server 8080 --directory .export/web")
    print("部署：npx wrangler pages deploy .export/web --project-name voxel-musou")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
