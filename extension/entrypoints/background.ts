import { defineBackground } from '#imports';
import {
  dataUrlToBase64,
  faviconToDataUrl,
  submitCapture,
  type CapturePayloadInput,
  type ImagePart,
  type SubmitResult,
} from '@/core/captureClient';
import { chromeStoragePort } from '@/core/pairing';
import { withExtractionGuard, type ExtractedPage } from '@/content/extractor';

// Background service worker (EC-6): message hub for the popup, registrar of
// the three context-menu entries, and the on-demand injector of the extractor.
// The privileged fetch face stays loopback-only; image bytes are read in the
// page's own context so the extension itself never fetches off-loopback.

/** Output path of the unlisted extractor script (wxt IIFE build artifact). */
const EXTRACTOR_SCRIPT = '/extractor.js';

type SubmitReply = SubmitResult | { ok: false; reason: 'unpaired' };

/** The two info fields the three menu entries actually consume. */
interface ContextMenuInfo {
  srcUrl?: string;
  linkUrl?: string;
}

export default defineBackground(() => {
  browser.runtime.onInstalled.addListener(() => {
    void registerContextMenus();
  });

  browser.runtime.onMessage.addListener((message, _sender, sendResponse) => {
    if (message?.type === 'curator/submit-current-tab') {
      void captureCurrentTab().then(sendResponse);
      return true;
    }
    return false;
  });

  browser.contextMenus.onClicked.addListener((info, tab) => {
    // Menu flows have no popup surface; failures land in the five-cause
    // matrix on the popup next time it opens (v1 scope, no notifications).
    void handleContextMenu(String(info.menuItemId), info, tab?.id);
  });
});

async function registerContextMenus(): Promise<void> {
  await browser.contextMenus.removeAll();
  browser.contextMenus.create({
    id: 'curator-capture-page',
    title: '收录此页面到 Curator',
    contexts: ['page'],
  });
  browser.contextMenus.create({
    id: 'curator-capture-image',
    title: '收录此图片到 Curator',
    contexts: ['image'],
  });
  browser.contextMenus.create({
    id: 'curator-capture-link',
    title: '收录此链接到 Curator',
    contexts: ['link'],
  });
}

async function handleContextMenu(
  menuItemId: string,
  info: ContextMenuInfo,
  tabId: number | undefined,
): Promise<void> {
  const pairing = await chromeStoragePort(browser.storage.local).get();
  if (!pairing) {
    return;
  }
  if (menuItemId === 'curator-capture-image' && info.srcUrl && tabId !== undefined) {
    await captureImage(pairing, info.srcUrl, tabId);
  } else if (menuItemId === 'curator-capture-link' && info.linkUrl) {
    await submitCapture(pairing, { source: 'url', value: info.linkUrl });
  } else if (menuItemId === 'curator-capture-page' && tabId !== undefined) {
    await capturePage(pairing, tabId);
  }
}

async function captureCurrentTab(): Promise<SubmitReply> {
  const pairing = await chromeStoragePort(browser.storage.local).get();
  if (!pairing) {
    return { ok: false, reason: 'unpaired' };
  }
  const [tab] = await browser.tabs.query({ active: true, currentWindow: true });
  if (!tab?.id || !tab.url) {
    return { ok: false, reason: 'serverError' };
  }
  return capturePage(pairing, tab.id, tab.url, tab.title, tab.favIconUrl);
}

async function capturePage(
  pairing: Parameters<typeof submitCapture>[0],
  tabId: number,
  tabUrl?: string,
  tabTitle?: string,
  favIconUrl?: string,
): Promise<SubmitReply> {
  const url = tabUrl ?? (await browser.tabs.get(tabId)).url;
  if (!url) {
    return { ok: false, reason: 'serverError' };
  }
  // Extraction starts on click and never blocks the submit past 3s: when the
  // guard fires we submit without a body (AC5.2.2 degradation).
  const page = await extractTabArticle(tabId);
  const payload: CapturePayloadInput = {
    source: 'url',
    value: url,
    title: page?.title ?? tabTitle,
    body: page?.body ?? undefined,
    favicon: await faviconBase64(favIconUrl),
  };
  return submitCapture(pairing, payload);
}

async function captureImage(
  pairing: Parameters<typeof submitCapture>[0],
  imageUrl: string,
  tabId: number,
): Promise<SubmitReply> {
  // Image bytes are fetched in the page context (page's own origin) — this
  // keeps the extension's own fetch face loopback-only; the single exemption
  // stays favicon-to-data-url (NFR7.10).
  const image = await readImageViaPage(tabId, imageUrl);
  if (!image) {
    return { ok: false, reason: 'serverError' };
  }
  const filename = filenameFromUrl(imageUrl);
  const payload: CapturePayloadInput = { source: 'imageData', value: filename };
  const part: ImagePart = { bytes: image.bytes, filename };
  return submitCapture(pairing, payload, part);
}

async function extractTabArticle(tabId: number): Promise<ExtractedPage | null> {
  try {
    await browser.scripting.executeScript({
      target: { tabId },
      files: [EXTRACTOR_SCRIPT],
    });
    const page = await withExtractionGuard(
      browser.tabs.sendMessage(tabId, { type: 'curator/extract-page' }),
    );
    return page ?? null;
  } catch {
    // Injection can fail on privileged pages — degrade to link+title capture.
    return null;
  }
}

async function faviconBase64(favIconUrl: string | undefined): Promise<string | undefined> {
  if (!favIconUrl) {
    return undefined;
  }
  const dataUrl = await faviconToDataUrl(favIconUrl);
  if (!dataUrl) {
    return undefined;
  }
  const base64 = dataUrlToBase64(dataUrl);
  return base64.length > 0 ? base64 : undefined;
}

// Self-contained injected function: serialized into the page world, so it may
// not close over any module import.
function readImageAsDataUrl(imageUrl: string): Promise<string> {
  return fetch(imageUrl)
    .then((response) => response.blob())
    .then(
      (blob) =>
        new Promise<string>((resolve, reject) => {
          const reader = new FileReader();
          reader.onload = () => resolve(String(reader.result));
          reader.onerror = () => reject(reader.error);
          reader.readAsDataURL(blob);
        }),
    );
}

async function readImageViaPage(
  tabId: number,
  imageUrl: string,
): Promise<{ bytes: Uint8Array<ArrayBuffer> } | null> {
  try {
    const results = await browser.scripting.executeScript({
      target: { tabId },
      func: readImageAsDataUrl,
      args: [imageUrl],
    });
    const dataUrl = results?.[0]?.result;
    if (typeof dataUrl !== 'string') {
      return null;
    }
    const base64 = dataUrlToBase64(dataUrl);
    const binary = atob(base64);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) {
      bytes[i] = binary.charCodeAt(i);
    }
    return { bytes };
  } catch {
    return null;
  }
}

function filenameFromUrl(url: string): string {
  try {
    const last = new URL(url).pathname.split('/').filter(Boolean).pop();
    return last && last.length > 0 ? last : 'image.png';
  } catch {
    return 'image.png';
  }
}
