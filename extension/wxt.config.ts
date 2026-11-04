import { defineConfig } from 'wxt';

// u7 manifest (MV3). Permission set is the minimal closure agreed in fd R-04:
// activeTab + scripting for on-demand content-script injection (no persistent
// wide host grant), storage for the pairing state, contextMenus for the three
// right-click entries. Host permissions are loopback-only (NFR7.10): the
// extension must never gain privileged network reach beyond Curator itself.
export default defineConfig({
  manifest: {
    name: 'Curator 收录',
    description: '一键收录当前页到 Curator（正文提取 / 右键收录 / 配对）',
    permissions: ['activeTab', 'scripting', 'storage', 'contextMenus'],
    host_permissions: ['http://127.0.0.1:*'],
  },
});
