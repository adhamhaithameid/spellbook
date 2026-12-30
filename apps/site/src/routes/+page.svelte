<script lang="ts">
import Card from "../lib/Card.svelte";
import { compose } from "../lib/cards";
import Footer from "../lib/Footer.svelte";
import Head from "../lib/Head.svelte";
import Intro from "../lib/Intro.svelte";
</script>

<Head
  title="Spellbook: AI skill and prompt cards for Mac"
  description="Spellbook is a free macOS app that keeps your AI skills and prompts as 3D cards. Drag a card into an app and its text goes in."
/>

<main id="top">
  <section class="hero ground-alt" data-enter>
    <div class="wrap">
      <div class="intro">
        <h1>AI skill and prompt cards for your Mac</h1>
        <div>
          <p class="lead">Spellbook keeps your AI skills and prompts as 3D cards. Drag a card into an app, let go, and its text is in the box.</p>
          <div class="btn-row">
            <a class="btn btn--primary" href="https://github.com/adhamhaithameid/spellbook">Get Spellbook on GitHub</a>
            <Intro />
            <a class="btn btn--secondary" href="./install">See the install steps</a>
          </div>
          <p class="note">Free and open source. In development: you build it from source today.</p>
        </div>
      </div>
      <div class="table">
        <div class="chat" id="chat">
          <div class="chat__bar">
            <label for="message">Your message to an AI app</label>
            <button class="text-btn" type="button" id="clear" hidden>Clear the text</button>
          </div>
          <textarea id="message" rows="5" spellcheck="false" placeholder="Drag a card into this box and let go. With the keyboard: choose a card and press Enter."></textarea>
          <p class="hidden" role="status" id="cast-status"></p>
        </div>
        <div class="hands" id="hands">
        <ul class="hand" data-hand="left" aria-label="Skills">
          <li><Card tag="button" id="tdd" /></li>
          <li><Card tag="button" id="frontend" /></li>
          <li><Card tag="button" id="ship" /></li>
          <li><Card tag="button" id="review" /></li>
          <li><Card tag="button" id="docs" /></li>
        </ul>
        <ul class="hand" data-hand="right" aria-label="Prompts">
          <li><Card tag="button" id="cause" /></li>
          <li><Card tag="button" id="change" /></li>
          <li><Card tag="button" id="plan" /></li>
          <li><Card tag="button" id="explain" /></li>
          <li><Card tag="button" id="simpler" /></li>
        </ul>
        </div>
        <fieldset class="segments">
          <legend class="hidden">Card style</legend>
          <label><input type="radio" name="style" value="ticket" checked />Spell ticket</label>
          <label><input type="radio" name="style" value="trading" />Trading cards</label>
          <label><input type="radio" name="style" value="arcane" />Arcane</label>
          <label><input type="radio" name="style" value="tarot" />Tarot</label>
          <label><input type="radio" name="style" value="desk" />Paper desk</label>
        </fieldset>
      </div>
    </div>
  </section>

  <section class="section" id="panel">
    <div class="wrap">
      <div class="head">
        <h2>Open it as a window, a dock or from the notch</h2>
        <p>Press <kbd>⌥ Space</kbd> and search, or point at the dock or the notch. Fill in the blanks, then drag. Eight starter prompts are included.</p>
      </div>
      <div class="app">
        <div class="app__list">
          <label class="field field--row">Search<input type="search" id="search" autocomplete="off" /></label>
          <ul class="grid" id="results" aria-label="Prompts">
            <li><Card tag="button" id="tests" aria-pressed="true" /></li>
            <li><Card tag="button" id="cause" aria-pressed="false" /></li>
            <li><Card tag="button" id="change" aria-pressed="false" /></li>
            <li><Card tag="button" id="explain" aria-pressed="false" /></li>
            <li><Card tag="button" id="plan" aria-pressed="false" /></li>
            <li><Card tag="button" id="simpler" aria-pressed="false" /></li>
            <li><Card tag="button" id="access" aria-pressed="false" /></li>
            <li><Card tag="button" id="senior" aria-pressed="false" /></li>
          </ul>
          <p class="empty" id="empty" hidden>No card has these words.</p>
        </div>
        <div class="app__details" id="details">
          <h3 id="details-title">Write tests first</h3>
          <div id="blanks">
            <label class="field">behaviour<input value="the empty basket" autocomplete="off" /></label>
          </div>
          <pre id="preview">{compose(['tests'], 'chat')}</pre>
          <div class="app__foot">
            <span role="status" id="copy-status"></span>
            <button class="btn btn--secondary" type="button" id="copy">Copy the text</button>
          </div>
        </div>
      </div>
    </div>
  </section>

  <section class="section" id="styles">
    <div class="wrap">
      <div class="head">
        <h2>Five card styles</h2>
        <p>Each style has its own paper, light and spell. Choose one here and every card on this page changes.</p>
      </div>
      <div class="styles" role="radiogroup" aria-label="Card style for the page">
        <label class="style">
          <span class="style__name"><input type="radio" name="big-style" value="ticket" checked />Spell ticket</span>
          <span class="style__idea">A card with a stub. A cast tears it off.</span>
          <Card tag="span" id="cause" look="ticket" aria-hidden="true" />
        </label>
        <label class="style">
          <span class="style__name"><input type="radio" name="big-style" value="trading" />Trading cards</span>
          <span class="style__idea">Thick stock, foil details and bright light.</span>
          <Card tag="span" id="frontend" look="trading" aria-hidden="true" />
        </label>
        <label class="style">
          <span class="style__name"><input type="radio" name="big-style" value="arcane" />Arcane</span>
          <span class="style__idea">A page from an old book, held by wax.</span>
          <Card tag="span" id="plan" look="arcane" aria-hidden="true" />
        </label>
        <label class="style">
          <span class="style__name"><input type="radio" name="big-style" value="tarot" />Tarot</span>
          <span class="style__idea">An engraved emblem that turns over.</span>
          <Card tag="span" id="review" look="tarot" aria-hidden="true" />
        </label>
        <label class="style">
          <span class="style__name"><input type="radio" name="big-style" value="desk" />Paper desk</span>
          <span class="style__idea">Index cards, a clip and a ticket punch.</span>
          <Card tag="span" id="simpler" look="desk" aria-hidden="true" />
        </label>
      </div>
    </div>
  </section>

  <section class="section ground-alt" id="fits">
    <div class="wrap">
      <div class="head">
        <h2>Text that fits the app</h2>
        <p>The same two cards, dropped in three places. A terminal gets one line, because a line break there can act as Enter.</p>
      </div>
      <div class="split">
        <div class="windows">
          <div class="window">
            <h3>Chat app</h3>
            <pre>{compose(['tdd', 'simpler'], 'chat')}</pre>
          </div>
          <div class="window">
            <h3>Coding agent</h3>
            <pre>{compose(['tdd', 'simpler'], 'agent')}</pre>
          </div>
          <div class="window window--terminal">
            <h3>Terminal</h3>
            <pre>{compose(['tdd', 'simpler'], 'terminal')}</pre>
          </div>
        </div>
        <ul class="hand pair" data-hand="right" aria-hidden="true">
          <li><Card tag="div" id="tdd" /></li>
          <li><Card tag="div" id="simpler" /></li>
        </ul>
      </div>
    </div>
  </section>

  <section class="section ground-alt" id="skills">
    <div class="wrap">
      <div class="head">
        <h2>Skills from five coding agents</h2>
        <p>Spellbook reads the skills that are already on your Mac. Turn each one on or off per agent. Find and install more from skills.sh.</p>
      </div>
      <table class="matrix">
        <thead>
          <tr>
            <td></td>
            <th scope="col">
              <span id="skill-tdd">tdd</span>
              <Card tag="div" id="tdd" aria-hidden="true" />
            </th>
            <th scope="col">
              <span id="skill-frontend">frontend-design</span>
              <Card tag="div" id="frontend" aria-hidden="true" />
            </th>
            <th scope="col">
              <span id="skill-review">code-review</span>
              <Card tag="div" id="review" aria-hidden="true" />
            </th>
            <th scope="col">
              <span id="skill-docs">write-docs</span>
              <Card tag="div" id="docs" aria-hidden="true" />
            </th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <th scope="row" id="agent-0">Claude Code</th>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-tdd agent-0" checked /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-frontend agent-0" checked /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-review agent-0" checked /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-docs agent-0" checked /></td>
          </tr>
          <tr>
            <th scope="row" id="agent-1">Codex</th>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-tdd agent-1" checked /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-frontend agent-1" /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-review agent-1" checked /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-docs agent-1" /></td>
          </tr>
          <tr>
            <th scope="row" id="agent-2">Cursor</th>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-tdd agent-2" checked /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-frontend agent-2" checked /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-review agent-2" /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-docs agent-2" /></td>
          </tr>
          <tr>
            <th scope="row" id="agent-3">Gemini CLI</th>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-tdd agent-3" /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-frontend agent-3" /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-review agent-3" checked /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-docs agent-3" /></td>
          </tr>
          <tr>
            <th scope="row" id="agent-4">OpenCode</th>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-tdd agent-4" /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-frontend agent-4" /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-review agent-4" checked /></td>
            <td><input type="checkbox" class="switch" aria-labelledby="skill-docs agent-4" checked /></td>
          </tr>
        </tbody>
      </table>
    </div>
  </section>

  <section class="section" id="combos">
    <div class="wrap">
      <div class="head">
        <h2>Combos of cards you use together</h2>
        <p>Stack cards, set the order and save them as one card. Move a card here to see the text change.</p>
      </div>
      <div class="split">
        <ol class="stack" id="stack" aria-label="Cards in the combo">
          <li data-id="tdd">
            <Card tag="div" id="tdd" aria-hidden="true" />
            <span class="order">
              <button class="round" type="button" data-move="-1" aria-label="Move tdd earlier"><svg viewBox="0 0 16 16" aria-hidden="true"><path d="M10 3 5 8l5 5" /></svg></button>
              <button class="round" type="button" data-move="1" aria-label="Move tdd later"><svg viewBox="0 0 16 16" aria-hidden="true"><path d="m6 3 5 5-5 5" /></svg></button>
            </span>
          </li>
          <li data-id="tests">
            <Card tag="div" id="tests" aria-hidden="true" />
            <span class="order">
              <button class="round" type="button" data-move="-1" aria-label="Move Write tests first earlier"><svg viewBox="0 0 16 16" aria-hidden="true"><path d="M10 3 5 8l5 5" /></svg></button>
              <button class="round" type="button" data-move="1" aria-label="Move Write tests first later"><svg viewBox="0 0 16 16" aria-hidden="true"><path d="m6 3 5 5-5 5" /></svg></button>
            </span>
          </li>
          <li data-id="change">
            <Card tag="div" id="change" aria-hidden="true" />
            <span class="order">
              <button class="round" type="button" data-move="-1" aria-label="Move Review my change earlier"><svg viewBox="0 0 16 16" aria-hidden="true"><path d="M10 3 5 8l5 5" /></svg></button>
              <button class="round" type="button" data-move="1" aria-label="Move Review my change later"><svg viewBox="0 0 16 16" aria-hidden="true"><path d="m6 3 5 5-5 5" /></svg></button>
            </span>
          </li>
        </ol>
        <div class="window window--tall">
          <h3>What a coding agent gets</h3>
          <pre id="combo-text" aria-live="polite">{compose(['tdd', 'tests', 'change'], 'agent')}</pre>
        </div>
      </div>
    </div>
  </section>

  <section class="section" id="questions">
    <div class="wrap">
      <div class="head">
        <h2>Questions about Spellbook</h2>
      </div>
      <div class="split">
        <div class="faq">
        <div>
          <h3>Can I download the app?</h3>
          <p>Not yet. There is no signed download. Spellbook is in development, and today you build it from source.</p>
        </div>
        <div>
          <h3>Does a card press Enter for me?</h3>
          <p>No. A cast only adds text. You read it first, and you press Enter yourself.</p>
        </div>
        <div>
          <h3>Where are my prompts stored?</h3>
          <p>On your Mac, in a local SQLite file. There is no account and no telemetry. Spellbook goes online only for skills.sh, when you search, install or update skills.</p>
        </div>
        <div>
          <h3>Which apps are tested?</h3>
          <p>We test real mouse drags on macOS 26, into a text view and into Terminal. Drags into apps that need a sign-in are not tested yet.</p>
        </div>
        <div>
          <h3>Can I use Spellbook with no motion, or with only the keyboard?</h3>
          <p>Yes to both. Every feature works with motion off. Arrow keys move between cards, Enter copies a card and Space adds it to a stack.</p>
        </div>
        <div>
          <h3>Is there a version for Windows or Linux?</h3>
          <p>Later. The macOS app comes first, and there is no date for the others.</p>
        </div>
      </div>
        <div class="ask" aria-hidden="true"><Card tag="div" id="explain" /></div>
      </div>
    </div>
  </section>
</main>

<Footer page="index">
      <div>
        <h2>Build Spellbook on your Mac</h2>
        <p>The source is public and free to use. The install page has each command.</p>
        <p class="btn-row"><a class="btn btn--primary" href="https://github.com/adhamhaithameid/spellbook">Get Spellbook on GitHub</a></p>
      </div>
      <ul class="hand" data-hand="left" aria-hidden="true">
        <li><Card tag="div" id="cause" look="desk" /></li>
        <li><Card tag="div" id="tdd" look="tarot" /></li>
        <li><Card tag="div" id="ship" look="ticket" /></li>
        <li><Card tag="div" id="explain" look="trading" /></li>
        <li><Card tag="div" id="docs" look="arcane" /></li>
      </ul>
</Footer>
