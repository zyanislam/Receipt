// Starts the real service locally (wrangler dev) for a test file.
import { spawn } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const freePort = () => new Promise((resolve) => {
  const s = createServer().listen(0, "127.0.0.1", () => { const { port } = s.address(); s.close(() => resolve(port)); });
});

export async function startService(vars) {
  const port = await freePort();
  const base = `http://127.0.0.1:${port}`;
  const state = mkdtempSync(join(tmpdir(), "receipt-mail-"));
  const wrangler = spawn("npx", ["wrangler", "dev", "--ip", "127.0.0.1", "--port", String(port), "--inspector-port", String(await freePort()),
    "--persist-to", state, "--test-scheduled", "--show-interactive-dev-session=false",
    ...Object.entries(vars).flatMap(([k, v]) => ["--var", `${k}:${v}`])],
    { cwd: fileURLToPath(new URL("..", import.meta.url)), env: { ...process.env, WRANGLER_SEND_METRICS: "false" }, detached: true });
  let log = "";
  wrangler.stdout.on("data", (d) => (log += d));
  wrangler.stderr.on("data", (d) => (log += d));
  const stop = () => {
    process.kill(-wrangler.pid, "SIGTERM");
    rmSync(state, { recursive: true, force: true });
  };
  for (let i = 0; ; i++) {
    try { if ((await fetch(base)).ok) return { base, stop, log: () => log }; } catch {}
    if (i > 150) { stop(); throw new Error(`The service didn't start:\n${log}`); }
    await new Promise((r) => setTimeout(r, 200));
  }
}
