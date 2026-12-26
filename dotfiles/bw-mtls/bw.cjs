"use strict";

const fs = require("node:fs");
const path = require("node:path");

function entry() {
  const exts = process.platform === "win32" ? [".exe", ".cmd", ".ps1", ""] : [""];
  for (const dir of (process.env.PATH || "").split(path.delimiter)) {
    for (const ext of exts) {
      const bw = path.join(dir || ".", `bw${ext}`);
      let real;
      try {
        real = fs.realpathSync(bw);
        if (!fs.statSync(real).isFile()) continue;
      } catch {
        continue;
      }
      if (/\.[cm]?js$/.test(real)) return real;
      try {
        const pkg = require.resolve("@bitwarden/cli/package.json", { paths: [path.dirname(bw)] });
        const { bin } = JSON.parse(fs.readFileSync(pkg, "utf8"));
        return path.join(path.dirname(pkg), typeof bin === "string" ? bin : bin.bw);
      } catch {}
    }
  }
  return undefined;
}

const cli = entry();
if (!cli) {
  console.error("bw.cjs: the npm @bitwarden/cli is not on PATH");
  process.exit(127);
}
process.env.BW_NOINTERACTION = "true";
require("./preload.cjs");
require(cli);
