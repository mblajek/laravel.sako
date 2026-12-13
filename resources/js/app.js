// Laravel SAKO example: a "Tasks" app on a REST API written in SAKO (no dependencies).
// Validation happens in the backend: forms have no browser rules, and 422 errors are shown
// next to the fields. The token from POST /api/login lives in localStorage (Authorization: Bearer).
// Every screen has its own URL: /app, /app?done=0, /app/users?sort=-tasksCount&page=2, /app/users/5.
'use strict';
const root = document.getElementById('app');
const store = {
  get: k => { try { return localStorage.getItem(k); } catch { return null; } },
  set: (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch {} },
};
const state = {
  token: store.get('sako-token'), me: null, tasks: [], view: 'tasks', filter: 'all',
  editing: null, authTab: 'login', userId: null, user: null,
  users: { rows: [], meta: null, sort: '-createdAt', page: 1, filter: { name: '', email: '', isAdmin: '' } },
};

async function api(path, method = 'GET', body) {
  const headers = state.token ? { Authorization: 'Bearer ' + state.token } : {};
  // A string is a query string in the body (QUERY method), an object goes as JSON.
  const form = typeof body === 'string';
  if (body != null) headers['Content-Type'] = form ? 'application/x-www-form-urlencoded' : 'application/json';
  const r = await fetch('/api/' + path, { method, headers, body: form ? body : body && JSON.stringify(body) });
  const json = r.status === 204 ? null : await r.json().catch(() => null);
  if (r.status === 401 && state.token) { state.token = null; store.set('sako-token', null); }
  if (!r.ok) throw Object.assign(new Error(json?.message ?? 'Error ' + r.status), { status: r.status, errors: json?.errors });
  return json;
}

// --- small DOM helpers ---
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
// Time in whole minutes (the API's "minutes"): 45 min, 2 h, 1 h 30 min.
const duration = m => m < 60 ? `${m} min` : `${Math.floor(m / 60)} h` + (m % 60 ? ` ${m % 60} min` : '');
const count = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;
const when = iso => iso ? new Date(iso).toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : '—';
// In the users table, short and numeric: time to do as hh:mm, the date as dd.mm.yyyy and the time below it.
const hhmm = m => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
const whenLines = iso => iso ? [new Date(iso).toLocaleDateString('pl-PL', { day: '2-digit', month: '2-digit', year: 'numeric' }), h('br'),
  new Date(iso).toLocaleTimeString('pl-PL', { hour: '2-digit', minute: '2-digit' })] : '—';
// Numbers go as numbers and everything else as typed: let the backend judge it.
const num = v => { const t = String(v ?? '').trim().replace(',', '.'); return t !== '' && !isNaN(t) ? Number(t) : t; };

// 422 errors next to the form fields (Laravel's errors), anything else as a toast.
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

// --- URLs: the address bar holds the screen and its filters ---
function usersUrl() {
  const u = state.users, q = new URLSearchParams();
  if (u.sort !== '-createdAt') q.set('sort', u.sort);
  if (u.page > 1) q.set('page', u.page);
  for (const [k, v] of Object.entries(u.filter)) if (v) q.set(k, v);
  const qs = q.toString();
  return '/app/users' + (qs ? '?' + qs : '');
}
function tasksUrl() {
  return '/app' + (state.filter === 'all' ? '' : '?done=' + (state.filter === 'done' ? 1 : 0));
}
function fromUrl() {
  const path = location.pathname.replace(/\/+$/, ''), q = new URLSearchParams(location.search);
  const user = path.match(/^\/app\/users\/(\d+)$/);
  if (user) { state.view = 'user'; state.userId = Number(user[1]); }
  else if (path === '/app/users') {
    state.view = 'users';
    state.users.sort = q.get('sort') || '-createdAt';
    state.users.page = Number(q.get('page')) || 1;
    state.users.filter = { name: q.get('name') || '', email: q.get('email') || '', isAdmin: q.get('isAdmin') || '' };
  } else {
    state.view = 'tasks';
    state.filter = q.get('done') === '1' ? 'done' : q.get('done') === '0' ? 'open' : 'all';
  }
}
// Navigation inside the app: new history entry (or replace it while typing in a filter).
function go(url, replace = false) {
  if (url !== location.pathname + location.search) history[replace ? 'replaceState' : 'pushState'](null, '', url);
  fromUrl();
  return act(Promise.resolve());
}
const link = (href, attrs, ...kids) => h('a', { ...attrs, href, onclick: e => {
  if (e.metaKey || e.ctrlKey || e.shiftKey || e.button) return;
  e.preventDefault(); go(href);
} }, ...kids);
window.addEventListener('popstate', () => { fromUrl(); act(Promise.resolve()); });

