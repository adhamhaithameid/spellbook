import { createRequire } from "node:module";
import { expect, type Locator, type Page, test } from "@playwright/test";

const PAGES = ["/", "/install", "/privacy", "/changelog", "/library"];
const AXE = createRequire(import.meta.url).resolve("axe-core/axe.min.js");
const CHANGE =
  "Review the current diff for the new login page.\n\nList real defects only, most serious first. For each one, give the file, the line, how it fails and the smallest fix. Say so if you find nothing.";

const box = (page: Page) => page.getByLabel("Your message to an AI app");
const change = (page: Page) =>
  page
    .locator("#hands")
    .getByRole("button", { name: /^Prompt Review my change/ });
const live = (page: Page) => page.locator("html[data-cards=live]");

const middle = async (target: Locator) => {
  const b = await target.boundingBox();
  if (!b) throw new Error("not on the screen");
  return [b.x + b.width / 2, b.y + b.height / 2] as const;
};

/** Drags the left part of a card, because the next card covers its right part. */
async function drag(page: Page, card: Locator, to: readonly [number, number]) {
  const b = await card.boundingBox();
  if (!b) throw new Error("not on the screen");
  await page.mouse.move(b.x + b.width * 0.3, b.y + b.height / 2);
  await page.mouse.down();
  await page.mouse.move(b.x + b.width * 0.3, b.y + b.height / 2 - 20);
  await page.mouse.move(...to, { steps: 6 });
}

/** Opens a page and waits until its scripts answer. */
async function visit(page: Page, path = "/") {
  await page.goto(path);
  await expect(page.locator("html[data-ready]")).toBeAttached();
}

/** Makes WebGL fail as it does on a computer without it. */
const noWebGL = (page: Page) =>
  page.addInitScript(() => {
    const get = HTMLCanvasElement.prototype.getContext;
    HTMLCanvasElement.prototype.getContext = function (
      this: HTMLCanvasElement,
      type: string,
      ...rest: unknown[]
    ) {
      return type.startsWith("webgl")
        ? null
        : Reflect.apply(get, this, [type, ...rest]);
    } as typeof get;
  });

async function defects(page: Page) {
  await page.addScriptTag({ path: AXE });
  return page.evaluate(async () => {
    type Found = { violations: { id: string; nodes: { html: string }[] }[] };
    const { axe } = window as unknown as { axe: { run(): Promise<Found> } };
    const { violations } = await axe.run();
    return violations.flatMap(({ id, nodes }) =>
      nodes.map(({ html }) => `${id}: ${html}`),
    );
  });
}

for (const path of PAGES)
  test(`${path} loads with 3D cards and without errors`, async ({ page }) => {
    const errors: string[] = [];
    page.on(
      "console",
      (m) =>
        (m.type() === "error" || m.text().includes("hydration")) &&
        errors.push(m.text()),
    );
    page.on("pageerror", (e) => errors.push(e.message));
    page.on(
      "response",
      (r) => r.ok() || errors.push(`${r.status()} ${r.url()}`),
    );
    await page.goto(path);
    await expect(live(page)).toBeAttached({ timeout: 20_000 });
    await expect(page.locator("canvas.stage")).toHaveCount(1);
    await page.waitForTimeout(1000);
    expect(errors).toEqual([]);
  });

test("a card that is dragged into the box becomes its text", async ({
  page,
}) => {
  await visit(page);
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  await expect(page.locator("canvas.spell")).toBeAttached();
  await drag(page, change(page), await middle(box(page)));
  await expect(page.locator(".ghost")).toBeVisible();
  await expect(page.locator("#chat")).toHaveClass(/over/);
  await expect(box(page)).toHaveValue("");
  await page.mouse.up();
  await expect(box(page)).toHaveValue(CHANGE);
  await expect(page.locator(".ghost")).toHaveCount(0);
  await expect(page.locator("#cast-status")).toContainText("Review my change");
});

