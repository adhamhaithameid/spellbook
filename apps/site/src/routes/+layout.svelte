<script lang="ts">
import "../lib/style.css";
import { onMount, type Snippet, setContext } from "svelte";
import { page } from "$app/state";
import Nav from "../lib/Nav.svelte";
import { run } from "../lib/start";

let { children }: { children: Snippet } = $props();
let cards = 0;
setContext("card", () => cards++);
const name = $derived(
  page.url.pathname.split("/").filter(Boolean).pop() ?? "index",
);
onMount(run);
</script>

<Nav page={name} />
{@render children()}