// --- data ---
// The user list uses the new HTTP QUERY method: a GET with the parameters in a JSON body.
function usersQuery() {
  const u = state.users, filter = {};
  for (const [k, v] of Object.entries(u.filter)) if (v) filter[k] = v;
  return { filter, sort: u.sort, page: u.page, perPage: 10 };
}
async function loadUsers() {
  const r = await api('users', 'QUERY', usersQuery());
  state.users.rows = r.data;
  state.users.meta = r.meta;
}
async function load() {
  const filter = state.filter === 'all' ? '' : `?filter[done]=${state.filter === 'done' ? 1 : 0}`;
  const [{ data: me }, { data: tasks }] = await Promise.all([api('user'), api('tasks' + filter)]);
  state.me = me;
  state.tasks = tasks;
  if (!me.isAdmin && state.view !== 'tasks') { history.replaceState(null, '', '/app'); fromUrl(); }
  if (state.view === 'users') await loadUsers();
  if (state.view === 'user') state.user = (await api('users/' + state.userId)).data;
}
async function act(promise, ok, form) {
  try { await promise; if (ok) toast(ok); await load(); render(); }
  catch (e) {
    if (e.status === 401 || e.status === 503) return boot(e);
    if (e.status === 404 && state.view === 'user') { toast(e.message); return go('/app/users', true); }
    if (form && e.errors) showErrors(form, e); else toast(e.message);
  }
}

// --- views ---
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
    h('a', { class: 'brand', href: '/' }, 'LARAVEL ◊ SAKO'),
    h('p', { class: 'tag' }, 'Tasks on the ZAM-41 magnetic drum'),
    h('div', { class: 'card' },
      h('div', { class: 'tabs', role: 'tablist' }, tab('login', 'Sign in'), tab('register', 'Create account')),
      h('form', { class: 'stack', onsubmit: submit, novalidate: true },
        !login && h('label', {}, 'Name', h('input', { name: 'name', autocomplete: 'name' })),
        h('label', {}, 'Email', h('input', { name: 'email', autocomplete: 'email' })),
        h('label', {}, 'Password', h('input', { name: 'password', type: 'password', autocomplete: login ? 'current-password' : 'new-password' })),
        h('button', { class: 'btn primary' }, login ? 'Sign in' : 'Create account and sign in')),
      h('p', { class: 'hint' }, 'Validation runs on the server only, in SAKO. Try sending an empty form.')));
}

function bar() {
  const current = state.view === 'user' ? 'users' : state.view;
  const nav = (id, href, text) => link(href, { class: 'nav-link', 'aria-current': current === id ? 'page' : null }, text);
  return h('header', { class: 'bar' }, h('div', { class: 'bar-in' },
    h('a', { class: 'brand', href: '/' }, 'LARAVEL ◊ SAKO', h('small', {}, 'ZAM-41')),
    state.me.isAdmin && h('nav', { class: 'nav' }, nav('tasks', tasksUrl(), 'Tasks'), nav('users', usersUrl(), 'Users')),
    h('div', { class: 'who' },
      h('b', {}, state.me.name), state.me.isAdmin && h('span', { class: 'badge' }, 'admin'),
      h('button', { class: 'btn ghost small', onclick: passwordDialog }, 'Password'),
      h('button', { class: 'btn small', onclick: logout }, 'Sign out'))));
}

