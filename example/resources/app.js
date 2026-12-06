// Laravel SAKO, przykład: logowanie i lista moich zadań (kopiowane do public/resources).
// Token z POST /api/login trzymamy w localStorage i wysyłamy jako Authorization: Bearer.
const app = document.getElementById('app');
const store = {
  get: () => { try { return localStorage.getItem('sako-token'); } catch { return null; } },
  set: t => { try { t ? localStorage.setItem('sako-token', t) : localStorage.removeItem('sako-token'); } catch {} },
};
let token = store.get();

async function api(path, method = 'GET', body) {
  const headers = token ? { Authorization: 'Bearer ' + token } : {};
  const r = await fetch('/api/' + path, { method, headers, body: body && JSON.stringify(body) });
  const json = r.status === 204 ? null : await r.json();
  if (r.status === 401) { token = null; store.set(null); }
  if (!r.ok) throw Object.assign(new Error(json?.message ?? r.status), { status: r.status });
  return json;
}
const el = html => { const t = document.createElement('template'); t.innerHTML = html.trim(); return t.content; };
const show = msg => { const o = app.querySelector('output'); if (o) o.textContent = msg; };
const act = p => p.then(render).catch(e => e.status === 401 ? render() : show(e.message));

function loginView() {
  app.replaceChildren(el(`
    <div class="cols">
      <form id="login"><h2>Zaloguj</h2>
        <input name="email" type="email" placeholder="email" required>
        <input name="password" type="password" placeholder="hasło" required>
        <button>Zaloguj</button></form>
      <form id="register"><h2>Załóż konto</h2>
        <input name="name" placeholder="imię" maxlength="20" required>
        <input name="email" type="email" placeholder="email" maxlength="32" required>
        <input name="password" type="password" placeholder="hasło (min. 8)" required>
        <button>Załóż i zaloguj</button></form>
    </div><p><output></output></p>`));
  const login = async (email, password) => {
    const r = await api('login', 'POST', { email, password });
    token = r.token; store.set(token);
  };
  app.querySelector('#login').onsubmit = e => {
    e.preventDefault();
    const f = new FormData(e.target);
    act(login(f.get('email'), f.get('password')));
  };
  app.querySelector('#register').onsubmit = e => {
    e.preventDefault();
    const f = Object.fromEntries(new FormData(e.target));
    act(api('users', 'POST', f).then(() => login(f.email, f.password)));
  };
}

async function tasksView() {
  const [{ data: me }, { data: tasks }] = await Promise.all([api('user'), api('tasks')]);
  app.replaceChildren(el(`
    <p class="me">Zalogowano: <b></b> <button id="logout">Wyloguj</button></p>
    <form><input name="title" maxlength="40" placeholder="Nowe zadanie">
      <input name="hours" type="number" step="0.25" value="1" style="width:5em"> h <button>Dodaj</button></form>
    <p><output></output></p><ul></ul>`));
  app.querySelector('.me b').textContent = `${me.name} (${me.email})`;
  app.querySelector('#logout').onclick = () =>
    api('logout', 'POST').finally(() => { token = null; store.set(null); render(); });
  const ul = app.querySelector('ul');
  for (const t of tasks) {
    const li = el('<li><input type="checkbox"> <span></span> <button title="Zmień godziny">h</button> <button title="Usuń">×</button></li>').firstChild;
    const [check, , hours, del] = li.children;
    check.checked = !!t.done;
    li.querySelector('span').textContent = `${t.title} (${t.hours} h)`;
    check.onchange = () => act(api('tasks/' + t.id, 'PATCH', { done: check.checked }));
    hours.onclick = () => {
      const h = prompt('Godziny (0–24):', t.hours);
      if (h !== null) act(api('tasks/' + t.id, 'PATCH', { hours: Number(h) }));
    };
    del.onclick = () => act(api('tasks/' + t.id, 'DELETE'));
    ul.append(li);
  }
  if (!tasks.length) ul.replaceWith(el('<p>Brak zadań. Dodaj pierwsze.</p>'));
  app.querySelector('form').onsubmit = e => {
    e.preventDefault();
    const f = new FormData(e.target);
    act(api('tasks', 'POST', { title: f.get('title'), hours: Number(f.get('hours')) }));
  };
}

function render() {
  if (!token) return loginView();
  return tasksView().catch(e => {
    if (e.status === 401) return loginView();
    app.textContent = e.status === 500 ? 'Brak tabel? Uruchom: ./sakosan migrate' : e.message;
  });
}
render();
