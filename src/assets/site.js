// iselinbast.no – mobile menu, front-page carousel and image lightbox.
(function () {
  const esc = s => String(s || '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

  // ---------- Mobile menu ----------
  const toggle = document.querySelector('.menu-toggle');
  if (toggle) toggle.addEventListener('click', () => {
    const bar = toggle.closest('.topbar');
    bar.classList.toggle('open');
    toggle.setAttribute('aria-expanded', bar.classList.contains('open'));
  });

  // ---------- Front page: random works, at least one of each kind ----------
  const track = document.querySelector('[data-carousel]');
  if (track && window.ARTWORKS) {
    const shuffle = a => { a = a.slice(); for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
    const all = shuffle(ARTWORKS), chosen = [], kinds = new Set();
    for (const a of all) if (!kinds.has(a.kind)) { kinds.add(a.kind); chosen.push(a); }
    for (const a of all) if (chosen.length < 16 && !chosen.includes(a)) chosen.push(a);
    track.innerHTML = shuffle(chosen.slice(0, 16)).map(a =>
      `<figure><a href="${esc(a.f)}" data-page="${esc(a.page)}" data-kind="${esc(a.kind)}"><img src="${esc(a.t)}" alt="${esc(a.title || a.kind)}" loading="lazy"></a>` +
      `<figcaption><span class="kind">${esc(a.kind)}</span>${esc(a.title)}</figcaption></figure>`).join('');
    document.querySelectorAll('[data-scroll]').forEach(b => b.addEventListener('click', () =>
      track.scrollBy({ left: (b.dataset.scroll === 'next' ? 1 : -1) * track.clientWidth * .8, behavior: 'smooth' })));
  }

  // ---------- Lightbox for every gallery image ----------
  const FR = document.documentElement.lang === "fr";
  const L = FR ? { close: "Fermer", prev: "Précédent", next: "Suivant", more: "Voir plus : " } : { close: "Lukk", prev: "Forrige", next: "Neste", more: "Se flere: " };
  const lb = document.createElement('div');
  lb.className = 'lightbox';
  lb.innerHTML = '<button class="close" type="button" aria-label="' + L.close + '">×</button><button class="nav prev" type="button" aria-label="' + L.prev + '">‹</button>' +
    '<button class="nav next" type="button" aria-label="' + L.next + '">›</button><img alt=""><p></p><a class="more" hidden></a>';
  document.body.appendChild(lb);
  let group = [], at = 0;
  const links = root => [...root.querySelectorAll('figure > a[href^="/img/"], figure > a[href*=".jpg"]')];
  function show(i) {
    at = (i + group.length) % group.length;
    const a = group[at], fig = a.closest('figure'), cap = fig.querySelector('figcaption');
    const kind = cap && cap.querySelector('.kind') ? cap.querySelector('.kind').textContent : '';
    lb.querySelector('img').src = a.getAttribute('href');
    lb.querySelector('img').alt = a.querySelector('img') ? a.querySelector('img').alt : '';
    lb.querySelector('p').textContent = cap ? [kind, cap.textContent.slice(kind.length)].filter(Boolean).join(' · ') : '';
    const more = lb.querySelector('.more');
    if (a.dataset.page) { more.hidden = false; more.href = a.dataset.page; more.textContent = L.more + (a.dataset.kind || ''); } else more.hidden = true;
    lb.querySelectorAll('.nav').forEach(b => { b.hidden = group.length < 2; });
  }
  document.addEventListener('click', e => {
    const a = e.target.closest('figure > a');
    if (a && !lb.contains(a) && /\.(jpe?g|png)$/i.test(a.getAttribute('href'))) {
      e.preventDefault();
      group = links(a.closest('.gallery, [data-carousel], .ex-poster, main') || document);
      show(group.indexOf(a));
      lb.classList.add('open');
      return;
    }
    if (e.target.closest('.lightbox .prev')) show(at - 1);
    else if (e.target.closest('.lightbox .next')) show(at + 1);
    else if (e.target === lb || e.target.closest('.lightbox .close')) lb.classList.remove('open');
  });
  document.addEventListener('keydown', e => {
    if (!lb.classList.contains('open')) return;
    if (e.key === 'Escape') lb.classList.remove('open');
    if (e.key === 'ArrowLeft') show(at - 1);
    if (e.key === 'ArrowRight') show(at + 1);
  });
})();
