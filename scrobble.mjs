import { execFile } from 'node:child_process';
import { createHash } from 'node:crypto';
import { appendFileSync, existsSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { setDefaultAutoSelectFamilyAttemptTimeout } from 'node:net';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { Writable } from 'node:stream';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

setDefaultAutoSelectFamilyAttemptTimeout(3000);
const run = promisify(execFile);
const HOME = process.env.SCROBBLER_DATA || join(homedir(), '.cache/scrobbler');
const ENV = join(HOME, '.env');
if (existsSync(ENV)) process.loadEnvFile(ENV);
const STATE = join(HOME, 'state.json');
const LOG = join(HOME, 'plays.jsonl');
const LISTS = join(HOME, 'lists.jsonl');
const GUESSES = join(HOME, 'guesses.jsonl');
const STATUS = join(HOME, 'status.json');
const PID = join(HOME, 'watch.pid');
const LOGIN = process.env.SCROBBLER_LOGIN || join(homedir(), 'Library/Application Support/aScrobble/credentials.json');
const APPLE = join(HOME, 'apple.json');
const SESSION = join(HOME, 'lastfm.json');
const API = process.env.LASTFM_API || 'https://ws.audioscrobbler.com/2.0/';
const saved = existsSync(SESSION) ? JSON.parse(readFileSync(SESSION, 'utf8')) : null;
const account = saved?.session ? saved : null;
const USER = process.env.LASTFM_USER || saved?.name || '';
const KEY = process.env.LASTFM_KEY || saved?.key || '';
const HELPER = process.env.SCROBBLER_HELPER || '';
const BACKUP = process.env.SCROBBLER_BACKUP === '1';
const BEAT = join(HOME, 'awake');
const QUIET = 90e3;
const SSH = ['-o', 'BatchMode=yes', '-o', 'ConnectTimeout=6', '-o', 'ServerAliveInterval=5', '-o', 'ServerAliveCountMax=2', '-o', 'ControlMaster=auto', '-o', `ControlPath=${HOME}/ssh`, '-o', 'ControlPersist=90'];
const EVERY = 15;
const MIN = 60e3;
const DAY = 864e5;
const HOUR = 36e5;

const paint = (n, s) => process.stdout.isTTY ? `\x1b[${n}m${s}\x1b[0m` : s;
const dim = s => paint(2, s);
const bold = s => paint(1, s);
const clock = t => new Date(t).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' });
const length = ms => `${Math.floor(ms / MIN)}:${String(Math.floor(ms / 1000) % 60).padStart(2, '0')}`;

export const plain = s => String(s ?? '').normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase()
  .replace(/[([](feat|ft|with)\.? [^)\]]*[)\]]/g, '').replace(/&/g, 'and').replace(/[^\p{L}\p{N}]+/gu, '');
export const same = (a, b) => {
  if (plain(a.name) !== plain(b.name)) return false;
  const x = plain(a.artist), y = plain(b.artist);
  return x === y || (Math.min(x.length, y.length) > 2 && (x.startsWith(y) || y.startsWith(x)));
};

const MUSIC = `function run(argv) {
  const app = Application('Music');
  const out = { now: null, tracks: [] };
  const state = app.playerState();
  if (state !== 'stopped') try {
    const t = app.currentTrack;
    out.now = { state, name: t.name(), artist: t.artist(), album: t.album(), ms: t.duration() * 1000, at: app.playerPosition() * 1000 };
  } catch (e) {}
  const q = app.libraryPlaylists[0].tracks.whose({ playedDate: { _greaterThan: new Date(Number(argv[0])) } });
  const id = q.persistentID(), name = q.name(), artist = q.artist(), album = q.album(), ms = q.duration(), end = q.playedDate(), count = q.playedCount();
  out.tracks = id.map((v, i) => ({ id: v, name: name[i], artist: artist[i], album: album[i], ms: ms[i] * 1000, end: end[i].getTime(), count: count[i] }));
  // Each column above is its own request to Music. If a song finishes in between, the columns stop lining up
  // and songs get each other's play counts, so read the ones that matter again and make sure nothing moved.
  out.steady = [q.persistentID(), q.playedCount(), q.persistentID()].every((v, i) => String(v) === String(i === 1 ? count : id))
    && [name, artist, album, ms, end, count].every(v => v.length === id.length);
  return JSON.stringify(out);
}`;

async function ask(url, options = {}) {
  for (let i = 0; ; i++) {
    try { return await fetch(url, { ...options, signal: AbortSignal.timeout(10e3) }); } catch (e) {
      if (i === 2) throw Error(`no connection (${e.cause?.code || e.name})`);
      await new Promise(r => setTimeout(r, 1500));
    }
  }
}

async function readMac(since) {
  try { await run('pgrep', ['-x', 'Music']); } catch { return null; }
  for (let i = 0; i < 3; i++) {
    const { stdout } = await run('osascript', ['-l', 'JavaScript', '-e', MUSIC, String(since)], { timeout: 40e3, maxBuffer: 1 << 25 });
    const read = JSON.parse(stdout);
    if (read.steady) return read;
  }
  return null;
}

// Second guard against a bad reading: many songs jumping by several plays at once isn't listening.
export const looksWrong = (tracks, counts) => tracks.filter(t => t.count - (counts[t.id] ?? t.count) > 2).length > 5;

const hasApple = () => existsSync(APPLE) || existsSync(LOGIN);

function appleLogin() {
  if (existsSync(APPLE)) return JSON.parse(readFileSync(APPLE, 'utf8'));
  if (!existsSync(LOGIN)) throw Error('Apple Music is not signed in');
  return JSON.parse(JSON.parse(readFileSync(LOGIN, 'utf8'))['apple-tokens']);
}

