// Laravel SAKO, przykład: aplikacja „Zadania” na REST API w SAKO (bez zależności).
// Walidację robi backend: formularze nie mają reguł przeglądarki, a błędy 422 pokazujemy
// przy polach. Token z POST /api/login trzymamy w localStorage (Authorization: Bearer).
'use strict';
const root = document.getElementById('app');
const store = {
  get: k => { try { return localStorage.getItem(k); } catch { return null; } },
  set: (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch {} },
};
const state = {
  token: store.get('sako-token'), me: null, tasks: [], view: 'tasks', filter: store.get('sako-filter') || 'all',
  editing: null, authTab: 'login',
  users: { rows: [], meta: null, sort: '-created_at', page: 1, filter: { name: '', email: '' } },
};

async function api(path, method = 'GET', body) {
  const headers = state.token ? { Authorization: 'Bearer ' + state.token } : {};
  const r = await fetch('/api/' + path, { method, headers, body: body && JSON.stringify(body) });
  const json = r.status === 204 ? null : await r.json().catch(() => null);
  if (r.status === 401 && state.token) { state.token = null; store.set('sako-token', null); }
  if (!r.ok) throw Object.assign(new Error(json?.message ?? 'Błąd ' + r.status), { status: r.status, errors: json?.errors });
  return json;
}

