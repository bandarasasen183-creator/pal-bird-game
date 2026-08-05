/* ============================================================
   Copilot Podcast — main.js
   ============================================================ */

const prefersReducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

/* ============ Episode data ============ */
const EPISODES = [
  {
    num: 142,
    title: "The Ghost in the Autocomplete",
    desc: "Dr. Amara Chen on what models actually 'know' about your codebase — and what they only pretend to.",
    duration: "48:07",
    tags: ["AI", "Deep Dive"],
  },
  {
    num: 141,
    title: "Shipping at 3AM: Confessions of a Solo Dev",
    desc: "Indie hacker Leo Marsh built a $40k/mo product with an AI pair programmer and zero coworkers.",
    duration: "39:22",
    tags: ["Indie", "Career"],
  },
  {
    num: 140,
    title: "Design Systems That Design Themselves",
    desc: "Figma's Rosa Lindqvist on generative UI, token pipelines, and why taste is the last moat.",
    duration: "52:41",
    tags: ["Design", "Tools"],
  },
  {
    num: 139,
    title: "The Code Review Is Dead. Long Live the Code Review.",
    desc: "How three teams rebuilt their review culture when half the diff was machine-written.",
    duration: "44:15",
    tags: ["Culture", "Teams"],
  },
  {
    num: 138,
    title: "Prompt Engineering Is a Lie (Sort Of)",
    desc: "A linguist and a compiler engineer argue about whether talking to machines is a real skill.",
    duration: "57:03",
    tags: ["Debate", "AI"],
  },
  {
    num: 137,
    title: "Open Source in the Age of Infinite Forks",
    desc: "Maintainer burnout, license wars, and the surprising renaissance of tiny libraries.",
    duration: "41:38",
    tags: ["Open Source"],
  },
];

/* ============ Render episode cards ============ */
const episodeList = document.getElementById("episodeList");

const PLAY_ICON = '<svg viewBox="0 0 24 24" width="18" height="18" fill="currentColor"><path d="M8 5.14v14l11-7-11-7z"/></svg>';
const PAUSE_ICON = '<svg viewBox="0 0 24 24" width="18" height="18" fill="currentColor"><path d="M6 5h4v14H6zM14 5h4v14h-4z"/></svg>';

EPISODES.forEach((ep, i) => {
  const card = document.createElement("article");
  card.className = "ep-card reveal";
  card.style.setProperty("--stagger", `${(i % 3) * 0.1}s`);
  card.dataset.index = i;
  card.innerHTML = `
    <div class="ep-card__top">
      <span class="ep-card__num">EP ${ep.num}</span>
      <span class="ep-card__dur">${ep.duration}</span>
    </div>
    <h3>${ep.title}</h3>
    <p class="ep-card__desc">${ep.desc}</p>
    <div class="ep-card__foot">
      <div class="ep-card__tags">${ep.tags.map((t) => `<span class="tag">${t}</span>`).join("")}</div>
      <button class="ep-card__play" aria-label="Play episode ${ep.num}">${PLAY_ICON}</button>
    </div>
    <div class="ep-card__progress"><i></i></div>
  `;
  episodeList.appendChild(card);
});

/* ============ Simulated player + mini player ============ */
const miniPlayer = document.getElementById("miniPlayer");
const miniTitle = document.getElementById("miniTitle");
const miniTime = document.getElementById("miniTime");
const miniBar = document.getElementById("miniBar");
const miniToggle = document.getElementById("miniToggle");
const miniClose = document.getElementById("miniClose");

const player = {
  index: null,
  elapsed: 0,
  total: 0,
  playing: false,
  timer: null,
};

function parseDuration(str) {
  const [m, s] = str.split(":").map(Number);
  return m * 60 + s;
}

function formatTime(sec) {
  const m = String(Math.floor(sec / 60)).padStart(2, "0");
  const s = String(Math.floor(sec % 60)).padStart(2, "0");
  return `${m}:${s}`;
}

