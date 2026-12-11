// 小乌鸦暗色：点一下工具栏按钮，当前网站变暗或变回来，按网站记在 storage.local 的 sites 里。
//
// 记住的网站：注册一份只有 CSS 的内容脚本，网页一开始加载就盖上 dark.css，不跑任何脚本。
// 当场切换：插入或移除 dark.css；注册进去的那份移除不掉，所以 dark.css 的规则都挂在
// html:not([data-crow-off]) 上，关的时候给 <html> 贴一个 data-crow-off 就整份失效。

const CSS = "dark.css";
const ID = "crow-dark";
const ICON = {
  on: { 16: "icons/on16.png", 32: "icons/on32.png" },
  off: { 16: "icons/off16.png", 32: "icons/off32.png" },
};

function host(url) {
  try {
    const u = new URL(url);
    if (u.protocol !== "http:" && u.protocol !== "https:") return null;
    return u.hostname.replace(/^www\./, "");
  } catch {
    return null;
  }
}

async function getSites() {
  return (await chrome.storage.local.get({ sites: [] })).sites;
}

async function syncRegistration(sites) {
  const old = await chrome.scripting.getRegisteredContentScripts({ ids: [ID] });
  if (old.length) await chrome.scripting.unregisterContentScripts({ ids: [ID] });
  if (!sites.length) return;
  await chrome.scripting.registerContentScripts([{
    id: ID,
    matches: sites.flatMap((h) => [`*://${h}/*`, `*://www.${h}/*`]),
    css: [CSS],
    runAt: "document_start",
    persistAcrossSessions: true,
  }]);
}

async function paintIcon(tabId, url, sites) {
  const h = host(url);
  const on = h !== null && (sites ?? (await getSites())).includes(h);
  await chrome.action.setIcon({ tabId, path: on ? ICON.on : ICON.off }).catch(() => {});
}

// 只动最外层页面：iframe 里的内容已经跟着外层一起翻过，再盖一层会翻回去
async function applyToTab(tabId, on) {
  const target = { tabId };
  try {
    await chrome.scripting.executeScript({
      target,
      args: [on],
      func: (on) => {
        const root = document.documentElement;
        if (on) root.removeAttribute("data-crow-off");
        else root.setAttribute("data-crow-off", "");
      },
    });
    if (on) await chrome.scripting.insertCSS({ target, files: [CSS] });
    else await chrome.scripting.removeCSS({ target, files: [CSS] });
  } catch (e) {
    console.warn("小乌鸦进不去这个标签页", tabId, e.message);
  }
}

async function toggle(tab) {
  const h = host(tab.url);
  if (!h) return;
  const sites = await getSites();
  const on = !sites.includes(h);
  const next = on ? [...sites, h] : sites.filter((s) => s !== h);
  await chrome.storage.local.set({ sites: next });
  await syncRegistration(next);
  const tabs = (await chrome.tabs.query({})).filter((t) => host(t.url) === h);
  await Promise.all(tabs.map(async (t) => {
    await applyToTab(t.id, on);
    await paintIcon(t.id, t.url, next);
  }));
}

chrome.action.onClicked.addListener(toggle);

chrome.tabs.onUpdated.addListener((tabId, info, tab) => {
  if (info.url || info.status === "loading") paintIcon(tabId, tab.url);
});

chrome.tabs.onActivated.addListener(async ({ tabId }) => {
  const tab = await chrome.tabs.get(tabId);
  paintIcon(tabId, tab.url);
});

async function resync() {
  await syncRegistration(await getSites());
}
chrome.runtime.onInstalled.addListener(resync);
chrome.runtime.onStartup.addListener(resync);