// --- małe narzędzia DOM ---
function h(tag, attrs = {}, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v == null || v === false) continue;
    if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'class') el.className = v;
    else if (k === 'value') el.value = v;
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
const when = iso => iso ? new Date(iso).toLocaleString('pl-PL', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : '—';
// Liczbę wysyłamy jako liczbę, a wszystko inne tak, jak wpisano: niech oceni backend.
const num = v => { const t = String(v ?? '').trim().replace(',', '.'); return t !== '' && !isNaN(t) ? Number(t) : t; };

// Błędy 422 przy polach formularza (errors z Laravela), reszta w komunikacie.
function showErrors(form, e) {
  form.querySelectorAll('.field-err').forEach(x => x.remove());
  form.querySelectorAll('[aria-invalid]').forEach(x => x.removeAttribute('aria-invalid'));
  let placed = false;
  for (const [name, msgs] of Object.entries(e.errors ?? {})) {
    const input = form.elements[name];
    if (!input) continue;
    input.setAttribute('aria-invalid', 'true');
    (input.closest('label') ?? input).after(h('p', { class: 'field-err' }, msgs[0]));
    placed = true;
  }
  if (!placed) toast(e.message);
}

// --- dane ---
function usersQuery() {
  const u = state.users, q = new URLSearchParams({ sort: u.sort, page: u.page, per_page: 10 });
  let s = q.toString();
  for (const [k, v] of Object.entries(u.filter)) if (v) s += `&filter[${k}]=` + encodeURIComponent(v);
  return 'users?' + s;
}
async function loadUsers() {
  const r = await api(usersQuery());
  state.users.rows = r.data;
  state.users.meta = r.meta;
}
async function load() {
  const filter = state.filter === 'all' ? '' : `?filter[done]=${state.filter === 'done' ? 1 : 0}`;
  const [{ data: me }, { data: tasks }] = await Promise.all([api('user'), api('tasks' + filter)]);
  state.me = me;
  state.tasks = tasks;
  if (!me.admin) state.view = 'tasks';
  if (state.view === 'users') await loadUsers();
}
async function act(promise, ok, form) {
  try { await promise; if (ok) toast(ok); await load(); render(); }
  catch (e) {
    if (e.status === 401 || e.status === 503) return boot(e);
    if (form && e.errors) showErrors(form, e); else toast(e.message);
  }
}

// --- widoki ---
function authView() {
  const login = state.authTab === 'login';
  const submit = async e => {
    e.preventDefault();
    const form = e.target, f = Object.fromEntries(new FormData(form));
    try {
      if (!login) await api('users', 'POST', f);
      const r = await api('login', 'POST', { email: f.email, password: f.password });
      state.token = r.token; store.set('sako-token', r.token);
      await load(); render();
    } catch (e2) { e2.status === 503 ? boot(e2) : showErrors(form, e2); }
  };
  const tab = (id, text) => h('button', { type: 'button', role: 'tab', 'aria-selected': String(state.authTab === id), onclick: () => { state.authTab = id; render(); } }, text);
  return h('div', { class: 'auth' },
    h('span', { class: 'brand' }, 'LARAVEL SAKO'),
    h('p', { class: 'tag' }, 'Zadania na bębnie magnetycznym ZAM-41'),
    h('div', { class: 'card' },
      h('div', { class: 'tabs', role: 'tablist' }, tab('login', 'Logowanie'), tab('register', 'Nowe konto')),
      h('form', { class: 'stack', onsubmit: submit, novalidate: true },
        !login && h('label', {}, 'Imię', h('input', { name: 'name', autocomplete: 'name' })),
        h('label', {}, 'Email', h('input', { name: 'email', autocomplete: 'email' })),
        h('label', {}, 'Hasło', h('input', { name: 'password', type: 'password', autocomplete: login ? 'current-password' : 'new-password' })),
        h('button', { class: 'btn primary' }, login ? 'Zaloguj' : 'Załóż konto i zaloguj')),
      h('p', { class: 'hint' }, 'Walidacja jest tylko po stronie serwera, w SAKO. Spróbuj wysłać pusty formularz.')));
}

function bar() {
  const nav = (id, text) => h('button', { 'aria-current': state.view === id ? 'page' : null, onclick: () => { state.view = id; act(Promise.resolve()); } }, text);
  return h('header', { class: 'bar' }, h('div', { class: 'bar-in' },
    h('a', { class: 'brand', href: '#' }, 'LARAVEL SAKO', h('small', {}, 'ZAM-41')),
    state.me.admin && h('nav', { class: 'nav' }, nav('tasks', 'Zadania'), nav('users', 'Użytkownicy')),
    h('div', { class: 'who' },
      h('b', {}, state.me.name), state.me.admin && h('span', { class: 'badge' }, 'admin'),
      h('button', { class: 'btn ghost small', onclick: passwordDialog }, 'Hasło'),
      h('button', { class: 'btn small', onclick: logout }, 'Wyloguj'))));
}

function tasksView() {
  const all = state.me.tasks;
  const done = all.filter(t => t.done).length;
  const open = all.length - done;
  const left = all.filter(t => !t.done).reduce((s, t) => s + t.hours, 0);

  const desc = h('textarea', { name: 'description', placeholder: 'Opis (opcjonalnie, do 400 znaków)', hidden: true });
  const addForm = h('form', { class: 'card new', novalidate: true, onsubmit: e => {
    e.preventDefault();
    const f = Object.fromEntries(new FormData(e.target));
    act(api('tasks', 'POST', { title: f.title, hours: num(f.hours), description: f.description }), 'Dodano zadanie', e.target);
  } },
    h('div', { class: 'row' },
      h('input', { name: 'title', placeholder: 'Co jest do zrobienia?', 'aria-label': 'Tytuł zadania' }),
      h('input', { name: 'hours', inputmode: 'decimal', value: '1', 'aria-label': 'Godziny' }),
      h('button', { class: 'btn primary' }, 'Dodaj')),
    h('button', { type: 'button', class: 'btn ghost small', style: 'justify-self:start', onclick: e => { desc.hidden = !desc.hidden; e.target.textContent = desc.hidden ? '+ opis' : '− opis'; if (!desc.hidden) desc.focus(); } }, '+ opis'),
    desc);

  const filter = (id, text, n) => h('button', { 'aria-pressed': String(state.filter === id), onclick: () => { state.filter = id; store.set('sako-filter', id); act(Promise.resolve()); } }, `${text} ${n}`);
  return [
    h('h1', {}, 'Moje zadania'),
    h('p', { class: 'sub' }, `Witaj, ${state.me.name}. Filtry liczy backend: GET /api/tasks?filter[done]=0`),
    h('div', { class: 'stats' },
      h('div', { class: 'card stat' }, h('b', {}, open), h('span', {}, plural(open, 'otwarte', 'otwarte', 'otwartych'))),
      h('div', { class: 'card stat' }, h('b', {}, done), h('span', {}, plural(done, 'zrobione', 'zrobione', 'zrobionych'))),
      h('div', { class: 'card stat' }, h('b', {}, hours(left)), h('span', {}, 'do przerobienia'))),
    addForm,
    h('div', { class: 'filters' }, filter('all', 'Wszystkie', all.length), filter('open', 'Do zrobienia', open), filter('done', 'Zrobione', done)),
    state.tasks.length
      ? h('ul', { class: 'tasks' }, state.tasks.map(taskItem))
      : h('div', { class: 'card empty' }, all.length ? 'Nic tu nie ma przy tym filtrze.' : 'Brak zadań. Dodaj pierwsze powyżej.'),
  ];
}

function taskItem(t) {
  if (state.editing === t.id) {
    return h('li', { class: 'card task' }, h('form', { novalidate: true, onsubmit: e => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.target));
      act(api('tasks/' + t.id, 'PATCH', { title: f.title, hours: num(f.hours), description: f.description })
        .then(() => { state.editing = null; }), 'Zapisano', e.target);
    } },
      h('div', { class: 'row' },
        h('input', { name: 'title', value: t.title, 'aria-label': 'Tytuł' }),
        h('input', { name: 'hours', inputmode: 'decimal', value: String(t.hours).replace('.', ','), 'aria-label': 'Godziny' })),
      h('textarea', { name: 'description', placeholder: 'Opis', value: t.description }),
      h('div', { class: 'actions' },
        h('button', { type: 'button', class: 'btn ghost', onclick: () => { state.editing = null; render(); } }, 'Anuluj'),
        h('button', { class: 'btn primary' }, 'Zapisz'))));
  }
  let confirmDel = false;
  const del = h('button', { class: 'btn ghost small danger', onclick: () => {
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
    t.description && h('p', { class: 'desc' }, t.description),
    h('p', { class: 'meta' }, `dodano ${when(t.created_at)}` + (t.updated_at !== t.created_at ? ` · zmieniono ${when(t.updated_at)}` : '')));
}

function usersView() {
  const u = state.users, m = u.meta;
  const sortBy = field => { u.sort = u.sort === field ? '-' + field : field; u.page = 1; act(Promise.resolve()); };
  const th = (field, text) => {
    const dir = u.sort === field ? 'ascending' : u.sort === '-' + field ? 'descending' : 'none';
    return h('th', { 'aria-sort': dir }, h('button', { class: 'sort', onclick: () => sortBy(field) }, text, h('span', { class: 'arrow' }, dir === 'ascending' ? '▲' : dir === 'descending' ? '▼' : '↕')));
  };
  let timer;
  const filterInput = field => h('input', { value: u.filter[field], placeholder: 'filtruj…', 'aria-label': `Filtr ${field}`, oninput: e => {
    u.filter[field] = e.target.value; u.page = 1;
    clearTimeout(timer);
    timer = setTimeout(async () => {
      const pos = e.target.selectionStart;
      await act(Promise.resolve());
      const again = document.querySelector(`[aria-label="Filtr ${field}"]`);
      if (again) { again.focus(); again.setSelectionRange(pos, pos); }
    }, 350);
  } });
  const toggle = row => {
    const self = row.id === state.me.id;
    return h('label', { class: 'switch', title: self ? 'Swojego admina nie odbierzesz (sprawdza to backend)' : '' },
      h('input', { type: 'checkbox', checked: row.admin_id != null, onchange: e => act(
        e.target.checked ? api('admins', 'POST', { user_id: row.id }) : api('admins/' + row.admin_id, 'DELETE'),
        e.target.checked ? `${row.name} jest adminem` : `${row.name} nie jest już adminem`) }),
      h('span', {}, row.admin_id != null ? 'admin' : '—'));
  };
  return [
    h('h1', {}, 'Użytkownicy'),
    h('p', { class: 'sub' }, 'Sortowanie, filtry i strony liczy backend: ', h('code', {}, '/api/' + usersQuery())),
    h('div', { class: 'card table-wrap' }, h('table', {},
      h('thead', {},
        h('tr', {}, th('id', 'id'), th('name', 'Imię'), th('email', 'Email'), th('created_at', 'Utworzono'), h('th', {}, 'Admin')),
        h('tr', { class: 'filters-row' }, h('td'), h('td', {}, filterInput('name')), h('td', {}, filterInput('email')), h('td'), h('td'))),
      h('tbody', {}, u.rows.length ? u.rows.map(r => h('tr', {},
        h('td', { class: 'mono' }, r.id), h('td', {}, r.name), h('td', {}, r.email), h('td', { class: 'mono' }, when(r.created_at)), h('td', {}, toggle(r))))
        : h('tr', {}, h('td', { colspan: 5, class: 'empty' }, 'Nikt nie pasuje do filtrów.'))))),
    m && h('div', { class: 'pager' },
      h('button', { class: 'btn small', disabled: m.current_page <= 1, onclick: () => { u.page--; act(Promise.resolve()); } }, '← Poprzednia'),
      h('span', {}, `Strona ${m.current_page} z ${m.last_page} · ${m.total} ${plural(m.total, 'osoba', 'osoby', 'osób')}`),
      h('button', { class: 'btn small', disabled: m.current_page >= m.last_page, onclick: () => { u.page++; act(Promise.resolve()); } }, 'Następna →')),
  ];
}

function passwordDialog() {
  const form = h('form', { class: 'stack', novalidate: true, onsubmit: async e => {
    e.preventDefault();
    try {
      await api('password', 'PUT', Object.fromEntries(new FormData(form)));
      dlg.close(); toast('Hasło zmienione');
    } catch (e2) { showErrors(form, e2); }
  } },
    h('label', {}, 'Obecne hasło', h('input', { name: 'old', type: 'password', autocomplete: 'current-password' })),
    h('label', {}, 'Nowe hasło', h('input', { name: 'new', type: 'password', autocomplete: 'new-password' })),
    h('label', {}, 'Powtórz nowe hasło', h('input', { name: 'repeat', type: 'password', autocomplete: 'new-password' })),
    h('div', { class: 'actions' },
      h('button', { type: 'button', class: 'btn ghost', onclick: () => dlg.close() }, 'Anuluj'),
      h('button', { class: 'btn primary' }, 'Zmień hasło')));
  const dlg = h('dialog', {}, h('h2', {}, 'Zmiana hasła'), form);
  dlg.addEventListener('close', () => dlg.remove());
  document.body.append(dlg);
  dlg.showModal();
}

async function logout() {
  try { await api('logout', 'POST'); } catch {}
  state.token = null; state.me = null; store.set('sako-token', null);
  render();
}

function maintenanceView() {
  return h('div', { class: 'auth' },
    h('span', { class: 'brand' }, 'LARAVEL SAKO'),
    h('div', { class: 'card maint' },
      h('h1', {}, '503'),
      h('p', {}, 'Przerwa techniczna. Operator przewija taśmę.'),
      h('p', { class: 'hint' }, h('code', {}, './sakosan up'), ' kończy przerwę.'),
      h('button', { class: 'btn primary', onclick: () => boot() }, 'Spróbuj ponownie')));
}

function render() {
  if (!state.token || !state.me) { root.replaceChildren(authView()); return; }
  root.replaceChildren(bar(), h('main', {}, state.view === 'users' ? usersView() : tasksView()),
    h('footer', {}, 'Laravel SAKO · REST API w SAKO (ZAM-41, 1962) · baza danych na bębnie'));
}

async function boot(err) {
  try {
    if (err) throw err;
    if (state.token) await load();
    render();
  } catch (e) {
    if (e.status === 503) root.replaceChildren(maintenanceView());
    else if (e.status === 401) { state.me = null; render(); }
    else root.replaceChildren(h('p', { class: 'boot' }, e.status === 500 ? 'Brak tabel? Uruchom: ./sakosan migrate' : e.message));
  }
}
boot();
