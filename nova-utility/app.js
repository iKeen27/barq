'use strict';

const icons = {
  nova: '<path d="M12 2v7m0 6v7M2 12h7m6 0h7M5 5l4 4m6 6 4 4M5 19l4-4m6-6 4-4"/>',
  grid: '<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/>',
  pulse: '<path d="M2 12h5l3-7 4 14 3-7h5"/>',
  wifi: '<path d="M2 8a16 16 0 0 1 20 0M5 12a11 11 0 0 1 14 0m-11 4a6 6 0 0 1 8 0m-4 4h.01"/>',
  battery: '<rect x="2" y="6" width="18" height="12" rx="2"/><path d="M22 10v4M6 10h8v4H6z"/>',
  scan: '<path d="M8 3H5a2 2 0 0 0-2 2v3m13-5h3a2 2 0 0 1 2 2v3m0 8v3a2 2 0 0 1-2 2h-3m-8 0H5a2 2 0 0 1-2-2v-3m3-4h12"/>',
  clean: '<path d="m16 3 4 4-7 7m-2-4 5 5-6 6-7-7 5-5zM6 17l3-3"/>',
  device: '<rect x="4" y="4" width="16" height="12" rx="2"/><path d="m4 16-2 4h20l-2-4"/>',
  chevron: '<path d="m9 6 6 6-6 6"/>',
  search: '<circle cx="10.5" cy="10.5" r="6"/><path d="m15 15 5 5"/>',
  menu: '<path d="M4 6h16M4 12h16M4 18h16"/>',
  close: '<path d="m6 6 12 12M18 6 6 18"/>',
  cpu: '<rect x="6" y="6" width="12" height="12" rx="2"/><rect x="9" y="9" width="6" height="6" rx="1"/><path d="M9 3v3m6-3v3m-6 12v3m6-3v3M3 9h3m-3 6h3m12-6h3m-3 6h3"/>',
  memory: '<rect x="2" y="6" width="20" height="11" rx="2"/><path d="M6 10h3m3 0h3m3 0h1M6 17v3m4-3v3m4-3v3m4-3v3"/>',
  storage: '<rect x="3" y="4" width="18" height="16" rx="3"/><path d="M3 14h18m-4 3h.01m-4 0h.01"/>',
  temp: '<path d="M9 14.3V5a3 3 0 0 1 6 0v9.3a5 5 0 1 1-6 0zM12 9v8"/>',
  shield: '<path d="m12 2 8 4v5c0 5-3.4 8.7-8 11-4.6-2.3-8-6-8-11V6z"/><path d="m8.5 12 2.5 2.5 4.5-5"/>',
  sliders: '<path d="M4 7h6m4 0h6M4 17h10m4 0h2M10 4v6m4 4v6"/>',
  moon: '<path d="M20.5 14A8.5 8.5 0 0 1 10 3.5 8.8 8.8 0 1 0 20.5 14z"/>',
  rocket: '<path d="M8 16 4 14l3-5 4-1m-3 8 2 4 5-3 1-4m-8 3c1-7 6-12 13-13 0 7-5 12-11 14M6 18l-3 3"/><circle cx="15" cy="9" r="1.5"/>'
};

const metrics = [
  { title: 'Processor', icon: 'cpu', value: 24, unit: '%', detail: 'Intel Core i7-13700H', fill: 24, color: '#6aa8ff' },
  { title: 'Memory', icon: 'memory', value: 52, unit: '%', detail: '8.3 of 16 GB in use', fill: 52, color: '#a79afc' },
  { title: 'Storage', icon: 'storage', value: 64, unit: '%', detail: '305 of 476 GB used', fill: 64, color: '#74cbd2' },
  { title: 'Temperature', icon: 'temp', value: 54, unit: '°C', detail: 'CPU package', fill: 54, color: '#f0ab73' }
];