function currentCard() {
  return episodeList.querySelector(`.ep-card[data-index="${player.index}"]`);
}

function renderPlayerState() {
  const ep = EPISODES[player.index];
  miniTitle.textContent = `EP ${ep.num} — ${ep.title}`;
  miniTime.textContent = `${formatTime(player.elapsed)} / ${ep.duration}`;
  const pct = (player.elapsed / player.total) * 100;
  miniBar.style.width = `${pct}%`;
  const bar = currentCard()?.querySelector(".ep-card__progress i");
  if (bar) bar.style.width = `${pct}%`;

  miniToggle.innerHTML = player.playing ? PAUSE_ICON : PLAY_ICON;
  miniToggle.setAttribute("aria-label", player.playing ? "Pause" : "Play");
  miniPlayer.classList.toggle("is-paused", !player.playing);

  const cardBtn = currentCard()?.querySelector(".ep-card__play");
  if (cardBtn) cardBtn.innerHTML = player.playing ? PAUSE_ICON : PLAY_ICON;
}

function tick() {
  player.elapsed += 1;
  if (player.elapsed >= player.total) {
    player.elapsed = player.total;
    pause();
  }
  renderPlayerState();
}

function play(index) {
  if (player.index !== index) {
    // switching episodes: reset previous card
    const prev = currentCard();
    if (prev) {
      prev.classList.remove("is-playing");
      prev.querySelector(".ep-card__play").innerHTML = PLAY_ICON;
      prev.querySelector(".ep-card__progress i").style.width = "0%";
    }
    player.index = index;
    player.elapsed = 0;
    player.total = parseDuration(EPISODES[index].duration);
  }
  player.playing = true;
  clearInterval(player.timer);
  player.timer = setInterval(tick, 1000);
  currentCard()?.classList.add("is-playing");
  miniPlayer.classList.add("is-open");
  miniPlayer.setAttribute("aria-hidden", "false");
  renderPlayerState();
}

function pause() {
  player.playing = false;
  clearInterval(player.timer);
  renderPlayerState();
}

episodeList.addEventListener("click", (e) => {
  const card = e.target.closest(".ep-card");
  if (!card) return;
  const index = Number(card.dataset.index);
  if (player.index === index && player.playing) pause();
  else play(index);
});

miniToggle.addEventListener("click", () => {
  if (player.index === null) return;
  player.playing ? pause() : play(player.index);
});

miniClose.addEventListener("click", () => {
  pause();
  currentCard()?.classList.remove("is-playing");
  miniPlayer.classList.remove("is-open");
  miniPlayer.setAttribute("aria-hidden", "true");
});

// Seek by clicking the mini-player progress bar
miniPlayer.querySelector(".mini-player__progress").addEventListener("click", (e) => {
  if (player.index === null) return;
  const rect = e.currentTarget.getBoundingClientRect();
  const ratio = (e.clientX - rect.left) / rect.width;
  player.elapsed = Math.round(player.total * Math.min(Math.max(ratio, 0), 1));
  renderPlayerState();
});

/* ============ Hero waveform bars ============ */
const heroWave = document.getElementById("heroWave");
if (heroWave) {
  const BARS = 42;
  for (let i = 0; i < BARS; i++) {
    const bar = document.createElement("i");
    // organic wave shape: sum of two sines with a bit of jitter
    const h = 30 + 55 * Math.abs(Math.sin(i * 0.35) * 0.6 + Math.sin(i * 0.13) * 0.4);
    bar.style.height = `${Math.min(h, 100)}%`;
    bar.style.setProperty("--d", (i * 0.07).toFixed(2));
    heroWave.appendChild(bar);
  }
}

/* ============ Nav: scrolled state + mobile menu ============ */
const nav = document.getElementById("nav");
const burger = document.getElementById("burger");
const navLinks = document.getElementById("navLinks");

