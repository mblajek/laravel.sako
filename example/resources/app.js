// Laravel SAKO, przykład: aplikacja „Zadania” na REST API w SAKO (bez zależności).
// Token z POST /api/login trzymamy w localStorage i wysyłamy jako Authorization: Bearer.
'use strict';
const root = document.getElementById('app');
const store = {
  get: k => { try { return localStorage.getItem(k); } catch { return null; } },
  set: (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch {} },
};
const state = { token: store.get('sako-token'), me: null, tasks: [], users: [], view: 'tasks', filter: store.get('sako-filter') || 'all', editing: null, authTab: 'login' };

async function api(path, method = 'GET', body) {
  const headers = state.token ? { Authorization: 'Bearer ' + state.token } : {};
  const r = await fetch('/api/' + path, { method, headers, body: body && JSON.stringify(body) });
  const json = r.status === 204 ? null : await r.json().catch(() => null);
  if (r.status === 401 && state.token) { state.token = null; store.set('sako-token', null); }
  if (!r.ok) throw Object.assign(new Error(json?.message ?? 'Błąd ' + r.status), { status: r.status });
  return json;
}

// --- małe narzędzia DOM ---
function h(tag, attrs = {}, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v == null || v === false) continue;
    if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'class') el.className = v;
    else el.setAttribute(k, v === true ? '' : v);
  }
  el.append(...kids.flat().filter(k => k != null && k !== false));
  return el;
}
let toastTimer;
function toast(msg) {
  document.querySelector('.toast')?.remove();
  const t = h('div', { class: 'toast', role: 'status' }, msg);
  document.body.append(t);
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.remove(), 3500);
}
const hours = n => (Math.round(n * 100) / 100).toString().replace('.', ',') + ' h';
const plural = (n, one, few, many) => n === 1 ? one : (n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 10 || n % 100 >= 20) ? few : many);

// --- dane ---
async function load() {
  const [{ data: me }, { data: tasks }] = await Promise.all([api('user'), api('tasks')]);
  state.me = me;
  state.tasks = tasks;
  if (me.admin && state.view === 'users') state.users = (await api('users')).data;
  if (!me.admin) state.view = 'tasks';
}
async function act(promise, ok) {
  try { await promise; if (ok) toast(ok); await load(); render(); }
  catch (e) { if (e.status === 401) render(); else toast(e.message); }
}

// --- widoki ---
function authView() {
  const err = h('p', { class: 'err', role: 'alert' });
  const login = state.authTab === 'login';
  const submit = async e => {
    e.preventDefault();
    const f = Object.fromEntries(new FormData(e.target));
    err.textContent = '';
    try {
      if (!login) await api('users', 'POST', f);
      const r = await api('login', 'POST', { email: f.email, password: f.password });
      state.token = r.token; store.set('sako-token', r.token);
      await load(); render();
    } catch (e2) { err.textContent = e2.message; }
  };
  const tab = (id, text) => h('button', { type: 'button', role: 'tab', 'aria-selected': String(state.authTab === id), onclick: () => { state.authTab = id; render(); } }, text);
  return h('div', { class: 'auth' },
    h('span', { class: 'brand' }, 'LARAVEL SAKO'),
    h('p', { class: 'tag' }, 'Zadania na bębnie magnetycznym ZAM-41'),
    h('div', { class: 'card' },
      h('div', { class: 'tabs', role: 'tablist' }, tab('login', 'Logowanie'), tab('register', 'Nowe konto')),
      h('form', { class: 'stack', onsubmit: submit },
        !login && h('label', {}, 'Imię', h('input', { name: 'name', maxlength: 20, required: true, autocomplete: 'name' })),
        h('label', {}, 'Email', h('input', { name: 'email', type: 'email', maxlength: 32, required: true, autocomplete: 'email' })),
        h('label', {}, 'Hasło', h('input', { name: 'password', type: 'password', required: true, minlength: login ? null : 8, autocomplete: login ? 'current-password' : 'new-password' })),
        err,
        h('button', { class: 'btn primary' }, login ? 'Zaloguj' : 'Załóż konto i zaloguj'))));
}

