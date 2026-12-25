"use strict";
const assert = require("node:assert/strict");
const {selectTab} = require("./selector.js");
const tabs = [
  {id: 1, index: 0, active: false, title: "Google", url: "https://www.google.com"},
  {id: 2, index: 1, active: true, title: "YouTube - Music", url: "https://www.youtube.com"},
  {id: 3, index: 2, active: false, title: "YouTube - Playlist", url: "https://www.youtube.com"},
  {id: 4, index: 3, active: false, title: "Почта", url: "https://mail.google.com"}
];
assert.equal(selectTab(tabs, "текущую вкладку").tab.id, 2);
assert.equal(selectTab(tabs, "закрой вторую вкладку").tab.id, 2);
assert.equal(selectTab(tabs, "номер 3").tab.id, 3);
assert.equal(selectTab(tabs, "YouTube").status, "ambiguous");
assert.equal(selectTab(tabs, "YouTube - Playlist").tab.id, 3);
assert.equal(selectTab(tabs, "почта").tab.id, 4);
assert.equal(selectTab(tabs, "четвертая вкладка").tab.id, 4);
assert.equal(selectTab(tabs, "все вкладки").status, "unsupported");
assert.equal(selectTab(tabs, "пятую вкладку").status, "not_found");
assert.equal(selectTab(tabs, "unknown").status, "not_found");
assert.equal(selectTab(tabs, "вкладку номер два").tab.id, 2);
assert.equal(selectTab(tabs, "ютуб").status, "ambiguous");
console.log("PASS: 12 local tab-target selection checks");
