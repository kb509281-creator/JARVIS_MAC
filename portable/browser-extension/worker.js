"use strict";
importScripts("selector.js");
let running = false;
let timer = null;
const safeProtocol = u => {
  try { const parsed=new URL(u); return ["http:", "https:"].includes(parsed.protocol)&&!parsed.username&&!parsed.password; }
  catch (_) { return false; }
};
async function execute(command) {
  if (!command || Date.now() / 1000 >= command.expires) return "expired";
  if (!["activate", "close", "open"].includes(command.action)) return "unsupported";
  try {
    const win = await chrome.windows.getLastFocused({windowTypes: ["normal"]});
    if (!win || win.incognito) return "unsupported";
    if (command.action === "open") {
      if (!safeProtocol(command.target) || Date.now() / 1000 >= command.expires) return "unsupported";
      await chrome.tabs.create({windowId: win.id, url: command.target, active: true});
      return "ok";
    }
    const tabs = await chrome.tabs.query({windowId: win.id});
    const result = JarvisSelector.selectTab(tabs, command.target);
    if (result.status !== "ok") return result.status;
    const selected = result.tab;
    if (!safeProtocol(selected.url) || selected.incognito || selected.pinned && command.action === "close") return "unsupported";
    // Re-check the target's identity, index and URL after asynchronous lookup.
    const actual = await chrome.tabs.get(selected.id);
    if (Date.now() / 1000 >= command.expires) return "expired";
    if (actual.windowId !== win.id || actual.index !== selected.index || actual.url !== selected.url || actual.title !== selected.title || actual.active !== selected.active || actual.incognito || (actual.pinned && command.action==="close")) return "error";
    if (command.action === "close") {
      // Preserve the browser window when the user asked to close just its final tab.
      const currentTabs=await chrome.tabs.query({windowId:win.id});
      if (currentTabs.length===1 && currentTabs[0].id===selected.id) {
        await chrome.tabs.create({windowId:win.id,url:"about:blank",active:true});
      }
      const recheck=await chrome.tabs.get(selected.id);
      if (Date.now()/1000>=command.expires || recheck.windowId!==win.id || recheck.url!==selected.url || recheck.title!==selected.title || recheck.pinned || recheck.incognito) return "error";
      await chrome.tabs.remove(selected.id);
    } else {
      await chrome.tabs.update(selected.id, {active: true});
      await chrome.windows.update(win.id, {focused: true});
    }
    return "ok";
  } catch (_) {
    return "error";
  }
}
async function request(config, path, body) {
  const headers = {"Authorization": "Bearer " + config.token, "X-Jarvis-Client": config.client};
  if (body) headers["Content-Type"] = "application/json";
  const response = await fetch("http://127.0.0.1:" + config.port + path, {
    method: body ? "POST" : "GET",
    headers, body: body ? JSON.stringify(body) : undefined,
    cache: "no-store",
    redirect: "error",
    signal: AbortSignal.timeout(3500)
  });
  if (!response.ok) throw new Error("Bridge " + response.status);
  return response.json();
}
async function loop() {
  if (running) return;
  running = true;
  try {
    const {bridge} = await chrome.storage.session.get("bridge");
    if (!bridge) return;
    try {
      const {command} = await request(bridge, "/poll");
      await chrome.action.setBadgeText({text: "ON"});
      await chrome.action.setBadgeBackgroundColor({color: "#15754d"});
      if (command) {
        // Do not execute a command fetched from a disconnected/replaced pair.
        const {bridge: activePair} = await chrome.storage.session.get("bridge");
        if (!activePair || activePair.client !== bridge.client || activePair.token !== bridge.token) return;
        const status = await execute(command);
        await request(bridge, "/result", {id: command.id, status});
      }
    } catch (_) {
      await chrome.action.setBadgeText({text: "OFF"});
      await chrome.action.setBadgeBackgroundColor({color: "#a13030"});
    } finally {
      clearTimeout(timer);
      timer = setTimeout(loop, 650);
    }
  } finally { running = false; }
}
chrome.runtime.onMessage.addListener((message, sender, respond) => {
  if (sender.id !== chrome.runtime.id) return;
  if (message === "pair") {
    chrome.alarms.create("jarvis", {periodInMinutes: 0.5});
    loop();
    respond(true);
  }
  if (message === "unpair") {
    clearTimeout(timer);
    chrome.alarms.clear("jarvis");
    chrome.action.setBadgeText({text: ""});
    respond(true);
  }
});
chrome.alarms.onAlarm.addListener(alarm => { if (alarm.name === "jarvis") loop(); });
loop();
