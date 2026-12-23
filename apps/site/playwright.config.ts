import { defineConfig, devices } from "@playwright/test";

const url = "http://localhost:4173";
// The tests run the built site. Browsers are headless, so no window opens.
export default defineConfig({
  testDir: "tests",
  fullyParallel: true,
  workers: process.env.CI ? 2 : 1,
  retries: process.env.CI ? 1 : 0,
  forbidOnly: !!process.env.CI,
  timeout: 60_000,
  reporter: "list",
  use: { baseURL: url, headless: true, screenshot: "only-on-failure" },
  webServer: {
    command: "pnpm preview --port 4173 --strictPort",
    url,
    reuseExistingServer: !process.env.CI,
  },
  projects: [
    { name: "chromium", use: devices["Desktop Chrome"] },
    { name: "webkit", use: devices["Desktop Safari"] },
    {
      name: "firefox",
      // Headless Firefox has no WebGL on a Linux server. CI gives it a virtual screen.
      use: {
        ...devices["Desktop Firefox"],
        headless: !process.env.VIRTUAL_SCREEN,
      },
    },
  ],
});
