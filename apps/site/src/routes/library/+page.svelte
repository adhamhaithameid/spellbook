<script lang="ts">
import { onMount } from "svelte";
import Card from "../../lib/Card.svelte";
import { copy } from "../../lib/demos";
import Footer from "../../lib/Footer.svelte";
import Head from "../../lib/Head.svelte";
import { load, report, review } from "../../lib/review.svelte";
import { calm, read, scene } from "../../lib/scene";
import Verdict from "../../lib/Verdict.svelte";

const STYLES = [
  ["ticket", "Spell ticket", "A card with a stub. A cast tears it off."],
  ["trading", "Trading cards", "Thick stock, foil details and bright light."],
  ["arcane", "Arcane", "A page from an old book, held by wax."],
  ["tarot", "Tarot", "An engraved emblem that turns over."],
  ["desk", "Paper desk", "Index cards, a clip and a ticket punch."],
] as const;

const MOVES = [
  ["cast", "Cast", "The spell of the style, on the card."],
  ["fire", "Drop into an app", "The circle and fireworks where a card lands."],
  ["press", "Press", "The card goes down under the pointer."],
  ["join", "Join a stack", "A card joins a group of cards."],
  ["deal", "Deal", "Cards arrive one after the other."],
] as const;

const PICTURES = [
  ["hands", "Two hands of cards", 1200, 805],
  ["window-light", "Search window", 1200, 832],
  ["window-dark", "Search window, dark", 1200, 832],
  ["dock-light", "Dock", 1200, 1091],
  ["notch", "Notch", 1200, 686],
  ["details-light", "Card details", 600, 1280],
  ["settings-cards-light", "Card style settings", 1200, 825],
  ["groups-row-light", "A suggested group of skills", 1200, 150],
  ["style-ticket", "Spell ticket in the app", 1200, 569],
  ["style-trading", "Trading cards in the app", 1200, 569],
  ["style-arcane", "Arcane in the app", 1200, 569],
  ["style-tarot", "Tarot in the app", 1200, 569],
  ["style-desk", "Paper desk in the app", 1200, 569],
  ["cast-ticket", "Spell ticket cast", 1200, 912],
  ["cast-trading", "Trading cards cast", 1200, 912],
  ["cast-arcane", "Arcane cast", 1200, 912],
  ["cast-tarot", "Tarot cast", 1200, 912],
  ["cast-desk", "Paper desk cast", 1200, 912],
] as const;

let sound = $state(false);
let status = $state("");
const text = $derived(report(review));
onMount(load);

const middle = (element: Element) => {
  const box = element.getBoundingClientRect();
  return [box.x + box.width / 2, box.y + box.height / 2] as const;
};

function play(move: string, button: EventTarget | null, card?: HTMLElement) {
  const { stage, overlay } = scene;
  const group = (button as HTMLElement).closest("article");
  const target =
    card ?? group?.querySelector<HTMLElement>(".card.prompt") ?? undefined;
  const key = target?.dataset.card;
  if (!stage || !target || !key) {
    status = "The 3D cards are not ready, or this browser has no WebGL 2.";
    return;
  }
  status = "";
  stage.sound.on = sound;
  if (move === "cast") stage.cast(key);
  if (move === "join") stage.join(key);
  if (move === "deal") stage.deal();
  if (move === "press") {
    stage.press(key);
    setTimeout(() => stage.press(), 400);
  }
  if (move === "fire" && overlay) {
    const { data } = read(target);
    const [x, y] = middle(target);
    overlay.onEnd = () => stage.land();
    overlay.begin({
      style: target.dataset.style as (typeof STYLES)[number][0],
      cards: [data],
      reduced: calm(),
      sound,
      width: target.offsetWidth,
    });
    stage.lift([key]);
    overlay.move(x, y);
    setTimeout(() => overlay.drop(x, y - 120), 500);
  }
}

