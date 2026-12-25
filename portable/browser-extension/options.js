"use strict";
const code = document.getElementById("code");
const status = document.getElementById("status");
document.getElementById("pair").onclick = async () => {
  const match = code.value.trim().match(/^(\d{1,5}):([A-Za-z0-9_-]{43})$/);
  if (!match || Number(match[1]) < 1024 || Number(match[1]) > 65535) {
    status.textContent = "Неверный код."; return;
  }
  const port = Number(match[1]), token = match[2];
  const {bridge: old} = await chrome.storage.session.get("bridge");
  const client = old && old.port === port && old.token === token ? old.client
    : [...crypto.getRandomValues(new Uint8Array(16))].map(x => x.toString(16).padStart(2, "0")).join("");
  await chrome.storage.session.set({bridge: {port, token, client}});
  code.value = "";
  await chrome.runtime.sendMessage("pair");
  status.textContent = "Код сохранён для текущего сеанса. ON на значке означает активное подключение.";
};
document.getElementById("unpair").onclick = async () => {
  await chrome.storage.session.remove("bridge");
  await chrome.runtime.sendMessage("unpair");
  status.textContent = "Отключено. Для новой пары перезапусти Jarvis Browser Bridge.";
};
chrome.storage.session.get("bridge").then(({bridge}) => {
  status.textContent = bridge ? "Код сохранён для текущего сеанса." : "Не подключено.";
});