window.addEventListener("scroll", () => {
  nav.classList.toggle("is-scrolled", window.scrollY > 24);
}, { passive: true });

burger.addEventListener("click", () => {
  const open = navLinks.classList.toggle("is-open");
  burger.setAttribute("aria-expanded", String(open));
  burger.setAttribute("aria-label", open ? "Close menu" : "Open menu");
});

navLinks.addEventListener("click", (e) => {
  if (e.target.closest("a")) {
    navLinks.classList.remove("is-open");
    burger.setAttribute("aria-expanded", "false");
  }
});

/* ============ Scroll reveal ============ */
const revealObserver = new IntersectionObserver(
  (entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add("is-visible");
        revealObserver.unobserve(entry.target);
      }
    });
  },
  { threshold: 0.12, rootMargin: "0px 0px -40px 0px" }
);
document.querySelectorAll(".reveal").forEach((el) => revealObserver.observe(el));

/* ============ Animated counters ============ */
function animateCounter(el) {
  const target = parseFloat(el.dataset.count);
  const decimals = Number(el.dataset.decimals || (Number.isInteger(target) ? 0 : 1));
  const suffix = el.dataset.suffix || "";
  const duration = 1600;
  const start = performance.now();

  function frame(now) {
    const t = Math.min((now - start) / duration, 1);
    const eased = 1 - Math.pow(1 - t, 3); // ease-out cubic
    el.textContent = (target * eased).toFixed(decimals) + suffix;
    if (t < 1) requestAnimationFrame(frame);
  }
  if (prefersReducedMotion) {
    el.textContent = target.toFixed(decimals) + suffix;
  } else {
    requestAnimationFrame(frame);
  }
}

const counterObserver = new IntersectionObserver(
  (entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        animateCounter(entry.target);
        counterObserver.unobserve(entry.target);
      }
    });
  },
  { threshold: 0.6 }
);
document.querySelectorAll("[data-count]").forEach((el) => counterObserver.observe(el));

/* ============ Cursor glow + card spotlight ============ */
if (!prefersReducedMotion && matchMedia("(pointer: fine)").matches) {
  const glow = document.querySelector(".cursor-glow");
  document.addEventListener("pointermove", (e) => {
    glow.style.setProperty("--mx", `${e.clientX}px`);
    glow.style.setProperty("--my", `${e.clientY}px`);
  }, { passive: true });

  // Per-card spotlight position for .ep-card::before
  episodeList.addEventListener("pointermove", (e) => {
    const card = e.target.closest(".ep-card");
    if (!card) return;
    const rect = card.getBoundingClientRect();
    card.style.setProperty("--cx", `${e.clientX - rect.left}px`);
    card.style.setProperty("--cy", `${e.clientY - rect.top}px`);
  }, { passive: true });

  // 3D tilt on hover
  document.querySelectorAll(".tilt").forEach((el) => {
    el.addEventListener("pointermove", (e) => {
      const rect = el.getBoundingClientRect();
      const x = (e.clientX - rect.left) / rect.width - 0.5;
      const y = (e.clientY - rect.top) / rect.height - 0.5;
      el.style.transform = `perspective(900px) rotateY(${x * 8}deg) rotateX(${-y * 8}deg)`;
    });
    el.addEventListener("pointerleave", () => {
      el.style.transform = "";
    });
  });
}

/* ============ Subscribe form ============ */
const form = document.getElementById("subscribeForm");
const formMsg = document.getElementById("formMsg");

form.addEventListener("submit", (e) => {
  e.preventDefault();
  const email = form.email.value.trim();
  const valid = /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
  formMsg.classList.toggle("is-error", !valid);
  if (!valid) {
    formMsg.textContent = "Hmm, that email doesn't look right — mind double-checking?";
    return;
  }
  formMsg.textContent = "🎉 You're in! Check your inbox for a welcome note.";
  form.reset();
});

/* ============ Footer year ============ */
document.getElementById("year").textContent = new Date().getFullYear();
