import { defineConfig } from 'vitest/config';

// jsdom: the extractor suite runs Readability against static HTML fixtures
// (performance-design verification: real extraction, no network).
// Coverage scope = new logic files (core/, content/); popup/options/background
// entrypoints are UI surfaces verified by the manual checklist, not unit tests.
export default defineConfig({
  test: {
    environment: 'jsdom',
    coverage: {
      provider: 'v8',
      include: ['core/**', 'content/**'],
      thresholds: { lines: 80 },
    },
  },
});
