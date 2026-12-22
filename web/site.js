// Turns the deck to the page of the section under it.
const deck = document.querySelector(".deck");
const images = new Map([...deck.querySelectorAll("img")].map((image) => [image.dataset.name, image]));
const links = [...deck.querySelectorAll(".pill a")];
const steps = [...document.querySelectorAll("[data-deck]")];

function show(name) {
  if (deck.dataset.show === name && deck.dataset.ready) return;
  const image = images.get(name);
  deck.dataset.show = name;
  deck.dataset.ready = "yes";
  const width = Number(image.getAttribute("width"));
  deck.style.setProperty("--w", width);
  deck.style.setProperty("--h", image.getAttribute("height"));
  if (width < 300) deck.dataset.small = name.startsWith("closed") ? "closed" : "row"; else delete deck.dataset.small;
  for (const other of images.values()) other.classList.toggle("on", other === image);
  for (const link of links) {
    if (link.dataset.for.split(" ").includes(name)) link.setAttribute("aria-current", "true"); else link.removeAttribute("aria-current");
  }
}

function follow() {
  const line = innerHeight * 0.44;
  let current = steps[0];
  for (const step of steps) if (step.getBoundingClientRect().top <= line) current = step;
  show(current.dataset.deck);
}
addEventListener("scroll", follow, { passive: true });
addEventListener("resize", follow);

// It opens once, the way it does on a Mac.
if (scrollY < 10 && !matchMedia("(prefers-reduced-motion: reduce)").matches) {
  show("closed-calendar");
  setTimeout(follow, 650);
} else follow();

for (const button of document.querySelectorAll("[data-copy]")) {
  const label = button.querySelector("span");
  button.addEventListener("click", async () => {
    try { await navigator.clipboard.writeText(button.dataset.copy); label.textContent = "Copied"; }
    catch { getSelection().selectAllChildren(button.querySelector("code")); label.textContent = "Press ⌘C"; }
    setTimeout(() => { label.textContent = "Copy"; }, 2000);
  });
}
