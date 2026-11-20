/* 由 tools/extract-card-js.js 从 prototype.html 生成，别手改。
   只含渲染：三个模板 + 排版工具，没有任何 DOM / 事件 / 存储代码。 */
const SERIF = "'Noto Serif SC','Songti SC','STSong','SimSun',serif";
const SANS  = "'Inter','PingFang SC','Microsoft YaHei',sans-serif";
const MONO  = "'IBM Plex Mono','SF Mono',Consolas,monospace";

const CJK = /[\u2e80-\u9fff\uff00-\uffef\u3000-\u303f]/;

function esc(s){
  return String(s ?? '').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');
}
function T(x,y,size,fill,family,text,o){
  o = o || {};
  const w = o.w || 400, ls = o.ls || 0, anchor = o.anchor || 'start',
        op = o.op === undefined ? 1 : o.op, italic = !!o.italic;
  return `<text x="${x}" y="${y}" font-family="${family}" font-size="${size}" fill="${fill}"`
    + ` font-weight="${w}" letter-spacing="${ls}" text-anchor="${anchor}" opacity="${op}"`
    + (italic ? ' font-style="italic"' : '')
    + `>${esc(text)}</text>`;
}
function wrapCJK(text, maxW, fs){
  const lines = []; let cur = '', w = 0;
  /* 中文避头尾：标点不落在行首，宁可悬挂在上一行末尾 */
  const NO_START = /[，。、；：！？）》」』】·…％,.;:!?)\]}]/;
  String(text).split('').forEach(ch=>{
    const cw = CJK.test(ch) ? fs : (/[A-Z0-9]/.test(ch) ? fs*0.62 : fs*0.5);
    if (w + cw > maxW && cur){
      if (NO_START.test(ch)){ cur += ch; w += cw; return; }
      lines.push(cur.trim()); cur = ch; w = cw;
    }
    else { cur += ch; w += cw; }
  });
  if (cur.trim()) lines.push(cur.trim());
  return lines.length ? lines : [''];
}

/* 与 wrapCJK 一致的字宽度量（含字距） */
function textW(text, fs, ls = 0){
  let w = 0;
  for (const ch of String(text))
    w += CJK.test(ch) ? fs : (/[A-Z0-9]/.test(ch) ? fs*0.62 : fs*0.5);
  return w + ls * String(text).length;
}
/* 单行：缩字号直到放得下（不低于 min 比例） */
function fitFS(text, maxW, fs, ls = 0, min = 0.52){
  let f = fs;
  while (f > fs*min && textW(text, f, ls) > maxW) f *= 0.975;
  return f;
}
/* 多行：优先折行，仍超宽则整体缩字号；超过 maxLines 用省略号收尾 */
function wrapFit(text, maxW, fs, ls = 0, maxLines = 2, min = 0.55){
  let f = fs, lines;
  for (let k = 0; k < 80; k++){
    lines = wrapCJK(text, maxW, f);
    const widest = Math.max(...lines.map(l => textW(l, f, ls)));
    if (lines.length <= maxLines && widest <= maxW) break;
    f *= 0.96;
    if (f < fs*min) break;
  }
  lines = wrapCJK(text, maxW, f);
  if (lines.length > maxLines){
    lines = lines.slice(0, maxLines).map((l, i) =>
      i === maxLines-1 ? l.replace(/[\s,，、·/\-]*$/, '') + '…' : l);
  } else if (lines.length === 2){
    /* 均衡两行：末行太短（寡行）时按总宽对半分，避免只剩一个字 */
    const total = lines.reduce((a, l) => a + textW(l, f, ls), 0);
    const target = Math.min(maxW, total/2 + f*0.45);
    const l2 = wrapCJK(text, target, f);
    if (l2.length === 2 && textW(l2[1], f, ls) > textW(lines[1], f, ls) + f*0.5) lines = l2;
  }
  return { fs: f, lines };
}
function hexToHsl(hex){
  const n = parseInt(hex.slice(1),16);
  let r = (n>>16&255)/255, g = (n>>8&255)/255, b = (n&255)/255;
  const mx = Math.max(r,g,b), mn = Math.min(r,g,b);
  let h = 0, s = 0, l = (mx+mn)/2;
  if (mx !== mn){
    const d = mx-mn;
    s = l > .5 ? d/(2-mx-mn) : d/(mx+mn);
    if (mx === r) h = ((g-b)/d + (g<b?6:0));
    else if (mx === g) h = (b-r)/d + 2;
    else h = (r-g)/d + 4;
    h *= 60;
  }
  return {h, s, l};
}
function hslToHex(h,s,l){
  h = ((h%360)+360)%360;
  const c = (1-Math.abs(2*l-1))*s, x = c*(1-Math.abs((h/60)%2-1)), m = l-c/2;
  let r=0,g=0,b=0;
  if (h<60){r=c;g=x} else if (h<120){r=x;g=c} else if (h<180){g=c;b=x}
  else if (h<240){g=x;b=c} else if (h<300){r=x;b=c} else {r=c;b=x}
  const to = v => Math.round((v+m)*255).toString(16).padStart(2,'0');
  return '#'+to(r)+to(g)+to(b);
}
function shade(hex, dl, ds){
  const c = hexToHsl(hex);
  return hslToHex(c.h, Math.max(0,Math.min(1, c.s + (ds||0))), Math.max(0.05,Math.min(0.97, c.l + dl)));
}

