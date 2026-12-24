import type { Plugin } from "vite";
import { card, compose, type Target } from "../src/cards.ts";

const REPO = "https://github.com/adhamhaithameid/spellbook";
const KIND = { skill: "Skill", prompt: "Prompt", combo: "Combo" };

const safe = (text: string) =>
  text
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll('"', "&quot;");

const switchFor = (label: string, extra: string) =>
  `<label class="switch-row">${label}<input type="checkbox" class="switch" ${extra} /></label>`;

const nav = (page: string) => {
  const home = page === "index" ? "" : "./index.html";
  const install =
    page === "install"
      ? ' href="#top" aria-current="page"'
      : ' href="./install.html"';
  return `
    <header class="nav">
      <div class="wrap">
        <a class="skip" href="#top">Skip to content</a>
        <a class="logo" href="${home}#top">Spellbook</a>
        <nav id="menu" aria-label="Main">
          <a href="${home}#panel">Panel</a>
          <a href="${home}#styles">Styles</a>
          <a href="${home}#skills">Skills</a>
          <a href="${home}#questions">Questions</a>
          <a${install}>Install</a>
        </nav>
        <div class="tools">
          ${switchFor("Motion", 'id="motion" checked')}
          <a class="btn btn--primary" href="${REPO}">Get Spellbook on GitHub</a>
          <button class="btn btn--secondary nav__toggle" type="button" aria-expanded="false" aria-controls="menu">Menu</button>
        </div>
      </div>
    </header>`;
};

const footer = (page: string) => {
  const home = page === "index" ? "" : "./index.html";
  const install = page === "install" ? "" : "./install.html";
  return `
        <div class="links">
          <div>
            <h3>Spellbook</h3>
            <a href="${home}#panel">The panel</a>
            <a href="${home}#styles">Card styles</a>
            <a href="${home}#fits">Text for each app</a>
            <a href="${home}#combos">Combos</a>
          </div>
          <div>
            <h3>Install</h3>
            <a href="${install}#tools">Tools you need</a>
            <a href="${install}#build">Build steps</a>
            <a href="${install}#first">First launch</a>
            <a href="${install}#remove">Remove it</a>
          </div>
          <div>
            <h3>Project</h3>
            <a href="./privacy.html">Privacy</a>
            <a href="./changelog.html">Changelog</a>
            <a href="${REPO}/issues">Report an issue</a>
            <a href="${REPO}/blob/main/README.md">Read the README</a>
            <a href="${REPO}/blob/main/LICENSE">MIT licence</a>
          </div>
        </div>`;
};

/**
 * Fills the pages when they are built, so the text is in the HTML and shows without scripts:
 * `nav`, `footer`, `card <tag> <id> [attributes]` and `text <target> <ids…>` in HTML comments.
 */
export function parts(): Plugin {
  return {
    name: "parts",
    transformIndexHtml: {
      order: "pre",
      handler(html, { path }) {
        const page = /(\w+)\.html/.exec(path)?.[1] ?? "index";
        let count = 0;
        return html.replace(
          /<!-- (nav|footer|card|text)(?: (.*?))? -->/g,
          (_, name: string, rest = "") => {
            if (name === "nav") return nav(page);
            if (name === "footer") return footer(page);
            const [first = "", ...others] = rest.split(" ");
            if (name === "text") return safe(compose(others, first as Target));
            const [id = "", ...more] = others;
            const { kind, title, text } = card(id);
            const extra =
              more.join(" ") + (first === "button" ? ' type="button"' : "");
            return `<${first} class="card ${kind}" data-card="${id}-${count++}" ${extra}><span class="kind">${KIND[kind]}</span> <strong>${safe(title)}</strong> <span class="text">${safe(text)}</span></${first}>`;
          },
        );
      },
    },
  };
}
