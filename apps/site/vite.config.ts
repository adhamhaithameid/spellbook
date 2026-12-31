import adapter from "@sveltejs/adapter-static";
import { sveltekit } from "@sveltejs/kit/vite";
import { defineConfig } from "vite";

export default defineConfig({
  plugins: [sveltekit({ adapter: adapter({ pages: "dist", assets: "dist" }) })],
  build: {
    target: "es2023",
    // three.js is one large file. It loads after the page is ready.
    chunkSizeWarningLimit: 900,
  },
});
