import { defineConfig } from "vitest/config";

// jsdom: the extractor suite runs Readability against static HTML fixtures
// (performance-design verification: real extraction, no network).
// Coverage scope = the engine itself (content/); the app entry is a 3-line shim.
export default defineConfig({
  test: {
    environment: "jsdom",
    coverage: {
      provider: "v8",
      include: ["content/**"],
      thresholds: { lines: 80 },
    },
  },
});