function tasksView() {
  const all = state.me.tasks;
  const done = all.filter(t => t.done).length;
  const open = all.length - done;
  const left = all.filter(t => !t.done).reduce((s, t) => s + t.minutes, 0);

  const desc = h('textarea', { name: 'description', placeholder: 'Description (optional, up to 400 characters)', hidden: true });
  const addForm = h('form', { class: 'card new', novalidate: true, onsubmit: e => {
    e.preventDefault();
    const f = Object.fromEntries(new FormData(e.target));
    act(api('tasks', 'POST', { title: f.title, minutes: num(f.minutes), description: f.description }), 'Task added', e.target);
  } },
    h('div', { class: 'row' },
      h('input', { name: 'title', placeholder: 'What needs doing?', 'aria-label': 'Task title' }),
      h('input', { name: 'minutes', inputmode: 'numeric', value: '60', 'aria-label': 'Minutes', title: 'Minutes' }),
      h('button', { class: 'btn primary' }, 'Add')),
    h('button', { type: 'button', class: 'btn ghost small', style: 'justify-self:start', onclick: e => { desc.hidden = !desc.hidden; e.target.textContent = desc.hidden ? '+ description' : '− description'; if (!desc.hidden) desc.focus(); } }, '+ description'),
    desc);

  const filter = (id, text, n) => {
    const href = '/app' + (id === 'all' ? '' : '?done=' + (id === 'done' ? 1 : 0));
    return link(href, { class: 'pill', 'aria-current': state.filter === id ? 'true' : null }, `${text} ${n}`);
  };
  return [
    h('h1', {}, 'My tasks'),
    h('p', { class: 'sub' }, `Hello, ${state.me.name}. The backend does the filtering: GET /api/tasks?filter[done]=0`),
    h('div', { class: 'stats' },
      h('div', { class: 'card stat' }, h('b', {}, open), h('span', {}, 'open')),
      h('div', { class: 'card stat' }, h('b', {}, done), h('span', {}, 'done')),
      h('div', { class: 'card stat' }, h('b', {}, duration(left)), h('span', {}, 'still to do'))),
    addForm,
    h('div', { class: 'filters' }, filter('all', 'All', all.length), filter('open', 'Open', open), filter('done', 'Done', done)),
    state.tasks.length
      ? h('ul', { class: 'tasks' }, state.tasks.map(taskItem))
      : h('div', { class: 'card empty' }, all.length ? 'Nothing here with this filter.' : 'No tasks yet. Add the first one above.'),
  ];
}

function taskItem(t) {
  if (state.editing === t.id) {
    return h('li', { class: 'card task' }, h('form', { novalidate: true, onsubmit: e => {
      e.preventDefault();
      const f = Object.fromEntries(new FormData(e.target));
      act(api('tasks/' + t.id, 'PATCH', { title: f.title, minutes: num(f.minutes), description: f.description })
        .then(() => { state.editing = null; }), 'Saved', e.target);
    } },
      h('div', { class: 'row' },
        h('input', { name: 'title', value: t.title, 'aria-label': 'Title' }),
        h('input', { name: 'minutes', inputmode: 'numeric', value: String(t.minutes), 'aria-label': 'Minutes', title: 'Minutes' })),
      h('textarea', { name: 'description', placeholder: 'Description', value: t.description }),
      h('div', { class: 'actions' },
        h('button', { type: 'button', class: 'btn ghost', onclick: () => { state.editing = null; render(); } }, 'Cancel'),
        h('button', { class: 'btn primary' }, 'Save'))));
  }
  let confirmDel = false;
  const del = h('button', { class: 'btn ghost small danger', onclick: () => {
    if (!confirmDel) { confirmDel = true; del.textContent = 'Sure?'; setTimeout(() => { confirmDel = false; del.textContent = 'Delete'; }, 2500); return; }
    act(api('tasks/' + t.id, 'DELETE'), 'Deleted');
  } }, 'Delete');
  return h('li', { class: 'card task' + (t.done ? ' done' : '') },
    h('input', { type: 'checkbox', checked: !!t.done, 'aria-label': 'Done', onchange: e => act(api('tasks/' + t.id, 'PATCH', { done: e.target.checked })) }),
    h('span', { class: 'title' }, t.title),
    h('div', { class: 'side' },
      h('span', { class: 'chip' }, duration(t.minutes)),
      h('button', { class: 'btn ghost small', onclick: () => { state.editing = t.id; render(); } }, 'Edit'),
      del),
    t.description && h('p', { class: 'desc' }, t.description),
    h('p', { class: 'meta' }, `added ${when(t.createdAt)}` + (t.updatedAt !== t.createdAt ? ` · changed ${when(t.updatedAt)}` : '')));
}

