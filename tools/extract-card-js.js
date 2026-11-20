/* 从网页原型里抽出「只负责画卡」的那一段 JS，给 iOS 的 WKWebView 用。

   抽哪一段：从 `const SERIF` 开始，到 `const $ = id => document.getElementById` 之前。
   这一段里全是纯函数（T / textW / fitFS / wrapFit / flow / 三个模板 / buildBody / buildSVG），
   不碰 DOM，所以能直接在原生 App 的 WebView 里跑。

   用法：node tools/extract-card-js.js   （工作目录 ios-native/）
*/
const fs = require('fs');
const path = require('path');

const SRC = path.join(__dirname, '..', '..', 'prototype.html');
const OUT_DIR = path.join(__dirname, '..', 'BeanCard', 'Resources', 'card');

const html = fs.readFileSync(SRC, 'utf8');

const start = html.indexOf('const SERIF');
const end = html.indexOf('const $  = id => document.getElementById');
if (start < 0 || end < 0 || end <= start) {
  console.error('标记没找到：prototype.html 的结构可能变了');
  process.exit(1);
}

const core = html.slice(start, end).trimEnd();

const js = `/* 由 tools/extract-card-js.js 从 prototype.html 生成，别手改。
   只含渲染：三个模板 + 排版工具，没有任何 DOM / 事件 / 存储代码。 */
${core}

/* 原生侧唯一入口 */
window.__bean = { buildSVG, buildBody, SIZES, TEMPLATES };
`;

const cardHTML = `<!doctype html>
<html lang="zh">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
<style>
  html, body { margin: 0; padding: 0; background: transparent; }
  #stage { display: block; }
  #stage svg { display: block; }
  #err { position: fixed; inset: 0; padding: 16px; font: 11px/1.5 ui-monospace;
         color: #f87171; background: #171717; white-space: pre-wrap; display: none; }
</style>
</head>
<body>
<div id="stage"></div>
<pre id="err"></pre>
<script src="card.js"></script>
<script>
  // 原生调用：renderCard('paper', '3:4', payload) -> svg 字符串
  window.renderCard = function (tpl, size, payload) {
    try {
      var svg = window.__bean.buildSVG(tpl, size, payload || {});
      document.getElementById('stage').innerHTML = svg;
      return svg;
    } catch (e) {
      // 出错时把原因写在画布上，而不是留一片白 —— 白屏最难查
      var box = document.getElementById('err');
      box.style.display = 'block';
      box.textContent = '卡片渲染失败：' + (e && e.message ? e.message : e);
      throw e;
    }
  };
  // ready 只有在 card.js 真的把 __bean 挂上之后才算就绪
  window.ready = !!(window.__bean && window.__bean.buildSVG);
  if (!window.ready) {
    var box = document.getElementById('err');
    box.style.display = 'block';
    box.textContent = 'card.js 没有加载起来（window.__bean 缺失）';
  }
</script>
</body>
</html>
`;

fs.mkdirSync(OUT_DIR, { recursive: true });
fs.writeFileSync(path.join(OUT_DIR, 'card.js'), js);
fs.writeFileSync(path.join(OUT_DIR, 'card.html'), cardHTML);

console.log('card.js', (js.length / 1024).toFixed(1) + ' KB', '· 行数', js.split('\n').length);
console.log('card.html 写好');