function bar() {
  const nav = (id, text) => h('button', { 'aria-current': state.view === id ? 'page' : null, onclick: async () => {
    state.view = id;
    if (id === 'users') await act(Promise.resolve());
    else render();
  } }, text);
  return h('header', { class: 'bar' }, h('div', { class: 'bar-in' },
    h('a', { class: 'brand', href: '#' }, 'LARAVEL SAKO', h('small', {}, 'ZAM-41')),
    state.me.admin && h('nav', { class: 'nav' }, nav('tasks', 'Zadania'), nav('users', 'Użytkownicy')),
    h('div', { class: 'who' },
      h('b', {}, state.me.name), state.me.admin && h('span', { class: 'badge' }, 'admin'),
      h('button', { class: 'btn ghost small', onclick: passwordDialog }, 'Hasło'),
      h('button', { class: 'btn small', onclick: logout }, 'Wyloguj'))));
}

function tasksView() {
  const all = state.tasks;
  const done = all.filter(t => t.done).length;
  const open = all.length - done;
  const left = all.filter(t => !t.done).reduce((s, t) => s + t.hours, 0);
  const shown = all.filter(t => state.filter === 'all' || (state.filter === 'open' ? !t.done : t.done));

  const desc = h('textarea', { name: 'description', maxlength: 400, placeholder: 'Opis (opcjonalnie, do 400 znaków)', hidden: true });
  const addForm = h('form', { class: 'card new', onsubmit: e => {
    e.preventDefault();
    const f = Object.fromEntries(new FormData(e.target));
    act(api('tasks', 'POST', { title: f.title, hours: Number(f.hours), description: f.description }), 'Dodano zadanie');
  } },
    h('div', { class: 'row' },
      h('input', { name: 'title', maxlength: 32, placeholder: 'Co jest do zrobienia?', 'aria-label': 'Tytuł zadania' }),
      h('input', { name: 'hours', type: 'number', step: '0.25', min: 0, max: 24, value: 1, 'aria-label': 'Godziny' }),
      h('button', { class: 'btn primary' }, 'Dodaj')),
    h('button', { type: 'button', class: 'btn ghost small', style: 'justify-self:start', onclick: e => { desc.hidden = !desc.hidden; e.target.textContent = desc.hidden ? '+ opis' : '− opis'; if (!desc.hidden) desc.focus(); } }, '+ opis'),
    desc);

  const filter = (id, text) => h('button', { 'aria-pressed': String(state.filter === id), onclick: () => { state.filter = id; store.set('sako-filter', id); render(); } }, text);
  return [
    h('h1', {}, 'Moje zadania'),
    h('p', { class: 'sub' }, `Witaj, ${state.me.name}. Każda odpowiedź liczy się na ZAM-41.`),
    h('div', { class: 'stats' },
      h('div', { class: 'card stat' }, h('b', {}, open), h('span', {}, plural(open, 'otwarte', 'otwarte', 'otwartych'))),
      h('div', { class: 'card stat' }, h('b', {}, done), h('span', {}, plural(done, 'zrobione', 'zrobione', 'zrobionych'))),
      h('div', { class: 'card stat' }, h('b', {}, hours(left)), h('span', {}, 'do przerobienia'))),
    addForm,
    h('div', { class: 'filters' }, filter('all', `Wszystkie ${all.length}`), filter('open', `Do zrobienia ${open}`), filter('done', `Zrobione ${done}`)),
    shown.length
      ? h('ul', { class: 'tasks' }, shown.map(taskItem))
      : h('div', { class: 'card empty' }, all.length ? 'Nic tu nie ma przy tym filtrze.' : 'Brak zadań. Dodaj pierwsze powyżej.'),
  ];
}