const history = {
  '30': { cpu: [23, 32, 27, 46, 36, 23, 29, 19, 26, 33, 25, 41, 62, 51, 31, 36, 23, 20, 28, 36, 27, 19, 30, 44, 40, 26, 33, 24], memory: [44, 44, 45, 45, 47, 46, 46, 47, 47, 50, 49, 49, 50, 52, 52, 51, 51, 49, 50, 51, 51, 52, 54, 54, 55, 54, 53, 52] },
  '60': { cpu: [18, 16, 22, 31, 21, 33, 28, 38, 25, 33, 17, 28, 47, 38, 23, 27, 22, 35, 61, 38, 32, 22, 35, 19, 29, 44, 31, 24], memory: [40, 40, 42, 42, 41, 43, 43, 43, 44, 44, 43, 44, 45, 45, 45, 46, 48, 49, 52, 51, 50, 49, 51, 51, 53, 55, 54, 52] },
  '15': { cpu: [62, 56, 51, 38, 31, 36, 31, 23, 20, 20, 28, 31, 36, 31, 27, 21, 19, 25, 30, 37, 44, 42, 40, 29, 26, 33, 28, 24], memory: [50, 51, 52, 52, 52, 51, 51, 51, 49, 49, 50, 50, 51, 51, 51, 51, 52, 53, 54, 54, 54, 54, 55, 55, 54, 54, 53, 52] }
};

const health = [
  { title: 'Security', description: 'Microsoft Defender', state: 'Protected', icon: 'shield' },
  { title: 'Connectivity', description: 'Wi-Fi 6E', state: 'Connected', icon: 'wifi', route: 'network' },
  { title: 'Battery', description: '4 hr 12 min left', state: '78%', icon: 'battery', route: 'power' }
];

const routes = { overview: 'Overview', performance: 'Performance', network: 'Network', power: 'Power & battery' };
const main = document.querySelector('main');
const appBar = document.querySelector('.app-bar');
const sidebar = document.querySelector('#sidebar');
const search = document.querySelector('#nav-search');
const menu = document.querySelector('#menu');
const announcement = document.querySelector('#announcement');

function decorateIcons(root) {
  root.querySelectorAll('[data-icon]').forEach(slot => {
    slot.innerHTML = `<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">${icons[slot.dataset.icon]}</svg>`;
  });
}

function renderMetrics(container) {
  container.innerHTML = metrics.map(metric => `<article class="metric">
    <div class="metric-top"><span class="metric-icon" data-icon="${metric.icon}" aria-hidden="true"></span><h3>${metric.title}</h3></div>
    <p class="metric-value">${metric.value}<span>${metric.unit}</span></p>
    <p class="metric-detail">${metric.detail}</p>
    <div class="meter" aria-hidden="true" style="--reading:${metric.fill}%;--metric-color:${metric.color}"><span></span></div>
  </article>`).join('');
}

function renderHealth(container) {
  const rows = health.map(item => {
    const details = `<span class="health-icon" data-icon="${item.icon}" aria-hidden="true"></span><span><strong>${item.title}</strong><small>${item.description}</small></span><span class="pill">${item.state}</span>`;
    return `<li>${item.route ? `<a href="#${item.route}">${details}</a>` : details}</li>`;
  });
  container.insertAdjacentHTML('beforeend', `<section class="panel" aria-labelledby="health-heading"><div class="panel-heading"><div><h2 id="health-heading">Device health</h2><p>Protection, connection, and power</p></div></div><ul class="health-list">${rows.join('')}</ul></section>`);
}

