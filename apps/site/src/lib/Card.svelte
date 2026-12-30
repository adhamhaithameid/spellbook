<script lang="ts">
import { getContext } from "svelte";
import { card } from "./cards";

const KIND = { skill: "Skill", prompt: "Prompt", combo: "Combo" };

/** `look` is another card style than the page has. */
let {
  tag,
  id,
  look,
  ...rest
}: { tag: string; id: string; look?: string; [attribute: string]: unknown } =
  $props();

// The same numbers when the page is built and when it starts in the browser.
const next = getContext<() => number>("card");
const number = next();
const data = $derived(card(id));
</script>

<svelte:element
  this={tag}
  class="card {data.kind}"
  data-card="{id}-{number}"
  data-style={look}
  {...tag === "button" ? { type: "button" } : {}}
  {...rest}
  ><span class="kind">{KIND[data.kind]}</span> <strong>{data.title}</strong>
  <span class="text">{data.text}</span></svelte:element
>
