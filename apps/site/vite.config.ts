import { defineConfig } from "vite";
import { parts } from "./build/parts.ts";

export default defineConfig({
  // Relative links work on any host and in any folder.
  base: "./",
  plugins: [parts()],
  build: {
    target: "es2023",
    // three.js is one large file. It loads after the page is ready.
    chunkSizeWarningLimit: 900,
    rolldownOptions: {
      input: ["index.html", "install.html", "privacy.html", "changelog.html"],
    },
  },
});
