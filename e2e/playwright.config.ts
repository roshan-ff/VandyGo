import { defineConfig, devices } from '@playwright/test';

// E2E runs against a deployed environment (staging) or local `pnpm dev`.
// Install browsers once with: pnpm exec playwright install chromium
export default defineConfig({
  testDir: '.',
  timeout: 30_000,
  retries: process.env.CI ? 1 : 0,
  use: {
    trace: 'retain-on-failure',
    locale: 'en-IN',
    timezoneId: 'Asia/Kolkata',
  },
  projects: [{ name: 'mobile-chrome', use: { ...devices['Pixel 7'] } }],
});