async function share() {
  status = (await copy(text))
    ? "Copied. Paste it in the chat."
    : "Your browser blocked the copy. Select the text below.";
}
</script>

<Head
  title="Spellbook card library: every card and interaction"
  description="Every card style, 3D card and interaction of Spellbook on one page, to try and to review."
/>

<main id="top" data-spells>
  <section class="section" id="start">
    <div class="wrap">
      <div class="head">
        <h1>Card and interaction library</h1>
        <p>
          Try each card and each move. Mark it Keep, Change or Drop and write
          what you notice. Then copy your review at the end.
        </p>
      </div>
      <label class="switch-row"
        >Sound<input type="checkbox" class="switch" bind:checked={sound} /></label
      >
    </div>
  </section>

  <section class="section ground-alt" id="cards">
    <div class="wrap">
      <div class="head">
        <h2>Five styles of 3D card</h2>
        <p>Each style shows a skill, a prompt and a group of cards.</p>
      </div>
      {#each STYLES as [id, name, idea] (id)}
        <article class="shelf">
          <h3>{name}</h3>
          <p>{idea}</p>
          <ul class="grid models">
            {#each ["tdd", "cause", "ship"] as card (card)}
              <li>
                <Card
                  tag="button"
                  id={card}
                  look={id}
                  onclick={(e: MouseEvent) =>
                    play("cast", e.currentTarget, e.currentTarget as HTMLElement)}
                />
              </li>
            {/each}
          </ul>
          <div class="btn-row">
            {#each MOVES as [move, label] (move)}
              <button
                class="btn btn--secondary"
                type="button"
                onclick={(e) => play(move, e.currentTarget)}>{label}</button
              >
            {/each}
          </div>
          <Verdict id="style-{id}" {name} />
        </article>
      {/each}
    </div>
  </section>

  <section class="section" id="moves">
    <div class="wrap">
      <div class="head">
        <h2>Types of interaction</h2>
        <p>
          Judge each move across all styles. Use the buttons under a style to see
          it. Hover a card to see the tilt. Turn Motion off to see the calm form.
        </p>
      </div>
      <ul class="tiles">
        {#each [...MOVES, ["hover", "Hover tilt", "The card follows the pointer."], ["drag", "Grab and drag", "Try it on the first page: drag a card into the message box."], ["keys", "Keyboard", "Arrow keys move, Enter casts."], ["still", "Motion off", "No movement. Every feature still works."]] as [move, label, about] (move)}
          <li>
            <h3>{label}</h3>
            <p>{about}</p>
            <Verdict id="move-{move}" name={label} />
          </li>
        {/each}
      </ul>
    </div>
  </section>

  <section class="section ground-alt" id="designs">
    <div class="wrap">
      <div class="head">
        <h2>Designs of the Mac app</h2>
        <p>Pictures from the app's own tests, with example data.</p>
      </div>
      <ul class="designs">
        {#each PICTURES as [file, name, width, height] (file)}
          <li>
            <img
              src="./app/{file}.webp"
              alt={name}
              {width}
              {height}
              loading="lazy"
            />
            <h3>{name}</h3>
            <Verdict id="design-{file}" {name} />
          </li>
        {/each}
      </ul>
    </div>
  </section>

  <section class="section" id="review">
    <div class="wrap">
      <div class="head">
        <h2>Your review</h2>
        <p>It stays in this browser. Nothing is sent anywhere.</p>
      </div>
      <button
        class="btn btn--primary"
        type="button"
        disabled={!text}
        onclick={share}>Copy my review</button
      >
      <p role="status">{status}</p>
      {#if text}<pre>{text}</pre>{/if}
    </div>
  </section>
</main>

<Footer page="library">
  <div>
    <h2>Try a cast on this site first</h2>
    <p>The first page has two hands of cards and a message box.</p>
    <p class="btn-row">
      <a class="btn btn--primary" href="./">Try the cards</a>
    </p>
  </div>
</Footer>
