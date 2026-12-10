# Web runtime gate harness

Serves the Web export at the path it will live at (`/skytether/godot/`) and drives it in
Chrome at phone size, because every earlier visual claim in this project was a native
xvfb render and the owner judges on a phone.

    python3 web/csp_server.py                       # 127.0.0.1:8100, serves /tmp/serve, sets strict CSP
    node web/harness.mjs --label=phone412 --out=/tmp/harness/out

Requires the export copied to `/tmp/serve/skytether/godot/` and `puppeteer-core` available
(`npm i --no-save puppeteer-core`).

Two things the export needs before a strict CSP will run it:
  1. Godot emits a ~105-line inline boot script in index.html. Under
     `script-src 'self' 'wasm-unsafe-eval'` Chrome refuses it and nothing boots.
     Rewrite it to `<script src="index.boot.js"></script>` as a post-export step.
  2. No COOP/COEP headers are needed with thread_support=false; the build boots without
     cross-origin isolation.

Exit code 0 means the harness saw the game reach gameplay and play. 1 means FAILURE for
any reason. Point it at a build that cannot boot to prove the assertion can fail.

Synthetic input limit: dispatched touch events prove the handler runs. They do not prove a
finger on glass hits the same targets.