function usersView() {
  const u = state.users, m = u.meta;
  const sortBy = field => { u.sort = u.sort === field ? '-' + field : field; u.page = 1; go(usersUrl()); };
  const th = (field, text, attrs = {}) => {
    const dir = u.sort === field ? 'ascending' : u.sort === '-' + field ? 'descending' : 'none';
    return h('th', { 'aria-sort': dir, ...attrs }, h('button', { class: 'sort', onclick: () => sortBy(field) }, text, h('span', { class: 'arrow' }, dir === 'ascending' ? '▲' : dir === 'descending' ? '▼' : '↕')));
  };
  const two = { rowspan: 2 };
  // name and email are cut to the column width; the whole text is in the tooltip
  const cut = (text, kid = text) => h('td', { title: text }, h('div', { class: 'cut' }, kid));
  let timer;
  const filterInput = field => h('input', { value: u.filter[field], placeholder: 'filter…', 'aria-label': `Filter ${field}`, oninput: e => {
    u.filter[field] = e.target.value; u.page = 1;
    clearTimeout(timer);
    timer = setTimeout(async () => {
      const pos = e.target.selectionStart;
      await go(usersUrl(), true);
      const again = document.querySelector(`[aria-label="Filter ${field}"]`);
      if (again) { again.focus(); again.setSelectionRange(pos, pos); }
    }, 350);
  } });
  // the role is a computed field too (withExists('admin')): sort and filter like any other
  const roleFilter = h('select', { 'aria-label': 'Filter role', onchange: e => { u.filter.isAdmin = e.target.value; u.page = 1; go(usersUrl()); } },
    [['', 'all'], ['true', 'admin'], ['false', 'user']].map(([v, text]) => h('option', { value: v, selected: u.filter.isAdmin === v }, text)));
  const open = row => go('/app/users/' + row.id);
  return [
    h('h1', {}, 'Users'),
    h('p', { class: 'sub' }, 'Sorting, filters, task counts (withCount), time still to do (withSum of minutes), the role (withExists): computed fields you can sort and filter by, and pages come from the backend: ',
      h('code', {}, 'QUERY /api/users'), ' with the body ', h('code', {}, JSON.stringify(usersQuery()))),
    h('div', { class: 'card table-wrap' }, h('table', { class: 'users' },
      h('thead', {},
        h('tr', {}, th('id', 'id', two), th('name', 'Name', two), th('email', 'Email', two), h('th'),
          h('th', { colspan: 2, class: 'group' }, 'To do'), th('createdAt', 'Created', two), th('isAdmin', 'Role', two)),
        h('tr', {}, th('tasksCount', 'Tasks', { class: 'num' }), th('todoCount', 'cnt', { class: 'num' }), th('todoMinutes', 'time', { class: 'num' })),
        h('tr', { class: 'filters-row' }, h('td'), h('td', {}, filterInput('name')), h('td', {}, filterInput('email')), h('td'), h('td'), h('td'), h('td'), h('td', {}, roleFilter))),
      h('tbody', {}, u.rows.length ? u.rows.map(r => h('tr', { class: 'click', onclick: () => open(r) },
        h('td', { class: 'mono' }, r.id),
        cut(r.name, link('/app/users/' + r.id, { class: 'link', onclick: e => e.stopPropagation() }, r.name)),
        cut(r.email),
        h('td', { class: 'mono num' }, r.tasksCount), h('td', { class: 'mono num' }, r.todoCount),
        h('td', { class: 'mono num' }, r.todoCount ? hhmm(r.todoMinutes) : '—'),
        h('td', { class: 'mono' }, whenLines(r.createdAt)),
        h('td', {}, r.isAdmin ? h('span', { class: 'badge' }, 'admin') : h('span', { class: 'muted' }, '—'))))
        : h('tr', {}, h('td', { colspan: 8, class: 'empty' }, 'Nobody matches the filters.'))))),
    m && h('div', { class: 'pager' },
      h('button', { class: 'btn small', disabled: m.currentPage <= 1, onclick: () => { u.page--; go(usersUrl()); } }, '← Previous'),
      h('span', {}, `Page ${m.currentPage} of ${m.lastPage} · ${count(m.total, 'user')}`),
      h('button', { class: 'btn small', disabled: m.currentPage >= m.lastPage, onclick: () => { u.page++; go(usersUrl()); } }, 'Next →')),
  ];
}

