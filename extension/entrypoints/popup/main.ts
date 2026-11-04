import { browser } from 'wxt/browser';
import { faviconToDataUrl } from '@/core/captureClient';
import { checkHealth, chromeStoragePort } from '@/core/pairing';
import {
  SUCCESS_AUTOCLOSE_MS,
  ariaLiveTextKey,
  initialPopupState,
  statusTextKey,
  transition,
  type PopupEvent,
  type PopupState,
} from '@/core/popupState';
import { inferDisplayType } from '@/core/typeInference';

// UI layer: DOM wiring around the tested pure core (popupState/typeInference).
// The popup renders instantly from tab metadata; the /health pre-probe and the
// favicon conversion land later and only touch the status line (NFR2.4/3.6).

const STATUS_TEXT: Record<string, string> = {
  'popup.status.idle': '准备收录',
  'popup.status.submitting': '收录中…',
  'popup.status.success.created': '已入库',
  'popup.status.success.existing': '已在库',
  'popup.status.failed.unpaired': '未配对，请先完成配对',
  'popup.status.failed.unreachable': 'Curator 未运行，请先打开 Curator 应用',
  'popup.status.failed.unauthorized': '配对失效，请重新配对',
  'popup.status.failed.serverError': '收录失败，请重试',
  'popup.status.failed.timeout': '收录超时，请重试',
  'popup.status.closed': '完成',
  'popup.health.unauthorized': '配对失效，请重新配对',
  'popup.health.notRunning': 'Curator 未运行',
};

const ARIA_TEXT: Record<string, string> = {
  'popup.aria.idle': '就绪，可收录当前页',
  'popup.aria.submitting': '正在收录',
  'popup.aria.success.created': '已入库，即将关闭',
  'popup.aria.success.existing': '已在库，即将关闭',
  'popup.aria.failed.unpaired': '未配对',
  'popup.aria.failed.unreachable': 'Curator 未运行',
  'popup.aria.failed.unauthorized': '配对失效',
  'popup.aria.failed.serverError': '收录失败',
  'popup.aria.failed.timeout': '收录超时',
  'popup.aria.closed': '已关闭',
  'popup.aria.health.unauthorized': '配对失效，请重新配对',
  'popup.aria.health.notRunning': 'Curator 未运行',
};

const TYPE_LABEL: Record<string, string> = {
  article: '文章',
  videoLink: '视频',
  designImage: '设计图',
  techStack: '技术栈',
};

const status = document.querySelector<HTMLParagraphElement>('#status')!;
const ariaLive = document.querySelector<HTMLSpanElement>('#aria-live')!;
const captureButton = document.querySelector<HTMLButtonElement>('#capture')!;
const optionsButton = document.querySelector<HTMLButtonElement>('#open-options')!;

let state: PopupState = initialPopupState();

function render(): void {
  status.textContent = STATUS_TEXT[statusTextKey(state)] ?? '';
  ariaLive.textContent = ARIA_TEXT[ariaLiveTextKey(state)] ?? '';

  const busy = state.phase === 'submitting' || state.phase === 'success';
  captureButton.disabled = busy;
  const needsPairing =
    (state.phase === 'failed' && state.failureReason === 'unpaired') ||
    (state.phase === 'idle' && state.health === 'unauthorized');
  optionsButton.hidden = !needsPairing;
}

function apply(event: PopupEvent): void {
  state = transition(state, event);
  render();
}

optionsButton.addEventListener('click', () => {
  void browser.runtime.openOptionsPage();
});

captureButton.addEventListener('click', () => {
  void submitCurrentTab();
});

async function submitCurrentTab(): Promise<void> {
  apply({ type: 'capture' });
  const pairing = await loadPairing();
  if (!pairing) {
    apply({ type: 'unpaired' });
    return;
  }
  const response = (await browser.runtime.sendMessage({
    type: 'curator/submit-current-tab',
  })) as
    | { ok: true; outcome: 'created' | 'existing' }
    | { ok: false; reason: 'unauthorized' | 'serverError' | 'timeout' | 'unreachable' | 'unpaired' }
    | undefined;

  if (!response) {
    apply({ type: 'error', reason: 'serverError' });
    return;
  }
  if (response.ok) {
    apply({ type: 'result', outcome: response.outcome });
    setTimeout(() => window.close(), SUCCESS_AUTOCLOSE_MS);
    return;
  }
  if (response.reason === 'unreachable') {
    apply({ type: 'unreachable' });
  } else if (response.reason === 'unpaired') {
    apply({ type: 'unpaired' });
  } else {
    apply({ type: 'error', reason: response.reason });
  }
}

function loadPairing() {
  return chromeStoragePort(browser.storage.local).get();
}

async function renderTabMetadata(): Promise<void> {
  const [tab] = await browser.tabs.query({ active: true, currentWindow: true });
  const title = document.querySelector<HTMLHeadingElement>('#page-title')!;
  const favicon = document.querySelector<HTMLImageElement>('#favicon')!;
  const badge = document.querySelector<HTMLSpanElement>('#type-badge')!;

  // Zero-network first paint: title and type badge from tab metadata alone.
  title.textContent = tab?.title ?? '';
  const displayType = tab?.url ? inferDisplayType('url', tab.url) : null;
  if (displayType) {
    badge.textContent = TYPE_LABEL[displayType] ?? '';
    badge.classList.add(displayType);
    badge.hidden = false;
  }

  // The single exempted fetch: the icon only renders as a data: URL; any
  // failure just leaves the badge as the fallback (security design).
  if (tab?.favIconUrl) {
    const dataUrl = await faviconToDataUrl(tab.favIconUrl);
    if (dataUrl) {
      favicon.src = dataUrl;
      favicon.hidden = false;
    }
  }
}

async function preProbeHealth(): Promise<void> {
  const pairing = await loadPairing();
  if (!pairing) {
    return;
  }
  const probe = await checkHealth(pairing);
  apply({ type: 'healthProbe', status: probe });
}

void renderTabMetadata();
void preProbeHealth();
render();