function taskItem(t) {
  if (state.editing === t.id) {
    return h('li', { class: 'card task' }, h('form', { onsubmit: e => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.target));
      act(api('tasks/' + t.id, 'PATCH', { title: f.title, hours: Number(f.hours), description: f.description })
        .then(() => { state.editing = null; }), 'Zapisano');
    } },
      h('div', { class: 'row' },
        h('input', { name: 'title', maxlength: 32, value: t.title, 'aria-label': 'Tytuł' }),
        h('input', { name: 'hours', type: 'number', step: '0.25', min: 0, max: 24, value: t.hours, 'aria-label': 'Godziny' })),
      (() => { const ta = h('textarea', { name: 'description', maxlength: 400, placeholder: 'Opis' }); ta.value = t.description; return ta; })(),
      h('div', { class: 'actions' },
        h('button', { type: 'button', class: 'btn ghost', onclick: () => { state.editing = null; render(); } }, 'Anuluj'),
        h('button', { class: 'btn primary' }, 'Zapisz'))));
  }
  let confirmDel = false;
  const del = h('button', { class: 'btn ghost small danger', title: 'Usuń', onclick: () => {
    if (!confirmDel) { confirmDel = true; del.textContent = 'Na pewno?'; setTimeout(() => { confirmDel = false; del.textContent = 'Usuń'; }, 2500); return; }
    act(api('tasks/' + t.id, 'DELETE'), 'Usunięto');
  } }, 'Usuń');
  return h('li', { class: 'card task' + (t.done ? ' done' : '') },
    h('input', { type: 'checkbox', checked: !!t.done, 'aria-label': 'Zrobione', onchange: e => act(api('tasks/' + t.id, 'PATCH', { done: e.target.checked })) }),
    h('span', { class: 'title' }, t.title),
    h('div', { class: 'side' },
      h('span', { class: 'chip' }, hours(t.hours)),
      h('button', { class: 'btn ghost small', onclick: () => { state.editing = t.id; render(); } }, 'Edytuj'),
      del),
    t.description && h('p', { class: 'desc' }, t.description));
}

function usersView() {
  return [
    h('h1', {}, 'Użytkownicy'),
    h('p', { class: 'sub' }, 'Widzi to tylko admin (bramka ISA). Admina nadaje ./sakosan app:admin <id>.'),
    h('div', { class: 'card' }, h('table', {},
      h('thead', {}, h('tr', {}, h('th', {}, 'id'), h('th', {}, 'Imię'), h('th', {}, 'Email'))),
      h('tbody', {}, state.users.map(u => h('tr', {}, h('td', { class: 'mono' }, u.id), h('td', {}, u.name), h('td', {}, u.email))))))
  ];
}

function passwordDialog() {
  const err = h('p', { class: 'err', role: 'alert' });
  const dlg = h('dialog', {},
    h('h2', {}, 'Zmiana hasła'),
    h('form', { class: 'stack', onsubmit: async e => {
      e.preventDefault();
      try {
        await api('password', 'PUT', Object.fromEntries(new FormData(e.target)));
        dlg.close(); toast('Hasło zmienione');
      } catch (e2) { err.textContent = e2.message; }
    } },
      h('label', {}, 'Obecne hasło', h('input', { name: 'old', type: 'password', required: true, autocomplete: 'current-password' })),
      h('label', {}, 'Nowe hasło', h('input', { name: 'new', type: 'password', required: true, minlength: 8, autocomplete: 'new-password' })),
      h('label', {}, 'Powtórz nowe hasło', h('input', { name: 'repeat', type: 'password', required: true, autocomplete: 'new-password' })),
      err,
      h('div', { class: 'actions' },
        h('button', { type: 'button', class: 'btn ghost', onclick: () => dlg.close() }, 'Anuluj'),
        h('button', { class: 'btn primary' }, 'Zmień hasło'))));
  dlg.addEventListener('close', () => dlg.remove());
  document.body.append(dlg);
  dlg.showModal();
}

async function logout() {
  try { await api('logout', 'POST'); } catch {}
  state.token = null; state.me = null; store.set('sako-token', null);
  render();
}

function render() {
  if (!state.token || !state.me) { root.replaceChildren(authView()); return; }
  root.replaceChildren(bar(), h('main', {}, state.view === 'users' ? usersView() : tasksView()),
    h('footer', {}, 'Laravel SAKO · REST API w SAKO (ZAM-41, 1962) · baza danych na bębnie'));
}

(async () => {
  if (state.token) {
    try { await load(); }
    catch (e) { if (e.status !== 401) { root.replaceChildren(h('p', { class: 'boot' }, e.status === 500 ? 'Brak tabel? Uruchom: ./sakosan migrate' : e.message)); return; } }
  }
  render();
})();