async function readApple(type, offset = 0, login = appleLogin()) {
  const r = await ask(`https://api.music.apple.com/v1/me/recent/played/tracks?limit=30&offset=${offset}&types=${type}`, {
    headers: { Authorization: `Bearer ${login.developer_token}`, 'Music-User-Token': login.music_user_token, Origin: 'https://music.apple.com' },
  });
  if (r.status === 401 || r.status === 403) throw Error('Apple Music login has run out');
  if (!r.ok) throw Error(`Apple Music answered ${r.status}`);
  return (await r.json()).data.map(({ id, attributes: a }) => ({
    id, name: a.name, artist: a.artistName, album: a.albumName, ms: a.durationInMillis,
    art: a.artwork?.url.replace('{w}x{h}', '600x600'), genres: a.genreNames, url: a.url,
  }));
}

async function readHelper(file = 'plays.jsonl', lines = 500) {
  for (let i = 0; ; i++) {
    try {
      const { stdout } = await run('ssh', [...SSH, HELPER, `docker exec scrobbler tail -n ${lines} /data/${file}`], { timeout: 12e3, maxBuffer: 1 << 25 });
      return stdout.trim().split('\n').filter(Boolean).map(l => JSON.parse(l));
    } catch {
      if (i === 2) throw Error('could not reach the other computer to catch up');
      await new Promise(r => setTimeout(r, 2000));
    }
  }
}

const awake = { from: 0, checked: 0 };
function tellHelper() {
  const now = Date.now();
  if (!awake.from || now - awake.checked > 60e3) return;
  run('ssh', [...SSH, HELPER, `docker exec scrobbler sh -c "echo ${awake.from} ${now} > /data/awake"`], { timeout: 15e3 }).then(() => { awake.heard = Date.now(); }, () => {});
}

function readBeat() {
  try {
    const [from, at] = readFileSync(BEAT, 'utf8').trim().split(' ').map(Number);
    return from && at ? { from, at } : null;
  } catch { return null; }
}

export function takeOver(queue, beat, now) {
  const ready = [], keep = [];
  for (const p of queue) {
    if (beat && beat.from <= p.at && beat.at >= p.decided + 3 * MIN) continue;
    if (now - p.decided > 13 * DAY) continue;
    (now - (beat?.at ?? 0) > QUIET ? ready : keep).push(p);
  }
  return { ready, keep };
}

async function readLastfm(from) {
  if (!USER || !KEY) return [];
  const out = [];
  for (let page = 1, pages = 1; page <= pages && page <= 10; page++) {
    const q = new URLSearchParams({ method: 'user.getrecenttracks', user: USER, api_key: KEY, format: 'json', limit: 200, page, from: Math.floor(from / 1000) });
    const r = await ask(`${API}?${q}`);
    if (!r.ok) throw Error(`Last.fm answered ${r.status}`);
    const { recenttracks: j } = await r.json();
    pages = Number(j['@attr'].totalPages);
    for (const t of [j.track].flat()) if (t?.date) out.push({ name: t.name, artist: t.artist['#text'], at: t.date.uts * 1000 });
  }
  return out;
}

export function mixHistory(sent, events) {
  const left = [...sent];
  const mine = events.filter(e => e.at ?? e.seen).map(e => {
    const i = left.findIndex(t => same(t, e) && Math.abs(t.at - (e.at ?? e.seen)) < 10 * MIN);
    const match = i < 0 ? null : left.splice(i, 1)[0];
    return { name: e.name, artist: e.artist, art: e.art ?? match?.art, at: e.at ?? e.seen, verdict: match ? 'sent' : e.verdict };
  });
  return [...mine, ...left].sort((a, b) => b.at - a.at);
}

async function history(count) {
  if (!USER || !KEY) return mixHistory([], (load()?.events ?? []).filter(e => e.verdict !== 'library'));
  const q = new URLSearchParams({ method: 'user.getrecenttracks', user: USER, api_key: KEY, format: 'json', limit: Math.min(count, 200) });
  const r = await ask(`${API}?${q}`);
  if (!r.ok) throw Error(`Last.fm answered ${r.status}`);
  const { recenttracks: j } = await r.json();
  const state = load() ?? {};
  const sent = [j.track].flat().filter(t => t?.date).map(t => {
    const song = { name: t.name, artist: t.artist['#text'], at: t.date.uts * 1000, verdict: 'sent' };
    const image = t.image?.at(-1)?.['#text'];
    return { ...song, art: state.art?.[cover(song)] ?? (image && !image.includes('2a96cbd8b46e442fc41c2b86b821562f') ? image : undefined) };
  });
  const oldest = sent.at(-1)?.at ?? 0;
  return mixHistory(sent, (state.events ?? []).filter(e => e.verdict !== 'library' && (e.at ?? e.seen) >= oldest).map(e => ({ ...e, art: e.art ?? state.art?.[cover(e)] })));
}

export function sign(params, secret) {
  const text = Object.keys(params).sort().map(k => k + params[k]).join('') + secret;
  return createHash('md5').update(text, 'utf8').digest('hex');
}

async function callLastfm(method, params, { key, secret, session }) {
  const all = Object.fromEntries(Object.entries({ ...params, method, api_key: key, ...(session && { sk: session }) }).filter(([, v]) => v != null && v !== '').map(([k, v]) => [k, String(v)]));
  const r = await ask(API, { method: 'POST', body: new URLSearchParams({ ...all, api_sig: sign(all, secret), format: 'json' }) });
  const j = await r.json().catch(() => { throw Error(`Last.fm answered ${r.status}`); });
  if (j.error) throw Object.assign(Error(`Last.fm: ${j.message}`), { code: j.error });
  if (!r.ok) throw Error(`Last.fm answered ${r.status}`);
  return j;
}

const details = p => ({ artist: p.artist, track: p.name, album: p.album, duration: Math.round(p.ms / 1000) });

async function send(p) {
  try {
    const { scrobbles } = await callLastfm('track.scrobble', { ...details(p), timestamp: Math.floor(p.at / 1000) }, account);
    if (Number(scrobbles['@attr'].accepted)) return 'sent';
    p.reason = scrobbles.scrobble?.ignoredMessage?.['#text'] || 'no reason given';
    return 'refused';
  } catch (e) {
    if (e.code !== 6 && e.code !== 7) throw e;
    p.reason = e.message;
    return 'refused';
  }
}

