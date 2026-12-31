<script lang="ts">
import { Sound } from "@spellbook/cards/sound";

// The same words as the introduction of the Mac app.
const STEPS = [
  [
    "You type the same words again and again",
    "Long prompts, and skill names that you half remember. They sit in folders that you never open.",
  ],
  [
    "A skill teaches an AI helper one job",
    "It is a folder of instructions. An AI coding tool, such as Claude Code, loads it when you type its name.",
  ],
  [
    "A prompt is text that you reuse",
    "A blank such as {{file}} waits for you to fill it in before you use the prompt.",
  ],
  [
    "Spellbook holds both as cards",
    "Drag a card into an app and its text is in the box. Nothing is sent until you press Enter.",
  ],
] as const;

const sound = new Sound();
let dialog = $state<HTMLDialogElement>();
let next = $state<HTMLButtonElement>();
let step = $state(0);
const last = $derived(step === STEPS.length - 1);
const current = $derived(STEPS[step] ?? STEPS[0]);

// A browser plays sound only after a click, so the person starts the story.
function open() {
  step = 0;
  dialog?.showModal();
  next?.focus();
  sound.intro();
}

function back() {
  step--;
  // The button is off on step one. It must not take the focus with it.
  if (step === 0) next?.focus();
}
</script>

<button class="btn btn--secondary" type="button" onclick={open}
  >Show me what this is</button
>

<dialog class="intro-dialog" bind:this={dialog} aria-labelledby="intro-title">
  {#key step}
    <div class="intro-step">
      <h2 id="intro-title">{current[0]}</h2>
      <p>{current[1]}</p>
    </div>
  {/key}
  <div class="btn-row">
    <button
      class="btn btn--secondary"
      type="button"
      onclick={() => dialog?.close()}>Skip</button
    >
    <button
      class="btn btn--secondary"
      type="button"
      disabled={step === 0}
      onclick={back}>Back</button
    >
    <button
      class="btn btn--primary"
      type="button"
      bind:this={next}
      onclick={() => (last ? dialog?.close() : step++)}
      >{last ? "Try the cards" : "Next"}</button
    >
  </div>
  <p class="intro-count" role="status">Step {step + 1} of {STEPS.length}</p>
</dialog>