// The user page (admins), laid out like Jetstream's profile page:
// section title and description on the left, a card with the form and a footer button on the right.
function userView() {
  const u = state.user, self = u.id === state.me.id, isAdmin = u.isAdmin;
  const section = (title, desc, ...card) => h('section', { class: 'section' },
    h('div', { class: 'section-head' }, h('h2', {}, title), h('p', {}, desc)),
    h('div', { class: 'card section-card' }, ...card));
  const foot = (...kids) => h('div', { class: 'card-foot' }, ...kids);
  const profile = h('form', { novalidate: true, onsubmit: e => {
    e.preventDefault();
    const f = Object.fromEntries(new FormData(e.target));
    act(api('users/' + u.id, 'PATCH', { name: f.name, email: f.email }), 'Saved', e.target);
  } },
    h('div', { class: 'card-body stack' },
      h('label', {}, 'Name', h('input', { name: 'name', value: u.name, autocomplete: 'off' })),
      h('label', {}, 'Email', h('input', { name: 'email', value: u.email, autocomplete: 'off' }))),
    foot(h('button', { class: 'btn primary' }, 'Save')));
  const pass = h('form', { novalidate: true, onsubmit: e => {
    e.preventDefault();
    const form = e.target;
    act(api('users/' + u.id, 'PATCH', { password: form.elements.password.value }).then(() => form.reset()), 'Password set', form);
  } },
    h('div', { class: 'card-body stack' },
      h('label', {}, 'New password', h('input', { name: 'password', type: 'password', autocomplete: 'new-password' }))),
    foot(h('button', { class: 'btn' }, 'Set password')));
  const remove = () => confirmDialog(`Delete ${u.name}?`,
    `Their ${count(u.tasksCount, 'task')} (deleted explicitly by UserController@destroy) and sessions (cascadeOnDelete) go with the account.`,
    'Delete account', async () => {
      await api('users/' + u.id, 'DELETE');
      if (self) { state.token = null; state.me = null; store.set('sako-token', null); render(); return; }
      toast(`Deleted ${u.name}`); await go('/app/users', true);
    });
  const initials = u.name.split(/\s+/).map(w => w[0]).join('').slice(0, 2).toUpperCase();
  return [
    link('/app/users', { class: 'btn ghost small back' }, '← Users'),
    h('header', { class: 'profile-head' },
      h('div', { class: 'avatar', 'aria-hidden': 'true' }, initials),
      h('div', {},
        h('h1', {}, u.name, isAdmin && h('span', { class: 'badge title-badge' }, 'admin')),
        h('p', { class: 'sub' }, u.email)),
      h('dl', { class: 'facts' },
        h('div', {}, h('dt', {}, 'id'), h('dd', {}, u.id)),
        h('div', {}, h('dt', {}, 'tasks'), h('dd', {}, u.tasksCount)),
        h('div', {}, h('dt', {}, 'member since'), h('dd', {}, when(u.createdAt))),
        h('div', {}, h('dt', {}, 'updated'), h('dd', {}, when(u.updatedAt))))),
    section('Profile', 'Name and email address. The email must be unique (the unique rule, case-insensitive).', profile),
    section('Role', 'Admins see the user list and can edit users. POST /api/admins {userId} or DELETE /api/admins/{userId}.',
      h('div', { class: 'card-body' },
        h('label', { class: 'switch' },
          h('input', { type: 'checkbox', checked: isAdmin, onchange: e => act(
            e.target.checked ? api('admins', 'POST', { userId: u.id }) : api('admins/' + u.id, 'DELETE'),
            e.target.checked ? `${u.name} is now an admin` : `${u.name} is no longer an admin`) }),
          h('span', {}, 'Administrator')),
        self && h('p', { class: 'note' }, 'You cannot revoke your own role: the backend answers 422.'))),
    section('Password', 'An admin sets a password without the old one (UserPolicy). Everyone changes their own in the “Password” dialog in the top bar.', pass),
    section('Delete account', 'DELETE /api/users/' + u.id + '. UserController@destroy deletes the tasks explicitly (their foreign key is restrictOnDelete), sessions are cascadeOnDelete, and the admin role blocks the delete.',
      h('div', { class: 'card-body' }, h('p', { class: 'note' }, isAdmin
        ? 'Revoke the admin role first: while they have it, the admins.user_id foreign key stops the delete.'
        : u.tasksCount
          ? `The account goes for good, together with ${count(u.tasksCount, 'task')} and its sessions.`
          : 'The account goes for good, together with its sessions. There are no tasks.')),
      foot(h('button', { class: 'btn danger-fill', onclick: remove, disabled: isAdmin }, 'Delete user'))),
  ];
}

