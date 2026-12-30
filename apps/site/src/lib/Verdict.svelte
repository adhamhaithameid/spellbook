<script lang="ts">
import { review, save, VERDICTS } from "./review.svelte";

/** `id` is the key of the answer. `name` is what the owner reads in the report. */
let { id, name }: { id: string; name: string } = $props();
const answer = $derived(review[id] ?? { name, verdict: "", note: "" });
</script>

<div class="verdict">
  <fieldset>
    <legend class="hidden">Verdict for {name}</legend>
    {#each VERDICTS as verdict (verdict)}
      <label
        ><input
          type="radio"
          name="verdict-{id}"
          checked={answer.verdict === verdict}
          onchange={() => save(id, { ...answer, verdict })}
        />{verdict}</label
      >
    {/each}
  </fieldset>
  <label class="field"
    >Notes on {name}<textarea
      rows="2"
      value={answer.note}
      oninput={(e) => save(id, { ...answer, note: e.currentTarget.value })}
    ></textarea></label
  >
</div>