async function isLoved(track, artist) {
  const r = await ask(`${API}?${new URLSearchParams({ method: 'track.getInfo', username: USER, track, artist, autocorrect: 1, api_key: KEY, format: 'json' })}`);
  const j = await r.json();
  if (j.error && j.error !== 6) throw Error(`Last.fm: ${j.message}`);
  return j.track?.userloved === '1';
}

async function playCounts(track, artist) {
  if (!USER || !KEY) return {};
  const get = async params => {
    const r = await ask(`${API}?${new URLSearchParams({ username: USER, autocorrect: 1, api_key: KEY, format: 'json', ...params })}`);
    const j = await r.json();
    if (j.error && j.error !== 6) throw Error(`Last.fm: ${j.message}`);
    return j;
  };
  const [song, by] = await Promise.all([get({ method: 'track.getInfo', track, artist }), get({ method: 'artist.getInfo', artist })]);
  const count = v => v == null || v === '' ? undefined : Number(v);
  return { song: count(song.track?.userplaycount), artist: count(by.artist?.stats?.userplaycount) };
}

async function signIn() {
  let hidden = false;
  const output = new Writable({ write(chunk, _, next) { if (!hidden) process.stdout.write(chunk); next(); } });
  const input = createInterface({ input: process.stdin, output, terminal: process.stdin.isTTY });
  input.on('SIGINT', () => process.exit(130));
  const lines = input[Symbol.asyncIterator]();
  const answer = async (text, secret) => {
    process.stdout.write(text);
    hidden = !!secret;
    const { value } = await lines.next();
    hidden = false;
    if (secret) process.stdout.write('\n');
    return (value ?? '').trim();
  };
  const code = async (text, secret, fallback) => {
    for (let i = 0; i < 5; i++) {
      const typed = (await answer(text, secret)).replace(/\x1b\[20[01]~|\s/g, '') || fallback || '';
      if (/^[a-f0-9]{32}$/i.test(typed)) return typed;
      console.log(typed ? `That was ${typed.length} characters${typed.length === 32 ? ', but some are not 0-9 or a-f' : ', it should be 32'}. Try again.` : 'Nothing came through. Copy it again, then paste it here.');
    }
    throw Error('Nothing was saved.');
  };
  const { LASTFM_KEY = '', LASTFM_SECRET = '' } = process.env;
  const ready = [LASTFM_KEY, LASTFM_SECRET].every(v => /^[a-f0-9]{32}$/i.test(v.trim())) && LASTFM_KEY.trim() !== LASTFM_SECRET.trim();
  if (ready) console.log('Using the API key and secret from your .env file.');
  else if (LASTFM_SECRET) console.log('The API key or secret in your .env file does not look right, so type them here instead.');
  const key = ready ? LASTFM_KEY.trim() : await code('API key (press Return to use the one from your listening page): ', false, KEY);
  const askSecret = async () => {
    for (;;) {
      const typed = await code('Shared secret (hidden, so nothing shows when you paste): ', true);
      if (typed.toLowerCase() !== key.toLowerCase()) return typed;
      console.log('That was the API key. The shared secret is the other one, just below it.');
    }
  };
  let secret = ready ? LASTFM_SECRET.trim() : await askSecret();
  const { token } = await callLastfm('auth.getToken', {}, { key, secret });
  const page = `https://www.last.fm/api/auth/?api_key=${key}&token=${token}`;
  console.log(`\nApprove it in your browser:\n${page}\n`);
  if (process.stdin.isTTY && process.platform === 'darwin') await run('open', [page]).catch(() => {});
  await answer('Press Return here once you have approved it. ');
  let session;
  for (let i = 0; !session; i++) {
    try { ({ session } = await callLastfm('auth.getSession', { token }, { key, secret })); } catch (e) {
      if (i === 4 || (e.code !== 13 && e.code !== 14)) throw e;
      if (e.code === 14) { await answer('Last.fm says it is not approved yet. Approve it in the browser, then press Return. '); continue; }
      console.log(`That secret does not go with the API key ending in ${key.slice(-4)}. Copy the secret listed with that key.`);
      secret = await askSecret();
    }
  }
  writeFileSync(`${SESSION}.tmp`, JSON.stringify({ key, secret, session: session.key, name: session.name }), { mode: 0o600 });
  renameSync(`${SESSION}.tmp`, SESSION);
  console.log(`Signed in as ${session.name}. Songs will be sent to Last.fm the next time you start the scrobbler.`);
  input.close();
}

function keep(file, value) {
  writeFileSync(`${file}.tmp`, JSON.stringify(value), { mode: 0o600 });
  renameSync(`${file}.tmp`, file);
}

function appKeys() {
  const key = (process.env.LASTFM_KEY || saved?.key || '').trim(), secret = (process.env.LASTFM_SECRET || saved?.secret || '').trim();
  return [key, secret].every(v => /^[a-f0-9]{32}$/i.test(v)) ? { key, secret } : null;
}

async function saveKeys() {
  let text = '';
  for await (const chunk of process.stdin) text += chunk;
  const { key, secret } = JSON.parse(text);
  if (![key, secret].every(v => /^[a-f0-9]{32}$/i.test(v ?? '')) || key === secret) throw Error('Nothing was saved.');
  keep(SESSION, { key, secret });
}

async function connect() {
  const keys = appKeys();
  if (!keys) return { needs: 'keys' };
  const { token } = await callLastfm('auth.getToken', {}, keys);
  return { token, page: `https://www.last.fm/api/auth/?api_key=${keys.key}&token=${token}` };
}

async function finishConnect(token) {
  const keys = appKeys();
  try {
    const { session } = await callLastfm('auth.getSession', { token }, keys);
    keep(SESSION, { ...keys, session: session.key, name: session.name });
    return 'done';
  } catch (e) {
    if (e.code === 14) return 'waiting';
    throw e;
  }
}

async function saveApple() {
  let text = '';
  for await (const chunk of process.stdin) text += chunk;
  const { developer_token, music_user_token } = JSON.parse(text);
  if (!developer_token || !music_user_token) throw Error('Nothing was saved.');
  await readApple('songs', 0, { developer_token, music_user_token });
  keep(APPLE, { developer_token, music_user_token, saved: Date.now() });
}

function signIns() {
  const problem = lastError['Apple Music'];
  const apple = !hasApple() ? 'missing' : /run out/.test(problem ?? '') ? 'expired' : problem ? 'trouble' : 'ok';
  return { apple, ownApple: existsSync(APPLE), lastfm: account?.name, helper: HELPER ? Date.now() - (awake.heard ?? 0) < 5 * MIN : undefined };
}

async function readTotals() {
  if (!USER || !KEY) return null;
  const midnight = new Date().setHours(0, 0, 0, 0) / 1000;
  const get = async params => {
    const r = await ask(`${API}?${new URLSearchParams({ user: USER, api_key: KEY, format: 'json', ...params })}`);
    if (!r.ok) throw Error(`Last.fm answered ${r.status}`);
    return r.json();
  };
  const [last, today, all] = await Promise.all([get({ method: 'user.getrecenttracks', limit: 1 }), get({ method: 'user.getrecenttracks', limit: 1, from: midnight }), get({ method: 'user.getinfo' })]);
  const lastAt = Math.max(0, ...[last.recenttracks.track].flat().filter(t => t?.date).map(t => t.date.uts * 1000));
  return { lastAt, today: Number(today.recenttracks['@attr'].total), total: Number(all.user.playcount), photo: all.user.image?.at(-1)?.['#text'] || undefined };
}

export function usualGap(times) {
  const t = [...times].sort((a, b) => a - b);
  if (t.length < 50) return null;
  const days = Math.max(3, Math.round((t.at(-1) - t[0]) / DAY));
  const gaps = t.slice(1).map((v, i) => v - t[i]).sort((a, b) => b - a).slice(0, days);
  return Math.max(8 * HOUR, gaps[Math.floor(gaps.length * 0.1)]);
}

const hours = ms => `${Math.round(ms / HOUR)} hours`;

export function findAlerts(state, now, errors, heard) {
  const day = new Date(now).toDateString(), out = [];
  if (/run out/.test(errors['Apple Music'] ?? '')) out.push({ id: `apple ${day}`, title: 'Apple Music needs you to sign in again', text: 'Songs from your phone are not being scrobbled until you do.' });
  const stuck = (state.unchecked ?? []).filter(p => now - p.at - p.ms > 45 * MIN).length;
  if (stuck && now - (state.sendOk ?? now) > 30 * MIN) out.push({ id: `stuck ${day}`, title: 'Songs are not reaching Last.fm', text: `${stuck} ${stuck === 1 ? 'song is' : 'songs are'} waiting. They are saved and will be sent when it works again.` });
  if (heard && now - heard > HOUR) out.push({ id: `backup ${day}`, title: 'The backup computer is not answering', text: 'Songs played while this Mac is off will not be scrobbled.' });
  const last = state.totals?.lastAt, usual = state.usual?.ms;
  if (last && usual && now - state.totals.at < 10 * MIN && now - last > usual + HOUR) out.push({ id: `quiet ${last}`, title: `No scrobbles for ${hours(now - last)}`, text: 'That is longer than usual for you. If you have been listening, something may be wrong.' });
  if (state.guess?.text) out.push({ id: `guess ${state.guess.day}`, title: 'Offline guessing test', text: state.guess.text });
  return out;
}

export function scoreGuess(songs, plays, from, to) {
  const real = plays.filter(p => p.at > from - 10 * MIN && p.at < to + MIN);
  let right = 0, skips = 0;
  const seen = [];
  for (const g of songs) {
    if (seen.some(o => same(o, g))) continue;
    seen.push(g);
    const i = real.findIndex(p => same(p, g));
    if (i < 0) skips++; else { right++; real.splice(i, 1); }
  }
  return { right, skips, missed: real.filter(p => p.at >= from && seen.some(g => same(g, p))).length, fits: seen.reduce((n, g) => n + g.ms, 0) <= (to - from) * 1.05 };
}

export function windows(events, size) {
  const groups = new Map();
  for (const e of events) if (e.live && e.songs?.length) {
    const k = Math.floor(e.at / size);
    groups.set(k, [...(groups.get(k) ?? []), ...e.songs]);
  }
  return [...groups].map(([k, songs]) => ({ from: k * size, to: (k + 1) * size, songs }));
}

async function guessGap(gap) {
  const pages = await Promise.all([0, 30, 60, 90, 120, 150, 180, 210].map(o => readApple('songs,library-songs', o).catch(() => [])));
  const deep = pages.flat();
  const fresh = new Set(['recent', 'library'].flatMap(key => {
    const lib = key === 'library';
    return (fromRecent(deep.filter(t => t.id.startsWith('i.') === lib), gap.lists[key]?.filter(id => id.startsWith('i.') === lib), 150) ?? []).map(t => t.id);
  }));
  const songs = deep.filter(t => fresh.has(t.id)).map(({ id, name, artist, ms }) => ({ id, name, artist, ms }));
  appendFileSync(GUESSES, JSON.stringify({ from: gap.closed, to: gap.to, songs }) + '\n');
}

async function guessReport() {
  const [plays, events] = await Promise.all([readHelper('plays.jsonl', 3000), readHelper('lists.jsonl', 6000)]);
  const now = Date.now(), add = list => list.reduce((t, r) => ({ right: t.right + r.right, skips: t.skips + r.skips, missed: t.missed + r.missed }), { right: 0, skips: 0, missed: 0 });
  const real = existsSync(GUESSES) ? readFileSync(GUESSES, 'utf8').trim().split('\n').filter(Boolean).map(l => JSON.parse(l)).filter(g => now - g.to > 20 * MIN) : [];
  const sets = { 'Real times this Mac was off': real, 'Pretend 1 hour gaps': windows(events, HOUR), 'Pretend 4 hour gaps': windows(events, 4 * HOUR) };
  return Object.entries(sets).map(([name, list]) => {
    const scored = list.filter(g => now - g.to > 20 * MIN && g.songs.length).map(g => scoreGuess(g.songs, plays, g.from, g.to));
    const t = add(scored), all = t.right + t.skips + t.missed, tight = add(scored.filter(r => r.fits)), some = tight.right + tight.skips + tight.missed;
    return { name, gaps: scored.length, ...t, all, percent: all ? Math.round(100 * t.right / all) : null, fitPercent: some ? Math.round(100 * tight.right / some) : null };
  });
}

export function fromLibrary(tracks, counts) {
  const plays = [];
  for (const t of tracks) {
    const extra = t.count - (counts[t.id] ?? t.count - 1);
    for (let i = Math.min(extra, 20) - 1; i >= 0; i--) {
      plays.push({ ...t, at: t.end - t.ms * (i + 1), exact: i === 0, from: 'library' });
    }
  }
  return plays.sort((a, b) => a.at - b.at);
}

export function fromRecent(list, before, most = 20) {
  if (!before?.length) return [];
  const ids = list.map(t => t.id);
  for (let n = 0; n <= most; n++) {
    const moved = new Set(ids.slice(0, n));
    const rest = before.filter(id => !moved.has(id));
    if ([before, rest].some(b => b.length >= 5 && b.slice(0, 5).every((id, i) => ids[n + i] === id))) return list.slice(0, n);
  }
  return null;
}

export function dropFinished(added, list, heads, now) {
  if (!heads) return added;
  return added.filter((t, i) => {
    if (list.filter(o => o.id === t.id).length > 1) return true;
    if (t.id === heads.current) return added.length === 1;
    return !(i === 0 && t.id === heads.previous && now - heads.seen < MIN);
  });
}

export function markFinished(ids, held, skipped) {
  for (const p of held) if (ids.includes(p.id)) p.finished = true;
  return skipped.filter(p => ids.includes(p.id));
}

export function passedOver(older, live, gap) {
  return older.map(p => ({ ...p, verdict: live && p.ms > gap ? 'skipped' : 'unsure' })).reverse();
}

const nearest = (list, p, off) => {
  let best = -1;
  list.forEach((o, i) => {
    const d = off(o);
    if (same(o, p) && d >= -5 * MIN && d <= 30 * MIN && (best < 0 || Math.abs(d) < Math.abs(off(list[best])))) best = i;
  });
  return best < 0 ? null : list.splice(best, 1)[0];
};

export function fromMac(state, plays) {
  state.phone ??= [];
  state.macPlays ??= [];
  return plays.filter(p => {
    const twin = nearest(state.phone, p, o => p.at - o.at);
    if (!twin) state.macPlays.push({ name: p.name, artist: p.artist, at: p.at });
    return !twin?.sent;
  });
}

export function fromPhone(state, p, now) {
  if (nearest(state.macPlays ??= [], p, o => o.at - p.seen)) return 'counted';
  if (p.verdict === 'played') (state.phone ??= []).push({ ...p, due: now + 2 * MIN });
  return p.verdict;
}

export function openGap(state, now) {
  if (!state.checked || now - state.checked < 3 * MIN) return;
  const from = Math.min(state.gap?.from ?? Infinity, state.checked, ...(state.held ?? []).map(p => p.seen));
  state.gap = { closed: state.checked, lists: { recent: state.recent, library: state.library }, from: from - 30e3, to: now, until: now + 30 * MIN, next: now, taken: state.gap?.taken ?? [] };
  for (const p of state.held ?? []) p.missed = true;
}

export function catchUp(state, plays, now) {
  let count = 0;
  for (const p of plays) {
    if (p.at < state.gap.from || p.at > state.gap.to + 20e3 || state.gap.taken.includes(p.at)) continue;
    state.gap.taken.push(p.at);
    if ((state.sentPlays ?? []).some(o => same(o, p) && Math.abs(o.at - p.at) < 10 * MIN)) continue;
    if (fromPhone(state, { ...p, seen: p.at, exact: false, from: 'helper', verdict: 'played' }, now) === 'played') count++;
  }
  return count;
}

export function overdue(state, now, macOpen) {
  const out = [];
  for (const p of state.phone ?? []) {
    if (p.sent || (macOpen && now < p.due)) continue;
    p.sent = true;
    const { due, sent, ...play } = p;
    out.push(play);
  }
  state.phone = (state.phone ?? []).filter(p => now - p.at < 15 * DAY);
  state.macPlays = (state.macPlays ?? []).filter(p => now - p.at < 15 * DAY);
  return out;
}

export function settle(held, now) {
  const done = [], keep = [];
  held.sort((a, b) => a.seen - b.seen);
  for (const p of held) {
    const next = held.find(o => o.seen > p.seen);
    const need = Math.min(p.ms * 0.4, 4 * MIN);
    const most = p.macMax == null ? Infinity : p.macMax + 20e3;
    if (p.finished) done.push({ ...p, verdict: 'played' });
    else if (next) {
      const heard = Math.min(most, (next.live ? next.seen : next.prev ?? 0) - p.seen);
      const verdict = p.twin ? 'unsure' : heard >= need ? 'played' : p.live && Math.min(most, next.seen - p.seen) < need ? 'skipped' : 'unsure';
      done.push({ ...p, verdict });
    } else if (now - p.seen >= p.ms + MIN && !p.onMac) done.push({ ...p, verdict: p.twin ? 'unsure' : most < need ? 'skipped' : 'played' });
    else keep.push(p);
  }
  return { done, keep };
}

export function claim(play, scrobbles) {
  const slack = play.exact ? 6 * MIN : 45 * MIN;
  const gap = s => Math.min(Math.abs(s.at - play.at), Math.abs(s.at - play.at - play.ms));
  let best = -1;
  scrobbles.forEach((s, i) => {
    if (!s.used && gap(s) <= slack && same(s, play) && (best < 0 || gap(s) < gap(scrobbles[best]))) best = i;
  });
  if (best < 0) return false;
  return scrobbles[best].used = true;
}

const row = p => `${(p.exact ? '' : '~') + clock(p.at)}`.padStart(9) + `  ${bold(p.name)} ${dim('by')} ${p.artist}  ${dim(`${p.album} · ${length(p.ms)}`)}`;

const outcome = (result, p) => ({
  onLastfm: dim('already on Last.fm'),
  wouldSend: paint(32, 'would send'),
  sent: paint(32, 'sent'),
  refused: paint(31, `not accepted (${p.reason})`),
})[result];

async function alreadyRunning() {
  try {
    const pid = Number(readFileSync(PID, 'utf8'));
    if (pid && pid !== process.pid) {
      const { stdout } = await run('ps', ['-p', String(pid), '-o', 'command=']);
      if (stdout.includes('scrobble.mjs')) return true;
    }
  } catch {}
  writeFileSync(PID, String(process.pid));
  return false;
}

function load() {
  try { return JSON.parse(readFileSync(STATE, 'utf8')); } catch { return null; }
}
function save(state) {
  writeFileSync(`${STATE}.tmp`, JSON.stringify(state), { mode: 0o600 });
  renameSync(`${STATE}.tmp`, STATE);
}

const cover = p => `${plain(p.name)}|${plain(p.artist)}`;

function report(state, now) {
  const brief = ({ name, artist, album, art, url, ms, at, seen, verdict }) => ({ name, artist, album, art, url, ms, at, seen, verdict });
  const waiting = (state.phone ?? []).filter(p => !p.sent).map(p => ({ ...p, verdict: 'library' }));
  const current = state.current && now - state.current.seen < state.current.ms + 2 * MIN ? brief(state.current) : null;
  const problems = Object.entries(lastError).filter(([, e]) => e).map(([name, e]) => `${name}: ${e}`);
  writeFileSync(`${STATUS}.tmp`, JSON.stringify({ checked: now, practice: !account, user: USER, accounts: signIns(), today: state.totals?.today, total: state.totals?.total, photo: state.totals?.photo, guess: state.guess?.text || undefined, alerts: findAlerts(state, now, lastError, awake.heard), current, problems, recent: [...waiting.reverse(), ...(state.events ?? []).filter(p => p.verdict !== 'library')].slice(0, 60).map(p => brief({ ...p, art: p.art ?? state.art?.[cover(p)] })) }));
  renameSync(`${STATUS}.tmp`, STATUS);
}

let watching = false;
let lastLine = '';
let lastError = {};
const attempt = async (name, fn) => {
  try { const v = await fn(); lastError[name] = ''; return v; } catch (e) {
    if (lastError[name] !== e.message) console.log(dim(`${name}: ${e.message}`));
    lastError[name] = e.message;
    return null;
  }
};

const forget = name => { lastError[name] = ''; return null; };

async function check() {
  const now = Date.now();
  const state = load() ?? { counts: {}, recent: [], held: [], since: now, first: true };
  const [mac, songs, library] = await Promise.all([
    attempt('Music app', () => readMac(state.first ? now - 3 * DAY : state.since - 3 * DAY)),
    hasApple() ? attempt('Apple Music', () => readApple('songs')) : forget('Apple Music'),
    hasApple() ? attempt('Apple Music library', () => readApple('library-songs')) : forget('Apple Music library'),
  ]);
  let fresh = state.unchecked ?? [];
  if (HELPER) {
    awake.heard ??= now;
    if (!state.awake || now - (state.checked ?? 0) > 3 * MIN) {
      state.awake = now;
      state.sendOk = now;
      awake.heard = now;
    }
    openGap(state, now);
  }
  const beat = BACKUP ? readBeat() : null;
  const sending = account && (!BACKUP || now - (beat?.at ?? 0) > QUIET);
  let playing = null;

  if (mac) {
    const wrong = looksWrong(mac.tracks, state.counts);
    if (wrong) console.log(dim('Play counts jumped for many songs at once, so none of those were sent.'));
    if (state.macReady && !wrong) fresh.push(...fromMac(state, fromLibrary(mac.tracks.filter(t => t.id in state.counts || t.end > state.since - 10 * MIN), state.counts)));
    for (const t of mac.tracks) state.counts[t.id] = t.count;
    state.macReady = true;
    state.since = now;
    const line = mac.now?.state === 'playing' ? `${mac.now.name}|${mac.now.artist}` : '';
    if (line && line !== lastLine) playing = mac.now;
    if (line && line !== lastLine) console.log(`${paint(33, '  playing')}  ${bold(mac.now.name)} ${dim('by')} ${mac.now.artist}  ${dim(`${mac.now.album} · ${length(mac.now.at)} of ${length(mac.now.ms)}`)}`);
    lastLine = line;
  }

  if (state.gap && !state.gap.guessed && !BACKUP) {
    state.gap.guessed = true;
    await guessGap(state.gap).catch(() => {});
  }
  if (state.gap && now > state.gap.until) delete state.gap;
  if (state.gap && now >= state.gap.next) {
    const plays = await attempt('Catching up', readHelper);
    state.gap.next = now + 2 * MIN;
    if (plays) {
      state.gap.ok = true;
      const count = catchUp(state, plays, now);
      if (count) console.log(dim(`Caught up: ${count} ${count === 1 ? 'song' : 'songs'} played while this computer was off.`));
    }
  }

  const arrived = [];
  const passed = [];
  for (const [key, list] of [['recent', songs], ['library', library]]) {
    if (!list?.length) continue;
    const added = fromRecent(list, state[key]?.filter(id => id.startsWith('i.') === (key === 'library')));
    state.misses ??= {};
    state.synced ??= {};
    if (!added && !state.misses[key]) console.log(dim(`Apple's ${key === 'library' ? 'library' : 'streaming'} history changed, catching up. Songs in the next minute or two may be missed.`));
    if (added || (state.misses[key] = (state.misses[key] ?? 0) + 1) >= 3) {
      state[key] = list.map(t => t.id);
      state.misses[key] = 0;
    }
    if (!added) continue;
    const prev = state.synced[key] ?? state.checked ?? 0;
    const live = now - prev < 90e3;
    state.synced[key] = now;
    state.heads ??= {};
    const heads = state.heads[key];
    const started = dropFinished(added, list, heads, now);
    const ended = added.filter(t => !started.includes(t)).map(t => t.id);
    const rescued = markFinished(ended, state.held, state.skipped ?? []);
    state.skipped = (state.skipped ?? []).filter(p => !rescued.includes(p));
    passed.push(...rescued.map(p => ({ ...p, verdict: 'played' })));
    if (added.length) appendFileSync(LISTS, JSON.stringify({ at: now, key, live, added: added.map(t => t.name), started: started.map(t => t.name), songs: started.map(({ id, name, artist, ms }) => ({ id, name, artist, ms })) }) + '\n');
    if (started.length) state.heads[key] = { current: started[0].id, previous: started[1]?.id ?? heads?.current, seen: now };
    const [newest, ...older] = started.map(t => ({ ...t, seen: now, at: now, prev, live, missed: !live, exact: false, from: key }));
    if (newest) arrived.push(newest);
    passed.push(...passedOver(older, live, now - (heads?.seen ?? prev)));
  }
  if (arrived.length > 1) for (const p of arrived) p.twin = true;
  state.held.push(...arrived);

  for (const p of state.held) {
    p.onMac = !!mac?.now && same(mac.now, p);
    if (p.onMac) p.macMax = Math.max(p.macMax ?? 0, mac.now.at);
  }
  if (!songs || !library) for (const p of state.held) p.onMac = true;
  const { done, keep } = settle(state.held, now);
  state.held = keep;
  state.skipped = [...(state.skipped ?? []), ...done.filter(p => p.verdict !== 'played')].filter(p => now - p.seen < 10 * MIN);
  state.art ??= {};
  for (const t of [...(songs ?? []), ...(library ?? [])]) if (t.art) { delete state.art[cover(t)]; state.art[cover(t)] = t.art; }
  state.art = Object.fromEntries(Object.entries(state.art).slice(-300));
  const note = (p, verdict) => { state.events = [{ ...p, art: p.art ?? state.art[cover(p)], verdict }, ...(state.events ?? [])].slice(0, 200); };
  if (arrived.length) state.current = arrived[0];
  for (const p of [...done, ...passed].sort((a, b) => a.seen - b.seen)) {
    if (p.missed && state.gap?.ok) continue;
    if (p.from === 'library') {
      const verdict = fromPhone(state, p, now);
      if (verdict === 'counted') continue;
      if (verdict === 'played') {
        if (mac) console.log(paint(34, ' finished') + `  ${bold(p.name)} ${dim('by')} ${p.artist}  ${dim('waiting up to 2 minutes for the Music app to report it')}`);
        continue;
      }
    }
    if (p.verdict !== 'played') note(p, p.verdict);
    if (p.verdict === 'skipped') console.log(dim(`  skipped  ${p.name} by ${p.artist}`));
    else if (p.verdict === 'unsure') console.log(paint(35, ' not sure') + dim(`  ${p.name} by ${p.artist}, could be played or skipped`));
    else if (!fresh.some(f => same(f, p))) fresh.push(p);
  }
  fresh.push(...overdue(state, now, !!mac));
  for (const t of arrived) {
    if (now - t.prev < 15 * MIN && !(mac?.now && same(mac.now, t))) console.log(`${paint(36, ' on phone')}  ${bold(t.name)} ${dim('by')} ${t.artist}  ${dim(`${t.album} · started about ${clock(now)}`)}`);
  }
  const latest = arrived.at(-1);
  if (latest?.live && mac?.now?.state !== 'playing') playing = latest;
  if (BACKUP) {
    const c = state.current;
    playing = sending && c?.live && now - c.seen < c.ms && state.announced !== c.seen ? c : null;
    if (playing) state.announced = c.seen;
  }
  if (sending && playing) await attempt('Last.fm now playing', () => callLastfm('track.updateNowPlaying', details(playing), account));
  fresh = fresh.filter(p => p.ms > 30e3);

  if (fresh.length) {
    const scrobbles = await attempt('Last.fm', () => readLastfm(Math.min(...fresh.map(p => p.at)) - 60 * MIN));
    state.sent = (state.sent ?? []).filter(t => now - t < 15 * DAY);
    const others = scrobbles?.filter(s => !state.sent.includes(s.at));
    const left = [];
    for (const p of fresh.sort((a, b) => a.at - b.at)) {
      if (!scrobbles || left.length) { left.push(p); continue; }
      let result = claim(p, others) ? 'onLastfm' : 'wouldSend';
      if (result === 'wouldSend' && account && BACKUP) state.backup = [...(state.backup ?? []), { ...p, decided: now }];
      else if (result === 'wouldSend' && account) {
        result = await attempt('Sending', () => send(p));
        if (!result) { left.push(p); continue; }
        if (result === 'sent') {
          state.sent.push(Math.floor(p.at / 1000) * 1000);
          state.sentPlays = [...(state.sentPlays ?? []), { name: p.name, artist: p.artist, at: p.at }].slice(-300);
        }
      }
      console.log(`${row(p)}  ${outcome(result, p)}`);
      note(p, result);
      appendFileSync(LOG, JSON.stringify({ ...p, checked: now, result, onLastfm: result === 'onLastfm' }) + '\n');
    }
    state.unchecked = left;
    if (!left.length) state.sendOk = now;
  }
  if (state.backup?.length) {
    const { ready, keep } = takeOver(state.backup, beat, now);
    const there = ready.length ? await attempt('Last.fm', () => readLastfm(Math.min(...ready.map(p => p.at)) - 60 * MIN)) : [];
    const others = there?.filter(t => !(state.sent ?? []).includes(t.at));
    for (const p of ready) {
      const result = !others ? null : claim(p, others) ? 'onLastfm' : await attempt('Sending', () => send(p));
      if (!result) { keep.push(p); continue; }
      if (result === 'sent') state.sent = [...(state.sent ?? []), Math.floor(p.at / 1000) * 1000];
      console.log(`${row(p)}  ${outcome(result, p)}${result === 'sent' ? dim(' by the backup') : ''}`);
      state.events = (state.events ?? []).filter(e => !(e.at === p.at && e.name === p.name));
      note(p, result);
    }
    state.backup = keep;
  }
  if (state.first) console.log(dim(`Ready. Checking every ${EVERY} seconds.`));
  if (!state.unchecked?.length) state.sendOk = now;
  if (!BACKUP && account && !(now - state.usual?.at < DAY)) {
    const from = now - 30 * DAY;
    const past = await readLastfm(from).catch(() => null);
    if (past) state.usual = { ms: usualGap(past.map(p => p.at)), at: now };
  }
  const day = new Date(now).toDateString();
  if (HELPER && watching && new Date(now).getHours() >= 11 && state.guess?.day !== day && !(now - state.guess?.tried < HOUR)) {
    state.guess = { ...state.guess, tried: now };
    const report = await guessReport().catch(() => null);
    const best = report?.find(r => r.all >= 10);
    if (report) state.guess = { day, tried: now, text: best ? `${best.percent}% right so far: ${best.right} of ${best.all} (${best.name.toLowerCase()}).` : '' };
  }
  delete state.first;
  if (fresh.length || !(now - state.totals?.at < 5 * MIN)) {
    const totals = await readTotals().catch(() => null);
    if (totals) state.totals = { ...totals, at: now };
  }
  state.checked = now;
  save(state);
  report(state, now);
  const first = !awake.checked;
  Object.assign(awake, { from: state.awake ?? 0, checked: Date.now() });
  if (first && HELPER && watching) tellHelper();
}

async function compare(hours) {
  const from = Date.now() - hours * 36e5;
  const [mac, scrobbles] = await Promise.all([readMac(from), readLastfm(from - 60 * MIN)]);
  if (!mac) return console.log('Open the Music app first.');
  const plays = mac.tracks.filter(t => t.ms > 30e3).map(t => ({ ...t, at: t.end - t.ms, exact: true })).sort((a, b) => a.at - b.at);
  const missing = plays.filter(p => !claim(p, scrobbles));
  const left = scrobbles.filter(s => !s.used && s.at > from);
  console.log(`Last ${hours} hours`);
  console.log(`  ${plays.length} library songs with a real play time, ${plays.length - missing.length} already on Last.fm at that time`);
  console.log(`  ${left.length} other scrobbles (songs outside your library, or earlier plays of the same song)`);
  if (missing.length) console.log('\nIn the Music app but not on Last.fm at that time:');
  for (const p of missing) console.log(row(p));
}

function log(count) {
  if (!existsSync(LOG)) return console.log('Nothing logged yet.');
  for (const l of readFileSync(LOG, 'utf8').trim().split('\n').slice(-count)) {
    const p = JSON.parse(l);
    console.log(`${row(p)}  ${outcome(p.result ?? (p.onLastfm ? 'onLastfm' : 'wouldSend'), p)}`);
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  mkdirSync(HOME, { recursive: true, mode: 0o700 });
  const [cmd = 'watch', n, by] = process.argv.slice(2);
  if (cmd === 'watch' && await alreadyRunning()) { console.log('The scrobbler is already running. Quit the Scrobbler app or the other Terminal copy first.'); process.exit(3); }
  if (cmd === 'watch') console.log(dim(account && BACKUP ? `Backup for ${account.name}: sends only while the other computer is off.` : account ? `Sending to Last.fm as ${account.name}.` : 'Practice mode: nothing is sent to Last.fm.'));
  if (cmd === 'login') await signIn().catch(e => { console.log(e.message); process.exit(1); });
  else if (cmd === 'guesses') for (const r of await guessReport()) console.log(`${r.name}: ${r.all ? `${r.percent}% right. ${r.gaps} gaps, ${r.right} right, ${r.skips} skips counted by mistake, ${r.missed} repeats missed${r.fitPercent == null ? '' : `. When everything fit: ${r.fitPercent}%`}` : 'nothing yet'}`);
  else if (cmd === 'connect') console.log(JSON.stringify(await connect()));
  else if (cmd === 'save-keys') { await saveKeys(); console.log('done'); }
  else if (cmd === 'connected') console.log(await finishConnect(n));
  else if (cmd === 'disconnect') { if (saved) keep(SESSION, { key: saved.key, secret: saved.secret }); console.log('done'); }
  else if (cmd === 'save-apple') { await saveApple(); console.log('done'); }
  else if (cmd === 'forget-apple') { rmSync(APPLE, { force: true }); console.log('done'); }
  else if (cmd === 'history') console.log(JSON.stringify(await history(Number(n) || 200)));
  else if (cmd === 'plays') console.log(JSON.stringify(await playCounts(n, by)));
  else if (cmd === 'loved') console.log(await isLoved(n, by) ? 'yes' : 'no');
  else if (cmd === 'love' || cmd === 'unlove') {
    if (!account) throw Error('Sign in to Last.fm first.');
    await callLastfm(`track.${cmd}`, { track: n, artist: by }, account);
    console.log('done');
  } else if (cmd === 'compare') await compare(Number(n) || 24);
  else if (cmd === 'log') log(Number(n) || 30);
  else if (cmd === 'once') await check();
  else if (cmd === 'watch' && (watching = true) && (HELPER ? setInterval(tellHelper, 30e3) : true)) for (;;) { await check(); await new Promise(r => setTimeout(r, EVERY * 1000)); }
  else console.log('Use: watch, once, login, guesses, loved|love|unlove <song> <artist>, compare [hours], log [count]');
}
