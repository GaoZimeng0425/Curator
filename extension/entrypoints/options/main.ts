import { browser } from 'wxt/browser';
import { checkHealth, chromeStoragePort, parsePairingString } from '@/core/pairing';

// Options page (fd W1.3): paste the pairing string, validate it against the
// live server via GET /health, then persist to chrome.storage.local.

const input = document.querySelector<HTMLTextAreaElement>('#pairing-input')!;
const message = document.querySelector<HTMLParagraphElement>('#form-message')!;
const saveButton = document.querySelector<HTMLButtonElement>('#save')!;
const formSection = document.querySelector<HTMLElement>('#pair-form')!;
const pairedSection = document.querySelector<HTMLElement>('#paired')!;
const pairedHost = document.querySelector<HTMLElement>('#paired-host')!;
const pairedMessage = document.querySelector<HTMLElement>('#paired-message')!;
const resetButton = document.querySelector<HTMLButtonElement>('#reset')!;

const storage = chromeStoragePort(browser.storage.local);

function showMessage(text: string, isError: boolean): void {
  message.textContent = text;
  if (isError) {
    message.setAttribute('role', 'alert');
  } else {
    message.removeAttribute('role');
  }
}

function showPaired(host: string, announcement: string): void {
  pairedHost.textContent = host;
  pairedMessage.textContent = announcement;
  pairedSection.hidden = false;
  formSection.hidden = true;
}

function showForm(): void {
  formSection.hidden = false;
  pairedSection.hidden = true;
  pairedMessage.textContent = '';
}

saveButton.addEventListener('click', () => {
  void savePairing();
});

async function savePairing(): Promise<void> {
  const config = parsePairingString(input.value);
  if (!config) {
    showMessage('配对串无法识别：需要 host:端口:配对码（或同形状 JSON），且不能缺段或留空。', true);
    return;
  }
  saveButton.disabled = true;
  showMessage('正在校验…', false);
  const status = await checkHealth(config);
  saveButton.disabled = false;

  if (status === 'ok') {
    await storage.set(config);
    showPaired(`${config.host}:${config.port}`, '配对成功');
    return;
  }
  if (status === 'unauthorized') {
    showMessage('配对码无效（401）：请在主应用设置页重新复制配对串。', true);
    return;
  }
  showMessage('无法连接 Curator：请确认主应用已运行，再重试。', true);
}

resetButton.addEventListener('click', () => {
  void storage.clear().then(() => {
    input.value = '';
    showMessage('', false);
    showForm();
  });
});

async function init(): Promise<void> {
  const existing = await storage.get();
  if (existing) {
    showPaired(`${existing.host}:${existing.port}`, '');
  }
}

void init();