/* ---------------------------------------------------------------- data */
/* ---------------------------------------------------------------- templates */

/* 风味 token 按词折行（不在词中间断开），并均衡各行长度 */
/* ---------------------------------------------------------------- templates */

/* 风味 token 按词折行（不在词中间断开），并均衡各行长度 */
/* ---------------------------------------------------------------- templates */

/* 风味 token 按词折行（不在词中间断开），并均衡各行长度 */
function flow(tokens, maxW, fs, sep){
  const gap = textW(sep, fs, 0);
  const wOf = arr => arr.reduce((a, t) => a + textW(t, fs, 0), 0) + Math.max(0, arr.length-1)*gap;
  const lines = []; let cur = [], w = 0;
  tokens.forEach(tk=>{
    const tw = textW(tk, fs, 0);
    const add = cur.length ? tw + gap : tw;
    if (w + add > maxW && cur.length){ lines.push(cur); cur = [tk]; w = tw; }
    else { cur.push(tk); w += add; }
  });
  if (cur.length) lines.push(cur);

  /* 末行太短时，从上一行挪 token 下来（避免「桃子 · 青柠」这种孤零零的一行） */
  for (let i = lines.length-1; i > 0; i--){
    for (let g = 0; g < 40 && lines[i-1].length > 1; g++){
      if (wOf(lines[i]) >= wOf(lines[i-1])*0.72) break;
      const moved = [lines[i-1][lines[i-1].length-1], ...lines[i]];
      if (wOf(moved) > maxW) break;
      lines[i-1].pop(); lines[i] = moved;
    }
  }
  return lines.map(a => a.join(sep));
}

