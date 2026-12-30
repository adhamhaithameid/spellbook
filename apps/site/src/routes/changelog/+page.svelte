<script lang="ts">
import Card from "../../lib/Card.svelte";
import Footer from "../../lib/Footer.svelte";
import Head from "../../lib/Head.svelte";
</script>

<Head
  title="Spellbook changelog: what is new"
  description="What changed in each version of the Spellbook app for macOS."
/>

<div class="reading">
<main id="top">
  <section class="section" id="start" data-enter>
    <div class="wrap">
      <div class="head">
        <h1>What is new in Spellbook</h1>
        <p>There is no signed download yet. These versions are in the source on GitHub.</p>
      </div>
    </div>
  </section>

  <section class="section ground-alt" id="v0-2">
    <div class="wrap">
      <div class="head">
        <h2>Version 0.2, December 2026</h2>
        <p>A new app, made only for macOS.</p>
      </div>
      <div class="facts facts--wide">
        <div>
          <h3>Four ways to open it</h3>
          <p>Choose a search window, a dock, the notch or two hands of cards.</p>
        </div>
        <div>
          <h3>The last five cards</h3>
          <p>The window and the dock show what you used last, and when.</p>
        </div>
        <div>
          <h3>Cards in Metal</h3>
          <p>All five styles, the spells and the fireworks are drawn by the Mac itself.</p>
        </div>
        <div>
          <h3>The window gets out of the way</h3>
          <p>It disappears when you start to drag, so you always see the target.</p>
        </div>
        <div>
          <h3>Your cards stay</h3>
          <p>Version 0.2 uses the same prompts, combos and settings as 0.1.</p>
        </div>
      </div>
    </div>
  </section>

  <section class="section" id="v0-1">
    <div class="wrap">
      <div class="head">
        <h2>Version 0.1, December 2026</h2>
        <p>The first version that casts.</p>
      </div>
      <div class="facts facts--wide">
        <div>
          <h3>Drag a card into an app</h3>
          <p>It becomes text for that app: a command in coding agents, a sentence elsewhere, one line in a terminal.</p>
        </div>
        <div>
          <h3>Skills</h3>
          <p>Read, switch on and off, delete, and get new ones from skills.sh.</p>
        </div>
        <div>
          <h3>Prompts</h3>
          <p>Write your own with blanks, group cards into combos, and save them as a file.</p>
        </div>
      </div>
    </div>
  </section>
</main>

<Footer page="changelog">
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
