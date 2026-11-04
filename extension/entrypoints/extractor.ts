import { browser } from 'wxt/browser';
import { defineUnlistedScript } from 'wxt/utils/define-unlisted-script';
import { extractArticle } from '@/content/extractor';

// Unlisted script (built as an IIFE at extractor.js): injected on demand via
// scripting.executeScript from the background worker (fd W3.1) — the extension
// never holds a persistent wide-host content-script grant. executeScript
// re-runs the whole IIFE on each injection, so the listener is guarded.
export default defineUnlistedScript(() => {
  const frame = window as { __curatorExtractorReady?: boolean };
  if (frame.__curatorExtractorReady) {
    return;
  }
  frame.__curatorExtractorReady = true;
  browser.runtime.onMessage.addListener((message, _sender, sendResponse) => {
    if (message?.type === 'curator/extract-page') {
      sendResponse(extractArticle(document));
    }
    return false;
  });
});