/* A. 纸感极简：标题 / 风味 / 一句话 / 五维 / 规格，自上而下五段 */
function paper(d, W, H, s, pad){
  const ink = '#1B1712', mid = '#574A3D', soft = '#9E9080', hair = '#E3D8C7';
  const C = W - 2*pad;
  const nFs = 33*s;                                /* 豆名是标题，必须大于风味 */
  const nls = CJK.test(d.name) ? 0 : -nFs*0.012;   /* 负字距只给拉丁字母，汉字加了会挤 */

  let o = `<rect width="${W}" height="${H}" fill="#FBF8F1"/>`;

  /* 没打分时五维整块不画，中段会空掉一大片，把风味/故事整体下移补掉 */
  // 网页端传 {acidity:8.6,...}，原生端传 [8.6,8.2,...]，两边都得认
  const dimAt = (k, i) => {
    const v = d.dims;
    if (!v) return undefined;
    if (Array.isArray(v)) return v[i];
    return v[k];
  };
  const dimsOn = !!(d.dims && DIMS.some(([k], i) => Number(dimAt(k, i)) > 0));
  const vshift = dimsOn ? 0 : 84*s;

  /* 顶部：拉丁字距与汉字分开画——给汉字加字距是最常见的排版错误 */
  const ty = 44*s;
  const orW = textW('SINGLE ORIGIN', 6.4*s, 1.9*s);
  o += T(pad, ty, 6.4*s, soft, SANS, 'SINGLE ORIGIN', {ls:1.9*s, w:600});
  o += T(pad + orW + 9*s, ty, 6.4*s, '#B4A696', SANS, '单品咖啡');
  const dots = d.flavors.slice(0, 4);
  dots.forEach((f, i)=>{
    o += `<circle cx="${W - pad - (dots.length-1-i)*12*s}" cy="${ty-2.4*s}" r="${2.4*s}" fill="${FCOLOR[f] || '#B9A78C'}"/>`;
  });

  let y = 112*s;
  const nm = wrapFit(d.name, C, nFs, nls, 2, 0.66);
  nm.lines.forEach((ln, i)=> o += T(pad, y + i*nm.fs*1.12, nm.fs, ink, SERIF, ln, {w:600, ls:nls}));
  let cy = y + (nm.lines.length-1)*nm.fs*1.12 + 26*s;

  const en = (d.en || '').toUpperCase();
  if (en){
    o += T(pad, cy, fitFS(en, C, 8.0*s, 2.2*s, 0.72), '#8C7D6C', SANS, en, {ls:2.2*s, w:500});
    cy += 26*s;
  }

  const parts = [...new Set([d.country, d.region, d.farm].filter(Boolean))];
  if (parts.length){
    const place = parts.join('  ·  ');
    o += T(pad, cy, fitFS(place, C, 11.4*s, 0.3*s, 0.7), mid, SANS, place, {ls:0.3*s});
    cy += 18*s;
  }
  o += `<line x1="${pad}" y1="${cy}" x2="${W-pad}" y2="${cy}" stroke="${hair}" stroke-width="${0.9*s}"/>`;

  /* 风味：紧贴分隔线，是视线落下的第一块内容；字号小于豆名，不抢标题 */
  const ffs = 28*s, flh = ffs*1.24;
  o += T(pad, cy + 30*s + vshift, 6.4*s, '#AC9E8E', SANS, 'TASTING NOTES', {ls:2.1*s, w:600});
  const fl = flow(d.flavors.length ? d.flavors : ['待杯测'], C, ffs, '\u2002·\u2002').slice(0, 2);
  fl.forEach((ln, i)=> o += T(pad, cy + 60*s + vshift + i*flh, ffs, ink, SERIF, ln, {w:500}));
  let fy = cy + 60*s + vshift + (fl.length-1)*flh;

  /* 一句话：让卡上有「人」的痕迹，也是中段留白的填充内容 */
  if (d.story){
    const st = wrapFit(d.story, C*0.94, 11.2*s, 0, 4, 0.7);
    st.lines.forEach((ln, i)=> o += T(pad, fy + 38*s + i*19.5*s, st.fs, mid, SERIF, ln, {op:0.82}));
    fy = fy + 38*s + (st.lines.length-1)*19.5*s;
  }

  /* 五维结构：全宽连续条，五条读懂一支豆的骨架 */
  const ry = H - 128*s;
  /* 没打分就整块不画 —— 别用默认值凑五根条，那是假信息 */
  const hasDims = dimsOn;
  if (hasDims) {
  const blockH = 30*s + 4*34*s;
  let sy = fy + 44*s;
  const gap = ry - blockH - sy;
  if (gap > 260*s) sy += (gap - 200*s)*0.5;      /* 竖版画布太高时，把这一块往中间拉一点 */
  o += T(pad, sy, 6.4*s, '#AC9E8E', SANS, 'STRUCTURE', {ls:2.1*s, w:600});
  o += T(W - pad, sy, 6.2*s, '#C4B8A8', MONO, '0 — 10', {anchor:'end', ls:1*s});
  const x0 = pad + 60*s, x1 = W - pad - 26*s, wAll = Math.max(80*s, x1 - x0);
  DIMS.forEach(([key, label], i)=>{
    const ly = sy + 30*s + i*34*s;
    const raw = dimAt(key, i);
    const v = Math.max(0, Math.min(10, Number.isFinite(+raw) ? +raw : (DIMS.find(m => m[0] === key) || [0,0,0])[2]));
    o += T(pad, ly, 8.8*s, mid, SANS, label);
    o += `<rect x="${x0}" y="${ly - 1.2*s}" width="${wAll}" height="${1.2*s}" fill="${hair}"/>`;
    o += `<rect x="${x0}" y="${ly - 2.7*s}" width="${Math.max(2*s, wAll*v/10)}" height="${2.7*s}" fill="${ink}" opacity="0.78"/>`;
    o += T(W - pad, ly, 7.6*s, '#7D6F5F', MONO, v.toFixed(1), {anchor:'end'});
  });
  }

  /* 规格底栏：两行四列，标签全部大写等宽，数值从属于豆名 */
  o += `<line x1="${pad}" y1="${ry}" x2="${W-pad}" y2="${ry}" stroke="${hair}" stroke-width="${0.9*s}"/>`;
  const cw = C/4;
  const rows = [
    [['ALTITUDE', d.altitude, MONO], ['VARIETY', d.variety, SERIF], ['PROCESS', d.process, SERIF], ['SCA', d.score, SERIF]],
    [['ROASTED', (d.date || '').replace(/-/g, '.'), MONO], ['NET WT', d.weight, MONO], ['ROAST', d.roast, SERIF], ['', '', SANS]]
  ];
  rows.forEach((r, ri)=> r.forEach((c, i)=>{
    if (!c[0]) return;
    const x = pad + i*cw;
    o += T(x, ry + 22*s + ri*46*s, 6.4*s, '#AC9E8E', SANS, c[0], {ls:1.5*s, w:600});
    o += T(x, ry + 40*s + ri*46*s, fitFS(c[1] || '—', cw - 10*s, 11.0*s, 0, 0.62), '#3B322A', c[2], c[1] || '—', {w:500, ls:0.2*s});
  }));
  return o;
}