function drawChart(canvas, period) {
  const width = canvas.clientWidth;
  const height = canvas.clientHeight;
  if (!width || !height) return;
  const ratio = window.devicePixelRatio || 1;
  canvas.width = Math.round(width * ratio);
  canvas.height = Math.round(height * ratio);
  const ctx = canvas.getContext('2d');
  ctx.scale(canvas.width / width, canvas.height / height);
  ctx.font = '12px "Segoe UI", system-ui, sans-serif';
  ctx.fillStyle = '#b2adb9';
  const percentLabel = ctx.measureText('100%');
  const labelOffset = Math.ceil((percentLabel.actualBoundingBoxAscent - percentLabel.actualBoundingBoxDescent) / 2);
  const left = Math.ceil(percentLabel.width) + 10;
  const right = width - 5;
  const top = Math.ceil(percentLabel.actualBoundingBoxAscent) - labelOffset + 2;
  const bottom = height - 25;
  const y = value => bottom - value * (bottom - top) / 100;

  [100, 75, 50, 25, 0].forEach(value => {
    const row = y(value);
    ctx.fillText(`${value}%`, 1, row + labelOffset);
    ctx.beginPath();
    ctx.moveTo(left, row);
    ctx.lineTo(right, row);
    ctx.strokeStyle = '#3b3943';
    ctx.stroke();
  });

  [0, 1, 2, 3].forEach(index => {
    const label = index === 3 ? 'Now' : `−${Number(period) * (3 - index) / 3}m`;
    const x = left + index * (right - left) / 3;
    ctx.textAlign = ['left', 'center', 'center', 'right'][index];
    ctx.fillText(label, x, height - 5);
  });

  const values = history[period];
  function linePath(series) {
    ctx.beginPath();
    series.forEach((value, index) => {
      const x = left + index * (right - left) / (series.length - 1);
      if (index === 0) ctx.moveTo(x, y(value));
      else ctx.lineTo(x, y(value));
    });
  }

  linePath(values.cpu);
  ctx.lineTo(right, bottom);
  ctx.lineTo(left, bottom);
  ctx.closePath();
  const fill = ctx.createLinearGradient(0, top, 0, bottom);
  fill.addColorStop(0, '#6aa8ff44');
  fill.addColorStop(1, '#6aa8ff04');
  ctx.fillStyle = fill;
  ctx.fill();

  [[values.memory, '#a79afc'], [values.cpu, '#6aa8ff']].forEach(([series, color]) => {
    linePath(series);
    ctx.lineWidth = 2;
    ctx.lineJoin = 'round';
    ctx.strokeStyle = color;
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(right, y(series.at(-1)), 3, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();
  });
}

function renderMonitor(container, id) {
  container.insertAdjacentHTML('beforeend', `<section class="panel" aria-labelledby="${id}-heading">
    <div class="panel-heading"><div><h2 id="${id}-heading">Resource usage</h2><p>Processor and memory utilization</p></div>
    <select aria-label="Chart time range"><option value="15">Last 15 min</option><option value="30" selected>Last 30 min</option><option value="60">Last 60 min</option></select></div>
    <figure><figcaption class="legend"><span><i aria-hidden="true"></i>Processor</span><span><i aria-hidden="true"></i>Memory</span></figcaption>
    <canvas role="img"></canvas></figure></section>`);
  const panel = container.lastElementChild;
  const select = panel.querySelector('select');
  const canvas = panel.querySelector('canvas');
  function update() {
    const values = history[select.value];
    canvas.setAttribute('aria-label', `Last ${select.value} minutes of sample usage. Processor now ${values.cpu.at(-1)} percent, peaking at ${Math.max(...values.cpu)} percent. Memory now ${values.memory.at(-1)} percent, peaking at ${Math.max(...values.memory)} percent.`);
    drawChart(canvas, select.value);
  }
  select.addEventListener('change', update);
  new ResizeObserver(update).observe(canvas);
  update();
}

function toggleMenu(open) {
  sidebar.classList.toggle('open', open);
  menu.setAttribute('aria-expanded', String(open));
  menu.setAttribute('aria-label', open ? 'Close navigation' : 'Open navigation');
}

function showRoute(focus) {
  const hash = location.hash.slice(1);
  if (hash === 'main') return;
  const route = Object.hasOwn(routes, hash) ? hash : 'overview';
  main.querySelectorAll('.view').forEach(view => { view.hidden = view.id !== route; });
  sidebar.querySelectorAll('[data-route]').forEach(link => {
    if (link.dataset.route === route) link.setAttribute('aria-current', 'page');
    else link.removeAttribute('aria-current');
  });
  document.querySelector('#location').textContent = routes[route];
  appBar.querySelector('.route-mode').hidden = route === 'overview';
  document.title = `${routes[route]} | NOVA Utility`;
  toggleMenu(false);
  if (focus) document.querySelector(`#${route} h1`).focus({ preventScroll: true });
  window.scrollTo(0, 0);
}

function filterNavigation() {
  const query = search.value.trim().toLowerCase();
  const groups = [...sidebar.querySelectorAll('.nav-label')];
  let total = 0;
  groups.forEach(label => {
    let entry = label.nextElementSibling;
    let shown = 0;
    while (entry.matches('a, button')) {
      entry.hidden = !entry.textContent.toLowerCase().includes(query);
      if (!entry.hidden) shown++;
      entry = entry.nextElementSibling;
    }
    label.hidden = shown === 0;
    total += shown;
  });
  document.querySelector('#search-empty').hidden = total > 0;
}

function bindSettings() {
  for (const input of document.querySelectorAll('.switch')) {
    const key = `nova.utility.settings.${input.id}`;
    try {
      const saved = localStorage.getItem(key);
      if (saved === 'true' || saved === 'false') input.checked = saved === 'true';
    } catch { /* Keep the current session usable if browser storage is unavailable. */ }
    input.addEventListener('change', () => {
      try { localStorage.setItem(key, String(input.checked)); }
      catch { /* The switch still works for the current session. */ }
      const label = document.getElementById(`${input.id}-label`).textContent;
      announcement.textContent = `${label} ${input.checked ? 'on' : 'off'} in the demo.`;
    });
  }
}

const tools = {
  optimize: { title: 'Preview scan', description: 'Preview a maintenance scan using the demo device readings.', action: 'Run demo scan', results: [['Temporary files', '1.4 GB available to reclaim'], ['Startup apps', '2 apps to review'], ['Device health', 'No issues detected']] },
  diagnostics: { title: 'System diagnostics', description: 'Check the sample status of key Windows services.', action: 'Run demo diagnostics', results: [['Security', 'Microsoft Defender active'], ['System drive', 'Healthy'], ['Connectivity', 'Gateway reachable']] },
  cleanup: { title: 'Storage cleanup', description: 'Review sample files that would be eligible for cleanup.', action: 'Preview demo files', results: [['Temporary files', '870 MB'], ['Delivery Optimization cache', '420 MB'], ['Thumbnails', '110 MB']] },
  device: { title: 'Device profile', description: 'NOVA-LAPTOP', results: [['Operating system', 'Windows 11 Pro, 64-bit'], ['Processor', 'Intel Core i7-13700H'], ['Installed memory', '16 GB'], ['System drive', '512 GB NVMe SSD']] }
};

function showTool(key) {
  const tool = tools[key];
  const dialog = document.querySelector('#tool-dialog');
  const title = dialog.querySelector('#tool-title');
  const description = dialog.querySelector('#tool-description');
  const body = dialog.querySelector('#tool-body');
  const action = dialog.querySelector('#tool-action');
  title.textContent = tool.title;
  description.textContent = tool.description;
  body.replaceChildren();
  function showResults() {
    body.innerHTML = `<dl class="detail-list">${tool.results.map(([label, value]) => `<div><dt>${label}</dt><dd>${value}</dd></div>`).join('')}</dl>`;
  }
  if (!tool.action) showResults();
  action.textContent = tool.action || 'Done';
  action.onclick = () => {
    if (!tool.action || body.hasChildNodes()) {
      dialog.close();
      return;
    }
    showResults();
    action.textContent = 'Done';
    description.textContent = 'Demo results for NOVA-LAPTOP.';
    announcement.textContent = `${tool.title} results are ready.`;
  };
  dialog.showModal();
}

renderMetrics(document.querySelector('#overview-metrics'));
renderMetrics(document.querySelector('#performance-metrics'));
const overviewMonitor = document.querySelector('#overview-monitor');
renderMonitor(overviewMonitor, 'overview-usage');
renderHealth(overviewMonitor);
renderMonitor(document.querySelector('#performance-monitor'), 'performance-usage');
decorateIcons(document);
bindSettings();
showRoute(false);

search.addEventListener('input', filterNavigation);
search.addEventListener('keydown', event => {
  if (event.key !== 'Enter') return;
  event.preventDefault();
  sidebar.querySelector('nav :is(a, button):not([hidden])')?.click();
});
menu.addEventListener('click', () => toggleMenu(!sidebar.classList.contains('open')));
sidebar.addEventListener('keydown', event => {
  if (event.key === 'Escape' && sidebar.classList.contains('open')) {
    toggleMenu(false);
    menu.focus();
  }
});
window.addEventListener('hashchange', () => showRoute(true));
document.querySelectorAll('a[href^="#"]:not(.skip)').forEach(link => {
  link.addEventListener('click', () => {
    if (link.hash === location.hash) showRoute(true);
    search.value = '';
    filterNavigation();
  });
});
document.querySelectorAll('[data-tool]').forEach(button => {
  button.addEventListener('click', () => showTool(button.dataset.tool));
});
document.querySelector('.skip').addEventListener('click', event => {
  event.preventDefault();
  main.focus();
  window.scrollTo(0, appBar.offsetTop);
});
