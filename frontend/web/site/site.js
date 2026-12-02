const API = '/api';

function header(active = '') {
  return `<header class="topbar"><div class="container nav"><a class="brand" href="/"><span class="brand-mark">▶</span><span>Caption<span style="color:var(--purple)">Pro</span></span></a><button class="menu-toggle" aria-label="Toggle navigation">☰</button><nav class="navlinks"><a class="${active==='home'?'active':''}" href="/">Home</a><a class="${active==='about'?'active':''}" href="/about">About</a><a class="${active==='contact'?'active':''}" href="/contact">Contact</a><a class="workspace-link" href="/workspace/#/dashboard" hidden>Workspace</a><a class="profile-link" href="/profile" hidden>Profile</a></nav><div class="actions"><a class="button secondary login-link" href="/login">Log in</a><a class="button signup-link" href="/register">Get started</a><a class="button workspace-button" href="/workspace/#/dashboard" hidden>Open workspace</a></div></div></header>`;
}

function footer() {
  return `<footer class="footer"><div class="container footer-row"><a class="brand" href="/"><span class="brand-mark">▶</span><span>Caption<span style="color:var(--purple)">Pro</span></span></a><span>Make every word count.</span></div></footer>`;
}

function mountShell(active) {
  const mount = document.querySelector('[data-header]');
  if (mount) mount.innerHTML = header(active);
  const foot = document.querySelector('[data-footer]');
  if (foot) foot.innerHTML = footer();
  document.querySelector('.menu-toggle')?.addEventListener('click', () => document.querySelector('.navlinks')?.classList.toggle('open'));
  updateNavigation();
}

async function api(path, options = {}) {
  const response = await fetch(`${API}${path}`, {
    credentials: 'same-origin',
    headers: { 'Content-Type': 'application/json', ...(options.headers || {}) },
    ...options,
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(body.detail || 'Something went wrong. Please try again.');
  return body;
}

async function updateNavigation() {
  try {
    await api('/auth/me', { method: 'GET', headers: {} });
    document.querySelectorAll('.workspace-link,.profile-link,.workspace-button').forEach(el => el.hidden = false);
    document.querySelectorAll('.login-link,.signup-link').forEach(el => el.hidden = true);
  } catch (_) {
    document.querySelectorAll('.workspace-link,.profile-link,.workspace-button').forEach(el => el.hidden = true);
    document.querySelectorAll('.login-link,.signup-link').forEach(el => el.hidden = false);
  }
}

function showError(message) {
  const node = document.querySelector('.form-error');
  if (node) { node.textContent = message; node.style.display = 'block'; }
}

function bindAuthForm() {
  const form = document.querySelector('[data-auth-form]');
  if (!form) return;
  form.addEventListener('submit', async event => {
    event.preventDefault();
    const submit = form.querySelector('[type=submit]');
    const data = Object.fromEntries(new FormData(form));
    const register = form.dataset.authForm === 'register';
    if (register && data.password !== data.confirm) return showError('Your passwords do not match.');
    submit.disabled = true;
    submit.textContent = register ? 'Creating account…' : 'Signing in…';
    try {
      await api(`/auth/session/${register ? 'register' : 'login'}`, {
        method: 'POST',
        body: JSON.stringify({ email: data.email, password: data.password }),
      });
      window.location.assign('/workspace/#/dashboard');
    } catch (error) {
      showError(error.message);
      submit.disabled = false;
      submit.textContent = register ? 'Create account' : 'Log in';
    }
  });
}

async function loadProfile() {
  const email = document.querySelector('[data-profile-email]');
  if (!email) return;
  try {
    const [user, usage] = await Promise.all([api('/auth/me'), api('/usage')]);
    email.textContent = user.email;
    document.querySelector('[data-profile-plan]').textContent = `${user.plan || 'free'} PLAN`.toUpperCase();
    document.querySelector('[data-month-usage]').textContent = `${(usage.this_month_seconds_processed / 60).toFixed(1)} min`;
    document.querySelector('[data-total-usage]').textContent = `${(usage.total_seconds_processed / 60).toFixed(1)} min`;
    document.querySelector('[data-video-usage]').textContent = `${usage.videos_processed}`;
  } catch (_) {
    window.location.replace('/login?next=%2Fprofile');
  }
  document.querySelector('[data-logout]')?.addEventListener('click', async () => {
    try { await api('/auth/logout', { method: 'POST', body: '{}' }); }
    finally { window.location.assign('/'); }
  });
}

mountShell(document.body.dataset.active || '');
bindAuthForm();
loadProfile();