/* B. 情绪色块：豆名左上、风味右下的对角线；色块本身就是内容 */
function chroma(d, W, H, s, pad){
  const base = FCOLOR[d.flavors[0]] || '#B4703A';
  const c = hexToHsl(base);
  const c1 = hslToHex(c.h, Math.min(0.86, Math.max(0.34, c.s)), Math.max(0.40, Math.min(0.56, c.l)));
  const c2 = hslToHex((c.h + 14) % 360, Math.min(0.80, c.s*0.85), Math.max(0.12, c.l*0.34));
  const C = W - 2*pad;

  let o = `<defs><linearGradient id="cg" x1="0" y1="0" x2="1" y2="1">`
        + `<stop offset="0" stop-color="${c1}"/><stop offset="1" stop-color="${c2}"/></linearGradient></defs>`;
  o += `<rect width="${W}" height="${H}" fill="url(#cg)"/>`;
  o += `<circle cx="${W*0.92}" cy="${H*0.14}" r="${W*0.40}" fill="#fff" opacity="0.06"/>`;
  o += `<circle cx="${W*0.04}" cy="${H*0.94}" r="${W*0.30}" fill="#000" opacity="0.09"/>`;

  /* 顶部：产区 + 烘焙度胶囊 */
  const ty = H*0.098;
  const pillW = Math.max(40*s, textW(d.roast, 8.0*s, 1.4*s) + 20*s), pillH = 18*s;
  const origin = [d.country, d.region].filter(Boolean).join(' / ').toUpperCase();
  o += T(pad, ty, fitFS(origin, C - pillW - 18*s, 7.0*s, 2.4*s, 0.66), '#fff', SANS, origin,
         {ls:2.4*s, w:600, op:0.78});
  o += `<rect x="${W-pad-pillW}" y="${ty-12.5*s}" width="${pillW}" height="${pillH}" rx="${pillH/2}"`
     + ` fill="none" stroke="#fff" stroke-width="${0.8*s}" opacity="0.5"/>`;
  o += T(W-pad-pillW/2, ty+1.6*s, 7.6*s, '#fff', SANS, d.roast, {anchor:'middle', ls:1.2*s, op:0.95});

  /* 豆名：左上角的一个标签，不做主角 */
  const nm = wrapFit(d.name, C*0.78, 19*s, 0.2*s, 2, 0.6);
  nm.lines.forEach((ln, i)=>{
    o += T(pad, ty + 34*s + i*nm.fs*1.24, nm.fs, '#fff', SERIF, ln, {w:500, op:0.92, ls:0.2*s});
  });

  /* 大字风味：默认一行撑满版心，字多的豆退化成右下角竖排 */
  const words = (d.flavors.length ? d.flavors : ['待杯测']).slice(0, 5);
  const sep = '\u2002·\u2002';
  const raw = words.join(sep);
  const w100 = textW(raw, 100, 0) || 1;
  const fsz = Math.min(64*s, C*0.99/w100*100);
  if (fsz >= 30*s){
    o += T(pad, H*0.52, fsz, '#fff', SERIF, raw, {w:600, ls:-fsz*0.01});
  } else {
    const list = words.slice(0, 3);
    const fs0 = 40*s, lh = fs0*1.2;
    const top = H*0.54 - (list.length-1)*lh/2;
    list.forEach((w, i)=>{
      const f = fitFS(w, C*0.86, fs0, -0.6*s, 0.62);
      o += T(W-pad, top + i*lh, f, '#fff', SERIF, w, {w:600, ls:-0.6*s, anchor:'end', op: i ? 0.88 : 1});
    });
  }

  /* 底栏 */
  const ry = H - 74*s;
  o += `<line x1="${pad}" y1="${ry}" x2="${W-pad}" y2="${ry}" stroke="#fff" stroke-width="${0.8*s}" opacity="0.28"/>`;
  const bits = [d.process, d.altitude, d.variety].filter(Boolean).join('  /  ');
  o += T(pad, ry + 20*s, fitFS(bits, C - 74*s, 8.4*s, 0.5*s, 0.62), '#fff', SANS, bits, {op:0.74, ls:0.5*s});
  o += T(pad, ry + 38*s, 8.4*s, '#fff', MONO, (d.date || '').replace(/-/g, '.'), {op:0.58});

  o += T(W-pad, ry + 20*s, 6.6*s, '#fff', SANS, 'SCA', {anchor:'end', ls:1.8*s, op:0.62});
  o += T(W-pad, ry + 40*s, 18*s, '#fff', SERIF, d.score, {anchor:'end', w:600, op:0.96});
  return o;
}

