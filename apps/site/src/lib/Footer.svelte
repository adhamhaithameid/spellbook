<script lang="ts">
import type { Snippet } from "svelte";

const REPO = "https://github.com/adhamhaithameid/spellbook";
let { page, children }: { page: string; children: Snippet } = $props();
const home = $derived(page === "index" ? "" : "./");
const install = $derived(page === "install" ? "" : "./install");
</script>

<footer class="closing" id="get">
  <div class="wrap">
    <div class="close">{@render children()}</div>
    <div class="directory">
      <div class="links">
        <div>
          <h3>Spellbook</h3>
          <a href="{home}#panel">The panel</a>
          <a href="{home}#styles">Card styles</a>
          <a href="{home}#fits">Text for each app</a>
          <a href="{home}#combos">Combos</a>
        </div>
        <div>
          <h3>Install</h3>
          <a href="{install}#tools">Tools you need</a>
          <a href="{install}#build">Build steps</a>
          <a href="{install}#first">First launch</a>
          <a href="{install}#remove">Remove it</a>
        </div>
        <div>
          <h3>Project</h3>
          <a href="./library">Card library</a>
          <a href="./privacy">Privacy</a>
          <a href="./changelog">Changelog</a>
          <a href="{REPO}/issues">Report an issue</a>
          <a href="{REPO}/blob/main/README.md">Read the README</a>
          <a href="{REPO}/blob/main/LICENSE">MIT licence</a>
        </div>
      </div>
      <p class="legal">
        Spellbook is open source under the MIT licence. Product names belong to
        their owners.
      </p>
    </div>
  </div>
</footer>
