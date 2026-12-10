const menuButton = document.querySelector('.menu-toggle');
const menu = document.querySelector('#site-nav');

function closeMenu() {
  menu.classList.remove('open');
  menuButton.setAttribute('aria-expanded', 'false');
  menuButton.setAttribute('aria-label', 'Abrir menú');
}

menuButton.addEventListener('click', () => {
  const isOpen = menu.classList.toggle('open');
  menuButton.setAttribute('aria-expanded', String(isOpen));
  menuButton.setAttribute('aria-label', isOpen ? 'Cerrar menú' : 'Abrir menú');
});
menu.querySelectorAll('a').forEach(link => link.addEventListener('click', closeMenu));
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && menu.classList.contains('open')) {
    closeMenu();
    menuButton.focus();
  }
});

const track = document.querySelector('#promo-track');
const slides = [...track.querySelectorAll('.promo-card')];
const previousButton = document.querySelector('#carousel-prev');
const nextButton = document.querySelector('#carousel-next');
const rotationButton = document.querySelector('#carousel-toggle');
const controls = document.querySelector('.carousel-buttons');
const carouselCount = document.querySelector('#carousel-count');
const currentSlide = document.querySelector('#current-slide');
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
let activeIndex = 0;
let scrollFrame = 0;
let rotationTimer = 0;
let rotationWanted = slides.length > 1 && !reducedMotion.matches;
let carouselVisible = !('IntersectionObserver' in window);

if (slides.length > 1) controls.hidden = false;

function slideOffset(index) {
  return slides[index].offsetLeft - slides[0].offsetLeft;
}

function updateActiveSlide() {
  let nearest = 0;
  let nearestDistance = Infinity;
  slides.forEach((slide, index) => {
    const distance = Math.abs(slideOffset(index) - track.scrollLeft);
    if (distance < nearestDistance) {
      nearestDistance = distance;
      nearest = index;
    }
  });
  if (nearest !== activeIndex) {
    activeIndex = nearest;
    currentSlide.textContent = String(nearest + 1).padStart(2, '0');
  }
  previousButton.disabled = activeIndex === 0;
  nextButton.disabled = activeIndex === slides.length - 1;
}

function goToSlide(index) {
  const target = Math.max(0, Math.min(index, slides.length - 1));
  track.scrollTo({ left: slideOffset(target), behavior: reducedMotion.matches ? 'auto' : 'smooth' });
}

function updateRotationButton() {
  rotationButton.hidden = reducedMotion.matches || slides.length < 2;
  rotationButton.textContent = rotationWanted ? 'Pausar' : 'Reanudar';
  rotationButton.setAttribute('aria-label', rotationWanted ? 'Pausar rotación automática' : 'Reanudar rotación automática');
  carouselCount.setAttribute('aria-live', rotationWanted ? 'off' : 'polite');
}

function scheduleRotation() {
  clearTimeout(rotationTimer);
  if (!rotationWanted || !carouselVisible || document.hidden || reducedMotion.matches) return;
  rotationTimer = window.setTimeout(() => {
    goToSlide((activeIndex + 1) % slides.length);
    scheduleRotation();
  }, 6500);
}

function pauseRotation() {
  if (!rotationWanted) return;
  rotationWanted = false;
  updateRotationButton();
  scheduleRotation();
}

previousButton.addEventListener('click', () => {
  pauseRotation();
  goToSlide(activeIndex - 1);
});
nextButton.addEventListener('click', () => {
  pauseRotation();
  goToSlide(activeIndex + 1);
});
rotationButton.addEventListener('click', () => {
  rotationWanted = !rotationWanted;
  updateRotationButton();
  scheduleRotation();
});
track.addEventListener('keydown', event => {
  if (event.target !== track) return;
  if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
    event.preventDefault();
    pauseRotation();
    goToSlide(activeIndex + (event.key === 'ArrowRight' ? 1 : -1));
  }
});
track.addEventListener('pointerenter', pauseRotation);
track.addEventListener('pointerdown', pauseRotation);
track.addEventListener('focusin', pauseRotation);
track.addEventListener('wheel', pauseRotation, { passive: true });
track.addEventListener('scroll', () => {
  cancelAnimationFrame(scrollFrame);
  scrollFrame = requestAnimationFrame(updateActiveSlide);
}, { passive: true });
window.addEventListener('resize', updateActiveSlide);
document.addEventListener('visibilitychange', scheduleRotation);
reducedMotion.addEventListener('change', () => {
  if (reducedMotion.matches) rotationWanted = false;
  updateRotationButton();
  scheduleRotation();
});
if ('IntersectionObserver' in window) {
  new IntersectionObserver(([entry]) => {
    carouselVisible = entry.isIntersecting;
    scheduleRotation();
  }, { threshold: .2 }).observe(track);
}
updateActiveSlide();
updateRotationButton();
scheduleRotation();
