<script lang="ts">
const REPO = "https://github.com/adhamhaithameid/spellbook";
let { page }: { page: string } = $props();
const home = $derived(page === "index" ? "" : "./");
</script>

<header class="nav">
  <div class="wrap">
    <a class="skip" href="#top">Skip to content</a>
    <a class="logo" href="{home}#top">Spellbook</a>
    <nav id="menu" aria-label="Main">
      <a href="{home}#panel">Panel</a>
      <a href="{home}#styles">Styles</a>
      <a href="{home}#skills">Skills</a>
      <a href="{home}#questions">Questions</a>
      <a
        href={page === "library" ? "#top" : "./library"}
        aria-current={page === "library" ? "page" : undefined}>Library</a
      >
      <a
        href={page === "install" ? "#top" : "./install"}
        aria-current={page === "install" ? "page" : undefined}>Install</a
      >
    </nav>
    <div class="tools">
      <label class="switch-row"
        >Motion<input type="checkbox" class="switch" id="motion" checked /></label
      >
      <a class="btn btn--primary" href={REPO}>Get Spellbook on GitHub</a>
      <button
        class="btn btn--secondary nav__toggle"
        type="button"
        aria-expanded="false"
        aria-controls="menu">Menu</button
      >
    </div>
  </div>
</header>