test("a drop outside the box and the Escape key do nothing", async ({
  page,
}) => {
  await visit(page);
  await drag(page, change(page), [30, 90]);
  await page.mouse.up();
  await expect(page.locator(".ghost")).toHaveCount(0);
  await expect(box(page)).toHaveValue("");
  await drag(page, change(page), await middle(box(page)));
  await page.keyboard.press("Escape");
  await page.mouse.up();
  await expect(box(page)).toHaveValue("");
});

test("the keyboard moves through a hand and casts", async ({ page }) => {
  await visit(page);
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  const hand = page.getByRole("list", { name: "Skills" });
  await hand.getByRole("button").first().focus();
  await page.keyboard.press("Enter");
  await expect(box(page)).toHaveValue("Use the tdd skill.");
  await page.keyboard.press("ArrowRight");
  await expect(hand.getByRole("button").nth(1)).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(box(page)).toHaveValue("Use the frontend-design skill.");
});

test("a cast keeps the visitor's own words", async ({ page }) => {
  await visit(page);
  await box(page).fill("Look at the login page.");
  await change(page).press("Enter");
  await expect(box(page)).toHaveValue(`Look at the login page.\n${CHANGE}`);
  await page.getByRole("button", { name: "Clear the text" }).click();
  await expect(box(page)).toHaveValue("");
});

test("both pickers change the card style", async ({ page }) => {
  await visit(page);
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  const html = page.locator("html");
  await page.locator(".segments").getByText("Tarot").click();
  await expect(html).toHaveAttribute("data-style", "tarot");
  await expect(page.locator("[name=big-style][value=tarot]")).toBeChecked();
  for (const id of ["ticket", "trading", "arcane", "desk"]) {
    await page.locator(`[name=big-style][value=${id}]`).check();
    await expect(html).toHaveAttribute("data-style", id);
    await expect(page.locator(`[name=style][value=${id}]`)).toBeChecked();
  }
});

test("the page follows reduced motion and the switch changes it", async ({
  page,
}) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await visit(page);
  const html = page.locator("html");
  await expect(html).toHaveAttribute("data-moving", "off");
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  await page.waitForTimeout(1500);
  const still = () => page.evaluate(() => document.getAnimations().length);
  expect(await still()).toBe(0);
  await drag(page, change(page), await middle(box(page)));
  await page.mouse.up();
  await expect(box(page)).toHaveValue(CHANGE);
  await page.getByLabel("Motion").check();
  await expect(html).toHaveAttribute("data-moving", "on");
  await page.reload();
  await expect(html).toHaveAttribute("data-moving", "on");
});

test("with motion off the cards do not move", async ({ page, browserName }) => {
  test.skip(
    browserName !== "chromium",
    "one engine draws the same picture twice",
  );
  await page.emulateMedia({ reducedMotion: "reduce" });
  await visit(page);
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  await page.waitForTimeout(2500);
  const hands = page.locator("#hands");
  const before = await hands.screenshot();
  await page.waitForTimeout(700);
  expect((await hands.screenshot()).equals(before)).toBe(true);
});

test("without WebGL the plain cards can be read and cast", async ({ page }) => {
  await noWebGL(page);
  const scripts: Promise<string>[] = [];
  page.on("response", (r) => r.url().endsWith(".js") && scripts.push(r.text()));
  await visit(page);
  await page.waitForTimeout(2000);
  await expect(page.locator("canvas")).toHaveCount(0);
  const code = await Promise.all(scripts);
  expect(code.some((c) => c.includes("WebGLRenderer"))).toBe(false); // no 3D code
  const title = change(page).locator("strong");
  await expect(title).toHaveCSS("opacity", "1");
  await expect(title).toHaveText("Review my change");
  await drag(page, change(page), await middle(box(page)));
  await page.mouse.up();
  await expect(box(page)).toHaveValue(CHANGE);
  await page
    .getByRole("list", { name: "Skills" })
    .getByRole("button")
    .first()
    .press("Enter");
  await expect(box(page)).toHaveValue("Use the tdd skill.");
});

test("the 3D cards come back after a lost graphics context", async ({
  page,
}) => {
  await visit(page);
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  await page.evaluate(() => {
    const canvas = document.querySelector<HTMLCanvasElement>("canvas.stage");
    canvas?.setAttribute("id", "first");
    canvas
      ?.getContext("webgl2")
      ?.getExtension("WEBGL_lose_context")
      ?.loseContext();
  });
  await expect(page.locator("#first")).toHaveCount(0);
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  await expect(page.locator("canvas.stage")).toHaveCount(1);
});

