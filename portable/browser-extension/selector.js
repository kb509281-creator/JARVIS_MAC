// Matching takes place locally in the browser. No titles or URLs are sent back.
(function (root) {
  "use strict";
  const norm = s => String(s || "").toLowerCase().replace(/ё/g, "е").replace(/[^\p{L}\p{N}]+/gu, " ").trim().replace(/ +/g, " ");
  const ordinals = [
    ["первую", "первая", "первой", "первый", "один", "first"],
    ["вторую", "вторая", "второй", "два", "second"],
    ["третью", "третья", "третьей", "третий", "три", "third"],
    ["четвертую", "четвертая", "четвертой", "четвертый", "четыре", "fourth"],
    ["пятую", "пятая", "пятой", "пятый", "пять", "fifth"],
    ["шестую", "шестая", "шестой", "шесть", "sixth"],
    ["седьмую", "седьмая", "седьмой", "семь", "seventh"],
    ["восьмую", "восьмая", "восьмой", "восемь", "eighth"],
    ["девятую", "девятая", "девятой", "девятый", "девять", "ninth"],
    ["десятую", "десятая", "десятой", "десятый", "десять", "tenth"]
  ];
  const current = new Set(["current", "active", "текущую", "текущая", "текущей", "текущую вкладку", "активную", "активная", "эту", "эту вкладку", "текущую активную", "current tab"]);
  function selectTab(tabs, target) {
    let n = norm(target);
    n = n.replace(/^(?:закрой|закрыть|открой|открыть|переключись на|перейди на)\s+/, "");
    const currentRequested = current.has(n);
    n = n.replace(/^(?:вкладку|вкладка|вкладке|вкладки|tab)\s+/, "").replace(/\s+(?:вкладку|вкладка|вкладке|вкладки|tab)$/, "");
    if (currentRequested || current.has(n)) {
      const match = tabs.filter(t => t.active);
      return match.length === 1 ? {status: "ok", tab: match[0]} : {status: match.length ? "ambiguous" : "not_found"};
    }
    const digits = n.match(/^(?:номер |под номером )?(\d{1,3})$/);
    const ordinal = ordinals.findIndex(names => names.includes(n.replace(/^(?:номер |под номером )/, "")));
    const i = digits ? Number(digits[1]) - 1 : ordinal;
    if (digits || i >= 0) {
      const match = tabs.find(t => t.index === i);
      return match ? {status: "ok", tab: match} : {status: "not_found"};
    }
    if (!n || ["все", "all", "вкладку", "вкладки", "tab", "tabs"].includes(n)) return {status: "unsupported"};
    n = ({ "ютуб": "youtube", "ютюб": "youtube", "гугл": "google", "телеграм": "telegram", "телега": "telegram", "гитхаб": "github", "чат джипити": "chatgpt", "чат гпт": "chatgpt", "гугл докс":"google docs", "гугл документы":"google docs", "гоит":"goit", "го айти":"goit", "нетфликс":"netflix" })[n] || n;
    // Known sites must match the actual host, never a lookalike or a page title.
    const knownHosts = {"youtube":["youtube.com","www.youtube.com","m.youtube.com","youtu.be"],"google":["google.com","www.google.com","google.pl","www.google.pl"],"github":["github.com","www.github.com"],"chatgpt":["chatgpt.com","www.chatgpt.com"],"google docs":["docs.google.com","drive.google.com"],"goit":["edu.goit.global","www.edu.goit.global"],"netflix":["netflix.com","www.netflix.com"],"telegram":["web.telegram.org","telegram.org","t.me"]};
    if (knownHosts[n]) {
      const match=tabs.filter(t=>{try {const u=new URL(t.url);return ["https:","http:"].includes(u.protocol)&&!u.username&&!u.password&&knownHosts[n].includes(u.hostname.toLowerCase());}catch(_){return false;}});
      return match.length===1 ? {status:"ok",tab:match[0]} : {status:match.length?"ambiguous":"not_found"};
    }
    const names = tabs.map(tab => {
      let host = "", first = "";
      try {
        host = new URL(tab.url).hostname.replace(/^www\./, "");
        first = host.split(".")[0];
      } catch (_) {}
      return {tab, names: [norm(tab.title), norm(host), norm(first)]};
    });
    let matching = names.filter(x => x.names.some(y => y === n));
    if (!matching.length) matching = names.filter(x => x.names.some(y => y && y.includes(n)));
    return matching.length === 1 ? {status: "ok", tab: matching[0].tab} : {status: matching.length ? "ambiguous" : "not_found"};
  }
  root.JarvisSelector = {selectTab};
  if (typeof module !== "undefined" && module.exports) module.exports = root.JarvisSelector;
})(globalThis);
