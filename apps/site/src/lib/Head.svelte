<script lang="ts">
let { title, description }: { title: string; description: string } = $props();
</script>

<svelte:head>
  <title>{title}</title>
  <meta name="description" content={description} />
  <meta property="og:type" content="website" />
  <meta property="og:title" content={title} />
  <meta property="og:description" content={description} />
  <meta property="og:image" content="./share.jpg" />
  <meta name="twitter:card" content="summary_large_image" />
</svelte:head>