test("the panel searches, fills blanks and shows the text", async ({
  page,
}) => {
  await visit(page);
  const panel = page.locator("#panel");
  await panel.getByLabel("Search").fill("root cause");
  await expect(panel.getByRole("button", { name: /^Prompt/ })).toHaveCount(1);
  await panel.getByRole("button", { name: /Find the root cause/ }).click();
  await panel.getByLabel("problem").fill("the menu is empty");
  await expect(panel.locator("#preview")).toContainText(
    "This fails: the menu is empty",
  );
  await panel.getByLabel("problem").fill("");
  await panel.getByRole("button", { name: "Copy the text" }).click();
  await expect(panel.locator("#copy-status")).toHaveText(
    "Fill in “problem” first.",
  );
  await panel.getByLabel("Search").fill("zzz");
  await expect(panel.getByText("No card has these words.")).toBeVisible();
});

test("the order of a combo is the order of its text", async ({ page }) => {
  await visit(page);
  await expect(page.locator("#combo-text")).toHaveText(/^\/tdd/);
  await page.getByRole("button", { name: "Move tdd later" }).click();
  await expect(page.locator("#combo-text")).toHaveText(
    /^Add tests[\s\S]*Use the tdd skill\./,
  );
});

const AGENTS = {
  "You are on a Mac":
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
  "You are on Windows":
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36",
  "You are on Linux":
    "Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0",
  "You are on a phone or tablet":
    "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
  "You are on a phone or tablet. ":
    "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36",
};
for (const [line, userAgent] of Object.entries(AGENTS))
  test.describe(userAgent.slice(12, 40), () => {
    test.use({ userAgent });
    test(`the install page says: ${line}`, async ({ page }) => {
      await page.goto("/install");
      await expect(page.locator("#os")).toContainText(line);
      if (!line.includes("Mac"))
        await expect(page.locator("#os")).toContainText("only for macOS today");
      await expect(
        page.getByText("apps/macos/Scripts/build.sh release", { exact: true }),
      ).toBeVisible();
    });
  });

test("the introduction opens, moves and closes", async ({ page }) => {
  await visit(page);
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  const open = page.getByRole("button", { name: "Show me what this is" });
  await open.click();
  const intro = page.getByRole("dialog");
  await expect(intro).toContainText("Step 1 of 4");
  const next = intro.getByRole("button", { name: "Next" });
  await expect(next).toBeFocused();
  await next.press("Enter");
  await intro.getByRole("button", { name: "Back" }).press("Enter");
  await expect(next).toBeFocused();
  // The page is light, and the dialog on it is dark. Its buttons must be too.
  await expect(intro).toHaveCSS("color-scheme", "dark");
  for (let i = 0; i < 3; i++)
    await intro.getByRole("button", { name: "Next" }).click();
  await expect(intro).toContainText("Spellbook holds both as cards");
  // The words fade in. Contrast counts when they are fully there.
  await page.waitForTimeout(800);
  expect(await defects(page)).toEqual([]);
  await intro.getByRole("button", { name: "Try the cards" }).click();
  await expect(intro).toBeHidden();
  // The keyboard path. Safari does not focus a button on a click.
  await open.press("Enter");
  await page.keyboard.press("Escape");
  await expect(intro).toBeHidden();
  await expect(open).toBeFocused();
});

test("the library keeps a review and writes it as text", async ({ page }) => {
  await page.goto("/library");
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  const style = page.locator("article").first();
  await style.getByRole("button", { name: "Cast", exact: true }).click();
  await style.getByLabel("Change").check();
  await style.getByLabel("Notes on Spell ticket").fill("The tear is too slow.");
  await page.reload();
  await expect(page.locator("#review pre")).toContainText(
    "- Spell ticket: Change. The tear is too slow.",
  );
});

