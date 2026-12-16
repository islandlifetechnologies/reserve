const statusEl = document.getElementById('status');
const itemsListEl = document.getElementById('items-list');
const usernameInput = document.getElementById('username');

function renderItems(items) {
  itemsListEl.innerHTML = '';
  for (const item of items) {
    const li = document.createElement('li');
    li.textContent = `#${item.id} - ${item.name} (${item.status})`;
    itemsListEl.appendChild(li);
  }
}

document.getElementById('login-btn').addEventListener('click', async () => {
  const res = await fetch('/api/login', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    credentials: 'include',
    body: JSON.stringify({ username: usernameInput.value }),
  });
  const text = await res.text();
  statusEl.textContent = `POST /login -> ${res.status}: ${text}`;
});

document.getElementById('items-btn').addEventListener('click', async () => {
  const res = await fetch('/api/items', {
    credentials: 'include',
  });
  const text = await res.text();
  if (res.ok) {
    const data = JSON.parse(text);
    const items = data.items || [];
    renderItems(items);
    statusEl.textContent = `GET /items -> 200 OK (${items.length} items)`;
  } else {
    renderItems([]);
    statusEl.textContent = `GET /items -> ${res.status}: ${text}`;
  }
});

document.getElementById('logout-btn').addEventListener('click', async () => {
  const res = await fetch('/api/logout', {
    method: 'POST',
    credentials: 'include',
  });
  const text = await res.text();
  renderItems([]);
  statusEl.textContent = `POST /logout -> ${res.status}: ${text}`;
});
