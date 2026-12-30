(function () {
  'use strict';

  const { evaluateSheet, definedNamesFromLines, highlightLine, escapeHtml } = window.SolvrCalculator;
  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  const COPY_ICON = '<svg viewBox="0 0 24 24" width="17" height="17" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="9" width="12" height="12" rx="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>';
  const CHECK_ICON = '<svg viewBox="0 0 24 24" width="17" height="17" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="20 6 9 17 4 12"></polyline></svg>';
  const PLAY_ICON = '<svg viewBox="0 0 24 24" width="15" height="15" fill="currentColor" aria-hidden="true"><path d="M8 5.5v13l10.5-6.5z"></path></svg>';
  const PAUSE_ICON = '<svg viewBox="0 0 24 24" width="15" height="15" fill="currentColor" aria-hidden="true"><rect x="6.5" y="5" width="3.5" height="14" rx="1"></rect><rect x="14" y="5" width="3.5" height="14" rx="1"></rect></svg>';

  // Theme colors from Core/Theme.swift.
  const THEMES = {
    'default-dark': {
      name: 'Default',
      bg: '#2C2C2E', sidebar: '#1E1E1E',
      text: 'rgba(255, 255, 255, 0.85)', secondary: '#98989D',
      lineNum: '#48484A', lineNumActive: '#8E8E93', result: '#0091FF', error: '#FF4245',
      caret: '#007AFF', activeLine: 'rgba(255, 255, 255, 0.06)',
      syntax: { heading: 'rgba(255, 255, 255, 0.85)', comment: '#8E8E93', value: '#FF9230', calendarDate: '#30D158', timeOfDay: '#B78A66', unit: '#00D2E0', name: '#6D7CFF' }
    },
    'default-light': {
      name: 'Default',
      bg: '#F2F2F7', sidebar: '#FFFFFF',
      text: 'rgba(0, 0, 0, 0.85)', secondary: '#8E8E93',
      lineNum: '#C7C7CC', lineNumActive: '#8E8E93', result: '#0088FF', error: '#FF383C',
      caret: '#007AFF', activeLine: 'rgba(0, 0, 0, 0.05)',
      syntax: { heading: 'rgba(0, 0, 0, 0.85)', comment: '#8E8E93', value: '#FF8D28', calendarDate: '#34C759', timeOfDay: '#AC7F5E', unit: '#00C3D0', name: '#6155F5' }
    },
    'catppuccin-latte': {
      name: 'Catppuccin Latte',
      bg: '#E6E9EF', sidebar: '#EFF1F5',
      text: '#4C4F69', secondary: '#6C6F85',
      lineNum: '#8C8FA1', lineNumActive: '#8839EF', result: '#1E66F5', error: '#D20F39',
      caret: '#DC8A78', activeLine: 'rgba(76, 79, 105, 0.07)',
      syntax: { heading: '#D20F39', comment: '#7C7F93', value: '#FE640B', calendarDate: '#40A02B', timeOfDay: '#8839EF', unit: '#DF8E1D', name: '#1E66F5' }
    },
    'tokyo-night-day': {
      name: 'Tokyo Night Day',
      bg: '#D0D5E3', sidebar: '#E1E2E7',
      text: '#3760BF', secondary: '#6172B0',
      lineNum: '#A8AECB', lineNumActive: '#B15C00', result: '#2E7DE9', error: '#C64343',
      caret: '#3760BF', activeLine: '#C4C8DA',
      syntax: { heading: '#2E7DE9', comment: '#848CB5', value: '#B15C00', calendarDate: '#587539', timeOfDay: '#7847BD', unit: '#188092', name: '#2E7DE9' }
    },
    'alucard': {
      name: 'Alucard',
      bg: '#CECCC0', sidebar: '#FFFBEB',
      text: '#1F1F1F', secondary: '#6C664B',
      lineNum: '#6C664B', lineNumActive: '#644AC9', result: '#036A96', error: '#CB3A2A',
      caret: '#644AC9', activeLine: '#E2DECA',
      syntax: { heading: '#644AC9', comment: '#6C664B', value: '#644AC9', calendarDate: '#846E15', timeOfDay: '#A3144D', unit: '#036A96', name: '#14710A' }
    },
    'catppuccin-mocha': {
      name: 'Catppuccin Mocha',
      bg: '#1E1E2E', sidebar: '#181825',
      text: '#CDD6F4', secondary: '#A6ADC8',
      lineNum: '#7F849C', lineNumActive: '#CBA6F7', result: '#89B4FA', error: '#F38BA8',
      caret: '#F5E0DC', activeLine: 'rgba(205, 214, 244, 0.07)',
      syntax: { heading: '#F38BA8', comment: '#9399B2', value: '#FAB387', calendarDate: '#A6E3A1', timeOfDay: '#CBA6F7', unit: '#F9E2AF', name: '#89B4FA' }
    },
    'tokyo-night': {
      name: 'Tokyo Night',
      bg: '#16161E', sidebar: '#1A1B26',
      text: '#C0CAF5', secondary: '#A9B1D6',
      lineNum: '#3B4261', lineNumActive: '#FF9E64', result: '#7AA2F7', error: '#DB4B4B',
      caret: '#C0CAF5', activeLine: '#292E42',
      syntax: { heading: '#7AA2F7', comment: '#565F89', value: '#FF9E64', calendarDate: '#9ECE6A', timeOfDay: '#9D7CD8', unit: '#2AC3DE', name: '#7AA2F7' }
    },
    'dracula': {
      name: 'Dracula',
      bg: '#21222C', sidebar: '#282A36',
      text: '#F8F8F2', secondary: '#6272A4',
      lineNum: '#6272A4', lineNumActive: '#BD93F9', result: '#8BE9FD', error: '#FF5555',
      caret: '#FF79C6', activeLine: 'rgba(68, 71, 90, 0.46)',
      syntax: { heading: '#BD93F9', comment: '#6272A4', value: '#BD93F9', calendarDate: '#F1FA8C', timeOfDay: '#FF79C6', unit: '#8BE9FD', name: '#50FA7B' }
    }
  };

  function themeStyleVars(theme) {
    return [
      `--t-bg:${theme.bg}`, `--t-sidebar:${theme.sidebar}`,
      `--t-text:${theme.text}`, `--t-secondary:${theme.secondary}`,
      `--t-linenum:${theme.lineNum}`, `--t-linenum-active:${theme.lineNumActive}`,
      `--t-result:${theme.result}`, `--t-error:${theme.error}`, `--t-caret:${theme.caret}`,
      `--t-active:${theme.activeLine}`,
      `--t-heading:${theme.syntax.heading}`, `--t-comment:${theme.syntax.comment}`,
      `--t-value:${theme.syntax.value}`, `--t-date:${theme.syntax.calendarDate}`,
      `--t-time:${theme.syntax.timeOfDay}`, `--t-unit:${theme.syntax.unit}`, `--t-name:${theme.syntax.name}`
    ].join(';');
  }

  const LISBON = [
    'flight = $640',
    'hotel = €120 times 5 in USD',
    '',
    '## In Lisbon',
    'food = €45 times 5 in USD',
    'train = €32 times 2 in USD // to Porto',
    'museum = €15 times 2 in USD'
  ];

  const SIDE_SHEETS = [
    { title: 'Monthly budget', lines: ['rent = $1800', 'groceries = $640', 'utilities = $185', 'internet = $60', 'left = $5000 - rent - groceries - utilities - internet'] },
    { title: 'Lisbon', lines: LISBON },
    { title: 'Tokyo', lines: ['flight = $980', 'hotel = ¥18500 times 6', 'rail = ¥29000', 'food = ¥8000 times 6'] }
  ];

  function startWindowDemo() {
    const winEl = document.querySelector('[data-demo-window]');
    const winState = {
      title: 'Lisbon',
      lines: LISBON.slice(),
      activeLine: -1,
      caretLine: -1,
      caretOffset: 0,
      typing: false,
      manualSidebar: false
    };

    const linesEl = document.querySelector('[data-demo-lines]');
    const summaryEl = document.querySelector('[data-demo-summary]');
    const titleEl = document.querySelector('[data-demo-title]');
    const captionEl = document.querySelector('[data-demo-caption]');

    function renderWindow() {
      const result = evaluateSheet(winState.lines);
      titleEl.textContent = winState.title;

      // Sidebar previews
      const updateSideRow = (s, row) => {
        const isLisbon = s.title === 'Lisbon' && !winState.manualSidebar;
        let previewLine = '';
        if (s.title === 'Lisbon') {
          const lines = isLisbon || winState.title === 'Lisbon' ? winState.lines : s.lines;
          previewLine = lines.find((l) => l.trim() && !l.trim().startsWith('#') && !l.trim().startsWith('//')) || '';
        } else {
          previewLine = s.lines[0] || '';
        }
        const selected = winState.title === s.title;
        row.setAttribute('aria-current', String(selected));
        row.querySelector('.demo-side-preview').textContent = previewLine;
      };
      SIDE_SHEETS.forEach((s) => updateSideRow(s, document.querySelector(`[data-demo-side-sheet="${s.title}"]`)));

      // Lines: reconcile row elements by index to preserve caret and transitions.
      while (linesEl.children.length < winState.lines.length) {
        const row = document.createElement('div');
        row.className = 'demo-line';
        row.innerHTML = '<span class="demo-ln"></span><div class="demo-expr"><span class="demo-expr-text"></span></div><span class="demo-res"></span>';
        linesEl.appendChild(row);
      }
      while (linesEl.children.length > Math.max(winState.lines.length, 1)) {
        linesEl.removeChild(linesEl.lastElementChild);
      }
      if (winState.lines.length === 0) {
        const row = document.createElement('div');
        row.className = 'demo-line';
        row.innerHTML = '<span class="demo-ln"></span><div class="demo-expr"><span class="demo-expr-text"></span></div><span class="demo-res"></span>';
        linesEl.appendChild(row);
      }

      const names = definedNamesFromLines(winState.lines);
      result.rows.forEach((r, i) => {
        const row = linesEl.children[i];
        row.classList.toggle('is-active', winState.activeLine === i);
        row.querySelector('.demo-ln').textContent = String(i + 1);
        const textSpan = row.querySelector('.demo-expr-text');
        const showCaret = winState.caretLine === i;
        const raw = winState.lines[i] || '';
        const offset = showCaret ? Math.min(winState.caretOffset, raw.length) : raw.length;
        const before = raw.slice(0, offset);
        const after = raw.slice(offset);
        const caretHtml = showCaret ? `<span class="demo-caret ${winState.typing ? 'is-typing' : ''}"></span>` : '';
        const html = highlightLine(before, names) + caretHtml + (after ? highlightLine(after, names) : '');
        if (textSpan.dataset.html !== html) {
          textSpan.innerHTML = html;
          textSpan.dataset.html = html;
        }
        const resSpan = row.querySelector('.demo-res');
        let display = '';
        let isErr = false;
        const typingThisLine = winState.typing && winState.caretLine === i;
        if (r.kind === 'expr' && !r.incomplete && !typingThisLine && (r.error || (r.formatted && r.formatted.display))) {
          display = r.error || r.formatted.display;
          isErr = !!r.error;
        } else if (typingThisLine && r.kind === 'expr' && !r.incomplete && r.formatted && r.formatted.display) {
          display = r.formatted.display;
        }
        if (resSpan.textContent !== display) {
          resSpan.textContent = display;
          if (display && !reduceMotion && !winState.typing) {
            resSpan.animate([{ opacity: 0.4, transform: 'translateY(2px)' }, { opacity: 1, transform: 'none' }], { duration: 180, easing: 'ease-out' });
          }
        }
        resSpan.classList.toggle('is-error', isErr);
      });

      summaryEl.textContent = result.total != null ? `Total: ${result.total}` : '';
      if (winState.activeLine === 0) linesEl.scrollTop = 0;
      if (winState.activeLine > 0 && linesEl.scrollHeight > linesEl.clientHeight) {
        const row = linesEl.children[winState.activeLine];
        if (row) {
          const bottom = row.getBoundingClientRect().bottom - linesEl.getBoundingClientRect().bottom;
          if (bottom > 0) linesEl.scrollTop += Math.ceil(bottom);
        }
      }
    }

    // Scenes produce cue lists and a pure render of the state snapshot at cue boundaries.
    const SCENES = [
      {
        caption: 'Change one value, and every result that depends on it updates, along with the total.',
        start: { lines: LISBON, line: 0, offset: LISBON[0].length, typing: false },
        build() {
          const cues = [];
          let t = 500;
          const base = LISBON.slice();
          const setLines = (lines, activeIdx, caretOffset, typing) => () => {
            winState.title = 'Lisbon';
            winState.lines = lines.slice();
            winState.activeLine = activeIdx;
            winState.caretLine = activeIdx;
            winState.caretOffset = caretOffset;
            winState.typing = typing;
            renderWindow();
          };
          cues.push({ at: 60, run: setLines(base, 0, base[0].length, false) });
          t = 750;
          // Backspace "640" from "flight = $640"
          let cur = base[0];
          for (let k = 0; k < 3; k++) {
            cur = cur.slice(0, -1);
            const snapshot = cur;
            const len = snapshot.length;
            cues.push({ at: t, run: () => { const l = base.slice(); l[0] = snapshot; setLines(l, 0, len, true)(); } });
            t += 110;
          }
          // Type "840"
          for (const ch of ['8', '4', '0']) {
            cur += ch;
            const snapshot = cur;
            const len = snapshot.length;
            cues.push({ at: t, run: () => { const l = base.slice(); l[0] = snapshot; setLines(l, 0, len, true)(); } });
            t += 120;
          }
          cues.push({ at: t + 50, run: () => { winState.typing = false; renderWindow(); } });
          return { cues, duration: t + 2900 };
        }
      },
      {
        caption: 'Results appear next to each expression while you type.',
        start: { lines: [''], line: 0, offset: 0, typing: true },
        build() {
          const cues = [];
          let t = 300;
          const shown = [];
          const update = (activeIdx, caretLine, caretOffset, typing) => () => {
            while (shown.length <= activeIdx) shown.push('');
            winState.title = 'Lisbon';
            winState.lines = shown.slice();
            winState.activeLine = activeIdx;
            winState.caretLine = caretLine;
            winState.caretOffset = caretOffset;
            winState.typing = typing;
            renderWindow();
          };
          cues.push({ at: 50, run: update(0, 0, 0, true) });
          t = 350;
          LISBON.forEach((line, idx) => {
            if (idx > 0) {
              cues.push({ at: t, run: update(idx, idx, 0, true) });
              t += 140;
            }
            const step = line.startsWith('##') ? 18 : 26;
            for (let k = 1; k <= line.length; k++) {
              const partial = line.slice(0, k);
              cues.push({
                at: t,
                run: () => {
                  shown[idx] = partial;
                  winState.lines = shown.slice();
                  winState.activeLine = idx;
                  winState.caretLine = idx;
                  winState.caretOffset = partial.length;
                  winState.typing = true;
                  renderWindow();
                }
              });
              t += step;
            }
            // Show result on completed line and rest briefly.
            cues.push({ at: t, run: () => { winState.typing = false; renderWindow(); } });
            t += line === '' ? 100 : 260;
          });
          cues.push({ at: t, run: () => { winState.activeLine = -1; winState.caretLine = -1; winState.typing = false; renderWindow(); } });
          return { cues, duration: t + 2700 };
        }
      },
      {
        caption: 'Made a mistake? You see what went wrong on that line, and the rest of the sheet keeps working.',
        start: { lines: LISBON.concat(['', '']), line: 7, offset: 0, typing: false },
        build() {
          const cues = [];
          let t = 350;
          const base = LISBON.concat(['', '']);
          const target1 = 'split = food / 0';
          const target2 = 'each = split / 2';
          const runType = (lineIdx, text) => {
            for (let k = 1; k <= text.length; k++) {
              const partial = text.slice(0, k);
              const len = partial.length;
              cues.push({
                at: t,
                run: () => {
                  const l = base.slice();
                  for (let r = 0; r <= lineIdx; r++) {
                    if (l[r] === undefined) l[r] = '';
                  }
                  l[lineIdx] = partial;
                  base[lineIdx] = partial;
                  winState.title = 'Lisbon';
                  winState.lines = l.slice();
                  winState.activeLine = lineIdx;
                  winState.caretLine = lineIdx;
                  winState.caretOffset = len;
                  winState.typing = true;
                  renderWindow();
                }
              });
              t += 28;
            }
            cues.push({ at: t, run: () => { winState.typing = false; renderWindow(); } });
            t += 700;
          };
          cues.push({ at: 40, run: () => { winState.title = 'Lisbon'; winState.lines = base.slice(); winState.activeLine = 7; winState.caretLine = 7; winState.caretOffset = 0; renderWindow(); } });
          runType(7, target1);
          base[8] = '';
          runType(8, target2);
          cues.push({ at: t, run: () => { winState.activeLine = -1; winState.caretLine = -1; renderWindow(); } });
          return { cues, duration: t + 4400 };
        }
      }
    ];

    const player = {
      sceneIndex: 0,
      paused: reduceMotion,
      autoAdvance: !reduceMotion,
      elapsed: 0,
      duration: 1,
      cues: [],
      cursor: 0,
      lastFrame: null
    };

    const playBtn = document.querySelector('[data-demo-play]');
    const sceneTabBtns = Array.from(document.querySelectorAll('.demo-scene-btn[data-scene]'));

    function syncPlayButton() {
      playBtn.innerHTML = (player.paused ? PLAY_ICON + '<span>Play</span>' : PAUSE_ICON + '<span>Pause</span>');
      playBtn.setAttribute('aria-label', player.paused ? 'Play animation' : 'Pause animation');
      playBtn.title = player.paused ? 'Play' : 'Pause';
    }

    function loadScene(index, opts) {
      player.sceneIndex = ((index % SCENES.length) + SCENES.length) % SCENES.length;
      winState.manualSidebar = false;
      sceneTabBtns.forEach((btn) => {
        const active = Number(btn.dataset.scene) === player.sceneIndex;
        btn.setAttribute('aria-selected', String(active));
        btn.tabIndex = active ? 0 : -1;
      });
      captionEl.textContent = SCENES[player.sceneIndex].caption;
      const built = SCENES[player.sceneIndex].build();
      player.cues = built.cues;
      player.duration = built.duration;
      player.elapsed = 0;
      player.cursor = 0;
      player.lastFrame = null;
      if (opts.static) {
        // Show the finished frame so reduced-motion users see full content immediately.
        player.elapsed = built.cues.length ? built.cues[built.cues.length - 1].at : 0;
        while (player.cursor < player.cues.length && player.cues[player.cursor].at <= player.elapsed) {
          player.cues[player.cursor].run();
          player.cursor++;
        }
        winState.activeLine = -1;
        winState.caretLine = -1;
        winState.typing = false;
        renderWindow();
        player.paused = true;
        player.autoAdvance = false;
      } else {
        if (opts.play) {
          player.paused = false;
          player.autoAdvance = true;
        }
        if (player.cues.length && player.cues[0].at === 0) {
          player.cues[0].run();
          player.cursor = 1;
        } else {
          // Apply initial scene state deterministically.
          const { lines, line, offset, typing } = SCENES[player.sceneIndex].start;
          Object.assign(winState, { title: 'Lisbon', lines: lines.slice(), activeLine: line, caretLine: line, caretOffset: offset, typing });
          renderWindow();
        }
      }
      syncPlayButton();
      updateProgressBars();
    }

    function updateProgressBars() {
      const progress = Math.min(1, player.elapsed / player.duration);
      sceneTabBtns.forEach((btn, i) => {
        const bar = btn.querySelector('.demo-scene-bar');
        bar.style.transform = i === player.sceneIndex ? `scaleX(${progress})` : 'scaleX(0)';
      });
    }

    let inView = true;
    const viewObserver = new IntersectionObserver(([entry]) => { inView = entry.isIntersecting; }, { threshold: 0.25 });
    viewObserver.observe(winEl);

    function tick(now) {
      if (player.lastFrame == null) player.lastFrame = now;
      const dt = Math.min(80, now - player.lastFrame);
      player.lastFrame = now;
      if (!player.paused && inView) {
        player.elapsed += dt;
        while (player.cursor < player.cues.length && player.cues[player.cursor].at <= player.elapsed) {
          player.cues[player.cursor].run();
          player.cursor++;
        }
        if (player.elapsed >= player.duration) {
          if (player.autoAdvance) {
            loadScene(player.sceneIndex + 1, { play: true });
          } else {
            player.paused = true;
            syncPlayButton();
          }
        }
        updateProgressBars();
      }
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);

    sceneTabBtns.forEach((btn) => {
      btn.addEventListener('click', () => {
        loadScene(Number(btn.dataset.scene), { play: true });
      });
      btn.addEventListener('keydown', (e) => {
        if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') {
          e.preventDefault();
          const dir = e.key === 'ArrowRight' ? 1 : -1;
          const next = (Number(btn.dataset.scene) + dir + sceneTabBtns.length) % sceneTabBtns.length;
          sceneTabBtns[next].focus();
          loadScene(next, { play: !player.paused });
        }
      });
    });

    playBtn.addEventListener('click', () => {
      if (player.paused) {
        player.paused = false;
        player.autoAdvance = true;
        if (winState.manualSidebar || (player.cursor >= player.cues.length && player.elapsed >= player.duration)) {
          loadScene(player.sceneIndex, { play: true });
          return;
        }
      } else {
        player.paused = true;
      }
      syncPlayButton();
    });

    document.querySelector('[data-demo-replay]').addEventListener('click', () => {
      loadScene(player.sceneIndex, { play: true });
    });

    // Clickable sidebar sheets -> show that sheet statically in window (pauses loop so user can inspect).
    document.querySelector('[data-demo-sidebar]').addEventListener('click', (e) => {
      const btn = e.target.closest('[data-demo-side-sheet]');
      if (!btn) return;
      const sheet = SIDE_SHEETS.find((s) => s.title === btn.dataset.demoSideSheet);
      if (!sheet) return;
      player.paused = true;
      player.autoAdvance = false;
      winState.manualSidebar = true;
      winState.title = sheet.title;
      winState.lines = sheet.lines.slice();
      winState.activeLine = -1;
      winState.caretLine = -1;
      winState.typing = false;
      renderWindow();
      captionEl.textContent = `${sheet.title} sheet — paused for inspection. Press Play or choose a scene to resume the motion demo.`;
      syncPlayButton();
    });

    loadScene(0, reduceMotion ? { static: true } : { play: true });
  }

  startWindowDemo();

  function writeClipboard(text) {
    if (navigator.clipboard && window.isSecureContext) {
      return navigator.clipboard.writeText(text).catch(() => fallbackCopy(text));
    }
    return Promise.resolve(fallbackCopy(text));
  }

  function fallbackCopy(text) {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    try { document.execCommand('copy'); } catch (_) { /* noop */ }
    ta.remove();
  }

  document.querySelectorAll('.page-specimen').forEach(form => {
    const fields = Array.from(form.querySelectorAll('input'));
    const reset = form.querySelector('[type="reset"]');
    function updateExample() {
      const lines = fields.map(field => field.value);
      const { rows } = evaluateSheet(lines);
      const names = definedNamesFromLines(lines);
      fields.forEach((field, index) => {
        const row = rows[index];
        field.nextElementSibling.innerHTML = highlightLine(field.value, names);
        const output = field.closest('.page-example-row').querySelector('output');
        output.textContent = row.error || row.formatted?.display || '';
        output.classList.toggle('is-error', Boolean(row.error));
      });
      reset.disabled = fields.every(field => field.value === field.defaultValue);
    }
    fields.forEach(field => field.addEventListener('scroll', () => {
      field.nextElementSibling.scrollLeft = field.scrollLeft;
    }));
    form.addEventListener('input', updateExample);
    form.addEventListener('reset', () => requestAnimationFrame(updateExample));
    form.addEventListener('submit', event => event.preventDefault());
    updateExample();
  });

  // Conversions
  const CONV_SETS = {
    fiat: ['€89 times 3 in USD', '£42 in USD', '¥12000 in USD'],
    len: ['12 ft in m', '3.5 m in ft', '80 cm in inches'],
    crypto: ['0.5 BTC in USD', '2 ETH in USD', '1000 USD in BTC']
  };
  const convForm = document.querySelector('[data-conv-form]');
  document.querySelectorAll('[data-conv]').forEach(chip => chip.addEventListener('click', () => {
    convForm.querySelectorAll('input').forEach((field, index) => {
      field.defaultValue = CONV_SETS[chip.dataset.conv][index];
      field.value = field.defaultValue;
    });
    convForm.dispatchEvent(new Event('input'));
    document.querySelectorAll('[data-conv]').forEach(other => other.setAttribute('aria-pressed', String(other === chip)));
  }));

  // Time zones: the expression under each clock is the one a sheet would hold.
  const scrubInput = document.querySelector('[data-scrub]');
  function updateScrubClocks() {
    const hour = Number(scrubInput.value);
    const spoken = `${hour % 12 || 12}${hour < 12 ? 'am' : 'pm'}`;
    const hhmm = `${String(hour).padStart(2, '0')}:00`;
    scrubInput.setAttribute('aria-valuetext', hhmm);
    scrubInput.style.setProperty('--fill', hour / 23);
    document.querySelector('[data-source-time]').textContent = hhmm;
    document.querySelectorAll('[data-zone]').forEach(zone => {
      const expression = `${spoken} lisbon in ${zone.dataset.zone}`;
      zone.querySelector('.page-zone-time').textContent = evaluateSheet([expression]).rows[0].formatted.display;
      zone.querySelector('.page-zone-expr').innerHTML = highlightLine(expression, new Set());
    });
  }
  scrubInput.addEventListener('input', updateScrubClocks);
  updateScrubClocks();

  // Saved sheet: quitting hides the form, which keeps what the visitor typed.
  const saved = document.querySelector('[data-saved]');
  const quit = document.querySelector('[data-quit]');
  quit.addEventListener('click', () => {
    quit.textContent = saved.classList.toggle('is-closed') ? 'Open Solvr' : 'Quit Solvr';
  });

  // Folders sort tile
  const FTILES = [
    { id: 'bills', name: 'Bills', sheet: '2027', recent: 2, manual: 1 },
    { id: 'home', name: 'Home', sheet: 'Budget', recent: 1, manual: 0 },
    { id: 'trips', name: 'Trips', sheet: 'Lisbon', recent: 0, manual: 2 }
  ];
  const folders = document.querySelector('[data-folders]');
  let fsort = 'alpha';
  function renderFTile(animate) {
    const box = folders;
    const before = new Map();
    if (animate && !reduceMotion) box.querySelectorAll('[data-fid]').forEach((el) => before.set(el.dataset.fid, el.getBoundingClientRect().top));
    const sorted = FTILES.slice().sort((a, b) => {
      if (fsort === 'alpha') return a.name.localeCompare(b.name);
      if (fsort === 'recent') return a.recent - b.recent;
      return a.manual - b.manual;
    });
    box.innerHTML = sorted.map((f) => `<div class="page-folder" data-fid="${f.id}" tabindex="0" role="group" aria-label="${f.name}, use up and down arrows to reorder"><span>${f.name}</span><span>${f.sheet}</span></div>`).join('');
    document.querySelectorAll('[data-fsort]').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.fsort === fsort)));
    if (animate && !reduceMotion) {
      box.querySelectorAll('[data-fid]').forEach((el) => {
        const prev = before.get(el.dataset.fid);
        if (prev != null) {
          const delta = prev - el.getBoundingClientRect().top;
          if (Math.abs(delta) > 1) el.animate([{ transform: `translateY(${delta}px)` }, { transform: 'translateY(0)' }], { duration: 320, easing: 'cubic-bezier(0.2,0.8,0.2,1)' });
        }
      });
    }
  }
  document.querySelectorAll('[data-fsort]').forEach((b) => b.addEventListener('click', () => { fsort = b.dataset.fsort; renderFTile(true); }));
  renderFTile(false);

  function reorderFolder(from, to) {
    const order = Array.from(folders.children, row => row.dataset.fid);
    const [id] = order.splice(from, 1);
    order.splice(to, 0, id);
    FTILES.forEach(folder => { folder.manual = order.indexOf(folder.id); });
    fsort = 'manual';
    renderFTile(true);
    folders.children[to].focus({ preventScroll: true });
  }

  let drag = null;
  folders.addEventListener('keydown', event => {
    if (!['ArrowUp', 'ArrowDown'].includes(event.key)) return;
    event.preventDefault();
    if (drag) return;
    const from = Array.from(folders.children).indexOf(event.target);
    const to = from + (event.key === 'ArrowUp' ? -1 : 1);
    if (folders.children[to]) reorderFolder(from, to);
  });
  folders.addEventListener('pointerdown', event => {
    const row = event.target.closest('[data-fid]');
    if (!row || drag || event.button !== 0 || !event.isPrimary) return;
    const rows = Array.from(folders.children);
    rows.forEach(item => item.getAnimations().forEach(animation => animation.cancel()));
    const from = rows.indexOf(row);
    const step = rows[1].offsetTop - rows[0].offsetTop;
    drag = { id: event.pointerId, start: event.clientY, row, rows, from, to: from, step };
    folders.setPointerCapture(event.pointerId);
  });
  folders.addEventListener('pointermove', event => {
    if (drag?.id !== event.pointerId) return;
    const { rows, row, start, from, step } = drag;
    const dy = Math.max(-from * step, Math.min((rows.length - 1 - from) * step, event.clientY - start));
    drag.to = from + Math.round(dy / step);
    row.classList.add('page-dragging');
    rows.forEach((item, i) => {
      let offset = 0;
      if (i === from) offset = dy;
      else if (i > from && i <= drag.to) offset = -step;
      else if (i < from && i >= drag.to) offset = step;
      item.style.transform = `translateY(${offset}px)`;
    });
  });
  function finishDrag(event) {
    if (drag?.id !== event.pointerId) return;
    const { row, rows, from, to } = drag;
    drag = null;
    row.classList.remove('page-dragging');
    if (event.type === 'pointerup' && from !== to) reorderFolder(from, to);
    else rows.forEach(item => item.style.removeProperty('transform'));
  }
  folders.addEventListener('pointerup', finishDrag);
  folders.addEventListener('lostpointercapture', finishDrag);

  // Themes tile: one light theme, one dark theme, Appearance Light/Dark/Auto
  let lightThemeID = 'default-light';
  let darkThemeID = 'default-dark';
  let appearanceMode = 'auto';
  const darkChoices = ['default-dark', 'catppuccin-mocha', 'tokyo-night', 'dracula'];
  const lightChoices = ['default-light', 'catppuccin-latte', 'tokyo-night-day', 'alucard'];
  const mqLight = window.matchMedia('(prefers-color-scheme: light)');

  function currentKind() {
    if (appearanceMode === 'auto') return mqLight.matches ? 'light' : 'dark';
    return appearanceMode;
  }

  function renderThemeTile() {
    const kind = currentKind();
    const t = THEMES[kind === 'light' ? lightThemeID : darkThemeID];
    const sheet = document.querySelector('[data-theme-sheet]');
    sheet.style.cssText = themeStyleVars(t);
    const lines = ['rent = $1800', 'food = €380 in USD', 'rent + food', 'half = rent / 2 // each', 'desk = 1.4 m in ft', '5pm lisbon in sf'];
    const r = evaluateSheet(lines);
    const names = definedNamesFromLines(lines);
    sheet.innerHTML = lines.map((l, i) => `<div class="page-theme-line"><span>${highlightLine(l, names)}</span><span>${escapeHtml(r.rows[i].formatted.display)}</span></div>`).join('');
    document.querySelectorAll('[data-app]').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.app === appearanceMode)));
    const choices = kind === 'light' ? lightChoices : darkChoices;
    const activeID = kind === 'light' ? lightThemeID : darkThemeID;
    const select = document.querySelector('[data-theme-select]');
    select.innerHTML = choices.map((id) => `<option value="${id}" ${id === activeID ? 'selected' : ''}>${THEMES[id].name}</option>`).join('');
    select.value = activeID;
    select.setAttribute('aria-label', kind === 'light' ? 'Light theme' : 'Dark theme');
    document.querySelector('[data-kind-label]').textContent = kind === 'light' ? 'Light theme' : 'Dark theme';
  }
  document.querySelector('[data-theme-select]').addEventListener('change', (e) => {
    if (currentKind() === 'light') lightThemeID = e.target.value;
    else darkThemeID = e.target.value;
    renderThemeTile();
  });
  document.querySelectorAll('[data-app]').forEach((b) => b.addEventListener('click', () => {
    appearanceMode = b.dataset.app;
    renderThemeTile();
  }));
  mqLight.addEventListener('change', () => { if (appearanceMode === 'auto') renderThemeTile(); });
  renderThemeTile();

  // Quick access: hotkey recorder + Show in Menu Bar toggle
  const recBtn = document.querySelector('[data-hotkey]');
  let recording = false;
  let recordedChord = '';
  let warnTimer = null;

  // Option changes the character in `key`, so letters and digits come from the key position.
  function recordedKeyName(e) {
    const position = e.code.match(/^(?:Key|Digit)(.)$/);
    if (position) return position[1];
    const names = { Space: 'Space', Enter: '↩', Backspace: '⌫', Delete: '⌦', ArrowLeft: '←', ArrowRight: '→', ArrowUp: '↑', ArrowDown: '↓', Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Semicolon: ';', Quote: "'", Comma: ',', Period: '.', Slash: '/', Backslash: '\\', Backquote: '`' };
    return names[e.code] || e.key;
  }

  function cancelRecording() {
    if (!recording) return;
    stopRecording();
    recBtn.style.color = '';
    recBtn.textContent = recordedChord || 'Click, then press keys';
  }

  function stopRecording() {
    recording = false;
    clearTimeout(warnTimer);
    recBtn.classList.remove('is-recording');
    window.removeEventListener('keydown', onRecordKey, true);
  }

  function onRecordKey(e) {
    if (!recording) return;
    // Plain Tab leaves the field, and the blur ends the recording.
    if (e.key === 'Tab' && !e.metaKey && !e.altKey && !e.ctrlKey) return;
    e.preventDefault();
    e.stopPropagation();
    if (e.key === 'Escape') {
      cancelRecording();
      return;
    }
    const mods = [];
    if (e.ctrlKey) mods.push('⌃');
    if (e.altKey) mods.push('⌥');
    if (e.shiftKey) mods.push('⇧');
    if (e.metaKey) mods.push('⌘');
    if (['Meta', 'Alt', 'Control', 'Shift'].includes(e.key)) {
      recBtn.style.color = '';
      recBtn.textContent = mods.length ? mods.join('') + '…' : 'Press a key…';
      return;
    }
    const hasRequiredMod = e.metaKey || e.altKey || e.ctrlKey; // Glossary: Command, Option, or Control
    if (!hasRequiredMod) {
      recBtn.textContent = 'Needs Command, Option, or Control';
      recBtn.style.color = '#FF4245';
      clearTimeout(warnTimer);
      warnTimer = setTimeout(() => { recBtn.style.color = ''; if (recording) recBtn.textContent = 'Press keys with ⌘, ⌥, or ⌃'; }, 1400);
      return;
    }
    clearTimeout(warnTimer);
    recBtn.style.color = '';
    recordedChord = mods.join('') + recordedKeyName(e);
    recBtn.textContent = recordedChord;
    stopRecording();
  }

  recBtn.addEventListener('click', () => {
    if (recording) {
      cancelRecording();
    } else {
      // Safari does not focus a clicked button, and the recording ends on blur.
      recBtn.focus();
      recording = true;
      recBtn.classList.add('is-recording');
      recBtn.textContent = 'Press keys with ⌘, ⌥, or ⌃…';
      window.addEventListener('keydown', onRecordKey, true);
    }
  });
  recBtn.addEventListener('blur', cancelRecording);

  const menuClock = document.querySelector('[data-menu-clock]');
  const updateMenuClock = () => { menuClock.textContent = new Date().toTimeString().slice(0, 5); };
  updateMenuClock();
  setInterval(updateMenuClock, 1000);
  const mbToggle = document.querySelector('[data-mb-toggle]');
  mbToggle.addEventListener('click', () => {
    const next = mbToggle.getAttribute('aria-checked') !== 'true';
    mbToggle.setAttribute('aria-checked', String(next));
    document.querySelector('[data-mb-icon]').hidden = !next;
  });

  // Copy button
  const copyBtn = document.querySelector('[data-copy]');
  let copiedTimer = null;
  function showCopied(copied) {
    copyBtn.classList.toggle('is-copied', copied);
    copyBtn.innerHTML = copied ? CHECK_ICON : COPY_ICON;
    copyBtn.setAttribute('aria-label', copied ? 'Copied' : 'Copy Homebrew command');
  }
  copyBtn.addEventListener('click', () => {
    writeClipboard('brew install --cask adeonir/tap/solvr');
    showCopied(true);
    clearTimeout(copiedTimer);
    copiedTimer = setTimeout(() => showCopied(false), 1800);
  });
})();
