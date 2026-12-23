import { type ChildProcess, spawn } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { remote } from "webdriverio";

const BINARY = join(import.meta.dirname, "../src-tauri/target/debug/spellbook");

export function makeHome(): string {
  const home = mkdtempSync(join(tmpdir(), "spellbook-e2e-"));
  mkdirSync(join(home, ".claude"));
  for (const name of ["alpha", "beta"]) {
    const dir = join(home, ".agents/skills", name);
    mkdirSync(dir, { recursive: true });
    writeFileSync(
      join(dir, "SKILL.md"),
      `---\nname: ${name}\ndescription: The ${name} skill\n---\n# About ${name}\n[link](https://example.com)\n`,
    );
  }
  return home;
}

function freePort(): Promise<number> {
  return new Promise((resolve, reject) => {
    const server = createServer().on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const address = server.address();
      server.close(() =>
        typeof address === "object" && address
          ? resolve(address.port)
          : reject(new Error("no port")),
      );
    });
  });
}

/** Starts the real app on a test home folder. Its window stays hidden. */
export async function start(home: string) {
  const port = await freePort();
  let log = "";
  const app: ChildProcess = spawn(BINARY, {
    env: {
      ...process.env,
      SPELLBOOK_HOME: home,
      TAURI_WEBDRIVER_PORT: String(port),
    },
  });
  for (const stream of [app.stdout, app.stderr])
    stream?.on("data", (d) => {
      log += d;
    });
  const deadline = Date.now() + 30_000;
  while (
    !(await fetch(`http://127.0.0.1:${port}/status`).then(
      (r) => r.ok,
      () => false,
    ))
  ) {
    if (app.exitCode !== null || Date.now() > deadline)
      throw new Error(`The app did not start.\n${log}`);
    await new Promise((r) => setTimeout(r, 100));
  }
  const browser = await remote({
    hostname: "127.0.0.1",
    port,
    logLevel: "error",
    capabilities: {
      browserName: "tauri",
      "wdio:enforceWebDriverClassic": true,
    },
  });
  await browser.$("[role=listbox]").waitForExist({ timeout: 15_000 });
  return {
    browser,
    clipboard: () => {
      const path = join(home, "clipboard.txt");
      return existsSync(path) ? readFileSync(path, "utf8") : undefined;
    },
    stop: async () => {
      await browser.deleteSession().catch(() => {});
      const exited = new Promise((r) => app.once("exit", r));
      app.kill();
      await exited;
    },
  };
}
