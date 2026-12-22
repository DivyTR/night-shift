"""Packs the web build into one HTML file that plays by double-clicking it: no server, no
hosting. For showing a build to somebody before it goes live.

    python3 tools/one_file.py [out.html]      (after exporting to build/web)
"""
import base64
import gzip
import io
import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
WEB = ROOT / "build" / "web"
PAGE = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Night Shift 3D preview</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
html,body{margin:0;height:100%;background:#0b0e18;color:#efe7d3;font:17px/1.5 system-ui,sans-serif;overflow:hidden}
#canvas{display:block;width:100%;height:100%;outline:0}
#cover{position:fixed;inset:0;background:linear-gradient(#0b0e1800 35%,#0b0e18e6 85%),url(@STREET@) center/cover;display:flex;flex-direction:column;justify-content:flex-end;gap:14px;padding:clamp(20px,5vw,56px);box-sizing:border-box}
h1{font-size:clamp(34px,6vw,52px);line-height:1.05;margin:0;text-shadow:0 2px 12px #000a}
p{margin:0;max-width:64ch;text-shadow:0 1px 6px #000c}
button{align-self:flex-start;min-height:52px;padding:0 30px;border:0;border-radius:4px;background:#f3ae42;color:#171a24;font:700 19px/1 system-ui,sans-serif;cursor:pointer}
button:disabled{background:#3a4154;color:#c3cadb;cursor:default}
button:focus-visible{outline:3px solid #efe7d3;outline-offset:3px}
</style>
</head>
<body>
<canvas id="canvas" tabindex="0">Your browser does not support the canvas tag.</canvas>
<div id="cover">
  <h1>Night Shift, in 3D</h1>
  <p>Walk with WASD or the arrow keys, press E to use things, Esc to pause. To compare with the pixel-art look, open Settings and turn "3D office" off; the change shows from the next night. Your save here is separate from the live game's.</p>
  <button id="play" disabled>Unpacking</button>
  <p id="note" role="status"></p>
</div>
@DATA@
<script>@ENGINE@</script>
<script>
{
  const SIZES = @SIZES@;
  const play = document.getElementById("play"), note = document.getElementById("note"), cover = document.getElementById("cover");
  const fail = e => { note.textContent = "It could not start: " + (e && e.message || e); play.textContent = "Not available"; console.error(e); };
  // The files in this page, unpacked when the engine asks for them.
  const unpack = (name, type) => {
    const el = document.getElementById("file:" + name);
    const text = atob(el.textContent.trim());
    el.remove();
    const bytes = new Uint8Array(text.length);
    for (let i = 0; i < text.length; i++) bytes[i] = text.charCodeAt(i);
    return new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip")), { headers: { "content-type": type } });
  };
  const has = url => { const n = String(url && url.url || url).split("?")[0].split("/").pop(); return document.getElementById("file:" + n) ? n : ""; };
  const real = window.fetch.bind(window);
  window.fetch = (input, init) => {
    const n = has(input);
    if (!n) return real(input, init);
    try { return Promise.resolve(unpack(n, n.endsWith(".wasm") ? "application/wasm" : "application/octet-stream")); }
    catch (e) { fail(e); return Promise.reject(e); }
  };
  if (window.AudioWorklet) {
    const add = AudioWorklet.prototype.addModule;
    AudioWorklet.prototype.addModule = function (url, options) {
      const n = has(url);
      return n ? unpack(n, "text/javascript").text().then(t => add.call(this, "data:text/javascript;base64," + btoa(t), options)) : add.call(this, url, options);
    };
  }
  const missing = Engine.getMissingFeatures({ threads: false });
  if (!window.DecompressionStream) missing.push("DecompressionStream (please update it)");
  if (missing.length) fail("this browser lacks " + missing.join(", "));
  else {
    const engine = new Engine({ args: [], canvasResizePolicy: 2, executable: "index", experimentalVK: false, fileSizes: SIZES, focusCanvas: true, gdextensionLibs: [] });
    Promise.all([engine.init("index"), engine.preloadFile("index.pck", "index.pck")]).then(() => {
      play.textContent = "Play";
      play.disabled = false;
      play.focus();
      play.onclick = () => {
        play.disabled = true;
        play.textContent = "Starting";
        engine.start({ args: ["--main-pack", "index.pck"] }).then(() => { cover.remove(); document.getElementById("canvas").focus(); }).catch(fail);
      };
    }).catch(fail);
  }
}
</script>
</body>
</html>
"""


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "build" / "night-shift.html"
    street = io.BytesIO()
    Image.open(ROOT / "assets/3d/wallpaper.png").convert("RGB").save(street, "JPEG", quality=84)
    names = ["index.wasm", "index.pck", "index.audio.worklet.js", "index.audio.position.worklet.js"]
    data = "\n".join('<script type="text/plain" id="file:%s">%s</script>' % (n, base64.b64encode(gzip.compress((WEB / n).read_bytes(), 9)).decode()) for n in names)
    engine = (WEB / "index.js").read_text().replace("</script", "<\\/script")
    page = PAGE
    for key, value in (("STREET", "data:image/jpeg;base64," + base64.b64encode(street.getvalue()).decode()),
                       ("SIZES", json.dumps({n: (WEB / n).stat().st_size for n in names[:2]})), ("DATA", data), ("ENGINE", engine)):
        page = page.replace("@%s@" % key, value)
    out.write_text(page)
    print("%s: %.1f MB" % (out, out.stat().st_size / 1e6))


main()
