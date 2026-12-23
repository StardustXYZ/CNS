// Changing page with a sideways swipe or, on the PC, with the arrow keys.
import { shared } from "./stato.js";
import { PAGES, route } from "./naviga.js";

const SWIPE_MIN = 70;      // px sideways to change page
const SWIPE_EDGE = 24;     // touches starting this close to the screen edge are Android's "back" gesture
let swipe = null; // the touch in progress: {x, y, horizontal}

/** The menu page a swipe leads to (step +1 = next, -1 = previous), or null at the ends and off the menu. */
function swipeTarget(step) {
    const index = PAGES.findIndex((p) => p.path === route().path || (p.path === "/" && route().path === ""));
    const target = index === -1 ? null : PAGES[index + step];
    return target ? `#${target.path}` : null;
}

function endSwipe() {
    swipe = null;
    const app = document.getElementById("app");
    app.style.transition = "";
    app.style.transform = "";
}

document.addEventListener("touchstart", (e) => {
    swipe = null;
    if (e.touches.length !== 1) return;
    const t = e.touches[0];
    if (t.clientX < SWIPE_EDGE || t.clientX > window.innerWidth - SWIPE_EDGE) return;
    if (e.target.closest(".nav-links, .segments, dialog, input, select, textarea")) return; // they scroll or type by themselves
    swipe = { x: t.clientX, y: t.clientY, horizontal: null };
}, { passive: true });

document.addEventListener("touchmove", (e) => {
    if (!swipe) return;
    const dx = e.touches[0].clientX - swipe.x;
    const dy = e.touches[0].clientY - swipe.y;
    // Decide once, after a few px: sideways = swipe, otherwise the page is just scrolling
    if (swipe.horizontal === null && Math.hypot(dx, dy) > 12) swipe.horizontal = Math.abs(dx) > Math.abs(dy) * 1.5;
    if (swipe.horizontal && swipeTarget(dx < 0 ? 1 : -1)) {
        const app = document.getElementById("app");
        app.style.transition = "none";
        app.style.transform = `translateX(${dx / 4}px)`; // the page follows the finger a little
    }
}, { passive: true });

document.addEventListener("touchend", (e) => {
    if (!swipe) return;
    const dx = e.changedTouches[0].clientX - swipe.x;
    const horizontal = swipe.horizontal;
    endSwipe();
    if (!horizontal || Math.abs(dx) < SWIPE_MIN) return;
    const step = dx < 0 ? 1 : -1; // finger to the left: next page
    const target = swipeTarget(step);
    if (!target) return;
    shared.swipeDirection = step > 0 ? "next" : "prev";
    location.hash = target;
});

document.addEventListener("touchcancel", endSwipe);

// On the PC the arrow keys do what the swipe does on the phone (not while typing in a box)
document.addEventListener("keydown", (e) => {
    if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
    if (e.target.closest("input, textarea, select, dialog, [contenteditable]")) return;
    const step = e.key === "ArrowRight" ? 1 : e.key === "ArrowLeft" ? -1 : 0;
    const target = step && swipeTarget(step);
    if (!target) return;
    e.preventDefault();
    shared.swipeDirection = step > 0 ? "next" : "prev";
    location.hash = target;
});

// The slide-in class goes away once played, so a later redraw never starts from an old animation
document.getElementById("app").addEventListener("animationend", (e) => e.currentTarget.classList.remove("swipe-next", "swipe-prev"));