/* C. 档案标签：证书式版式；信息靠字距与发丝线分工，不靠字号 */
function archive(d, W, H, s, pad){
  const gold = '#C6A15B', cream = '#EFE6D6', dim = '#9C8968';
  const C = W - 2*pad;

  let o = `<rect width="${W}" height="${H}" fill="#221A15"/>`;
  o += `<rect x="${15*s}" y="${15*s}" width="${W-30*s}" height="${H-30*s}" fill="none" stroke="${gold}" stroke-width="${1.1*s}" opacity="0.8"/>`;
  o += `<rect x="${21*s}" y="${21*s}" width="${W-42*s}" height="${H-42*s}" fill="none" stroke="${gold}" stroke-width="${0.4*s}" opacity="0.35"/>`;

  o += T(W/2, 62*s, 8.6*s, gold, SANS, 'BEAN ARCHIVE', {anchor:'middle', ls:4.6*s, w:600});
  o += T(W/2, 80*s, 7.2*s, dim, MONO, 'No. ' + String(d.score).replace('.', '').padStart(3, '0'),
         {anchor:'middle', ls:2.0*s});

  /* 豆名 */
  const nm = wrapFit(d.name, C - 16*s, 26*s, -0.3*s, 2, 0.66);
  let y = H*0.255;
  nm.lines.forEach((ln, i)=> o += T(W/2, y + i*nm.fs*1.2, nm.fs, cream, SERIF, ln, {anchor:'middle', w:600, ls:-0.3*s}));
  y += (nm.lines.length-1)*nm.fs*1.2 + 26*s;
  const aen = (d.en || '').toUpperCase();
  if (aen) o += T(W/2, y, fitFS(aen, C - 30*s, 7.4*s, 3.0*s, 0.62), dim, SANS, aen, {anchor:'middle', ls:3.0*s});

  /* 菱形分隔 */
  const dy = y + 26*s;
  o += `<line x1="${pad+30*s}" y1="${dy}" x2="${W/2-14*s}" y2="${dy}" stroke="${gold}" stroke-width="${0.5*s}" opacity="0.5"/>`;
  o += `<line x1="${W/2+14*s}" y1="${dy}" x2="${W-pad-30*s}" y2="${dy}" stroke="${gold}" stroke-width="${0.5*s}" opacity="0.5"/>`;
  o += `<rect x="${W/2-2.6*s}" y="${dy-2.6*s}" width="${5.2*s}" height="${5.2*s}" transform="rotate(45 ${W/2} ${dy})" fill="${gold}"/>`;

  /* 信息栏：五条，极小标签 + 值 + 虚线引导 */
  const rows = [
    ['ORIGIN',   [d.country, d.region].filter(Boolean).join(' / ')],
    ['FARM',     d.farm],
    ['ALTITUDE', d.altitude],
    ['VARIETY',  d.variety],
    ['PROCESS',  d.process]
  ];
  const ry = H*0.415, rowH = 30*s;
  rows.forEach((r, i)=>{
    const yy = ry + i*rowH;
    o += T(pad + 10*s, yy, 6.4*s, gold, SANS, r[0], {ls:1.8*s, w:600, op:0.85});
    const val = r[1] || '—';
    o += T(W - pad - 10*s, yy, fitFS(val, C*0.62, 10.4*s, 0, 0.6), cream, SERIF, val, {anchor:'end', w:500});
    o += `<line x1="${pad+10*s}" y1="${yy+9*s}" x2="${W-pad-10*s}" y2="${yy+9*s}" stroke="${dim}" stroke-width="${0.4*s}" opacity="0.2" stroke-dasharray="1 3"/>`;
  });

  /* 条形码 + 批号（先定位底部，风味块在剩余空间里居中） */
  const bby = H - 52*s;
  let hash = 0; for (const ch of (d.name + d.date)) hash = (hash*31 + ch.charCodeAt(0)) % 9973;
  let bx = pad + 10*s;
  for (let i = 0; i < 22; i++){
    hash = (hash*37 + 11) % 9973;
    const w = (hash % 3 === 0 ? 2.2 : 1.0) * s;
    const h = (13 + (hash % 5)*1.4) * s;
    o += `<rect x="${bx}" y="${bby-h}" width="${w}" height="${h}" fill="${cream}" opacity="0.55"/>`;
    bx += w + 2.2*s;
  }
  const bmeta = (d.date || '').replace(/-/g, '.') + '   ' + d.weight + '   ' + d.roast;
  o += T(pad + 10*s, bby + 12*s, 6.6*s, dim, MONO, bmeta, {ls:1.2*s});

  /* 风味：在信息栏与条形码之间居中 */
  const fTop = ry + rows.length*rowH, fBottom = bby - 46*s;
  const fy = fTop + Math.max(28*s, (fBottom - fTop)*0.42);
  o += T(W/2, fy, 6.4*s, gold, SANS, 'TASTING NOTES', {anchor:'middle', ls:2.8*s, w:600});
  const fstr = flow(d.flavors.length ? d.flavors : ['待杯测'], C - 20*s, 12.4*s, '  ·  ')[0];
  o += T(W/2, fy + 24*s, 12.4*s, cream, SERIF, fstr, {anchor:'middle', ls:0.6*s});

  /* 评分章 */
  const r = 22*s, scx = W - pad - 26*s, scy = bby - 12*s;
  o += `<circle cx="${scx}" cy="${scy}" r="${r}" fill="none" stroke="${gold}" stroke-width="${0.8*s}" opacity="0.75"/>`;
  o += `<circle cx="${scx}" cy="${scy}" r="${r-3.4*s}" fill="none" stroke="${gold}" stroke-width="${0.35*s}" opacity="0.35"/>`;
  o += T(scx, scy - 2.2*s, 6.4*s, dim, SANS, 'SCA', {anchor:'middle', ls:1.6*s});
  o += T(scx, scy + 13*s, 12.6*s, cream, SERIF, d.score, {anchor:'middle', w:600});
  return o;
}

