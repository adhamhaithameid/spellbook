import { existsSync, lstatSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";
import { afterAll, beforeAll, describe, expect, test } from "vitest";
import { makeHome, start } from "./app";

const axe = readFileSync(
  createRequire(import.meta.url).resolve("axe-core/axe.min.js"),
  "utf8",
);

describe.each(["full", "reduced"] as const)("motion: %s", (motion) => {
  let home: string;
  let app: Awaited<ReturnType<typeof start>>;
  const $ = (selector: string) => app.browser.$(selector);
  const button = (name: string) => $(`button=${name}`);
  const card = (title: string) => $(`//*[@role="option"][strong="${title}"]`);
  const field = (label: string) => $(`[aria-label="${label}"]`);
  const status = (text: string) =>
    app.browser.waitUntil(
      async () => (await $("[role=status]").getText()).includes(text),
      { timeoutMsg: `status never showed: ${text}` },
    );
  const find = async (query: string) => field("Search cards").setValue(query);
  const audit = async () => {
    await app.browser.execute(axe);
    const result = await app.browser.executeAsync((done) => {
      // @ts-expect-error axe is injected above
      window.axe.run().then((r) => done(r.violations));
    });
    expect(
      (result as { id: string; nodes: { html: string }[] }[]).map((v) => [
        v.id,
        v.nodes.map((n) => n.html),
      ]),
    ).toEqual([]);
  };

  beforeAll(async () => {
    home = makeHome();
    app = await start(home);
    await button("Settings").click();
    // The embedded driver cannot pick an option, so change the value as WebKit does.
    await app.browser.execute(
      (select, value) => {
        const element = select as unknown as HTMLSelectElement;
        element.value = value;
        element.dispatchEvent(new Event("change", { bubbles: true }));
      },
      await $("//label[contains(., 'Motion')]/select"),
      motion,
    );
    await status("Saved.");
    await audit();
    await button("Cards").click();
  });
  afterAll(() => app?.stop());

  test("motion setting reaches the page", async () => {
    expect(await $("html").getAttribute("data-motion")).toBe(motion);
  });

  test("a new user holds skills on the left and prompts on the right", async () => {
    expect(await app.browser.$$("[aria-label=Skills] .card").length).toBe(2);
    expect(await app.browser.$$("[aria-label=Prompts] .card").length).toBe(5);
    await audit();
  });

  test("the cards are in 3D and every style can be selected", async () => {
    await $(".hands.live").waitForExist();
    await button("Settings").click();
    await $(".styles.live").waitForExist();
    for (const style of ["Trading cards", "Arcane", "Tarot", "Paper desk"]) {
      await $(`//label[contains(., "${style}")]/span/input`).click();
      await status("Saved.");
      expect(
        await $(`//label[contains(., "${style}")]/span/input`).isSelected(),
      ).toBe(true);
    }
    await audit();
    await button("Cards").click();
    await $(".hands.live").waitForExist();
  });

  test("a skill is copied with the keyboard", async () => {
    await find("alpha");
    await app.browser.keys("Enter");
    await status("Copied");
    expect(app.clipboard()).toBe("Use the alpha skill.");
  });

  test("an empty blank stops the cast until it is filled", async () => {
    await find("simpler");
    await app.browser.keys("Enter");
    await status("Fill in “file”");
    expect(app.clipboard()).toBe("Use the alpha skill.");
    await $("[data-blank=file]").setValue("src/App.tsx");
    await button("Copy").click();
    await status("Copied");
    expect(app.clipboard()).toContain("Simplify src/App.tsx without");
  });

  test("a prompt can be created and edited, and survives a restart", async () => {
    await button("New prompt").click();
    await $("//label[contains(., 'Title')]/input").setValue("Mine");
    await $("form textarea").setValue("First text");
    await audit();
    await button("Save").click();
    await status("Saved.");
    await field("Edit").click();
    await $("form textarea").setValue("Second text");
    await button("Save").click();
    await status("Saved.");
    await app.stop();
    app = await start(home);
    expect(await $("html").getAttribute("data-motion")).toBe(motion);
    expect(await $("[value=desk]").isExisting()).toBe(false);
    await button("Settings").click();
    expect(await $("[value=desk]").isSelected()).toBe(true);
    await button("Cards").click();
    await find("mine");
    await card("Mine").click();
    await app.browser.waitUntil(
      async () =>
        (await $("[data-testid=preview]").getText()) === "Second text",
    );
  });

  test("stacked cards become a combo in their order", async () => {
    await find("mine");
    await card("Mine").click();
    await button("Add to stack").click();
    await find("beta");
    await card("beta").click();
    await button("Add to stack").click();
    await field("Move beta up").click();
    await audit();
    await button("Save as combo").click();
    await field("Combo name").setValue("Pair");
    await $(".stack button[type=submit]").click();
    await status("Saved.");
    await find("pair");
    await app.browser.keys("Enter");
    await status("Copied");
    expect(app.clipboard()).toBe("Use the beta skill.\nSecond text");
  });

  test("a skill is linked to an agent and unlinked again", async () => {
    const link = join(home, ".claude/skills/alpha");
    await find("alpha");
    await card("alpha").click();
    const box = $("//label[contains(., 'Claude Code')]/input");
    await box.click();
    await app.browser.waitUntil(() => existsSync(link));
    expect(lstatSync(link).isSymbolicLink()).toBe(true);
    await app.browser.waitUntil(() => box.isSelected());
    await box.click();
    await app.browser.waitUntil(() => !existsSync(link));
    expect(existsSync(join(home, ".agents/skills/alpha/SKILL.md"))).toBe(true);
  });

  test("a skill can be read, and its links do nothing", async () => {
    await find("alpha");
    await card("alpha").click();
    await $("summary").click();
    await $(".markdown h1").waitForExist();
    expect(await $(".markdown h1").getText()).toBe("About alpha");
    expect(await $(".markdown a").isExisting()).toBe(false);
  });

  test("prompts go to a file and come back", async () => {
    await button("Settings").click();
    await button("Export").click();
    await status("Your prompts are saved.");
    const path = join(home, "Spellbook prompts.json");
    const file = JSON.parse(readFileSync(path, "utf8"));
    expect(file.prompts).toContainEqual({
      title: "Mine",
      text: "Second text",
      category: "",
    });
    file.prompts.push({ title: "From a friend", text: "Hello {{name}}" });
    writeFileSync(path, JSON.stringify(file));
    await button("Import").click();
    await status(`1 new prompt. ${file.prompts.length - 1} already here.`);
    await audit();
    writeFileSync(path, "not a prompt file");
    await button("Import").click();
    await status("This is not a Spellbook prompt file");
    await button("Cards").click();
    await find("friend");
    await card("From a friend").waitForExist();
  });

  test("delete asks first", async () => {
    await find("mine");
    await card("Mine").click();
    await $("summary=Manage").click();
    await button("Delete").click();
    await button("Delete forever?").click();
    await status("Deleted.");
    expect(await card("Mine").isExisting()).toBe(false);
  });
});