function confirmDialog(title, text, okText, onOk) {
  const err = h('p', { class: 'field-err' });
  const dlg = h('dialog', {}, h('h2', {}, title), h('p', { class: 'note' }, text), err,
    h('div', { class: 'actions' },
      h('button', { type: 'button', class: 'btn ghost', onclick: () => dlg.close() }, 'Cancel'),
      h('button', { type: 'button', class: 'btn danger-fill', onclick: async () => {
        try { await onOk(); dlg.close(); } catch (e) { err.textContent = e.message; }
      } }, okText)));
  dlg.addEventListener('close', () => dlg.remove());
  document.body.append(dlg);
  dlg.showModal();
}

function passwordDialog() {
  const form = h('form', { class: 'stack', novalidate: true, onsubmit: async e => {
    e.preventDefault();
    try {
      await api('password', 'PUT', Object.fromEntries(new FormData(form)));
      dlg.close(); toast('Password changed');
    } catch (e2) { showErrors(form, e2); }
  } },
    h('label', {}, 'Current password', h('input', { name: 'old', type: 'password', autocomplete: 'current-password' })),
    h('label', {}, 'New password', h('input', { name: 'new', type: 'password', autocomplete: 'new-password' })),
    h('label', {}, 'Repeat the new password', h('input', { name: 'repeat', type: 'password', autocomplete: 'new-password' })),
    h('div', { class: 'actions' },
      h('button', { type: 'button', class: 'btn ghost', onclick: () => dlg.close() }, 'Cancel'),
      h('button', { class: 'btn primary' }, 'Change password')));
  const dlg = h('dialog', {}, h('h2', {}, 'Change password'), form);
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
    h('a', { class: 'brand', href: '/' }, 'LARAVEL ◊ SAKO'),
    h('div', { class: 'card maint' },
      h('h1', {}, '503'),
      h('p', {}, 'Down for maintenance. The operator is rewinding the tape.'),
      h('p', { class: 'hint' }, h('code', {}, './sakosan up'), ' ends the maintenance.'),
      h('button', { class: 'btn primary', onclick: () => boot() }, 'Try again')));
}

function render() {
  if (!state.token || !state.me) { root.replaceChildren(authView()); return; }
  const view = { users: usersView, user: userView }[state.view] ?? tasksView;
  root.replaceChildren(bar(), h('main', {}, view()),
    h('footer', {}, 'Laravel SAKO · a REST API in SAKO (ZAM-41, 1962) · the database is a magnetic drum'));
}

async function boot(err) {
  try {
    if (err) throw err;
    fromUrl();
    if (state.token) await load();
    render();
  } catch (e) {
    if (e.status === 503) root.replaceChildren(maintenanceView());
    else if (e.status === 401) { state.me = null; render(); }
    else root.replaceChildren(h('p', { class: 'boot' }, e.status === 500 ? 'No tables? Run: ./sakosan migrate' : e.message));
  }
}
boot();