function buildBody(tpl, size, d){
  const [W,H] = SIZES[size];
  const s = Math.min(W/600, H/800);
  const pad = 54*s;
  let body;
  if (tpl === 'chroma') body = chroma(d, W, H, s, pad);
  else if (tpl === 'archive') body = archive(d, W, H, s, pad);
  else body = paper(d, W, H, s, pad);
  return {W, H, body};
}
function buildSVG(tpl, size, d){
  const {W, H, body} = buildBody(tpl, size, d);
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W}" height="${H}">${body}</svg>`;
}

/* ── 数据层 ────────────────────────────────────────── */
/* ================================================================
   豆卡 v2 · 数据层
   生豆（green）→ 烘焙记录（roast）→ 熟豆（roasted）→ 豆卡（card）
   全部存 localStorage，无后端。
   ================================================================ */

const FLAVORS = [
  ['茉莉','#C9A7D8'], ['柑橘','#F0A03C'], ['莓果','#C2455E'], ['热带水果','#F2C14E'],
  ['蜂蜜','#D99A2B'], ['焦糖','#B4703A'], ['坚果','#A9805A'], ['可可','#6B4A3A'],
  ['香料','#9C5B3C'], ['酒香','#7B2E4A'], ['烟熏','#4A4038'], ['草本','#6E8B5A']
];
const FCOLOR = Object.fromEntries(FLAVORS);

const DIMS = [
  ['acidity','酸质', 8.6], ['sweetness','甜感', 8.2], ['body','醇厚度', 6.4],
  ['aftertaste','余韵', 8.0], ['clean','干净度', 9.0]
];

const SIZES = { '3:4':[600,800], '1:1':[760,760], '9:16':[540,960] };
const TEMPLATES = [
  ['paper','纸感极简','#FBF8F1','#B9A78C'],
  ['chroma','情绪色块','#C2455E','#F0A03C'],
  ['archive','档案标签','#221A15','#C6A15B']
];

const PROCESSES = ['水洗','日晒','蜜处理','厌氧日晒','厌氧水洗','半水洗','湿刨','二氧化碳浸渍','其他'];
const ROASTS = ['极浅烘','浅烘','中浅烘','中度烘','中深烘','深烘'];

const DB_KEY = 'beancard.db.v2';
const LEGACY_KEY = 'beancard.lib.v1';

/* ---------------------------------------------------------------- 小工具 */

/* 原生侧唯一入口 */
window.__bean = { buildSVG, buildBody, SIZES, TEMPLATES };
