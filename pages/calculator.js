// The calculations behind the page examples: an evaluator subset that follows the syntax roles
// (LineParts.swift), formatting (Money.swift, Numeric.swift, Units.swift, Duration.swift),
// diagnostics (Diagnostics.swift), and sheet total rule (SolvrCore.swift) of Core.
(function () {
  'use strict';

  // EUR/USD calibrated to the Lisbon sheet in docs/screenshots/main-window.png.
  const USD_PER = { USD: 1, EUR: 1.063785, GBP: 1.27, JPY: 1 / 156.4, BRL: 0.2, BTC: 96500, ETH: 3400 };
  const SYMBOL_TO_CODE = { '$': 'USD', '€': 'EUR', '£': 'GBP', '¥': 'JPY', 'R$': 'BRL', '₿': 'BTC' };
  const CODE_SYMBOL = { USD: '$', EUR: '€', GBP: '£', JPY: '¥', BRL: 'R$', BTC: '₿', ETH: 'Ξ' };
  const CURRENCY_WORDS = { dollar: 'USD', dollars: 'USD', euro: 'EUR', euros: 'EUR', real: 'BRL', reais: 'BRL', bitcoin: 'BTC' };

  const UNITS = {};
  function defUnit(key, dim, factor, symbol, aliases, extra) {
    const u = Object.assign({ key, dim, factor, symbol, isRelative: false, labelSingular: symbol, labelPlural: symbol }, extra || {});
    for (const a of aliases) UNITS[a] = u;
    return u;
  }
  defUnit('m', 'length', 1, 'm', ['m', 'meter', 'meters', 'metre', 'metres']);
  defUnit('cm', 'length', 0.01, 'cm', ['cm', 'centimeter', 'centimeters']);
  defUnit('mm', 'length', 0.001, 'mm', ['mm', 'millimeter', 'millimeters']);
  defUnit('km', 'length', 1000, 'km', ['km', 'kilometer', 'kilometers']);
  defUnit('ft', 'length', 0.3048, 'ft', ['ft', 'foot', 'feet']);
  defUnit('yd', 'length', 0.9144, 'yd', ['yd', 'yard', 'yards']);
  defUnit('mi', 'length', 1609.344, 'mi', ['mi', 'mile', 'miles']);
  defUnit('inch', 'length', 0.0254, 'in', ['inch', 'inches']);
  defUnit('B', 'data', 1, 'B', ['b', 'byte', 'bytes']);
  defUnit('KB', 'data', 1000, 'KB', ['kb', 'kilobyte', 'kilobytes']);
  defUnit('MB', 'data', 1e6, 'MB', ['mb', 'megabyte', 'megabytes']);
  defUnit('GB', 'data', 1e9, 'GB', ['gb', 'gigabyte', 'gigabytes']);
  defUnit('KiB', 'data', 1024, 'KiB', ['kib', 'kibibyte', 'kibibytes']);
  defUnit('MiB', 'data', 1048576, 'MiB', ['mib', 'mebibyte', 'mebibytes']);
  defUnit('px', 'text', 1, 'px', ['px', 'pixel', 'pixels']);
  defUnit('pt', 'text', 96 / 72, 'pt', ['pt', 'point', 'points']);
  defUnit('em', 'text', 1, 'em', ['em'], { isRelative: true });
  defUnit('rem', 'text', 1, 'rem', ['rem'], { isRelative: true });
  defUnit('c', 'temperature', 1, '°C', ['c', 'celsius']);
  defUnit('f', 'temperature', 1, '°F', ['f', 'fahrenheit']);
  defUnit('k', 'temperature', 1, 'K', ['k', 'kelvin']);
  defUnit('s', 'time', 1, 's', ['s', 'sec', 'secs', 'second', 'seconds'], { labelSingular: 's', labelPlural: 's' });
  defUnit('min', 'time', 60, 'min', ['min', 'mins', 'minute', 'minutes'], { labelSingular: 'min', labelPlural: 'min' });
  defUnit('hour', 'time', 3600, 'hour', ['h', 'hr', 'hrs', 'hour', 'hours'], { labelSingular: 'hour', labelPlural: 'hours' });
  defUnit('day', 'time', 86400, 'day', ['d', 'day', 'days'], { labelSingular: 'day', labelPlural: 'days' });
  defUnit('week', 'time', 604800, 'week', ['week', 'weeks'], { labelSingular: 'week', labelPlural: 'weeks' });

  const FUNCTIONS = new Set(['min', 'max', 'sqrt', 'round', 'log']);
  const RESERVED = new Set([
    'in', 'and', 'or', 'times', 'to', 'at', 'days', 'until', 'pi', 'timespan',
    ...FUNCTIONS, ...Object.keys(UNITS), 'usd', 'eur', 'gbp', 'jpy', 'brl', 'btc', 'eth', ...Object.keys(CURRENCY_WORDS)
  ]);

  const PLACES = {
    'pst': 'America/Los_Angeles', 'pdt': 'America/Los_Angeles',
    'est': 'America/New_York', 'edt': 'America/New_York',
    'gmt': 'Europe/London', 'bst': 'Europe/London',
    'cet': 'Europe/Paris', 'cest': 'Europe/Paris',
    'jst': 'Asia/Tokyo', 'utc': 'UTC',
    'ldn': 'Europe/London', 'london': 'Europe/London',
    'sf': 'America/Los_Angeles', 'san francisco': 'America/Los_Angeles',
    'nyc': 'America/New_York', 'new york': 'America/New_York',
    'tokyo': 'Asia/Tokyo', 'lisbon': 'Europe/Lisbon',
    'berlin': 'Europe/Berlin', 'paris': 'Europe/Paris',
    'sydney': 'Australia/Sydney', 'sao paulo': 'America/Sao_Paulo'
  };
  const AMBIGUOUS_PLACES = new Set(['portland', 'cambridge', 'richmond', 'springfield']);
  const PLACE_KEYS = Object.keys(PLACES).sort((a, b) => b.split(' ').length - a.split(' ').length || b.length - a.length);

  const MONTHS = {
    jan: 0, january: 0, feb: 1, february: 1, mar: 2, march: 2, apr: 3, april: 3,
    may: 4, jun: 5, june: 5, jul: 6, july: 6, aug: 7, august: 7,
    sep: 8, sept: 8, september: 8, oct: 9, october: 9, nov: 10, november: 10, dec: 11, december: 11
  };

  class CalcError extends Error {
    constructor(message, code) {
      super(message);
      this.code = code || 'error';
    }
  }
  class IncompleteError extends Error {}

  function escapeHtml(str) {
    return String(str).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  function formatPlain(value, precision) {
    const p = precision == null ? 2 : precision;
    if (!Number.isFinite(value)) throw new CalcError('Out of range', 'outOfRange');
    if (Math.abs(value) > 1e15 || (value !== 0 && Math.abs(value) < 1e-9)) throw new CalcError('Out of range', 'outOfRange');
    const neg = value < 0;
    const rounded = Number(Math.abs(value).toFixed(p));
    if (rounded === 0) return '0';
    const parts = rounded.toFixed(p).split('.');
    if (parts[1]) parts[1] = parts[1].replace(/0+$/, '');
    parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',');
    const text = parts[1] ? parts[0] + '.' + parts[1] : parts[0];
    return (neg ? '-' : '') + text;
  }

  function roundTo(value, scale) {
    const f = Math.pow(10, scale);
    return Math.round(value * f) / f;
  }

  function formatMoney(amount, code) {
    const symbol = CODE_SYMBOL[code] || code;
    const precision = code === 'BTC' || code === 'ETH' ? 10 : (code === 'JPY' ? 0 : 2);
    const rounded = roundTo(amount, precision);
    let number = formatPlain(rounded, precision);
    if (rounded !== roundTo(rounded, 0)) {
      const dec = number.includes('.') ? number.split('.')[1].length : 0;
      number += '0'.repeat(Math.max(0, precision - dec));
    }
    return symbol + ' ' + number;
  }

  function formatTimeOfDay(minutes) {
    const wrapped = ((Math.round(minutes) % 1440) + 1440) % 1440;
    const h = String(Math.floor(wrapped / 60)).padStart(2, '0');
    const m = String(wrapped % 60).padStart(2, '0');
    return h + ':' + m;
  }

  function formatTimespan(seconds) {
    const negative = seconds < 0;
    let rem = Math.abs(seconds);
    const parts = [];
    for (const key of ['day', 'hour', 'min']) {
      const u = UNITS[key];
      const whole = Math.floor(rem / u.factor + 1e-9);
      if (whole !== 0) {
        parts.push(formatPlain(whole) + ' ' + (whole === 1 ? u.labelSingular : u.labelPlural));
      }
      rem -= whole * u.factor;
    }
    if (parts.length === 0) {
      return (negative ? '-' : '') + formatPlain(rem) + ' s';
    }
    if (Math.abs(rem) > 1e-6) parts.push(formatPlain(rem) + ' s');
    return (negative ? '-' : '') + parts.join(' ');
  }

  function daysUntilDate(day, monthIndex, year) {
    const now = new Date();
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    let y = year || now.getFullYear();
    let target = new Date(y, monthIndex, day);
    if (!year && (target.getMonth() !== monthIndex || target.getDate() !== day)) {
      target = new Date(y + 1, monthIndex, day);
    }
    if (target < today) target = new Date(y + 1, monthIndex, day);
    return Math.round((target - today) / 86400000);
  }

  function zoneOffsetMs(timeZone, refDate) {
    const dtf = new Intl.DateTimeFormat('en-US', {
      timeZone, hour12: false, year: 'numeric', month: '2-digit', day: '2-digit',
      hour: '2-digit', minute: '2-digit', second: '2-digit'
    });
    const parts = {};
    for (const p of dtf.formatToParts(refDate)) if (p.type !== 'literal') parts[p.type] = p.value;
    const asUTC = Date.UTC(Number(parts.year), Number(parts.month) - 1, Number(parts.day), Number(parts.hour) % 24, Number(parts.minute), Number(parts.second));
    return asUTC - refDate.getTime();
  }

  function resolvePlace(name) {
    const key = name.trim().toLowerCase();
    if (AMBIGUOUS_PLACES.has(key)) throw new CalcError('Ambiguous city: ' + name, 'ambiguousCity');
    if (PLACES[key]) return PLACES[key];
    throw new CalcError('Unknown city: ' + name, 'unknownCity');
  }

  function convertClockMinutes(srcMinutes, srcTz, dstTz) {
    const now = new Date();
    const baseUTC = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate(), 0, 0, 0);
    const naiveUTC = baseUTC + srcMinutes * 60000;
    const firstPass = new Date(naiveUTC - zoneOffsetMs(srcTz, new Date(naiveUTC)));
    const offset = zoneOffsetMs(srcTz, firstPass);
    const instant = new Date(naiveUTC - offset);
    const dtf = new Intl.DateTimeFormat('en-GB', { timeZone: dstTz, hour: '2-digit', minute: '2-digit', hour12: false });
    const parts = dtf.formatToParts(instant);
    const hh = Number(parts.find((p) => p.type === 'hour').value) % 24;
    const mm = Number(parts.find((p) => p.type === 'minute').value);
    return hh * 60 + mm;
  }

  function convertUnitAmount(value, targetUnit, pixelBase) {
    if (targetUnit.dim === 'temperature') {
      const v = value.n;
      let kelvin;
      if (value.unit.key === 'c') kelvin = v + 273.15;
      else if (value.unit.key === 'f') kelvin = (v - 32) * 5 / 9 + 273.15;
      else kelvin = v;
      if (targetUnit.key === 'c') return kelvin - 273.15;
      if (targetUnit.key === 'f') return (kelvin - 273.15) * 9 / 5 + 32;
      return kelvin;
    }
    if (targetUnit.dim === 'text') {
      let px;
      if (value.unit.dim === 'length') px = (value.n * value.unit.factor / 0.0254) * 96;
      else if (value.unit.dim === 'text') px = value.unit.isRelative ? value.n * pixelBase : value.n * value.unit.factor;
      else throw new CalcError('Invalid syntax');
      if (targetUnit.isRelative) return px / pixelBase;
      return px / targetUnit.factor;
    }
    if (value.unit.dim === 'text' && targetUnit.dim === 'length') {
      const px = value.unit.isRelative ? value.n * pixelBase : value.n * value.unit.factor;
      const meters = (px / 96) * 0.0254;
      return meters / targetUnit.factor;
    }
    if (value.unit.dim !== targetUnit.dim) throw new CalcError('Invalid syntax');
    return (value.n * value.unit.factor) / targetUnit.factor;
  }

  function unitDisplayNumber(value, unit, pixelBase, converted) {
    if (unit.dim === 'text' && unit.isRelative) {
      if (converted) return formatPlain(value) + unit.symbol;
      return formatPlain(value * pixelBase) + 'px';
    }
    return unitSymbolDisplay(value, unit);
  }

  function unitSymbolDisplay(n, unit) {
    if (unit.dim === 'time') {
      const label = Math.abs(roundTo(n, 2)) === 1 ? unit.labelSingular : unit.labelPlural;
      return formatPlain(n) + ' ' + label;
    }
    if (unit.symbol === 'px' || unit.isRelative) return formatPlain(n) + unit.symbol;
    return formatPlain(n) + ' ' + unit.symbol;
  }

  function tokenize(text) {
    const tokens = [];
    let i = 0;
    while (i < text.length) {
      const rest = text.slice(i);
      const ws = rest.match(/^\s+/);
      if (ws) { i += ws[0].length; continue; }
      const money = rest.match(/^(R\$|\$|€|£|¥|₿)\s*(\d+(?:[.,]\d+)?)/);
      if (money) {
        tokens.push({ t: 'money', code: SYMBOL_TO_CODE[money[1]], n: Number(money[2].replace(',', '.')), raw: money[0] });
        i += money[0].length;
        continue;
      }
      const num = rest.match(/^\d+(?:\.\d+)?/);
      if (num) {
        tokens.push({ t: 'num', n: Number(num[0]), raw: num[0] });
        i += num[0].length;
        continue;
      }
      const word = rest.match(/^[A-Za-z_][A-Za-z0-9_]*/);
      if (word) {
        tokens.push({ t: 'word', v: word[0].toLowerCase(), raw: word[0] });
        i += word[0].length;
        continue;
      }
      const ch = text[i];
      tokens.push({ t: ch, raw: ch });
      i += 1;
    }
    return tokens;
  }

  function createParser(tokens, env) {
    let pos = 0;

    function peek(offset) { return tokens[pos + (offset || 0)] || { t: 'end' }; }
    function next() { return tokens[pos++] || { t: 'end' }; }
    function isWord(token, v) { return token && token.t === 'word' && token.v === v; }

    function parse() {
      if (tokens.length === 0) throw new IncompleteError();
      const v = parseAdd();
      if (pos < tokens.length) {
        // Remaining words after a complete expression are trailing labels/comments ignored by Solvr labels or cause syntax error
        throw new CalcError('Invalid syntax');
      }
      return v;
    }

    function parseAdd() {
      let left = parseIn();
      while (true) {
        const tk = peek();
        if (tk.t === '+' || tk.t === '-' || isWord(tk, 'and')) {
          next();
          const right = parseIn();
          left = applyBinary(tk.t === '+' || isWord(tk, 'and') ? '+' : '-', left, right);
        } else {
          break;
        }
      }
      return left;
    }

    function parseIn() {
      let left = parseMul();
      while (true) {
        const tk = peek();
        if (tk.t === 'word' && tk.v === 'in') {
          next();
          left = applyIn(left);
        } else if (tk.t === 'word' && tk.v === 'to' && isWord(peek(1), 'timespan')) {
          next(); next();
          if (left.kind !== 'duration') throw new CalcError('Invalid syntax');
          left = { kind: 'duration', sec: left.sec, unit: UNITS.min, timespan: true };
        } else {
          break;
        }
      }
      return left;
    }

    function parseMul() {
      let left = parseUnary();
      while (true) {
        const tk = peek();
        if (tk.t === '*' || tk.t === '/' || isWord(tk, 'times')) {
          next();
          const right = parseUnary();
          left = applyBinary(tk.t === '/' ? '/' : '*', left, right);
        } else {
          break;
        }
      }
      return left;
    }

    function parseUnary() {
      const tk = peek();
      if (tk.t === '-') { next(); const v = parseUnary(); return withNumber(v, v.kind === 'duration' ? -v.sec : -v.n); }
      if (tk.t === '+') { next(); return parseUnary(); }
      let v = parsePrimary();
      if (peek().t === '%') {
        next();
        v = { kind: 'percent', n: v.kind === 'percent' ? v.n : (v.sec != null ? v.sec : v.n) };
      }
      return v;
    }

    function readPlaceWords() {
      const words = [];
      while (peek().t === 'word') {
        const v = peek().v;
        if (v === 'in' || v === 'and' || v === 'times' || v === 'to' || v === 'at' || FUNCTIONS.has(v)) break;
        words.push(next().raw);
      }
      return words.join(' ');
    }

    function matchKnownPlaceWords() {
      // Collect candidate words that are not operators/conversions.
      const saved = pos;
      const words = [];
      while (peek().t === 'word') {
        const v = peek().v;
        if (v === 'in' || v === 'and' || v === 'times' || v === 'to' || v === 'at') break;
        words.push(next().v);
        if (words.length > 3) break;
      }
      pos = saved;
      for (let len = Math.min(words.length, 2); len >= 1; len--) {
        const candidate = words.slice(0, len).join(' ');
        if (PLACES[candidate] || AMBIGUOUS_PLACES.has(candidate)) {
          for (let k = 0; k < len; k++) next();
          return candidate;
        }
      }
      return null;
    }

    function parsePrimary() {
      const tk = peek();
      if (tk.t === 'end') throw new IncompleteError();
      if (tk.t === '(') {
        next();
        const v = parseAdd();
        if (peek().t !== ')') throw new IncompleteError();
        next();
        return v;
      }
      if (tk.t === 'money') {
        next();
        return { kind: 'money', currency: tk.code, n: tk.n, usd: tk.n * (USD_PER[tk.code] || 0) };
      }
      if (tk.t === 'num') {
        next();
        return parseNumberTail(tk.n);
      }
      if (tk.t === 'word') {
        if (tk.v === 'days' && isWord(peek(1), 'until')) {
          next(); next();
          const dayTk = peek();
          if (dayTk.t === 'end') throw new IncompleteError();
          if (dayTk.t !== 'num') throw new CalcError('Invalid syntax');
          next();
          const monthTk = peek();
          if (monthTk.t !== 'word' || !(monthTk.v in MONTHS)) throw new IncompleteError();
          next();
          let year;
          if (peek().t === 'num') { year = next().n; }
          const days = daysUntilDate(dayTk.n, MONTHS[monthTk.v], year);
          return { kind: 'duration', sec: days * 86400, unit: UNITS.day, display: formatPlain(days) + (days === 1 ? ' day' : ' days') };
        }
        if (tk.v === 'pi') { next(); return { kind: 'plain', n: Math.PI }; }
        if (FUNCTIONS.has(tk.v) && peek(1).t === '(') {
          next(); next();
          const args = [];
          if (peek().t === ')') throw new CalcError(tk.v + ' takes at least 1 argument');
          while (true) {
            args.push(parseAdd());
            if (peek().t === ';' || peek().t === ',') { next(); continue; }
            break;
          }
          if (peek().t !== ')') throw new IncompleteError();
          next();
          return applyFunction(tk.v, args);
        }
        // Variable lookup (single-word or multi-word defined names).
        const varMatch = matchVariableName();
        if (varMatch) {
          const entry = env.vars[varMatch.key];
          if (entry.incomplete) throw new IncompleteError();
          if (entry.error) throw new CalcError('Depends on an error', 'dependsOnError');
          return Object.assign({}, entry.value);
        }
        throw new CalcError('Undefined variable: ' + tk.raw);
      }
      if (tk.t === '$' || tk.t === '€') {
        next();
        throw new CalcError('Invalid syntax');
      }
      throw new CalcError('Invalid syntax');
    }

    function matchVariableName() {
      const saved = pos;
      const words = [];
      while (peek().t === 'word' && words.length < 4) {
        const v = peek().v;
        if (v === 'in' || v === 'and' || v === 'times' || v === 'to' || v === 'at' || v === 'until') break;
        words.push(next().v);
      }
      pos = saved;
      for (let len = words.length; len >= 1; len--) {
        const key = words.slice(0, len).join(' ');
        if (env.vars[key]) {
          for (let k = 0; k < len; k++) next();
          return { key };
        }
      }
      return null;
    }

    function parseNumberTail(n) {
      let minute = 0;
      let meridiem = null;
      let hadColon = false;
      if (peek().t === ':' && peek(1).t === 'num') {
        next();
        minute = next().n;
        hadColon = true;
      }
      if (peek().t === 'word' && (peek().v === 'am' || peek().v === 'pm')) {
        meridiem = next().v;
      }
      if (meridiem || hadColon) {
        let h24;
        if (meridiem) {
          if (n < 1 || n > 12 || minute > 59) throw new CalcError('Invalid syntax');
          h24 = (n % 12) + (meridiem === 'pm' ? 12 : 0);
        } else {
          if (n > 23 || minute > 59) throw new CalcError('Invalid syntax');
          h24 = n;
        }
        const srcMinutes = h24 * 60 + minute;
        const sourcePlace = matchKnownPlaceWords();
        const srcTz = sourcePlace ? resolvePlace(sourcePlace) : null;
        const localTz = Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC';
        if (peek().t === 'word' && peek().v === 'in') {
          next();
          const placeStr = readPlaceWords();
          if (!placeStr) throw new IncompleteError();
          const dstTz = resolvePlace(placeStr);
          const converted = convertClockMinutes(srcMinutes, srcTz || localTz, dstTz);
          return { kind: 'timeOfDay', minutes: converted, display: formatTimeOfDay(converted) };
        }
        if (srcTz) {
          const converted = convertClockMinutes(srcMinutes, srcTz, localTz);
          return { kind: 'timeOfDay', minutes: converted, display: formatTimeOfDay(converted) };
        }
        return { kind: 'timeOfDay', minutes: srcMinutes, display: formatTimeOfDay(srcMinutes) };
      }
      const nextTk = peek();
      if (nextTk.t === 'word') {
        const w = nextTk.v;
        const curCode = CURRENCY_WORDS[w] || (Object.prototype.hasOwnProperty.call(USD_PER, w.toUpperCase()) ? w.toUpperCase() : null);
        if (curCode) {
          next();
          return { kind: 'money', currency: curCode, n, usd: n * USD_PER[curCode] };
        }
        if (UNITS[w]) {
          next();
          return unitValue(n, UNITS[w]);
        }
      }
      if (nextTk.t === '°' || nextTk.t === '˚') {
        next();
        if (peek().t === 'word' && UNITS[peek().v] && UNITS[peek().v].dim === 'temperature') {
          const u = next();
          return unitValue(n, UNITS[u.v]);
        }
      }
      return { kind: 'plain', n };
    }

    function unitValue(n, unit) {
      if (unit.dim === 'time') return { kind: 'duration', sec: n * unit.factor, unit };
      return { kind: 'unit', n, unit };
    }

    function withNumber(v, n) {
      if (v.kind === 'money') return Object.assign({}, v, { n, usd: n * (USD_PER[v.currency] || 1) });
      if (v.kind === 'duration') return Object.assign({}, v, { sec: n });
      return Object.assign({}, v, { n });
    }

    function applyBinary(op, a, b) {
      if (b.kind === 'percent') {
        if (op === '+') return withNumber(a, a.n + a.n * b.n / 100);
        if (op === '-') return withNumber(a, a.n - a.n * b.n / 100);
        if (op === '*') return withNumber(a, a.n * b.n / 100);
        if (op === '/') return withNumber(a, a.n * 100 / b.n);
      }
      if (a.kind === 'percent') a = { kind: 'plain', n: a.n / 100 };
      if (b.kind === 'percent') b = { kind: 'plain', n: b.n / 100 };
      if (op === '+' || op === '-') {
        const sign = op === '+' ? 1 : -1;
        if (a.kind === 'money' && b.kind === 'money') {
          const usd = a.usd + sign * b.usd;
          return { kind: 'money', currency: a.currency, n: usd / USD_PER[a.currency], usd };
        }
        if (a.kind === 'money' && b.kind === 'plain') return withNumber(a, a.n + sign * b.n);
        if (a.kind === 'plain' && b.kind === 'money') {
          const n = a.n + sign * b.n;
          return { kind: 'money', currency: b.currency, n, usd: n * USD_PER[b.currency] };
        }
        if ((a.kind === 'unit' || a.kind === 'duration') && b.kind === a.kind) {
          if (a.kind === 'duration') return { kind: 'duration', sec: a.sec + sign * b.sec, unit: a.unit };
          const bn = convertUnitAmount(b, a.unit, env.pixelBase);
          if (a.unit.dim === 'temperature') throw new CalcError('Invalid syntax');
          return { kind: 'unit', n: a.n + sign * bn, unit: a.unit };
        }
        if (a.kind === 'plain' && b.kind === 'plain') return { kind: 'plain', n: a.n + sign * b.n };
        throw new CalcError('Invalid syntax');
      }
      if (op === '*') {
        if (a.kind === 'plain' && b.kind !== 'plain' && b.kind !== 'percent') return applyBinary('*', b, a);
        if (a.kind === 'plain') return withNumber(b, b.kind === 'duration' ? b.sec * a.n : b.n * a.n);
        if (b.kind === 'plain') {
          if (a.kind === 'duration') return { kind: 'duration', sec: a.sec * b.n, unit: a.unit };
          return withNumber(a, a.n * b.n);
        }
        throw new CalcError('Invalid syntax');
      }
      if (op === '/') {
        if (b.n === 0 || (b.kind === 'duration' && b.sec === 0)) throw new CalcError('Division by zero', 'divisionByZero');
        if (b.kind === 'plain') {
          if (a.kind === 'duration') return { kind: 'duration', sec: a.sec / b.n, unit: a.unit };
          return withNumber(a, a.n / b.n);
        }
        if (a.kind === 'money' && b.kind === 'money') return { kind: 'plain', n: a.usd / b.usd };
        if (a.kind === 'unit' && b.kind === 'unit') {
          if (a.unit.dim !== b.unit.dim) throw new CalcError('Invalid syntax');
          return { kind: 'plain', n: (a.n * a.unit.factor) / (b.n * b.unit.factor) };
        }
        throw new CalcError('Invalid syntax');
      }
      throw new CalcError('Invalid syntax');
    }

    function applyIn(value) {
      // Optional currency symbol target ($, €, £)
      let targetCurrency = null;
      const tk = peek();
      if (tk.t === '$') { next(); targetCurrency = 'USD'; }
      else if (tk.t === '€') { next(); targetCurrency = 'EUR'; }
      else if (tk.t === '£') { next(); targetCurrency = 'GBP'; }

      let targetUnit = null;
      let targetPlace = null;
      const words = [];
      while (peek().t === 'word') {
        const w = peek().v;
        if (w === 'at' || w === 'to' || w === 'in' || w === 'and' || w === 'times') break;
        words.push(next());
        if (words.length >= 3) break;
      }
      if (words.length === 0 && !targetCurrency) throw new IncompleteError();
      const phrase = words.map((w) => w.v).join(' ');

      if (!targetCurrency) {
        const single = words[0] ? words[0].v : '';
        targetCurrency = CURRENCY_WORDS[phrase] || CURRENCY_WORDS[single] || null;
        if (!targetCurrency && words.length === 1) {
          const up = single.toUpperCase();
          if (Object.prototype.hasOwnProperty.call(USD_PER, up)) targetCurrency = up;
        }
        if (!targetCurrency) {
          targetUnit = UNITS[phrase] || (words.length === 1 ? UNITS[single] : null);
        }
      }

      let pixelBase = env.pixelBase;
      if (peek().t === 'word' && peek().v === 'at') {
        next();
        const nTk = peek();
        if (nTk.t === 'end') throw new IncompleteError();
        if (nTk.t !== 'num') throw new CalcError('Invalid syntax');
        next();
        if (peek().t === 'word' && UNITS[peek().v]) next();
        pixelBase = nTk.n;
      }

      if (targetCurrency) {
        if (value.kind !== 'money') throw new CalcError('Invalid syntax');
        if (!(targetCurrency in USD_PER)) throw new CalcError('Exchange rate unavailable: ' + targetCurrency, 'exchangeRateUnavailable');
        const usd = value.usd != null ? value.usd : value.n * USD_PER[value.currency];
        const converted = usd / USD_PER[targetCurrency];
        return { kind: 'money', currency: targetCurrency, n: converted, usd };
      }
      if (targetUnit) {
        if (value.kind === 'money' || value.kind === 'plain' || value.kind === 'timeOfDay') throw new CalcError('Invalid syntax');
        if (value.kind === 'duration') {
          if (targetUnit.dim !== 'time') throw new CalcError('Invalid syntax');
          return { kind: 'duration', sec: value.sec, unit: targetUnit };
        }
        const converted = convertUnitAmount(value, targetUnit, pixelBase);
        return { kind: 'unit', n: converted, unit: targetUnit, pixelBaseUsed: pixelBase, converted: true };
      }
      throw new CalcError('Invalid syntax');
    }

    function applyFunction(name, args) {
      const nums = args.map((a) => {
        if (a.kind === 'duration') return a.sec;
        if (a.kind === 'money') return a.n;
        return a.n;
      });
      if (name === 'min' || name === 'max') {
        if (args.length < 2) throw new CalcError(name + ' takes at least 2 arguments');
        const target = name === 'min' ? Math.min(...nums) : Math.max(...nums);
        if (args.every((a) => a.kind === args[0].kind) && args[0].kind !== 'plain') {
          return withNumber(args[0], target);
        }
        return { kind: 'plain', n: target };
      }
      if (nums.length !== 1) throw new CalcError(name + ' takes 1 argument');
      const x = nums[0];
      if (name === 'sqrt') {
        if (x < 0) throw new CalcError('Not a real number', 'notARealNumber');
        return { kind: 'plain', n: Math.sqrt(x) };
      }
      if (name === 'round') return { kind: 'plain', n: Math.round(x) };
      if (name === 'log') {
        if (x <= 0) throw new CalcError('Not a real number', 'notARealNumber');
        return { kind: 'plain', n: Math.log10(x) };
      }
      throw new CalcError('Invalid syntax');
    }

    return { parse };
  }

  function parseExpression(exprText, env) {
    let text = exprText.trim();
    if (!text) throw new IncompleteError();
    const labelMatch = text.match(/^([A-Za-z][A-Za-z ]*?)\s+(?=\d|[$€£¥₿]|R\$)/);
    if (labelMatch) {
      const candidate = labelMatch[1].trim().toLowerCase();
      const words = candidate.split(/\s+/);
      const hasKeyword = words.some((w) => RESERVED.has(w) || MONTHS[w] != null || PLACES[w] || FUNCTIONS.has(w));
      if (!env.vars[candidate] && !hasKeyword) {
        text = text.slice(labelMatch[1].length).replace(/^\s+/, '');
      }
    }
    const tokens = tokenize(text);
    return createParser(tokens, env).parse();
  }

  function formatValue(v, env) {
    const pixelBase = v.pixelBaseUsed || env.pixelBase;
    switch (v.kind) {
      case 'money': {
        const code = v.currency;
        const amount = v.n != null ? v.n : v.usd / USD_PER[code];
        return { display: formatMoney(amount, code), num: amount, currencyAmount: amount, currencyCode: code, usd: v.usd != null ? v.usd : amount * USD_PER[code], measure: { type: 'currency', code } };
      }
      case 'duration': {
        if (v.timespan) {
          return { display: formatTimespan(v.sec), num: v.sec, measure: { type: 'time', unit: v.unit } };
        }
        if (v.display) return { display: v.display, num: v.sec / v.unit.factor, timeSec: v.sec, measure: { type: 'time', unit: v.unit } };
        return { display: unitSymbolDisplay(v.sec / v.unit.factor, v.unit), num: v.sec / v.unit.factor, timeSec: v.sec, measure: { type: 'time', unit: v.unit } };
      }
      case 'unit': {
        return { display: unitDisplayNumber(v.n, v.unit, pixelBase, v.converted), num: v.n, unitObj: v.unit, measure: { type: 'unit', dim: v.unit.dim, unit: v.unit } };
      }
      case 'timeOfDay':
        return { display: v.display || formatTimeOfDay(v.minutes), timeOfDay: true, measure: null };
      case 'percent':
        return { display: formatPlain(v.n) + '%', num: v.n / 100, plain: true, measure: null };
      default:
        return { display: formatPlain(v.n), num: v.n, plain: true, measure: null };
    }
  }

  function computeTotal(rows, env) {
    const eligible = rows.filter((r) => r.kind === 'expr' && !r.error && !r.incomplete && r.formatted);
    if (!eligible.length) return null;
    if (eligible.some((r) => r.formatted.timeOfDay)) return null;
    let group = null;
    for (const r of eligible) {
      if (r.formatted.measure) group = r.formatted.measure;
    }
    if (!group) {
      const sum = eligible.reduce((acc, r) => acc + (r.formatted.num || 0), 0);
      return formatPlain(sum);
    }
    if (group.type === 'currency') {
      const targetCode = group.code;
      let sum = 0;
      for (const r of eligible) {
        const f = r.formatted;
        if (f.currencyAmount != null && f.currencyCode) sum += (f.currencyCode === targetCode ? f.currencyAmount : (f.usd / USD_PER[targetCode]));
        else if (f.plain) sum += f.num;
      }
      return formatMoney(sum, targetCode);
    }
    if (group.type === 'unit') {
      const target = group.unit;
      let sum = 0;
      for (const r of eligible) {
        const f = r.formatted;
        if (f.plain) sum += f.num;
        else if (f.unitObj && f.unitObj.dim === target.dim) {
          if (target.dim === 'temperature') {
            sum += convertUnitAmount({ n: f.num, unit: f.unitObj }, target, env.pixelBase);
          } else if (target.dim === 'text') {
            const px = f.unitObj.isRelative ? f.num * env.pixelBase : f.num * f.unitObj.factor;
            sum += target.isRelative ? px / env.pixelBase : px / target.factor;
          } else {
            sum += (f.num * f.unitObj.factor) / target.factor;
          }
        }
      }
      return unitSymbolDisplay(sum, target);
    }
    if (group.type === 'time') {
      const target = group.unit;
      let sumSec = 0;
      for (const r of eligible) {
        if (r.formatted.timeSec != null) sumSec += r.formatted.timeSec;
        else if (r.formatted.plain) sumSec += r.formatted.num * target.factor;
      }
      return unitSymbolDisplay(sumSec / target.factor, target);
    }
    return null;
  }

  function evaluateSheet(lines) {
    const env = { vars: {}, pixelBase: 16 };
    const rows = [];
    for (let i = 0; i < lines.length; i++) {
      const raw = lines[i];
      const trimmed = raw.trim();
      if (!trimmed) {
        rows.push({ index: i, raw, kind: 'blank' });
        continue;
      }
      if (/^#{1,6}\s+/.test(trimmed)) {
        rows.push({ index: i, raw, kind: 'heading' });
        continue;
      }
      if (trimmed.startsWith('//')) {
        rows.push({ index: i, raw, kind: 'comment' });
        continue;
      }
      const commentIdx = raw.indexOf('//');
      const body = commentIdx >= 0 ? raw.slice(0, commentIdx) : raw;
      if (!/[\d$€£¥₿=+*/()]/.test(body) && !/times|\bin\b/.test(body)) {
        rows.push({ index: i, raw, kind: 'text' });
        continue;
      }
      const eqMatch = body.match(/=/);
      let lhs = null;
      let exprPart = body;
      if (eqMatch) {
        lhs = body.slice(0, eqMatch.index).trim().toLowerCase();
        exprPart = body.slice(eqMatch.index + 1);
      }
      try {
        if (lhs !== null) {
          if (!lhs) throw new IncompleteError();
          if (!/^[a-z_][a-z0-9_ ]*$/.test(lhs)) throw new CalcError('Invalid syntax');
          if (RESERVED.has(lhs)) throw new CalcError('Reserved name: ' + lhs, 'reservedName');
          if (!exprPart.trim()) throw new IncompleteError();
        }
        const value = parseExpression(exprPart, env);
        if (value.kind === 'percent' && !exprPart.includes('%')) throw new CalcError('Invalid syntax');
        const formatted = formatValue(value, env);
        if (lhs !== null) env.vars[lhs] = { value };
        rows.push({ index: i, raw, kind: 'expr', formatted, error: null, incomplete: false });
      } catch (err) {
        if (err instanceof IncompleteError) {
          if (lhs !== null) env.vars[lhs] = { incomplete: true };
          rows.push({ index: i, raw, kind: 'expr', incomplete: true, error: null });
        } else {
          const msg = err && err.message ? err.message : 'Invalid syntax';
          if (lhs !== null) env.vars[lhs] = { error: msg };
          rows.push({ index: i, raw, kind: 'expr', error: msg, incomplete: false });
        }
      }
    }
    return { rows, total: computeTotal(rows, env) };
  }

  function definedNamesFromLines(lines) {
    const names = new Set(['pi']);
    for (const line of lines) {
      const m = line.match(/^\s*([A-Za-z_][A-Za-z0-9_ ]*?)\s*=/);
      if (m && m[1].trim()) names.add(m[1].trim().toLowerCase());
    }
    return names;
  }

  function highlightLine(raw, definedNames) {
    const trimmed = raw.trim();
    if (trimmed.startsWith('//')) return `<span class="tk-comment">${escapeHtml(raw)}</span>`;
    if (/^#{1,6}\s/.test(trimmed)) return `<span class="tk-heading">${escapeHtml(raw)}</span>`;
    const commentIdx = raw.indexOf('//');
    const code = commentIdx >= 0 ? raw.slice(0, commentIdx) : raw;
    const tail = commentIdx >= 0 ? `<span class="tk-comment">${escapeHtml(raw.slice(commentIdx))}</span>` : '';

    const tokens = [];
    let i = 0;
    while (i < code.length) {
      const rest = code.slice(i);
      const ws = rest.match(/^\s+/);
      if (ws) { tokens.push({ k: 'ws', s: ws[0] }); i += ws[0].length; continue; }
      const money = rest.match(/^(R\$|\$|€|£|¥|₿)\s*\d+(?:[.,]\d+)?/);
      if (money) { tokens.push({ k: 'value', s: money[0] }); i += money[0].length; continue; }
      const clock = rest.match(/^\d{1,2}(?::\d{2})?\s*(?:am|pm)/i);
      if (clock) { tokens.push({ k: 'timeOfDay', s: clock[0], place: true }); i += clock[0].length; continue; }
      const num = rest.match(/^\d+(?:\.\d+)?/);
      if (num) { tokens.push({ k: 'value', s: num[0] }); i += num[0].length; continue; }
      const word = rest.match(/^[A-Za-z_][A-Za-z0-9_]*/);
      if (word) { tokens.push({ k: 'word', s: word[0], w: word[0].toLowerCase() }); i += word[0].length; continue; }
      tokens.push({ k: 'char', s: code[i] }); i += 1;
    }

    const out = [];
    let prevIn = false;
    let prevWasNumber = false;
    for (let p = 0; p < tokens.length; p++) {
      const tk = tokens[p];
      if (tk.k === 'ws') { out.push(tk.s); continue; }
      if (tk.k === 'value' || tk.k === 'timeOfDay') {
        out.push(`<span class="tk-${tk.k === 'value' ? 'value' : 'time'}">${escapeHtml(tk.s)}</span>`);
        prevIn = false;
        prevWasNumber = true;
        continue;
      }
      if (tk.k === 'word') {
        const w = tk.w;
        const nextNonWs = tokens.slice(p + 1).find((t) => t.k !== 'ws');
        if (prevWasNumber && (UNITS[w] || w in CURRENCY_WORDS || Object.prototype.hasOwnProperty.call(USD_PER, w.toUpperCase()))) {
          const cls = UNITS[w] && UNITS[w].dim === 'time' ? 'unit' : (UNITS[w] ? 'unit' : 'value');
          out.push(`<span class="tk-${cls}">${escapeHtml(tk.s)}</span>`);
          prevWasNumber = false;
          prevIn = false;
          continue;
        }
        prevWasNumber = false;
        if (w === 'in' || w === 'and' || w === 'times' || w === 'to' || w === 'at' || w === 'until' || w === 'days') {
          out.push(`<span class="tk-muted">${escapeHtml(tk.s)}</span>`);
          prevIn = (w === 'in');
          continue;
        }
        if (prevIn) {
          const up = w.toUpperCase();
          if (w in CURRENCY_WORDS || Object.prototype.hasOwnProperty.call(USD_PER, up)) {
            out.push(`<span class="tk-value">${escapeHtml(tk.s)}</span>`);
          } else if (UNITS[w]) {
            out.push(`<span class="tk-unit">${escapeHtml(tk.s)}</span>`);
          } else {
            out.push(escapeHtml(tk.s));
          }
          prevIn = false;
          continue;
        }
        if (definedNames.has(w)) {
          out.push(`<span class="tk-name">${escapeHtml(tk.s)}</span>`);
          prevIn = false;
          continue;
        }
        out.push(escapeHtml(tk.s));
        prevIn = false;
        continue;
      }
      out.push(`<span class="tk-muted">${escapeHtml(tk.s)}</span>`);
      prevIn = false;
      prevWasNumber = false;
    }
    return out.join('') + tail;
  }

  window.SolvrCalculator = { evaluateSheet, definedNamesFromLines, highlightLine, escapeHtml };
})();