test("every link goes to a page or a part that exists", async ({
  page,
  request,
  browserName,
}) => {
  test.skip(browserName !== "chromium", "links do not depend on the browser");
  const outside = new Set<string>();
  for (const path of PAGES) {
    await page.goto(path);
    const links = await page
      .locator("a")
      .evaluateAll((all) => all.map((a) => (a as HTMLAnchorElement).href));
    expect(links.length).toBeGreaterThan(10);
    for (const link of new Set(links)) {
      const url = new URL(link);
      if (url.origin !== new URL(page.url()).origin) {
        outside.add(link);
        continue;
      }
      const html = await (await request.get(link)).text();
      if (url.hash) expect(html, link).toContain(`id="${url.hash.slice(1)}"`);
      else expect(html, link).toContain("<h1");
    }
  }
  for (const link of outside) {
    const { status } = await request
      .get(link)
      .then((r) => ({ status: r.status() }));
    // 403 and 429 mean that the site does not want robots. The page still exists.
    expect([200, 403, 429], `${link}: ${status}`).toContain(status);
  }
});

for (const colorScheme of ["light", "dark"] as const)
  for (const path of PAGES)
    test(`${path} has no accessibility defects, ${colorScheme}`, async ({
      page,
    }) => {
      await page.emulateMedia({ colorScheme });
      // Once with 3D cards, once with plain cards.
      await page.goto(path);
      await expect(live(page)).toBeAttached({ timeout: 20_000 });
      expect(await defects(page)).toEqual([]);
      await noWebGL(page);
      await page.goto(path);
      expect(await defects(page)).toEqual([]);
    });

for (const path of PAGES)
  test(`${path} never scrolls sideways`, async ({ page }) => {
    for (const width of [320, 390, 768, 1024, 1440]) {
      await page.setViewportSize({ width, height: 900 });
      await page.goto(path);
      const over = await page.evaluate(
        () =>
          document.documentElement.scrollWidth -
          document.documentElement.clientWidth,
      );
      expect(over, `${width}px`).toBe(0);
    }
  });

test("the phone menu opens, closes and goes to a section", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await visit(page);
  const toggle = page.getByRole("button", { name: "Menu" });
  await toggle.click();
  await expect(toggle).toHaveAttribute("aria-expanded", "true");
  await page.keyboard.press("Escape");
  await expect(toggle).toHaveAttribute("aria-expanded", "false");
  await toggle.click();
  await page
    .getByRole("navigation")
    .getByRole("link", { name: "Skills" })
    .click();
  await expect(toggle).toHaveAttribute("aria-expanded", "false");
  await expect(page.locator("#skills h2")).toBeInViewport();
});

test("a tap casts and a held finger drags", async ({
  browser,
  browserName,
}) => {
  test.skip(
    browserName !== "chromium",
    "only Chromium can send touch points from a test",
  );
  const context = await browser.newContext({
    viewport: { width: 390, height: 844 },
    hasTouch: true,
    isMobile: true,
  });
  const page = await context.newPage();
  await page.goto("http://localhost:4173/");
  await expect(live(page)).toBeAttached({ timeout: 20_000 });
  const card = page.locator("#hands .skill").first();
  await card.tap({ position: { x: 20, y: 60 } });
  await expect(box(page)).toHaveValue("Use the tdd skill.");
  const cdp = await context.newCDPSession(page);
  const b = await change(page).boundingBox();
  if (!b) throw new Error("not on the screen");
  const touch = (type: "touchStart" | "touchMove" | "touchEnd", x = 0, y = 0) =>
    cdp.send("Input.dispatchTouchEvent", {
      type,
      touchPoints: type === "touchEnd" ? [] : [{ x, y }],
    });
  await touch("touchStart", b.x + 20, b.y + 60);
  await page.waitForTimeout(400);
  const [x, y] = await middle(box(page));
  for (const part of [0.3, 0.6, 1])
    await touch(
      "touchMove",
      b.x + 20 + (x - b.x - 20) * part,
      b.y + 60 + (y - b.y - 60) * part,
    );
  await expect(page.locator(".ghost")).toBeVisible();
  await touch("touchEnd");
  await expect(box(page)).toHaveValue(CHANGE);
  expect(await page.evaluate(() => scrollY)).toBe(0);
  await context.close();
});
