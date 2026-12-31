<script lang="ts">
import Card from "../../lib/Card.svelte";
import Footer from "../../lib/Footer.svelte";
import Head from "../../lib/Head.svelte";
</script>

<Head
  title="Spellbook privacy: what stays on your Mac"
  description="What the Spellbook app keeps on your Mac, when it goes online, and what this website stores."
/>

<div class="reading">
<main id="top">
  <section class="section" id="start" data-enter>
    <div class="wrap">
      <div class="head">
        <h1>Your cards stay on your Mac</h1>
        <p>Spellbook has no account, no server and no telemetry. This page says what the app keeps and when it goes online.</p>
      </div>
    </div>
  </section>

  <section class="section ground-alt" id="keeps">
    <div class="wrap">
      <div class="head">
        <h2>What the app keeps on your Mac</h2>
        <p>Everything is in one folder that you can open and delete.</p>
      </div>
      <div class="facts facts--wide">
        <div>
          <h3>Prompts, combos and settings</h3>
          <p>They are in a local database: Library, Application Support, dev.spellbook.desktop.</p>
        </div>
        <div>
          <h3>The text that you type in blanks</h3>
          <p>The app keeps the last text for each blank, so that you do not type it again.</p>
        </div>
        <div>
          <h3>The history of your casts</h3>
          <p>The app counts which card you used, when, and in which app. It does not store the text of the cast.</p>
        </div>
        <div>
          <h3>Skills</h3>
          <p>They stay in the folders of your coding agents. Spellbook reads them there.</p>
        </div>
      </div>
    </div>
  </section>

  <section class="section" id="online">
    <div class="wrap">
      <div class="head">
        <h2>When the app goes online</h2>
        <p>It goes online only for skills.sh, and only when you ask for it.</p>
      </div>
      <div class="facts facts--wide">
        <div>
          <h3>Search</h3>
          <p>The app sends the words that you type in Get Skills to skills.sh.</p>
        </div>
        <div>
          <h3>Install and update</h3>
          <p>The app runs the skills tool from npm. It downloads the skill from its source, with the telemetry of the tool off.</p>
        </div>
        <div>
          <h3>Everything else</h3>
          <p>Casting, search in your cards and settings work with no connection.</p>
        </div>
      </div>
    </div>
  </section>

  <section class="section ground-alt" id="reads">
    <div class="wrap">
      <div class="head">
        <h2>What the app can see</h2>
        <p>It asks for one macOS permission, Accessibility, and only to add a card that you drop on a window.</p>
      </div>
      <div class="facts facts--wide">
        <div>
          <h3>The app below your card</h3>
          <p>During a drag, Spellbook reads which app is below the pointer, to choose the right text. A drop on a text field needs no permission.</p>
        </div>
        <div>
          <h3>A card that you drop on a window</h3>
          <p>With Accessibility, Spellbook looks for the input field of that window and pastes the text there. It looks only at the type and place of each part. It keeps and sends nothing, and it never presses Enter.</p>
        </div>
        <div>
          <h3>The app in front</h3>
          <p>The dock can show over chosen apps only, so it checks which app is in front.</p>
        </div>
      </div>
    </div>
  </section>

  <section class="section" id="site">
    <div class="wrap">
      <div class="head">
        <h2>What this website stores</h2>
        <p>Two things, both in your browser. There are no cookies and no analytics.</p>
      </div>
      <div class="facts facts--wide">
        <div>
          <h3>Your Motion choice</h3>
          <p>If you use the Motion switch, your browser remembers it. It is not sent to anyone.</p>
        </div>
        <div>
          <h3>Your library review</h3>
          <p>The answers and notes that you type in the card library stay in your browser. They are not sent to anyone.</p>
        </div>
        <div>
          <h3>Links to other sites</h3>
          <p>GitHub, the App Store and rustup.rs have their own privacy rules.</p>
        </div>
      </div>
    </div>
  </section>
</main>

<Footer page="privacy">
      <div>
        <h2>Try a cast on this site first</h2>
        <p>The first page has two hands of cards and a message box. You need no install for that.</p>
        <p class="btn-row"><a class="btn btn--primary" href="./">Try the cards</a></p>
      </div>
      <ul class="hand" data-hand="left" aria-hidden="true">
        <li><Card tag="div" id="cause" look="desk" /></li>
        <li><Card tag="div" id="tdd" look="tarot" /></li>
        <li><Card tag="div" id="ship" look="ticket" /></li>
        <li><Card tag="div" id="explain" look="trading" /></li>
        <li><Card tag="div" id="docs" look="arcane" /></li>
      </ul>
</Footer>
</div>
